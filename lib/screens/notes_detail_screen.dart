import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/teaching_slide_deck_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/ai_teacher_classroom_screen.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/widgets/ai_lesson_studio.dart';
import 'package:mpsc_combine_ai/screens/mcq_set_screen.dart';
import 'package:mpsc_combine_ai/screens/study_content/study_content_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/teaching_slide_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/utils/student_media.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/lesson_video_player.dart';
import 'package:mpsc_combine_ai/widgets/notes_widgets.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';
import 'package:mpsc_combine_ai/widgets/storage_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mpsc_combine_ai/widgets/teaching_slide_viewer.dart';
import 'package:mpsc_combine_ai/widgets/topic_pdf_viewer.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/widgets/mission_enroll/mission_enroll.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';

class NotesDetailScreen extends StatefulWidget {
  const NotesDetailScreen({
    super.key,
    required this.subjectTitle,
    required this.chapter,
    required this.topicNumber,
    this.repository,
    this.mcqRepository,
    this.auth,
    this.slideRepository,
    this.pyqRepository,
    this.progressRepository,
    this.canAccessPaidContent,
  });

  final String subjectTitle;
  final ChapterItem chapter;
  final int topicNumber;
  final NotesRepository? repository;
  final McqRepository? mcqRepository;
  final AuthService? auth;
  final TeachingSlideRepository? slideRepository;
  final PyqRepository? pyqRepository;
  final StudentProgressRepository? progressRepository;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<NotesDetailScreen> createState() => _NotesDetailScreenState();
}

class _NotesDetailScreenState extends State<NotesDetailScreen> {
  AuthService get _auth => widget.auth ?? authService;
  late Stream<NoteItem?> _noteStream;

  Stream<NoteItem?> _watchNote() =>
      _notesRepository.watchPublishedNoteForChapter(
        widget.chapter.id,
        chapterTitle: widget.chapter.title,
        subjectId: widget.chapter.subjectId,
      );

  void _languageChanged() {
    if (mounted) setState(() {});
  }

  NotesRepository get _notesRepository => widget.repository ?? notesRepository;
  McqRepository get _mcqRepository => widget.mcqRepository ?? mcqRepository;
  StudentProgressRepository get _progress =>
      widget.progressRepository ?? studentProgressRepository;

  bool? _hasGroupCAccess;
  bool _groupCAccessCheckStarted = false;

  @override
  void initState() {
    super.initState();
    _noteStream = _watchNote();
    courseLanguageController.addListener(_languageChanged);
    _trackOpen();
    if (isGroupCPrelimsSubjectId(widget.chapter.subjectId)) {
      _loadGroupCAccess();
    }
  }

