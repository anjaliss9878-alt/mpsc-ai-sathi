import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_batch_seeder.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_chapter_docx_parser.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_scaffold.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';

enum _GroupCImportMode { chapterDocx, subjectMcqCsv, revisionTestsJson }

class AdminGroupCChapterImportScreen extends StatefulWidget {
  const AdminGroupCChapterImportScreen({super.key});

  @override
  State<AdminGroupCChapterImportScreen> createState() =>
      _AdminGroupCChapterImportScreenState();
}

class _AdminGroupCChapterImportScreenState
    extends State<AdminGroupCChapterImportScreen> {
  _GroupCImportMode _mode = _GroupCImportMode.chapterDocx;
  GroupCPrelimsSubjectData _subject = mpscGroupCPrelimsSubjects.first;
  String? _chapterTitle = mpscGroupCPrelimsSubjects.first.topics.first;
  String? _fileName;
  GroupCChapterBundle? _bundle;
  List<GroupCPreparedMcq> _mcqs = const [];
  GroupCRevisionTestContent? _tests;
  String? _error;
  String? _result;
  bool _busy = false;

  Future<void> _pickFile() async {
    setState(() {
      _error = null;
      _result = null;
    });
    final isDocx = _mode == _GroupCImportMode.chapterDocx;
    final isMcqCsv = _mode == _GroupCImportMode.subjectMcqCsv;
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: isDocx
          ? ['docx']
          : isMcqCsv
          ? ['csv', 'xlsx']
          : ['json'],
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      setState(() => _error = 'Could not read the selected file.');
      return;
    }
    try {
      if (isDocx) {
        final chapter = _chapterTitle;
        if (chapter == null) throw StateError('Select a chapter first.');
        final parsed = const GroupCChapterDocxParser().parse(
          bytes: bytes,
          subjectKey: _subject.subjectKey,
          chapterTitle: chapter,
          fileName: file.name,
        );
        setState(() {
          _bundle = parsed;
          _mcqs = const [];
          _tests = null;
          _fileName = file.name;
        });
      } else if (isMcqCsv) {
        final parsed = parseGroupCSubjectMcqFile(file.name, bytes);
        if (parsed.isEmpty) throw const FormatException('No MCQ rows found.');
        setState(() {
          _mcqs = parsed;
          _bundle = null;
          _tests = null;
          _fileName = file.name;
        });
      } else {
        final parsed = parseGroupCRevisionTestJson(bytes);
        setState(() {
          _tests = parsed;
          _mcqs = const [];
          _bundle = null;
          _fileName = file.name;
        });
      }
    } catch (error) {
      setState(() => _error = 'Could not parse the selected file: $error');
    }
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final firestore = FirebaseFirestore.instance;
      if (_bundle case final bundle?) {
        final result = await seedGroupCChapterBundles(
          firestore: firestore,
          bundles: [bundle],
        );
        setState(() {
          _result =
              'Chapter import: ${result.created} created, '
              '${result.existing} preserved or already present.';
        });
      } else if (_mcqs.isNotEmpty) {
        final result = await importGroupCSubjectMcqs(
          firestore: firestore,
          questions: _mcqs,
        );
        setState(() {
          _result =
              'MCQ import: ${result.created} created, '
              '${result.existing} existing or duplicate.';
        });
      } else if (_tests case final tests?) {
        final result = await seedGroupCRevisionTests(
          firestore: firestore,
          subjectTests: tests.subjectTests,
          fullLengthTests: tests.fullLengthTests,
        );
        setState(() {
          _result =
              'Revision tests: ${result.subjectTestsCreated} subject tests, '
              '${result.fullLengthTestsCreated} full-length tests created; '
              '${result.subjectTestsExisting + result.fullLengthTestsExisting} '
              'existing tests preserved.';
        });
      }
    } catch (error) {
      setState(() => _error = 'Import failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topicOptions = _subject.topics;
    final itemCount = _bundle != null
        ? 1 + _bundle!.pyqs.length + _bundle!.mcqs.length
        : _tests != null
        ? _tests!.subjectTests.length + _tests!.fullLengthTests.length
        : _mcqs.length;
    return AdminScaffold(
      title: 'Group C Content Import',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Imports use deterministic IDs and preserve existing authored '
            'content. Review a file before importing; run one import at a time.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<_GroupCImportMode>(
            initialValue: _mode,
            decoration: const InputDecoration(labelText: 'Import type'),
            items: const [
              DropdownMenuItem(
                value: _GroupCImportMode.chapterDocx,
                child: Text('Chapter DOCX bundle'),
              ),
              DropdownMenuItem(
                value: _GroupCImportMode.subjectMcqCsv,
                child: Text('Bulk subject MCQ CSV'),
              ),
              DropdownMenuItem(
                value: _GroupCImportMode.revisionTestsJson,
                child: Text('14 subject + 3 mock tests JSON'),
              ),
            ],
            onChanged: (selected) {
              if (selected == null) return;
              setState(() {
                _mode = selected;
                _bundle = null;
                _mcqs = const [];
                _tests = null;
                _fileName = null;
              });
            },
          ),
          if (_mode == _GroupCImportMode.chapterDocx) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<GroupCPrelimsSubjectData>(
              initialValue: _subject,
              decoration: const InputDecoration(labelText: 'Group C subject'),
              items: [
                for (final subject in mpscGroupCPrelimsSubjects)
                  DropdownMenuItem(
                    value: subject,
                    child: Text(subject.subject.titleEn),
                  ),
              ],
              onChanged: (subject) {
                if (subject == null) return;
                setState(() {
                  _subject = subject;
                  _chapterTitle = subject.topics.first;
                  _bundle = null;
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: topicOptions.contains(_chapterTitle)
                  ? _chapterTitle
                  : topicOptions.first,
              decoration: const InputDecoration(labelText: 'Chapter'),
              items: [
                for (final topic in topicOptions)
                  DropdownMenuItem(value: topic, child: Text(topic)),
              ],
              onChanged: (chapter) => setState(() {
                _chapterTitle = chapter;
                _bundle = null;
              }),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.upload_file_rounded),
            label: Text(
              _mode == _GroupCImportMode.chapterDocx
                  ? 'Choose chapter .docx'
                  : _mode == _GroupCImportMode.subjectMcqCsv
                  ? 'Choose subject MCQ .csv / .xlsx'
                  : 'Choose revision test .json',
            ),
          ),
          if (_fileName != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: Text(_fileName!),
                subtitle: Text(
                  _bundle != null
                      ? '1 notes package · ${_bundle!.pyqs.length} PYQs · '
                            '${_bundle!.mcqs.length} practice MCQs'
                      : _tests != null
                      ? '${_tests!.subjectTests.length} subject tests · '
                            '${_tests!.fullLengthTests.length} full-length tests'
                      : '$itemCount parsed MCQs',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _import,
              child: Text(_busy ? 'Importing…' : 'Import content'),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 12),
            Text(_result!, style: const TextStyle(color: Colors.green)),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
