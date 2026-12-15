import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/group_c_course_upload_screen.dart'
    show extractYouTubeVideoId;
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_pyq_explanation_parser.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_year_pyq_parser.dart';
import 'package:mpsc_combine_ai/admin/widgets/confirm_delete_dialog.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

enum GroupCUploadType {
  notes('Notes .docx'),
  pyq('PYQ Table .docx'),
  yearPyq('Year-wise PYQ WordTable / Bilingual (.docx)'),
  pyqExplanation('PYQ Answer Key & Explanation (.docx)'),
  mcqBank('MCQ Bank .docx'),
  youtube('YouTube Unlisted Video URL');

  const GroupCUploadType(this.label);

  final String label;
}

/// One parsed file in the bulk preview list.
class _BulkItem {
  _BulkItem(this.fileName);

  final String fileName;
  int? number;
  String label = '';
  bool isFree = false;
  String? error;
  String status = '';
  GroupCNotesResult? notes;
  GroupCPyqResult? pyq;
  GroupCMcqBankResult? mcq;
  YearPyqPaper? yearPyq;
  PyqExplanationPaper? explanationPaper;
  bool explanationEnglish = false;
  int? year;
  final Map<int, String> subjects = {};
}

/// "Group C Content Upload" hub: pick a subject and upload type, select one
/// or many `.docx` files, preview what was parsed, then write idempotently to
/// Firestore.
class GroupCContentUploadTab extends StatefulWidget {
  const GroupCContentUploadTab({
    super.key,
    required this.repository,
    this.importer,
    this.initialType = GroupCUploadType.notes,
  });

  final CrashCourseRepository repository;
  final GroupCWordImporter? importer;
  final GroupCUploadType initialType;

  @override
  State<GroupCContentUploadTab> createState() => _GroupCContentUploadTabState();
}

class _GroupCContentUploadTabState extends State<GroupCContentUploadTab> {
  final _videoTitle = TextEditingController();
  final _videoUrl = TextEditingController();
  String _subjectId = groupCCrashCourseSubjects.first.id;
  late GroupCUploadType _type;
  int _testSize = 50;
  int _year = DateTime.now().year;
  bool _videoFreePreview = false;
  bool _busy = false;
  String? _progress;
  double? _progressValue;
  List<_BulkItem> _items = [];

  GroupCCrashCourseSubject get _subject =>
      groupCCrashCourseSubjects.firstWhere((s) => s.id == _subjectId);

  bool get _isHistory => _subjectId == 'history';
  bool get _isPolity => _subjectId == 'polity';
  bool get _isGeography => _subjectId == 'geography';
  bool get _isEconomy => _subjectId == 'economy';
  bool get _isScience => _subjectId == 'science';
  bool get _isCurrentAffairs => _subjectId == 'current_affairs';
  bool get _isAptitude => _subjectId == 'aptitude';
  List<String>? get _chapterTitles => groupCCourseChapterTitles(_subjectId);

  GroupCWordImporter get _importer =>
      widget.importer ?? GroupCWordImporter(repo: widget.repository);

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  void dispose() {
    _videoTitle.dispose();
    _videoUrl.dispose();
    super.dispose();
  }

  void _reset() {
    _items = [];
    _progress = null;
    _progressValue = null;
  }

  String _stem(String name) =>
      name.replaceAll(RegExp(r'\.(?:docx|md|markdown)$', caseSensitive: false), '');

  void _applyChapterNumber(_BulkItem item, int? number) {
    item.number = number;
    if (item.notes == null) return;
    final chapters = _chapterTitles;
    if (chapters != null && number != null) {
      item.label = chapters[number - 1];
    } else {
      item.label = item.notes!.title.isNotEmpty
          ? item.notes!.title
          : _stem(item.fileName);
    }
  }