  @override
  void didUpdateWidget(covariant NotesDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapter != widget.chapter ||
        oldWidget.repository != widget.repository) {
      _noteStream = _watchNote();
    }
  }

  @override
  void dispose() {
    courseLanguageController.removeListener(_languageChanged);
    super.dispose();
  }

  Future<void> _loadGroupCAccess() async {
    if (_groupCAccessCheckStarted) return;
    _groupCAccessCheckStarted = true;
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _hasGroupCAccess = false);
      return;
    }
    try {
      final canAccess = await (widget.canAccessPaidContent ??
          groupCContentAccess.canAccessPaidContent)(uid);
      if (mounted) setState(() => _hasGroupCAccess = canAccess);
    } catch (e) {
      if (!mounted) return;
      setState(() => _hasGroupCAccess = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'कोर्स प्रवेश तपासता आला नाही. कृपया पुन्हा प्रयत्न करा.\n'
            '(Could not verify course enrollment: $e)',
          ),
        ),
      );
    }
  }

  Widget _groupCLockedView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 40),
              const SizedBox(height: 12),
              const Text(
                'हा Group C कोर्सचा सशुल्क भाग आहे.',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const CourseText(
                'हा सशुल्क भाग नोंदणी केलेल्या विद्यार्थ्यांसाठी आहे. '
                'प्रवेशासाठी नोंदणी करा.',
                english:
                    'This paid item is available to enrolled students. '
                    'Enroll to unlock access.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              if (kIsWeb)
                const MissionWebOffer()
              else if (defaultTargetPlatform == TargetPlatform.android)
                PlayCourseOffer(
                  onVerified: () {
                    _groupCAccessCheckStarted = false;
                    _loadGroupCAccess();
                  },
                )
              else
                const EnrollmentOpensButton(),
              const SizedBox(height: 8),
              const Text(
                'पेमेंट किंवा अ‍ॅक्सेससाठी मदत हवी आहे? WhatsApp: 9185004694',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _trackOpen() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      await _progress.markGoalTask(
        uid: uid,
        task: 'notes',
        done: true,
        sessionType: 'notes',
        sessionTitle: widget.chapter.title,
      );
      await _progress.upsertContinueSession(
        uid: uid,
        id: 'chapter_${widget.chapter.id}',
        type: 'notes',
        title: widget.chapter.title,
        subtitle: widget.subjectTitle,
        progress: 0.35,
        payload: {
          'chapterId': widget.chapter.id,
          'subjectId': widget.chapter.subjectId,
        },
      );
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('साइन इन करा आणि बुकमार्क जतन करा.')),
      );
      return;
    }
    try {
      await _progress.toggleBookmark(
        uid: uid,
        id: 'chapter_${widget.chapter.id}',
        type: 'note',
        title: widget.chapter.title,
        subtitle: widget.subjectTitle,
        refId: widget.chapter.id,
        meta: {'subjectId': widget.chapter.subjectId},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('बुकमार्क अपडेट झाले.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'बुकमार्क जतन करता आला नाही. कृपया पुन्हा प्रयत्न करा.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: NotesAppBar(
        title: widget.chapter.title,
        titleEn: widget.chapter.titleEn,
        actions: [
          IconButton(
            tooltip: 'शेअर',
            onPressed: () {
              SharePlus.instance.share(
                ShareParams(
                  text: '${widget.chapter.title}\n${widget.subjectTitle}',
                  subject: widget.chapter.title,
                ),
              );
            },
            icon: const Icon(Icons.share_outlined),
          ),
          if (uid != null)
            StreamBuilder<bool>(
              stream: _progress.watchIsBookmarked(
                uid,
                'chapter_${widget.chapter.id}',
              ),
              builder: (context, snapshot) {
                final bookmarked = snapshot.data ?? false;
                return IconButton(
                  tooltip: bookmarked ? 'Remove bookmark' : 'Bookmark',
                  onPressed: _toggleBookmark,
                  icon: Icon(
                    bookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                );
              },
            ),
        ],
      ),
      body: StreamBuilder<NoteItem?>(
        stream: _noteStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const ErrorState(
              message: 'नोट्स लोड करता आल्या नाहीत.\n(Could not load notes.)',
            );
          }
          // NoteItem? streams emit `null` when no note exists yet. AsyncSnapshot
          // treats null as !hasData, so gate Loading on connectionState only.
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingState();
          }

          final notes = snapshot.data;
          final chapter = widget.chapter;
          final isGroupCContent =
              notes?.examId == kGroupCPrelimsExamId ||
              isGroupCPrelimsSubjectId(chapter.subjectId);
          final isDemo = notes == null
              ? chapter.isFreeDemo
              : notes.isFreeDemo || notes.isFreePreview;
          if (isGroupCContent && !(isDemo && _auth.currentUser != null)) {
            if (_hasGroupCAccess == null) {
              _loadGroupCAccess();
              return const LoadingState();
            }
            if (!_hasGroupCAccess!) {
              return _groupCLockedView();
            }
          }
          final pdfs = <NoteAttachment>[
            ...?notes?.attachments.where(
              (a) => a.type == 'pdf' && a.url.trim().isNotEmpty,
            ),
            if ((notes?.pdfUrl ?? '').trim().isNotEmpty &&
                !(notes?.attachments.any((a) => a.url == notes.pdfUrl) ??
                    false))
              NoteAttachment(
                name: 'PDF Notes',
                url: notes!.pdfUrl.trim(),
                type: 'pdf',
              ),
            if (chapter.pdfUrl.isNotEmpty &&
                chapter.pdfUrl != notes?.pdfUrl &&
                !(notes?.attachments.any((a) => a.url == chapter.pdfUrl) ??
                    false))
              NoteAttachment(
                name: 'PDF Notes',
                url: chapter.pdfUrl,
                type: 'pdf',
              ),
          ];
          final primaryPdf = pdfs.isNotEmpty ? pdfs.first : null;
          final extraPdfs = pdfs.length > 1
              ? pdfs.skip(1).toList()
              : const <NoteAttachment>[];
          final images = [
            ...?notes?.attachments.where(
              (a) => a.type == 'image' && a.url.trim().isNotEmpty,
            ),
            ...?notes?.imageUrls
                .where(
                  (u) =>
                      u.trim().isNotEmpty &&
                      !(notes.attachments.any((a) => a.url == u)),
                )
                .map(
                  (u) => NoteAttachment(name: 'Image', url: u, type: 'image'),
                ),
          ];
          final videoFromNote = notes?.videoUrl.trim() ?? '';
          String videoUrl = videoFromNote;
          if (videoUrl.isEmpty && notes != null) {
            for (final a in notes.attachments) {
              if (a.type == 'video' && a.url.trim().isNotEmpty) {
                videoUrl = a.url.trim();
                break;
              }
            }
          }
          final otherFiles =
              notes?.attachments
                  .where(
                    (a) =>
                        a.type != 'pdf' &&
                        a.type != 'image' &&
                        a.type != 'video' &&
                        a.url.trim().isNotEmpty,
                  )
                  .toList() ??
              const [];
          final aiSummary = notes?.aiSummary.trim().isNotEmpty == true
              ? notes!.aiSummary.trim()
              : chapter.aiSummary.trim();
          final revisionExtra = chapter.revisionNotes.trim();
          final updatedAt = notes?.updatedAt ?? chapter.updatedAt;

          final importantPoints = notes?.importantPoints ?? const <String>[];
          final summaryPoints = notes?.revisionSummary ?? const <String>[];
          final keywordList = notes?.keywords ?? const <String>[];
          final chapterDescription = widget.chapter.description.trim();

          return CourseTranslatedContent(
            id: 'notes:${notes?.id ?? chapter.id}',
            hideWhileLoading: true,
            original: {
              'title': notes?.title.trim().isNotEmpty == true
                  ? notes!.title.trim()
                  : chapter.title,
              'contentMarkdown': notes?.contentMarkdown ?? '',
              'description': chapterDescription,
              'aiSummary': aiSummary,
              'revisionNotes': revisionExtra,
              for (var i = 0; i < importantPoints.length; i++)
                'point$i': importantPoints[i],
              for (var i = 0; i < summaryPoints.length; i++)
                'summary$i': summaryPoints[i],
              for (var i = 0; i < keywordList.length; i++)
                'keyword$i': keywordList[i],
            },
            english: {
              'title': notes?.title.trim().isNotEmpty == true
                  ? notes!.titleEn
                  : chapter.titleEn,
              'contentMarkdown': notes?.contentMarkdownEn ?? '',
            },
            builder: (context, translated, translating) => ResponsiveScrollView(
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: CourseLanguageToggle(),
                ),
                const TranslatingIndicator(
                  loadingMessage: 'Translating note to English...',
                ),
                _ChapterHero(
                  chapter: widget.chapter,
                  topicNumber: widget.topicNumber,
                  title: translated['title']!,
                  subtitle: courseText(widget.subjectTitle),
                  updatedAt: updatedAt,
                ),
                if (isDemo) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'FREE DEMO',
                        style: TextStyle(
                          color: Colors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
                if (chapterDescription.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  CourseTranslatableText(
                    translated['description']!,
                    loading: translating,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
                if (notes == null &&
                    aiSummary.isEmpty &&
                    pdfs.isEmpty &&
                    videoUrl.isEmpty &&
                    revisionExtra.isEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Detailed notes for this topic will be available soon.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _ChapterAiActions(
                  chapter: widget.chapter,
                  subjectTitle: widget.subjectTitle,
                  repository: widget.pyqRepository,
                ),
                if (aiSummary.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _notesHeading('AI सारांश', 'AI Summary'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 10),
                          translating && translated['aiSummary']!.isEmpty
                              ? const TranslationShimmer(lines: 4)
                              : NotesMarkdown(data: translated['aiSummary']!),
                        ],
                      ),
                    ),
                  ),
                ],
                if (revisionExtra.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Revision Notes',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 10),
                          translating && translated['revisionNotes']!.isEmpty
                              ? const TranslationShimmer(lines: 4)
                              : NotesMarkdown(
                                  data: translated['revisionNotes']!,
                                  textStyle: const TextStyle(height: 1.45),
                                ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (notes != null ||
                    pdfs.isNotEmpty ||
                    videoUrl.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  if (primaryPdf != null) ...[
                    TopicPdfViewer(
                      url: primaryPdf.url,
                      storagePath: notes?.pdfUrl == primaryPdf.url
                          ? (notes?.pdfStoragePath ?? '')
                          : '',
                      fileName: primaryPdf.name,
                      title: 'PDF Notes',
                      height: 220,
                    ),
                    for (final extra in extraPdfs) ...[
                      const SizedBox(height: 12),
                      TopicPdfViewer(
                        url: extra.url,
                        fileName: extra.name,
                        title: 'More notes',
                        height: 180,
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                  if (videoUrl.isNotEmpty) ...[
                    LessonVideoPlayer(
                      source: videoUrl,
                      progressId: 'note_${widget.chapter.id}',
                      title: widget.chapter.title,
                      subjectTitle: widget.subjectTitle,
                      thumbnailUrl: widget.chapter.thumbnailUrl,
                    ),
                    const SizedBox(height: 16),
                  ],
                  // 2. Rich text notes (optional secondary)
                  if (notes != null &&
                      (translated['contentMarkdown']!.trim().isNotEmpty ||
                          (translating &&
                              notes.contentMarkdown.trim().isNotEmpty)))
                    _MarkdownSection(
                      markdown: translated['contentMarkdown']!,
                      loading:
                          translating && translated['contentMarkdown']!.isEmpty,
                    ),
                  if (notes != null && notes.importantPoints.isNotEmpty) ...[
                    if (notes.contentMarkdown.trim().isNotEmpty)
                      const SizedBox(height: 16),
                    _ContentSection(
                      title: _notesHeading(
                        'महत्त्वाचे मुद्दे',
                        'Important Points',
                      ),
                      icon: Icons.star_rounded,
                      points: [
                        for (var i = 0; i < notes.importantPoints.length; i++)
                          translated['point$i']!,
                      ],
                      loading: translating,
                    ),
                  ],
                  // 3. Images
                  if (images.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _ImagesSection(images: images),
                  ],
                  if (otherFiles.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _OtherFilesSection(files: otherFiles),
                  ],
                  // Keywords
                  if (notes != null && notes.keywords.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Keywords',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (var i = 0; i < notes.keywords.length; i++)
                                  if (translated['keyword$i']!.isNotEmpty)
                                    Chip(
                                      label: Text(translated['keyword$i']!),
                                      visualDensity: VisualDensity.compact,
                                    ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  // 4. Summary
                  if (notes != null && notes.revisionSummary.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _ContentSection(
                      title: _notesHeading(
                        'पुनरावलोकन सारांश',
                        'Revision Summary',
                      ),
                      icon: Icons.summarize_rounded,
                      points: [
                        for (var i = 0; i < notes.revisionSummary.length; i++)
                          translated['summary$i']!,
                      ],
                      loading: translating,
                    ),
                  ],
                  // Chapter-authored MCQs
                  if (notes != null && notes.mcqs.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _ChapterMcqsSection(
                      key: ValueKey(notes.id),
                      noteId: notes.id,
                      title: notes.title.trim().isEmpty
                          ? chapter.title
                          : notes.title,
                      subjectId: chapter.subjectId,
                      subjectTitle: widget.subjectTitle,
                      chapterId: chapter.id,
                      mcqs: notes.mcqs,
                      currentUid: () => _auth.currentUser?.uid,
                      progress: _progress,
                      canAccessPaidContent: widget.canAccessPaidContent ??
                          groupCContentAccess.canAccessPaidContent,
                    ),
                  ],
                ],
                // Related subject MCQs (from MCQ Practice sets)
                const SizedBox(height: 16),
                _RelatedMcqsSection(
                  subjectTitle: widget.subjectTitle,
                  subjectId: widget.chapter.subjectId,
                  chapterId: widget.chapter.id,
                  repository: _mcqRepository,
                ),
                const SizedBox(height: 16),
                StreamBuilder<TeachingSlideDeckItem?>(
                  stream: (widget.slideRepository ?? teachingSlideRepository)
                      .watchForChapter(widget.chapter.id),
                  builder: (context, slideSnapshot) {
                    final deck = slideSnapshot.data;
                    if (deck == null || deck.slides.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.slideshow_rounded,
                          color: AppColors.orange,
                        ),
                        title: const Text(
                          'शिक्षण स्लाइड्स पहा (View Teaching Slides)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('${deck.slides.length} slides'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showTeachingSlideViewer(
                          context,
                          title: deck.title,
                          slides: deck.slides,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MarkdownSection extends StatelessWidget {
  const _MarkdownSection({required this.markdown, this.loading = false});

  final String markdown;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _notesHeading('नोट्स', 'Notes'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            loading
                ? const TranslationShimmer(lines: 6)
                : NotesMarkdown(data: markdown),
          ],
        ),
      ),
    );
  }
}

String _notesHeading(String marathi, String english) =>
    courseLanguageController.isEnglish ? english : marathi;

class _ImagesSection extends StatelessWidget {
  const _ImagesSection({required this.images});

  final List<NoteAttachment> images;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Images',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...images.map(
              (img) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: StorageImage(
                        storedUrl: img.url,
                        fit: BoxFit.contain,
                        height: 180,
                      ),
                    ),
                    if (friendlyAttachmentName(
                      img.name,
                      fallback: '',
                    ).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        friendlyAttachmentName(img.name, fallback: 'Image'),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChapterHero extends StatelessWidget {
  const _ChapterHero({
    required this.chapter,
    required this.topicNumber,
    required this.title,
    required this.subtitle,
    this.updatedAt,
  });

  final ChapterItem chapter;
  final int topicNumber;
  final String title;
  final String subtitle;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final thumb = chapter.thumbnailUrl.trim();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.12),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: thumb.isNotEmpty
                    ? StorageImage(storedUrl: thumb, fit: BoxFit.cover)
                    : const ColoredBox(color: Color(0xFF0F2942)),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xE60F2942), Color(0xF20F2942)],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.orange,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Topic $topicNumber',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                        height: 1.25,
                      ),
                    ),
                    if (subtitle.trim().isNotEmpty &&
                        subtitle.trim() != title.trim()) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (updatedAt != null)
            ColoredBox(
              color: const Color(0xFF0F2942),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Text(
                  'Updated ${updatedAt!.day.toString().padLeft(2, '0')}/'
                  '${updatedAt!.month.toString().padLeft(2, '0')}/'
                  '${updatedAt!.year}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OtherFilesSection extends StatelessWidget {
  const _OtherFilesSection({required this.files});

  final List<NoteAttachment> files;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'इतर फाईल्स',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            ...files.map(
              (f) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.insert_drive_file_rounded,
                  color: AppColors.navy,
                ),
                title: Text(
                  friendlyAttachmentName(f.name, fallback: 'Document'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => openExternalLink(context, f.url),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChapterMcqsSection extends StatefulWidget {
  const _ChapterMcqsSection({
    super.key,
    required this.noteId,
    required this.title,
    required this.subjectId,
    required this.subjectTitle,
    required this.chapterId,
    required this.mcqs,
    required this.currentUid,
    required this.progress,
    required this.canAccessPaidContent,
  });

  final String noteId;
  final String title;
  final String subjectId;
  final String subjectTitle;
  final String chapterId;
  final List<NoteMcq> mcqs;
  final String? Function() currentUid;
  final StudentProgressRepository progress;
  final Future<bool> Function(String uid) canAccessPaidContent;

  @override
  State<_ChapterMcqsSection> createState() => _ChapterMcqsSectionState();
}

class _ChapterMcqsSectionState extends State<_ChapterMcqsSection> {
  final Map<int, int?> _selected = {};
  final Set<int> _revealed = {};
  final Map<int, String> _attemptIds = {};
  final Map<int, DateTime> _attemptTimes = {};
  final Set<int> _saving = {};
  final Set<int> _saved = {};

  Future<void> _saveAnswer(int index, String uid) async {
    if (_saving.contains(index) || _saved.contains(index)) return;
    _saving.add(index);
    try {
      if (!await widget.canAccessPaidContent(uid)) return;
      if (widget.currentUid() != uid) {
        throw StateError('The signed-in account changed.');
      }
      final mcq = widget.mcqs[index];
      final selected = _selected[index]!;
      final correct = selected == mcq.correctIndex;
      final attemptId = _attemptIds.putIfAbsent(
        index,
        () => widget.progress.newTestAttemptId(uid),
      );
      final dateTime = _attemptTimes.putIfAbsent(index, DateTime.now);
      await widget.progress.saveTestAttempt(
        uid,
        TestResult(
          testTitle: widget.title,
          dateTime: dateTime,
          totalQuestions: 1,
          attempted: 1,
          correct: correct ? 1 : 0,
          wrong: correct ? 0 : 1,
          score: correct ? 1 : 0,
          maxScore: 1,
          percentage: correct ? 100 : 0,
          timeTakenSeconds: 0,
          questionResults: [
            QuestionResult(
              question: mcq.question,
              options: mcq.options,
              correctIndex: mcq.correctIndex,
              selectedIndex: selected,
              explanation: mcq.explanation,
              questionEn: mcq.questionEn,
              optionsEn: mcq.optionsEn,
              explanationEn: mcq.explanationEn,
              subjectId: widget.subjectId,
              subjectTitle: widget.subjectTitle,
              chapterId: widget.chapterId,
            ),
          ],
        ),
        attemptId: attemptId,
        kind: 'mcq',
        subjectId: widget.subjectId,
        chapterId: widget.chapterId,
      );
      _saved.add(index);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save practice answer: $error'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _saveAnswer(index, uid),
            ),
          ),
        );
      }
    } finally {
      _saving.remove(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MCQs (${widget.mcqs.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...List.generate(widget.mcqs.length, (qi) {
              final mcq = widget.mcqs[qi];
              final selected = _selected[qi];
              final revealed = _revealed.contains(qi);
              return CourseTranslatedContent(
                id: 'notes:${widget.noteId}:mcq:$qi',
                hideWhileLoading: true,
                original: courseQuestionFields(
                  mcq.question,
                  mcq.options,
                  mcq.explanation,
                ),
                english: courseQuestionEnglish(
                  mcq.questionEn,
                  mcq.optionsEn,
                  mcq.explanationEn,
                  mcq.options.length,
                ),
                builder: (context, translated, translating) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      translating && translated['question']!.isEmpty
                          ? const TranslationShimmer(lines: 2)
                          : Text(
                              '${qi + 1}. ${translated['question']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                      const TranslatingIndicator(),
                      const SizedBox(height: 8),
                      RadioGroup<int>(
                        groupValue: selected,
                        onChanged: (v) {
                          if (v == null || _revealed.contains(qi)) return;
                          setState(() {
                            _selected[qi] = v;
                            _revealed.add(qi);
                          });
                          final uid = widget.currentUid();
                          if (uid != null) _saveAnswer(qi, uid);
                        },
                        child: Column(
                          children: List.generate(mcq.options.length, (oi) {
                            final isCorrect = oi == mcq.correctIndex;
                            final isSelected = selected == oi;
                            Color? color;
                            if (revealed && isCorrect) color = Colors.green;
                            if (revealed && isSelected && !isCorrect) {
                              color = Colors.red;
                            }
                            return RadioListTile<int>(
                              dense: true,
                              enabled: !revealed,
                              contentPadding: EdgeInsets.zero,
                              value: oi,
                              title: CourseTranslatableText(
                                translated['option$oi']!,
                                loading: translating,
                                lines: 1,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: revealed && isCorrect
                                      ? FontWeight.w700
                                      : null,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      if (revealed &&
                          (translated['explanation']!.isNotEmpty ||
                              (translating &&
                                  mcq.explanation.trim().isNotEmpty)))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: CourseTranslatableText(
                            translated['explanation']!,
                            loading: translating,
                            lines: 2,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _RelatedMcqsSection extends StatelessWidget {
  const _RelatedMcqsSection({
    required this.subjectTitle,
    required this.subjectId,
    required this.chapterId,
    required this.repository,
  });

  final String subjectTitle;
  final String subjectId;
  final String chapterId;
  final McqRepository repository;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<McqItem>>(
      stream: repository.watchPublished(),
      builder: (context, snapshot) {
        if (snapshot.hasError || !snapshot.hasData) {
          return const SizedBox.shrink();
        }
        final all = snapshot.data!;
        // Prefer chapter/topic linkage only — never promote other chapters'
        // MCQs into this chapter merely because the subject matches.
        final mcqs = all
            .where(
              (q) =>
                  q.chapterId == chapterId ||
                  q.topicId == chapterId ||
                  (subjectId.isNotEmpty &&
                      chapterId.isEmpty &&
                      q.subjectId == subjectId),
            )
            .toList();
        if (mcqs.isEmpty) return const SizedBox.shrink();
        final preview = mcqs.take(5).toList();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MCQ सराव (${mcqs.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                ...preview.map(
                  (q) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.quiz_rounded,
                          size: 18,
                          color: AppColors.orange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (q.isAiPracticeQuestion)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    q.practiceLabel,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.orange,
                                    ),
                                  ),
                                ),
                              Text(
                                q.question,
                                style: const TextStyle(height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (mcqs.length > preview.length)
                  Text(
                    '+ ${mcqs.length - preview.length} अधिक MCQ Practice मध्ये',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => McqSetScreen(
                            setTitle: '$subjectTitle MCQ',
                            questions: mcqs,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.quiz_rounded),
                    label: const Text('Attempt MCQs'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ContentSection extends StatelessWidget {
  const _ContentSection({
    required this.title,
    required this.icon,
    required this.points,
    this.loading = false,
  });

  final String title;
  final IconData icon;
  final List<String> points;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.navy, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...points.map(
              (point) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 7),
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.orange,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: loading && point.isEmpty
                          ? const TranslationShimmer(lines: 1)
                          : NotesMarkdown(
                              data: point,
                              textStyle: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    height: 1.45,
                                  ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChapterAiActions extends StatelessWidget {
  const _ChapterAiActions({
    required this.chapter,
    required this.subjectTitle,
    this.repository,
  });

  final ChapterItem chapter;
  final String subjectTitle;
  final PyqRepository? repository;

  void _open(BuildContext context, AiLessonStudioTab tab) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AiTeacherClassroomScreen(
          chapter: chapter,
          subjectTitle: subjectTitle,
          autoTeachChapter: true,
          initialTab: tab,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = <({IconData icon, String label, VoidCallback onTap})>[
      if (enableAiVideoFeature) ...[
        (
          icon: Icons.videocam_rounded,
          label: 'AI Video',
          onTap: () => _open(context, AiLessonStudioTab.video),
        ),
        (
          icon: Icons.school_rounded,
          label: 'AI Teacher',
          onTap: () => _open(context, AiLessonStudioTab.askAi),
        ),
      ],
      (
        icon: Icons.menu_book_rounded,
        label: 'Notes',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StudyContentScreen(
              initialTopic: chapter.title,
              subjectTitle: subjectTitle,
              subjectId: chapter.subjectId,
              chapterId: chapter.parentChapterId.isNotEmpty
                  ? chapter.parentChapterId
                  : chapter.id,
              topicId: chapter.id,
            ),
          ),
        ),
      ),
      if (enableAiVideoFeature) ...[
        (
          icon: Icons.style_rounded,
          label: 'Quick Revision',
          onTap: () => _open(context, AiLessonStudioTab.revision),
        ),
        (
          icon: Icons.quiz_rounded,
          label: 'MCQ Practice',
          onTap: () => _open(context, AiLessonStudioTab.mcqs),
        ),
      ],
    ];
    return StreamBuilder<List<PyqItem>>(
      stream: (repository ?? pyqRepository).watchForChapter(chapter.id),
      builder: (context, pyqSnap) {
        final pyqs = pyqSnap.data ?? const [];
        final chips = [
          ...actions,
          if (pyqs.isNotEmpty)
            (
              icon: Icons.history_edu_rounded,
              label: 'PYQs',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PyqScreen()),
              ),
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AI शिक्षक',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in chips)
                  ActionChip(
                    avatar: Icon(a.icon, size: 18, color: AppColors.navy),
                    label: Text(a.label),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: AppColors.navy.withValues(alpha: 0.12),
                    ),
                    onPressed: a.onTap,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
