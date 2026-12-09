import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/group_c_content_upload_tab.dart';
import 'package:mpsc_combine_ai/admin/pyqs/admin_pyq_form_screen.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_free_demo_seeder.dart';
import 'package:mpsc_combine_ai/admin/tests/admin_test_form_screen.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_file_upload_field.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_list_tile.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_scaffold.dart';
import 'package:mpsc_combine_ai/admin/widgets/confirm_delete_dialog.dart';
import 'package:mpsc_combine_ai/admin/widgets/content_preview.dart';
import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/services/audit_log_repository.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/services/storage_service.dart';
import 'package:mpsc_combine_ai/utils/pyq_subjects.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';

class AdminGroupCCourseUploadScreen extends StatelessWidget {
  const AdminGroupCCourseUploadScreen({
    super.key,
    this.repository,
    this.pyqs,
    this.contentIndexRepository,
    this.videoRepository,
  });

  final CrashCourseRepository? repository;
  final PyqRepository? pyqs;
  final NotesRepository? contentIndexRepository;
  final PyqVideoRepository? videoRepository;

  @override
  Widget build(BuildContext context) {
    final courseRepository = repository ?? CrashCourseRepository();
    final pyqVideos =
        videoRepository ??
        PyqVideoRepository(firestore: courseRepository.firestore);
    return AdminScaffold(
      title: 'Group C Course Upload',
      body: DefaultTabController(
        length: 6,
        child: Column(
          children: [
            const Material(
              color: Colors.white,
              child: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: 'PYQ Videos'),
                  Tab(text: 'Revision Notes'),
                  Tab(text: 'PYQ Questions'),
                  Tab(text: 'Content Upload'),
                  Tab(text: 'Pricing & Offer'),
                  Tab(text: 'MCQ Tests'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _PyqVideoUploadTab(videoRepository: pyqVideos),
                  _RevisionNoteUploadTab(repository: courseRepository),
                  _PyqQuestionUploadTab(
                    repository: pyqs ?? pyqRepository,
                    contentIndexRepository: contentIndexRepository,
                    courseRepository: courseRepository,
                  ),
                  GroupCContentUploadTab(repository: courseRepository),
                  _PricingTab(repository: courseRepository),
                  _McqTestsTab(repository: courseRepository),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _McqTestsTab extends StatefulWidget {
  const _McqTestsTab({required this.repository});
  final CrashCourseRepository repository;

  @override
  State<_McqTestsTab> createState() => _McqTestsTabState();
}

class _McqTestsTabState extends State<_McqTestsTab> {
  String _subjectId = groupCCrashCourseSubjects.first.id;

  Future<void> _delete(GroupCMcqTest item) async {
    if (!await confirmDelete(context, item.test.title)) return;
    try {
      await widget.repository.deleteMcqTest(_subjectId, item.test.id);
      if (mounted) showAdminMessage(context, 'MCQ test deleted.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    }
  }

  Future<void> _toggle(GroupCMcqTest item) async {
    try {
      await widget.repository.setMcqTestFreePreview(
        _subjectId,
        item.test.id,
        !item.isFreePreview,
      );
    } catch (error) {
      if (mounted) showAdminError(context, error);
    }
  }

  void _edit(GroupCMcqTest item) {
    final subjectId = _subjectId;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminTestFormScreen(
          existing: item.test,
          onSaveCourseTest: (test) =>
              widget.repository.updateMcqTest(subjectId, test),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      DropdownButtonFormField<String>(
        initialValue: _subjectId,
        decoration: const InputDecoration(labelText: 'Subject'),
        items: [
          for (final subject in groupCCrashCourseSubjects)
            DropdownMenuItem(value: subject.id, child: Text(subject.title)),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _subjectId = value);
        },
      ),
      const SizedBox(height: 16),
      const Text('Upload new MCQ tests using Content Upload.'),
      StreamBuilder<List<GroupCMcqTest>>(
        stream: widget.repository.watchMcqTests(_subjectId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _UploadError(
              message: 'Could not load MCQ tests: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data!.isEmpty) {
            return const Text('No MCQ tests uploaded.');
          }
          return Column(
            children: [
              for (final item in snapshot.data!)
                AdminListTile(
                  title: item.test.title,
                  subtitle: item.isFreePreview ? 'FREE DEMO' : 'Locked',
                  icon: Icons.quiz_outlined,
                  onEdit: () => _edit(item),
                  onDelete: () => _delete(item),
                  onToggleActive: () => _toggle(item),
                  isActive: item.isFreePreview,
                  toggleTooltip: 'Toggle Free Preview',
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _PricingTab extends StatefulWidget {
  const _PricingTab({required this.repository});
  final CrashCourseRepository repository;

  @override
  State<_PricingTab> createState() => _PricingTabState();
}

class _PricingTabState extends State<_PricingTab> {
  final _price = TextEditingController();
  final _mrp = TextEditingController();
  final _offer = TextEditingController();
  late final Future<GroupCCoursePricing?> _initial = widget.repository.course
      .get()
      .then((doc) => GroupCCoursePricing.fromMap(doc.data()));
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    _mrp.dispose();
    _offer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = num.tryParse(_price.text.trim());
    final mrp = num.tryParse(_mrp.text.trim());
    if (price == null ||
        mrp == null ||
        !price.isFinite ||
        !mrp.isFinite ||
        price < 0 ||
        mrp < price) {
      showAdminMessage(
        context,
        'Enter valid prices; MRP must be at least the selling price.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.savePricing(
        GroupCCoursePricing(
          sellingPrice: price,
          mrp: mrp,
          offerLabel: _offer.text,
        ),
      );
      if (mounted) showAdminMessage(context, 'Course pricing saved.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<GroupCCoursePricing?>(
    future: _initial,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _UploadError(
          message: 'Could not load pricing: ${snapshot.error}',
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (!_loaded) {
        final pricing = snapshot.data;
        if (pricing != null) {
          _price.text = '${pricing.sellingPrice}';
          _mrp.text = '${pricing.mrp}';
          _offer.text = pricing.offerLabel;
        }
        _loaded = true;
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Selling Price (₹)'),
          ),
          TextField(
            controller: _mrp,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'MRP (₹)'),
          ),
          TextField(
            controller: _offer,
            decoration: const InputDecoration(
              labelText: 'Offer Label (optional)',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save pricing'),
          ),
        ],
      );
    },
  );
}

class _PyqVideoUploadTab extends StatefulWidget {
  const _PyqVideoUploadTab({required this.videoRepository});

  final PyqVideoRepository videoRepository;

  @override
  State<_PyqVideoUploadTab> createState() => _PyqVideoUploadTabState();
}

class _PyqVideoUploadTabState extends State<_PyqVideoUploadTab> {
  static const _firstYear = 2018;

  final _title = TextEditingController();
  final _url = TextEditingController();
  final _summary = TextEditingController();
  late final Stream<List<PyqVideoItem>> _videos = widget.videoRepository
      .watchAll();
  late String _subjectId = groupCCrashCourseSubjects.first.id;
  late int _year = _years.first;
  bool _isFreePreview = false;
  bool _isSaving = false;
  PyqVideoItem? _editing;

  /// 2018 up to 2026 (or the current year), latest first.
  List<int> get _years {
    final last = DateTime.now().year > 2026 ? DateTime.now().year : 2026;
    return [for (var year = last; year >= _firstYear; year--) year];
  }

  GroupCCrashCourseSubject get _subject =>
      groupCCrashCourseSubjects.firstWhere((item) => item.id == _subjectId);

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _summary.dispose();
    super.dispose();
  }

  void _edit(PyqVideoItem video) {
    setState(() {
      _editing = video;
      _subjectId =
          pyqSubjectFor(
            subjectId: video.subjectId,
            subject: video.subject,
          )?.id ??
          groupCCrashCourseSubjects.first.id;
      _year = video.year ?? _years.first;
      _title.text = video.title;
      _url.text = video.videoUrl;
      _summary.text = video.description;
      _isFreePreview = video.isFreePreview;
    });
  }

  void _resetForm() {
    _editing = null;
    _title.clear();
    _url.clear();
    _summary.clear();
    _isFreePreview = false;
    _year = _years.first;
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final url = _url.text.trim();
    if (title.isEmpty || extractYouTubeVideoId(url) == null) {
      showAdminMessage(
        context,
        title.isEmpty
            ? 'Enter a video title.'
            : 'Enter a valid YouTube video URL.',
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final subject = _subject;
      final editing = _editing;
      if (editing == null) {
        await widget.videoRepository.add(
          PyqVideoItem(
            id: '',
            title: title,
            subject: subject.title,
            subjectId: subject.id,
            year: _year,
            description: _summary.text.trim(),
            videoUrl: url,
            isFreePreview: _isFreePreview,
            order: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      } else {
        await widget.videoRepository.update(
          editing.copyWith(
            title: title,
            subject: editing.isLegacy ? null : subject.title,
            subjectId: editing.isLegacy ? null : subject.id,
            year: _year,
            description: _summary.text.trim(),
            videoUrl: url,
            isFreePreview: _isFreePreview,
          ),
        );
      }
      if (!mounted) return;
      setState(_resetForm);
      showAdminMessage(context, 'PYQ video saved.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete(PyqVideoItem video) async {
    if (!await confirmDelete(context, video.title)) return;
    try {
      await widget.videoRepository.deleteItem(video);
      if (!mounted) return;
      showAdminMessage(context, 'PYQ video deleted.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = _years;
    if (!years.contains(_year)) years.insert(0, _year);
    final editing = _editing;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _UploadSection(
          title: editing == null ? 'Add PYQ Video' : 'Edit PYQ Video',
          children: [
            DropdownButtonFormField<int>(
              key: ValueKey('pyq-video-year-$_year'),
              initialValue: _year,
              decoration: const InputDecoration(labelText: 'Year'),
              items: [
                for (final year in years)
                  DropdownMenuItem(value: year, child: Text('$year')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _year = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('pyq-video-subject-$_subjectId'),
              initialValue: _subjectId,
              decoration: const InputDecoration(labelText: 'Subject'),
              items: [
                for (final subject in groupCCrashCourseSubjects)
                  DropdownMenuItem(
                    value: subject.id,
                    child: Text(subject.title),
                  ),
              ],
              onChanged: _isSaving || (editing?.isLegacy ?? false)
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _subjectId = value);
                      }
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('pyq-video-title'),
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('pyq-video-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'YouTube Unlisted Video URL',
                hintText: 'youtube.com/watch?v=… · youtu.be/… · /shorts/…',
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_url.text.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  extractYouTubeVideoId(_url.text) == null
                      ? 'Could not extract a YouTube video ID.'
                      : 'YouTube video ID: ${extractYouTubeVideoId(_url.text)}',
                  style: TextStyle(
                    color: extractYouTubeVideoId(_url.text) == null
                        ? Colors.red
                        : Colors.green.shade800,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _summary,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Short Summary / Key Takeaways (optional)',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Free Demo (Preview)'),
              value: _isFreePreview,
              onChanged: (value) => setState(() => _isFreePreview = value),
            ),
            Row(
              children: [
                FilledButton.icon(
                  key: const ValueKey('pyq-video-save'),
                  onPressed: _isSaving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(editing == null ? 'Save Video' : 'Update Video'),
                ),
                if (editing != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(_resetForm),
                    child: const Text('Cancel edit'),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          'Uploaded PYQ Videos',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<PyqVideoItem>>(
          stream: _videos,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _UploadError(
                message: 'Could not load videos: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final sections = groupPyqVideosByYearAndSubject(
              snapshot.data!,
              includeHidden: true,
            );
            if (sections.isEmpty) {
              return const Text('No PYQ videos uploaded yet.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final section in sections) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Text(
                      section.year == null
                          ? 'Year not specified'
                          : '${section.year}',
                      key: ValueKey('admin-pyq-video-year-${section.year}'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  for (final group in section.subjects) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2),
                      child: Text(
                        '${group.subject.label} (${group.videos.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final video in group.videos)
                      AdminListTile(
                        title: video.title,
                        subtitle:
                            '${video.isFreePreview ? 'FREE DEMO' : 'Locked'}'
                            '${video.isLegacy ? ' · course upload' : ''}',
                        icon: Icons.ondemand_video_outlined,
                        onEdit: () => _edit(video),
                        onDelete: () => _delete(video),
                        onPreview: () =>
                            openExternalLink(context, video.videoUrl),
                        onToggleActive: () async {
                          try {
                            await widget.videoRepository.setFreePreview(
                              video,
                              !video.isFreePreview,
                            );
                          } catch (error) {
                            if (context.mounted) {
                              showAdminError(context, error);
                            }
                          }
                        },
                        isActive: video.isFreePreview,
                        toggleTooltip: video.isFreePreview
                            ? 'Disable Free Preview'
                            : 'Enable Free Preview',
                      ),
                  ],
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RevisionNoteUploadTab extends StatefulWidget {
  const _RevisionNoteUploadTab({required this.repository});

  final CrashCourseRepository repository;

  @override
  State<_RevisionNoteUploadTab> createState() => _RevisionNoteUploadTabState();
}

class _RevisionNoteUploadTabState extends State<_RevisionNoteUploadTab> {
  final _title = TextEditingController();
  final _markdown = TextEditingController();
  late String _subjectId = groupCCrashCourseSubjects.first.id;
  bool _isFreePreview = false;
  bool _isFreeDemo = false;
  bool _isSaving = false;
  bool _isSeeding = false;
  String _pdfUrl = '';
  String _pdfFileName = '';
  String _originalPdfUrl = '';
  String? _editingId;

  GroupCCrashCourseSubject get _subject =>
      groupCCrashCourseSubjects.firstWhere((item) => item.id == _subjectId);

  Stream<List<GroupCCrashCourseNote>> get _notes =>
      widget.repository.notes(_subjectId);

  @override
  void dispose() {
    _title.dispose();
    _markdown.dispose();
    super.dispose();
  }

  void _edit(GroupCCrashCourseNote note) {
    setState(() {
      _editingId = note.id;
      _subjectId = note.subjectId;
      _title.text = note.title;
      _markdown.text = note.markdown;
      _pdfUrl = note.pdfUrl;
      _originalPdfUrl = note.pdfUrl;
      _pdfFileName = note.pdfFileName;
      _isFreePreview = note.isFreePreview;
      _isFreeDemo = note.isFreeDemo;
    });
  }

  void _resetForm() {
    _editingId = null;
    _title.clear();
    _markdown.clear();
    _pdfUrl = '';
    _pdfFileName = '';
    _originalPdfUrl = '';
    _isFreePreview = false;
    _isFreeDemo = false;
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showAdminMessage(context, 'Enter a note topic or title.');
      return;
    }
    if (_markdown.text.trim().isEmpty && _pdfUrl.isEmpty) {
      showAdminMessage(context, 'Upload a PDF or enter text / Markdown notes.');
      return;
    }
    setState(() => _isSaving = true);
    try {
      await widget.repository.saveNote(
        id: _editingId,
        subjectId: _subject.id,
        subjectTitle: _subject.title,
        subjectOrder: _subject.order,
        title: title,
        markdown: _markdown.text,
        pdfUrl: _pdfUrl,
        pdfFileName: _pdfFileName,
        isFreePreview: _isFreePreview,
        isFreeDemo: _isFreeDemo,
      );
      if (_originalPdfUrl.isNotEmpty && _originalPdfUrl != _pdfUrl) {
        await storageService.deleteByUrl(_originalPdfUrl);
      }
      if (!mounted) return;
      setState(_resetForm);
      showAdminMessage(context, 'Revision note saved.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete(GroupCCrashCourseNote note) async {
    if (!await confirmDelete(context, note.title)) return;
    try {
      await widget.repository.deleteNote(note.subjectId, note.id);
      await storageService.deleteByUrl(note.pdfUrl);
      if (!mounted) return;
      showAdminMessage(context, 'Revision note deleted.');
    } catch (error) {
      if (mounted) showAdminError(context, error);
    }
  }

  void _cancelEdit() {
    final uploadedUrl = _pdfUrl == _originalPdfUrl ? '' : _pdfUrl;
    setState(_resetForm);
    if (uploadedUrl.isNotEmpty) storageService.deleteByUrl(uploadedUrl);
  }

  Future<void> _togglePreview(GroupCCrashCourseNote note) async {
    try {
      await widget.repository.setNoteFreePreview(
        subjectId: note.subjectId,
        id: note.id,
        value: !note.isFreePreview,
      );
    } catch (error) {
      if (mounted) showAdminError(context, error);
    }
  }

  Future<void> _seedDemo() async {
    setState(() => _isSeeding = true);
    try {
      final created = await seedGroupCFreeDemo(
        firestore: widget.repository.firestore,
      );
      if (mounted) {
        showAdminMessage(context, 'Free Demo seeded: $created new documents.');
      }
    } catch (error) {
      if (mounted) showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _isSeeding = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      FilledButton.tonalIcon(
        onPressed: _isSeeding ? null : _seedDemo,
        icon: const Icon(Icons.add_circle_outline),
        label: const Text('Seed Free Demo Module'),
      ),
      const SizedBox(height: 12),
      _UploadSection(
        title: _editingId == null ? 'Add Revision Note' : 'Edit Revision Note',
        children: [
          DropdownButtonFormField<String>(
            initialValue: _subjectId,
            decoration: const InputDecoration(labelText: 'Subject'),
            items: [
              for (final subject in groupCCrashCourseSubjects)
                DropdownMenuItem(value: subject.id, child: Text(subject.title)),
            ],
            onChanged: _isSaving || _editingId != null
                ? null
                : (value) {
                    if (value != null) setState(() => _subjectId = value);
                  },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Topic / Title'),
          ),
          const SizedBox(height: 16),
          AdminFileUploadField(
            label: 'PDF file (optional)',
            folder: 'notes',
            currentUrl: _pdfUrl.isEmpty ? null : _pdfUrl,
            currentFileName: _pdfFileName.isEmpty ? null : _pdfFileName,
            allowedExtensions: const ['pdf'],
            onUploaded: (url, name) {
              setState(() {
                _pdfUrl = url;
                _pdfFileName = name;
              });
            },
            onCleared: () {
              setState(() {
                _pdfUrl = '';
                _pdfFileName = '';
              });
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _markdown,
            minLines: 5,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'Text / Markdown notes (optional)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Free Demo (Preview)'),
            value: _isFreePreview,
            onChanged: (value) => setState(() => _isFreePreview = value),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Free Demo / मोफत डेमो'),
            value: _isFreeDemo,
            onChanged: (value) => setState(() => _isFreeDemo = value ?? false),
          ),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_editingId == null ? 'Save Note' : 'Update Note'),
              ),
              if (_editingId != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _cancelEdit,
                  child: const Text('Cancel edit'),
                ),
              ],
            ],
          ),
        ],
      ),
      const SizedBox(height: 20),
      Text(
        'Uploaded ${_subject.title} Notes',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      StreamBuilder<List<GroupCCrashCourseNote>>(
        stream: _notes,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _UploadError(
              message: 'Could not load notes: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data!.isEmpty) {
            return const Text(
              'No revision notes uploaded for this subject yet.',
            );
          }
          return Column(
            children: [
              for (final note in snapshot.data!)
                AdminListTile(
                  title: note.title,
                  subtitle: [
                    if (note.pdfUrl.isNotEmpty) 'PDF',
                    if (note.markdown.isNotEmpty) 'Text / Markdown',
                    note.isFreePreview ? 'FREE DEMO' : 'Locked',
                  ].join(' · '),
                  icon: Icons.description_outlined,
                  onEdit: () => _edit(note),
                  onDelete: () => _delete(note),
                  onPreview: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(note.title),
                      content: SingleChildScrollView(
                        child: note.markdown.isEmpty
                            ? Text(
                                note.pdfFileName.isEmpty
                                    ? 'PDF uploaded'
                                    : note.pdfFileName,
                              )
                            : NotesMarkdown(data: note.markdown),
                      ),
                      actions: [
                        if (note.pdfUrl.isNotEmpty)
                          TextButton(
                            onPressed: () =>
                                openExternalLink(context, note.pdfUrl),
                            child: const Text('Open PDF'),
                          ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  onToggleActive: () => _togglePreview(note),
                  isActive: note.isFreePreview,
                  toggleTooltip: note.isFreePreview
                      ? 'Disable Free Preview'
                      : 'Enable Free Preview',
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _PyqQuestionUploadTab extends StatelessWidget {
  const _PyqQuestionUploadTab({
    required this.repository,
    required this.contentIndexRepository,
    required this.courseRepository,
  });

  final PyqRepository repository;
  final NotesRepository? contentIndexRepository;
  final CrashCourseRepository courseRepository;

  Future<void> _openForm(BuildContext context, {PyqItem? item}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminPyqFormScreen(
          existing: item,
          initialExamId: kGroupCPrelimsExamId,
          initialTargetGroup: TargetGroup.groupC,
          initialStatus: NoteWorkflowStatus.published,
          contentIndexRepository: contentIndexRepository,
          onBeforeSave: _ensureCourseSubject,
        ),
      ),
    );
  }

  Future<void> _ensureCourseSubject(PyqItem item) async {
    for (final subject in groupCCrashCourseSubjects) {
      if (!subject.pyqSubjectIds.contains(item.subjectId)) continue;
      await courseRepository.ensureSubject(
        subjectId: subject.id,
        title: subject.title,
        order: subject.order,
      );
      return;
    }
  }

  Future<void> _delete(BuildContext context, PyqItem item) async {
    if (!await confirmDelete(context, item.title)) return;
    try {
      await repository.delete(item.id);
      await auditLogRepository.log(
        action: 'delete',
        module: 'PYQs',
        targetLabel: item.title,
      );
      if (context.mounted) showAdminMessage(context, 'PYQ deleted.');
    } catch (error) {
      if (context.mounted) showAdminError(context, error);
    }
  }

  Future<void> _toggleFreePreview(BuildContext context, PyqItem item) async {
    try {
      await repository.update(
        item.copyWith(isFreePreview: !item.isFreePreview),
      );
    } catch (error) {
      if (context.mounted) showAdminError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _UploadSection(
        title: 'MPSC Group C PYQ Questions',
        children: [
          const Text(
            'Add year-wise questions with four options, correct answer, '
            'explanation and Free Demo (Preview) access.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _openForm(context),
            icon: const Icon(Icons.add),
            label: const Text('Add Group C PYQ'),
          ),
        ],
      ),
      const SizedBox(height: 20),
      StreamBuilder<List<PyqItem>>(
        stream: repository.watchAll(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _UploadError(
              message: 'Could not load PYQs: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!
              .where((item) => item.examId == kGroupCPrelimsExamId)
              .toList();
          if (items.isEmpty) {
            return const Text('No Group C PYQs have been added yet.');
          }
          return Column(
            children: [
              for (final item in items)
                AdminListTile(
                  title: item.title,
                  subtitle: [
                    if (item.year != null) '${item.year}',
                    if (item.subject.isNotEmpty) item.subject,
                    item.isFreePreview ? 'FREE DEMO' : 'Locked',
                  ].join(' · '),
                  icon: Icons.quiz_outlined,
                  onEdit: () => _openForm(context, item: item),
                  onDelete: () => _delete(context, item),
                  onPreview: () => showPyqPreview(context, item),
                  onToggleActive: () => _toggleFreePreview(context, item),
                  isActive: item.isFreePreview,
                  toggleTooltip: item.isFreePreview
                      ? 'Disable Free Preview'
                      : 'Enable Free Preview',
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _UploadSection extends StatelessWidget {
  const _UploadSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );
}

class _UploadError extends StatelessWidget {
  const _UploadError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Text(
    message,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );
}

String? extractYouTubeVideoId(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  String? candidate;
  if (host == 'youtu.be' || host == 'www.youtu.be') {
    candidate = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  } else if (host == 'youtube.com' ||
      host == 'www.youtube.com' ||
      host == 'm.youtube.com' ||
      host == 'youtube-nocookie.com' ||
      host == 'www.youtube-nocookie.com') {
    candidate = uri.queryParameters['v'];
    if (candidate == null && uri.pathSegments.length >= 2) {
      if (const {'embed', 'shorts', 'live'}.contains(uri.pathSegments.first)) {
        candidate = uri.pathSegments[1];
      }
    }
  }
  if (candidate == null ||
      !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(candidate)) {
    return null;
  }
  return candidate;
}