  Future<void> _pickFiles() async {
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      allowMultiple: _type != GroupCUploadType.yearPyq,
      type: FileType.custom,
      allowedExtensions: _type == GroupCUploadType.notes
          ? const ['docx', 'md', 'markdown']
          : const ['docx'],
    );
    if (picked == null || picked.files.isEmpty) return;
    final items = <_BulkItem>[];
    for (final file in picked.files) {
      final item = _BulkItem(file.name);
      final bytes = file.bytes;
      if (bytes == null) {
        item.error = 'Could not read the file.';
        items.add(item);
        continue;
      }
      try {
        switch (_type) {
          case GroupCUploadType.notes:
            item.notes = RegExp(r'\.(?:md|markdown)$', caseSensitive: false)
                    .hasMatch(file.name)
                ? parseGroupCNotesMarkdown(bytes)
                : parseGroupCNotesDocx(bytes);
            final chapters = _chapterTitles;
            var number = detectNotesChapterNumber(
              file.name,
              subjectId: _subjectId,
            );
            if (number != null &&
                (chapters == null || number < 1 || number > chapters.length)) {
              number = null;
            }
            _applyChapterNumber(item, number);
          case GroupCUploadType.pyq:
            item.pyq = parseGroupCPyqTableDocx(bytes);
          case GroupCUploadType.yearPyq:
            final paper = parseYearPyqDocx(bytes, fileName: file.name);
            item.yearPyq = paper;
            if (paper.detectedYear != null &&
                paper.detectedYear! >= 1900 &&
                paper.detectedYear! <= DateTime.now().year + 1) {
              item.year = paper.detectedYear;
            }
            for (final question in paper.questions) {
              final subject =
                  matchGroupCSubject(question.subjectName) ??
                  classifyYearPyq(question);
              if (subject != null) item.subjects[question.number] = subject.id;
            }
          case GroupCUploadType.pyqExplanation:
            final paper = parsePyqExplanationDocx(bytes, fileName: file.name);
            item.explanationPaper = paper;
            item.explanationEnglish = isEnglishExplanationFileName(file.name);
            if (paper.detectedYear != null &&
                paper.detectedYear! >= 1900 &&
                paper.detectedYear! <= DateTime.now().year + 1) {
              item.year = paper.detectedYear;
            }
          case GroupCUploadType.mcqBank:
            item.mcq = parseGroupCMcqBankDocx(bytes);
            item.number = detectMcqSetNumber(file.name, subjectId: _subjectId);
            item.label = item.number != null
                ? '${_isAptitude ? 'MRM' : _isCurrentAffairs ? 'CAM' : _isScience ? 'SM' : _isEconomy ? 'EM' : _isGeography ? 'GM' : _isPolity ? 'PM' : 'HM'}${item.number}'
                : _stem(file.name);
          case GroupCUploadType.youtube:
            break;
        }
      } on GroupCWordFormatException catch (e) {
        item.error = e.message;
      } catch (e) {
        item.error = '$e';
      }
      items.add(item);
    }
    items.sort((a, b) {
      final byNumber = (a.number ?? 1 << 20).compareTo(b.number ?? 1 << 20);
      return byNumber != 0 ? byNumber : a.fileName.compareTo(b.fileName);
    });
    setState(() {
      _reset();
      _items = items;
    });
  }

  List<_BulkItem> get _valid => [for (final i in _items) if (i.error == null) i];

  bool get _canUpload {
    if (_busy) return false;
    if (_type == GroupCUploadType.youtube) {
      return _videoUrl.text.trim().isNotEmpty &&
          _videoTitle.text.trim().isNotEmpty;
    }
    return _valid.isNotEmpty &&
        !(_type == GroupCUploadType.pyqExplanation &&
            _valid.any((item) => item.year == null || item.explanationPaper == null)) &&
        !(_type == GroupCUploadType.yearPyq &&
            _valid.any((item) =>
                item.year == null ||
                item.yearPyq == null ||
                item.subjects.length != item.yearPyq!.questions.length)) &&
        !((_isPolity || _isGeography || _isEconomy || _isScience || _isCurrentAffairs || _isAptitude) &&
            _type == GroupCUploadType.notes &&
            _valid.any((item) => item.number == null));
  }

  Future<String> _uploadItem(_BulkItem item, int index) async {
    final subject = _subject;
    switch (_type) {
      case GroupCUploadType.notes:
        await _importer.importNotes(
          item.notes!,
          subject: subject,
          chapterTitle: item.label,
          isFreePreview: item.isFree,
          chapterOrder: item.number,
        );
        return '${item.notes!.practice.length} quick-practice questions';
      case GroupCUploadType.pyq:
        final count = await _importer.importPyq(
          item.pyq!,
          fallbackSubject: subject,
          isFreePreview: item.isFree,
        );
        return '$count PYQ questions';
      case GroupCUploadType.yearPyq:
        final count = await _importer.importYearPyq(
          item.yearPyq!,
          year: item.year!,
          subjects: {
            for (final entry in item.subjects.entries)
              entry.key: groupCCrashCourseSubjects.firstWhere(
                (s) => s.id == entry.value,
              ),
          },
          isFreePreview: item.isFree,
        );
        return '$count PYQ questions';
      case GroupCUploadType.pyqExplanation:
        final result = await _importer.importPyqExplanations(
          item.explanationPaper!,
          year: item.year!,
          english: item.explanationEnglish,
        );
        final unmatched = result.unmatchedNumbers;
        return 'Updated explanations for ${result.updatedDocuments} PYQs of ${item.year}'
            '${unmatched.isEmpty ? '' : ' · No matching PYQ: ${unmatched.join(', ')}'}';
      case GroupCUploadType.mcqBank:
        final tests = await _importer.importMcqBank(
          item.mcq!.questions,
          subject: subject,
          bankName: item.label,
          testSize: _testSize,
          isFreePreview: item.isFree,
          setNumber: item.number ?? index + 1,
        );
        return '$tests practice tests';
      case GroupCUploadType.youtube:
        return '';
    }
  }

  Future<void> _upload() async {
    setState(() => _busy = true);
    try {
      if (_type == GroupCUploadType.youtube) {
        final subject = _subject;
        final videoId = extractYouTubeVideoId(_videoUrl.text);
        if (videoId == null) {
          throw const FormatException('Enter a valid YouTube video URL.');
        }
        await widget.repository.saveVideo(
          id: 'pyq_${subject.id}_$_year',
          subjectId: subject.id,
          subjectTitle: subject.title,
          subjectOrder: subject.order,
          title: _videoTitle.text,
          year: _year,
          videoUrl: _videoUrl.text,
          videoId: videoId,
          summary: '',
          isFreePreview: _videoFreePreview,
        );
        if (mounted) {
          showAdminMessage(
            context,
            'YouTube PYQ video saved for ${subject.title} $_year.',
          );
        }
        return;
      }
      final items = _valid;
      var failed = 0;
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        setState(() {
          _progress = 'Uploading ${i + 1} of ${items.length}…';
          _progressValue = i / items.length;
          item.status = 'Uploading…';
        });
        try {
          final detail = await _uploadItem(item, i);
          if (mounted) setState(() => item.status = 'Saved · $detail');
        } catch (e) {
          failed++;
          if (mounted) setState(() => item.status = 'Failed: $e');
        }
      }
      if (!mounted) return;
      setState(() {
        _progress = 'Finished: ${items.length - failed} of ${items.length} '
            'uploaded${failed > 0 ? ', $failed failed' : ''}.';
        _progressValue = 1;
      });
      showAdminMessage(context, _progress!);
    } catch (e) {
      if (mounted) showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _preview(_BulkItem item) {
    if (item.error != null) return 'Could not parse: ${item.error}';
    if (item.explanationPaper != null) {
      return '${item.explanationPaper!.items.length} answers/explanations';
    }
    final notes = item.notes;
    if (notes != null) {
      return '${notes.headingCount} headings, ${notes.tableCount} tables, '
          '${notes.images.length} images, '
          '${notes.practice.length} practice questions';
    }
    if (item.yearPyq != null) {
      final paper = item.yearPyq!;
      final cancelled = paper.questions.where((q) => q.isCancelled).length;
      return '${paper.questions.length} questions · '
          '${item.subjects.length} subjects detected'
          '${paper.isWordTable ? ' · WordTable' : ''}'
          '${cancelled == 0 ? '' : ' · $cancelled cancelled (not scored)'}'
          '${item.year == null ? '' : ' · ${item.year}'}';
    }
    final pyq = item.pyq;
    if (pyq != null) {
      final cancelled = pyq.rows.where((r) => r.isCancelled).length;
      final groups = <String, int>{};
      for (final r in pyq.rows) {
        groups.update(
          '${r.subjectName} ${r.year}',
          (v) => v + 1,
          ifAbsent: () => 1,
        );
      }
      return '${pyq.rows.length} questions ($cancelled cancelled): '
          '${groups.entries.map((e) => '${e.key} → ${e.value}').join(', ')}';
    }
    final mcq = item.mcq;
    if (mcq != null) {
      final tests = splitMcqIntoTests(mcq.questions, _testSize).length;
      return '${mcq.questions.length} MCQs (options shuffled) → $tests '
          'practice tests of up to $_testSize questions';
    }
    return '';
  }

  List<String> get _duplicateWarnings {
    final seen = <int>{};
    return [
      for (final i in _valid)
        if (i.number != null && !seen.add(i.number!))
          '${i.fileName}: number ${i.number} is used by more than one file; '
              'the later upload overwrites the earlier one.',
    ];
  }

  Widget _itemCard(_BulkItem item) {
    final theme = Theme.of(context);
    final warnings = item.notes?.warnings ??
        item.pyq?.warnings ??
        item.mcq?.warnings ??
        item.yearPyq?.warnings ??
        const <String>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.fileName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (item.error == null && item.label.isNotEmpty)
              Text(item.label),
            const SizedBox(height: 4),
            Text(
              _preview(item),
              style: item.error != null
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
            if (item.error == null &&
                item.notes != null &&
                _chapterTitles != null) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: item.number,
                decoration: InputDecoration(
                  labelText: _isCurrentAffairs || _isAptitude
                      ? '${_isAptitude ? 'Maths / Reasoning' : 'Current Affairs'} module'
                      : '${_isHistory ? 'History' : _isPolity ? 'Polity' : _isGeography ? 'Geography' : _isScience ? 'Science' : 'Economics'} chapter',
                  isDense: true,
                ),
                items: [
                  for (var n = 1; n <= _chapterTitles!.length; n++)
                    DropdownMenuItem(
                      value: n,
                      child: Text(
                        _chapterTitles![n - 1],
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _applyChapterNumber(item, v)),
              ),
              if (item.number == null)
                Text(
                  _isCurrentAffairs || _isAptitude
                      ? 'Module number not detected from the file name.'
                      : 'Chapter number not detected from the file name.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
            for (final w in warnings.take(3))
              Text(w, style: TextStyle(color: theme.colorScheme.error)),
            if (item.explanationPaper != null) ...[
              for (final w in item.explanationPaper!.warnings)
                Text(w, style: TextStyle(color: theme.colorScheme.error)),
              DropdownButtonFormField<int>(
                key: ValueKey('explanation-year-${item.fileName}'),
                initialValue: item.year,
                decoration: const InputDecoration(labelText: 'Exam year'),
                items: [
                  for (var y = DateTime.now().year + 1; y >= 1900; y--)
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: _busy ? null : (value) => setState(() => item.year = value),
              ),
              if (item.year == null)
                Text('Select the exam year.', style: TextStyle(color: theme.colorScheme.error)),
              DropdownButtonFormField<bool>(
                key: ValueKey('explanation-language-${item.fileName}'),
                initialValue: item.explanationEnglish,
                decoration: const InputDecoration(labelText: 'Language'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('Marathi')),
                  DropdownMenuItem(value: true, child: Text('English')),
                ],
                onChanged: _busy ? null : (value) => setState(() => item.explanationEnglish = value ?? false),
              ),
            ],
            if (item.yearPyq != null) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: ValueKey('year-pyq-${item.fileName}'),
                initialValue: item.year,
                decoration: const InputDecoration(labelText: 'Exam year'),
                items: [
                  for (var y = DateTime.now().year + 1; y >= 1900; y--)
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: _busy ? null : (value) => setState(() => item.year = value),
              ),
              if (item.year == null)
                Text('Select the exam year.', style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 8),
              const Text('Review every question and subject. Re-importing the same year and question number updates the existing entry; a Marathi and an English file of the same year are merged into one bilingual question.'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 140,
                  dataRowMaxHeight: 200,
                  columns: const [
                    DataColumn(label: Text('No.')),
                    DataColumn(label: Text('Question, options and explanation')),
                    DataColumn(label: Text('Subject')),
                  ],
                  rows: [
                    for (final q in item.yearPyq!.questions)
                      DataRow(cells: [
                        DataCell(Text('${q.number}')),
                        DataCell(SizedBox(
                          width: 400,
                          child: SingleChildScrollView(
                            child: Text(
                              '${q.question}\n'
                              '${[for (var i = 0; i < q.options.length; i++) '${String.fromCharCode(65 + i)}) ${q.options[i]}'].join('\n')}\n'
                              'Answer: ${String.fromCharCode(65 + q.correctIndex)}'
                              '${q.explanation.isEmpty ? '' : '\n${q.explanation}'}',
                            ),
                          ),
                        )),
                        DataCell(SizedBox(
                          width: 200,
                          child: DropdownButton<String>(
                            key: ValueKey('year-pyq-subject-${q.number}'),
                            isExpanded: true,
                            value: item.subjects[q.number],
                            hint: const Text('Select subject'),
                            items: [
                              for (final subject in groupCCrashCourseSubjects)
                                DropdownMenuItem(value: subject.id, child: Text(subject.title)),
                            ],
                            onChanged: _busy ? null : (value) => setState(() {
                              if (value != null) item.subjects[q.number] = value;
                            }),
                          ),
                        )),
                      ]),
                  ],
                ),
              ),
            ],
            if (item.error == null && item.explanationPaper == null)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Free Demo (isFreePreview)'),
                value: item.isFree,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => item.isFree = v ?? false),
              ),
            if (item.status.isNotEmpty) Text(item.status),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final years = [for (var y = DateTime.now().year + 1; y >= 2010; y--) y];
    final valid = _valid;
    final allFree = valid.isNotEmpty && valid.every((i) => i.isFree);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Group C Content Upload',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (_type != GroupCUploadType.yearPyq && _type != GroupCUploadType.pyqExplanation) DropdownButtonFormField<String>(
          key: const ValueKey('hub-subject'),
          initialValue: _subjectId,
          decoration: const InputDecoration(labelText: 'Subject'),
          items: [
            for (final s in groupCCrashCourseSubjects)
              DropdownMenuItem(value: s.id, child: Text(s.title)),
          ],
          onChanged: (v) => setState(() {
            _subjectId = v ?? _subjectId;
            _reset();
          }),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<GroupCUploadType>(
          key: const ValueKey('hub-type'),
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Upload type'),
          items: [
            for (final t in GroupCUploadType.values)
              DropdownMenuItem(value: t, child: Text(t.label)),
          ],
          onChanged: (v) => setState(() {
            _type = v ?? _type;
            _reset();
          }),
        ),
        const SizedBox(height: 12),
        if (_type == GroupCUploadType.mcqBank) ...[
          DropdownButtonFormField<int>(
            initialValue: _testSize,
            decoration: const InputDecoration(labelText: 'Questions per test'),
            items: const [
              DropdownMenuItem(value: 50, child: Text('50 questions')),
              DropdownMenuItem(value: 25, child: Text('25 questions')),
            ],
            onChanged: (v) => setState(() => _testSize = v ?? _testSize),
          ),
          const SizedBox(height: 12),
        ],
        if (_type == GroupCUploadType.youtube) ...[
          DropdownButtonFormField<int>(
            initialValue: _year,
            decoration: const InputDecoration(labelText: 'PYQ year'),
            items: [
              for (final y in years)
                DropdownMenuItem(value: y, child: Text('$y')),
            ],
            onChanged: (v) => setState(() => _year = v ?? _year),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _videoTitle,
            decoration: const InputDecoration(labelText: 'Video title'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _videoUrl,
            decoration: const InputDecoration(
              labelText: 'YouTube unlisted URL',
              helperText: 'One video per subject and year; saving replaces it.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          SwitchListTile(
            title: const Text('Free Demo (isFreePreview)'),
            value: _videoFreePreview,
            onChanged: _busy
                ? null
                : (value) => setState(() => _videoFreePreview = value),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickFiles,
            icon: const Icon(Icons.upload_file),
            label: Text(
              _items.isEmpty
                  ? _type == GroupCUploadType.yearPyq
                      ? 'Choose one year-wise .docx file'
                      : 'Choose .docx files (multiple allowed)'
                  : '${_items.length} files selected · choose again',
            ),
          ),
          if (_type == GroupCUploadType.notes)
            const Text('UTF-8 .md and .markdown notes are also supported.'),
          if (_type == GroupCUploadType.notes && _chapterTitles != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _isHistory
                    ? 'File names like "H 1.docx" … "H 12.docx" map to History chapters 1–12 automatically.'
                    : _isPolity
                    ? 'File names like "P 1.docx" or "Polity 1.docx" … "P 10.docx" map to Polity chapters 1–10 automatically.'
                    : _isGeography
                    ? 'File names like "G 1.docx", "Geo 1.docx" or "Geography 1.docx" … "G 10.docx" map to Geography chapters 1–10 automatically.'
                    : _isEconomy
                    ? 'File names like "E 1.docx", "Eco 1.docx" or "Economics 1.docx" … "E 10.docx" map to Economics chapters 1–10 automatically.'
                    : _isScience
                    ? 'File names like "S 1.docx", "Sci 1.docx" or "Science 1.docx" … "S 12.docx" map to Science chapters 1–12 automatically.'
                    : _isCurrentAffairs
                    ? 'File names like "CA 1.docx", "C 1.docx", "Current 1.docx" or "Module 1.docx" map to Current Affairs modules 1–8 automatically.'
                    : 'File names like "M 1.docx", "Math 1.docx", "Maths 1.docx", "MR 1.docx" or "CSAT 1.docx" map to Maths / Reasoning modules 1–8 automatically.',
              ),
            ),
          if (_type == GroupCUploadType.mcqBank)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _isAptitude
                    ? 'File names like "MM1.docx" or "MRM1.docx" are detected as numbered sets.'
                    : _isCurrentAffairs
                    ? 'File names like "CAM1.docx" or "CM1.docx" are detected as numbered sets.'
                    : _isScience
                    ? 'File names like "SM1.docx" … "SM5.docx" are detected as numbered sets.'
                    : _isEconomy
                    ? 'File names like "EM1.docx" … "EM5.docx" are detected as numbered sets.'
                    : _isGeography
                    ? 'File names like "GM1.docx" … "GM5.docx" are detected as numbered sets.'
                    : _isPolity
                    ? 'File names like "PM1.docx" … "PM5.docx" are detected as numbered sets.'
                    : 'File names like "HM1.docx" … "HM5.docx" are detected as numbered sets.',
              ),
            ),
          if (_items.length > 1)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Free Demo for all files'),
              value: allFree,
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      for (final i in valid) {
                        i.isFree = v;
                      }
                    }),
            ),
          for (final w in _duplicateWarnings)
            Text(
              w,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          for (final item in _items) _itemCard(item),
        ],
        if (_progress != null) ...[
          const SizedBox(height: 8),
          Text(_progress!, style: const TextStyle(fontWeight: FontWeight.w700)),
          LinearProgressIndicator(value: _progressValue),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _canUpload ? _upload : null,
          child: Text(_busy ? 'Uploading…' : _type == GroupCUploadType.yearPyq
              ? 'Confirm & Import'
              : 'Upload to Firestore'),
        ),
      ],
    );
  }
}
