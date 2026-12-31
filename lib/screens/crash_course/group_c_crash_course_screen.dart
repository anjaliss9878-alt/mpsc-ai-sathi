import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart'
    show groupCCourseChapterTitles;
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_hub_screen.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';
import 'package:mpsc_combine_ai/widgets/notes_print_button.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
import 'package:mpsc_combine_ai/widgets/mission_enroll/mission_enroll.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';

class GroupCChapterNoteTitles extends StatelessWidget {
  const GroupCChapterNoteTitles({
    super.key,
    required this.repository,
    required this.subjectId,
    required this.builder,
  });

  final CrashCourseRepository repository;
  final String subjectId;
  final Widget Function(BuildContext, List<GroupCCrashCourseNote>) builder;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<GroupCCrashCourseNote>>(
        stream: repository.notes(subjectId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              message: 'Could not load chapter titles: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) return const LoadingState();
          return builder(context, snapshot.data!);
        },
      );
}

String groupCChapterEnglishTitle({
  required String chapterId,
  required String chapterTitle,
  required String chapterTitleEn,
  required Iterable<GroupCCrashCourseNote> notes,
  String noteTitle = '',
  String noteTitleEn = '',
}) {
  final visible = notes.where((note) => note.isStudentVisible);
  final title = chapterTitle.trim().toLowerCase();
  final note =
      visible.where(
        (note) =>
            chapterId.isNotEmpty &&
            (note.id == chapterId || note.chapterId == chapterId),
      ).firstOrNull ??
      visible.where(
        (note) =>
            title.isNotEmpty &&
            (note.chapterTitle.trim().toLowerCase() == title ||
                note.title.trim().toLowerCase() == title),
      ).firstOrNull;
  if (note != null) {
    return note.titleEn.trim().isNotEmpty ? note.titleEn : note.title;
  }
  if (noteTitleEn.trim().isNotEmpty) return noteTitleEn;
  if (noteTitle.trim().isNotEmpty) return noteTitle;
  return chapterTitleEn.trim().isNotEmpty ? chapterTitleEn : chapterTitle;
}

class GroupCCrashCourseCard extends StatelessWidget {
  const GroupCCrashCourseCard({
    super.key,
    this.repository,
    this.classroomBuilder,
    this.uid,
    this.canAccessPaidContent,
    this.pyqRepository,
  });

  final CrashCourseRepository? repository;
  final Widget Function(String topic)? classroomBuilder;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final PyqRepository? pyqRepository;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.school_outlined),
      title: const Text(kGroupCRevisionCourseTitle),
      subtitle: const CourseText(
        'अभ्यासक्रम / मोफत प्रीव्ह्यू पहा',
        english: 'View syllabus / Free preview',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupCCrashCourseScreen(
            repository: repository,
            classroomBuilder: classroomBuilder,
            uid: uid,
            canAccessPaidContent: canAccessPaidContent,
            pyqRepository: pyqRepository,
          ),
        ),
      ),
    ),
  );
}

class GroupCCrashCourseScreen extends StatefulWidget {
  const GroupCCrashCourseScreen({
    super.key,
    this.repository,
    this.classroomBuilder,
    this.uid,
    this.canAccessPaidContent,
    this.pyqRepository,
  });

  final CrashCourseRepository? repository;
  final Widget Function(String topic)? classroomBuilder;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final PyqRepository? pyqRepository;

  @override
  State<GroupCCrashCourseScreen> createState() =>
      _GroupCCrashCourseScreenState();
}

class GroupCCrashCourseNotesScreen extends StatelessWidget {
  const GroupCCrashCourseNotesScreen({
    super.key,
    required this.subject,
    required this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final GroupCCrashCourseSubject subject;
  final CrashCourseRepository repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<CrashCourseItem>>(
    stream: repository.subjects(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: ErrorState(
            message: 'Could not load subjects: ${snapshot.error}',
          ),
        );
      }
      if (!snapshot.hasData) return const Scaffold(body: LoadingState());
      final matches = snapshot.data!.where((item) => item.id == subject.id);
      return _GroupCSubjectContentScreen(
        subject:
            matches.firstOrNull ??
            CrashCourseItem(id: subject.id, title: subject.title),
        repository: repository,
        uid: uid,
        canAccessPaidContent: canAccessPaidContent,
        pyqRepository: PyqRepository(firestore: repository.firestore),
        initialTab: 1,
      );
    },
  );
}

class GroupCFreeDemoScreen extends StatelessWidget {
  const GroupCFreeDemoScreen({
    super.key,
    required this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final CrashCourseRepository repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<CrashCourseItem>>(
    stream: repository.subjects(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: ErrorState(message: 'Could not load demo: ${snapshot.error}'),
        );
      }
      if (!snapshot.hasData) return const Scaffold(body: LoadingState());
      final items = snapshot.data!.where((item) => item.id == 'free_demo');
      if (items.isEmpty) {
        return const Scaffold(
          body: EmptyState(message: 'Free demo is not available yet.'),
        );
      }
      return _GroupCSubjectContentScreen(
        subject: items.first,
        repository: repository,
        uid: uid,
        canAccessPaidContent: canAccessPaidContent,
        pyqRepository: PyqRepository(firestore: repository.firestore),
        initialTab: 1,
      );
    },
  );
}

/// Opens a specific uploaded course note while enforcing course access.
class GroupCCrashCourseNoteScreen extends StatelessWidget {
  const GroupCCrashCourseNoteScreen({
    super.key,
    required this.subjectId,
    required this.noteId,
    this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final String subjectId;
  final String noteId;
  final CrashCourseRepository? repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) {
    final currentUid = uid ?? authService.currentUser?.uid;
    if (currentUid == null) {
      return const Scaffold(
        body: ErrorState(message: 'Sign in to open this note.'),
      );
    }
    final crashCourse = repository ?? CrashCourseRepository();
    return StreamBuilder<List<GroupCCrashCourseNote>>(
      stream: crashCourse.notes(subjectId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: ErrorState(message: 'Could not load note: ${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) return const Scaffold(body: LoadingState());
        final matches = snapshot.data!.where((note) => note.id == noteId);
        if (matches.isEmpty) {
          return const Scaffold(
            body: EmptyState(
              message: 'This course note is no longer available.',
            ),
          );
        }
        final note = matches.first;
        if (note.isFreePreview || note.isFreeDemo) {
          return _GroupCNoteDetailScreen(
            note: note,
            uid: currentUid,
            canAccessPaidContent: canAccessPaidContent,
          );
        }
        return _paidNote(note, currentUid);
      },
    );
  }

  Widget _paidNote(GroupCCrashCourseNote note, String uid) {
    return StatefulBuilder(builder: (context, refresh) => FutureBuilder<bool>(
      future:
          (canAccessPaidContent ?? groupCContentAccess.canAccessPaidContent)(
            uid,
          ),
      builder: (context, access) {
        if (access.hasError) {
          return Scaffold(
            body: ErrorState(
              message: 'Could not verify access: ${access.error}',
            ),
          );
        }
        if (!access.hasData) return const Scaffold(body: LoadingState());
        if (!access.data!) {
          return Scaffold(
            appBar: AppBar(title: Text(note.title)),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline_rounded, size: 40),
                    const SizedBox(height: 12),
                    const CourseText(
                      'हा Group C कोर्सचा सशुल्क भाग आहे.',
                      english: 'This is a paid part of the Group C course.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    if (kIsWeb)
                      const MissionWebOffer()
                    else if (defaultTargetPlatform == TargetPlatform.android)
                      PlayCourseOffer(onVerified: () => refresh(() {}))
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
          );
        }
        return _GroupCNoteDetailScreen(
          note: note,
          uid: uid,
          canAccessPaidContent: canAccessPaidContent,
        );
      },
    ));
  }
}

class _GroupCCrashCourseScreenState extends State<GroupCCrashCourseScreen> {
  late final CrashCourseRepository _repository =
      widget.repository ?? CrashCourseRepository();
  late final PyqRepository _pyqRepository =
      widget.pyqRepository ?? PyqRepository(firestore: _repository.firestore);
  late Future<bool> _access = _loadAccess();

  Future<bool> _loadAccess() async {
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid == null || uid.isEmpty) return false;
    return (widget.canAccessPaidContent ??
        groupCContentAccess.canAccessPaidContent)(uid);
  }

  @override
  void didUpdateWidget(GroupCCrashCourseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        (oldWidget.uid != widget.uid ||
            oldWidget.canAccessPaidContent != widget.canAccessPaidContent)) {
      _access = _loadAccess();
    }
  }

  void _refreshAccess() => setState(() => _access = _loadAccess());

  Widget _androidOffer(AsyncSnapshot<bool> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const SizedBox.shrink();
    }
    if (snapshot.hasError) {
      return Card(
        child: ListTile(
          title: const Text('Could not verify course enrollment.'),
          trailing: TextButton(
            onPressed: _refreshAccess,
            child: const Text('Retry'),
          ),
        ),
      );
    }
    if (snapshot.data != false) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PlayCourseOffer(onVerified: _refreshAccess),
            const SizedBox(height: 8),
            const Text(
              'पेमेंट किंवा अ‍ॅक्सेससाठी मदत हवी आहे? WhatsApp: 9185004694',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return _courseListPage(
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: MissionWebOffer(),
          ),
        ),
      );
    }
    if (defaultTargetPlatform != TargetPlatform.android) {
      return _courseListPage();
    }
    return FutureBuilder<bool>(
      future: _access,
      builder: (context, snapshot) => _courseListPage(_androidOffer(snapshot)),
    );
  }

  Widget _courseListPage([Widget? header]) => _CourseListPage(
    title: kGroupCRevisionCourseTitle,
    emptyMessage: 'अभ्यासक्रम अद्याप उपलब्ध नाही.',
    header: header,
    load: () => _repository.subjects().map(
      (stored) => [
        ...stored.where((item) => item.id == 'free_demo'),
        for (final subject in groupCCrashCourseSubjects)
          CrashCourseItem(
            id: subject.id,
            title: subject.title,
            isFreeDemo:
                stored
                    .where((item) => item.id == subject.id)
                    .firstOrNull
                    ?.isFreeDemo ==
                true,
          ),
      ],
    ),
    onOpen: (context, subject) async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _GroupCSubjectContentScreen(
            subject: subject,
            repository: _repository,
            classroomBuilder: widget.classroomBuilder,
            uid: widget.uid,
            canAccessPaidContent: widget.canAccessPaidContent,
            pyqRepository: _pyqRepository,
          ),
        ),
      );
      if (mounted &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        _refreshAccess();
      }
    },
  );
}

class _GroupCSubjectContentScreen extends StatefulWidget {
  const _GroupCSubjectContentScreen({
    required this.subject,
    required this.repository,
    required this.uid,
    required this.canAccessPaidContent,
    required this.pyqRepository,
    this.classroomBuilder,
    this.initialTab = 0,
  });

  final CrashCourseItem subject;
  final CrashCourseRepository repository;
  final Widget Function(String topic)? classroomBuilder;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final PyqRepository pyqRepository;
  final int initialTab;

  @override
  State<_GroupCSubjectContentScreen> createState() =>
      _GroupCSubjectContentScreenState();
}

class _GroupCSubjectContentScreenState
    extends State<_GroupCSubjectContentScreen> {
  late Future<void> _accessFuture;
  bool _accessLoaded = false;
  bool _hasPaidAccess = false;
  String? _accessError;

  @override
  void initState() {
    super.initState();
    _accessFuture = _loadAccess();
  }

  GroupCCrashCourseSubject get _courseSubject =>
      groupCCrashCourseSubjects.firstWhere(
        (subject) => subject.id == widget.subject.id,
        orElse: () => GroupCCrashCourseSubject(
          id: widget.subject.id,
          title: widget.subject.title,
          order: 0,
          pyqSubjectIds: const [],
        ),
      );

  Future<void> _loadAccess() async {
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _accessLoaded = true);
      return;
    }
    var paidAccess = false;
    String? accessError;
    try {
      paidAccess =
          await (widget.canAccessPaidContent ??
              groupCContentAccess.canAccessPaidContent)(uid);
    } catch (error) {
      accessError = error.toString();
    }
    if (!mounted) return;
    setState(() {
      _hasPaidAccess = paidAccess;
      _accessError = accessError;
      _accessLoaded = true;
    });
  }

  void _retryAccess() {
    setState(() {
      _accessLoaded = false;
      _accessError = null;
    });
    _accessFuture = _loadAccess();
  }

  Future<bool> _canOpen(bool isFreePreview) async {
    if ((widget.uid ?? authService.currentUser?.uid) == null) return false;
    if (isFreePreview) return true;
    if (!_accessLoaded) await _accessFuture;
    if (_hasPaidAccess) return true;
    if (!mounted) return false;
    showEnrollmentOffer(context, onVerified: _retryAccess);
    return false;
  }

  Future<void> _openVideo(GroupCCrashCourseVideo video) async {
    if (!await _canOpen(video.isFreePreview) || !mounted) return;
    await openExternalLink(context, video.videoUrl);
  }

  Future<void> _openNote(GroupCCrashCourseNote note) async {
    if (!await _canOpen(note.isFreePreview || note.isFreeDemo) || !mounted) {
      return;
    }
    if (note.markdown.isEmpty && note.pdfUrl.isNotEmpty) {
      await openExternalLink(context, note.pdfUrl);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _GroupCNoteDetailScreen(
          note: note,
          uid: widget.uid,
          progress: StudentProgressRepository(
            firestore: widget.repository.firestore,
          ),
          canAccessPaidContent: widget.canAccessPaidContent,
        ),
      ),
    );
  }

  Future<void> _openMcqTest(GroupCMcqTest item) async {
    if (!await _canOpen(item.isFreePreview || item.test.isFreeDemo) ||
        !mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CbtTestScreen(test: item.test, shuffleOptions: true),
      ),
    );
  }

  Future<void> _openPyqs() async {
    final ids = _courseSubject.pyqSubjectIds;
    if (ids.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PyqScreen(
          initialSubjectIds: ids,
          examId: kGroupCPrelimsExamId,
          title: '${_courseSubject.title} PYQs',
          repository: widget.pyqRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    initialIndex: widget.initialTab,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.subject.title),
        actions: [
          if (enableAiVideoFeature)
            IconButton(
              tooltip: 'Chapter topics',
              icon: const Icon(Icons.topic_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _GroupCChapterTopicsPage(
                    subject: widget.subject,
                    repository: widget.repository,
                    classroomBuilder: widget.classroomBuilder,
                  ),
                ),
              ),
            ),
        ],
        bottom: const HeaderTabBar(
          labels: [
            Text('PYQ Videos'),
            Text('Revision Notes'),
            Text('PYQ Questions'),
            Text('MCQ Tests'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_accessError != null)
            MaterialBanner(
              content: Text(
                'Could not verify course enrollment. Paid content remains '
                'locked. $_accessError',
              ),
              actions: [
                TextButton(onPressed: _retryAccess, child: const Text('Retry')),
              ],
            ),
          Expanded(
            child: TabBarView(
              children: [
                _GroupCVideosTab(
                  subjectId: widget.subject.id,
                  repository: widget.repository,
                  onOpen: _openVideo,
                  hasPaidAccess: _hasPaidAccess,
                ),
                _GroupCNotesTab(
                  subjectId: widget.subject.id,
                  repository: widget.repository,
                  onOpen: _openNote,
                  hasPaidAccess: _hasPaidAccess,
                ),
                _GroupCPyqsTab(
                  subject: _courseSubject,
                  hasPaidAccess: _hasPaidAccess,
                  onOpen: _openPyqs,
                  onEnroll: () =>
                      showEnrollmentOffer(context, onVerified: _retryAccess),
                  pyqRepository: widget.pyqRepository,
                ),
                _GroupCMcqTestsTab(
                  subjectId: widget.subject.id,
                  repository: widget.repository,
                  onOpen: _openMcqTest,
                  hasPaidAccess: _hasPaidAccess,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _GroupCVideosTab extends StatefulWidget {
  const _GroupCVideosTab({
    required this.subjectId,
    required this.repository,
    required this.onOpen,
    required this.hasPaidAccess,
  });

  final String subjectId;
  final CrashCourseRepository repository;
  final ValueChanged<GroupCCrashCourseVideo> onOpen;
  final bool hasPaidAccess;

  @override
  State<_GroupCVideosTab> createState() => _GroupCVideosTabState();
}

class _GroupCVideosTabState extends State<_GroupCVideosTab> {
  int? _year;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<GroupCCrashCourseVideo>>(
    stream: widget.repository.videos(widget.subjectId),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(message: 'Could not load videos.\n${snapshot.error}');
      }
      if (!snapshot.hasData) return const LoadingState();
      final all = snapshot.data!;
      final years = all.map((video) => video.year).toSet().toList()
        ..sort((a, b) => b.compareTo(a));
      final videos = _year == null
          ? all
          : all.where((video) => video.year == _year).toList();
      if (all.isEmpty) {
        return const EmptyState(
          message: 'या विषयाचे व्हिडिओ लवकरच अपलोड होतील.',
          icon: Icons.ondemand_video_outlined,
        );
      }
      return Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All years'),
                  selected: _year == null,
                  onSelected: (_) => setState(() => _year = null),
                ),
                for (final year in years) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('$year'),
                    selected: _year == year,
                    onSelected: (_) => setState(() => _year = year),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: videos.length,
              itemBuilder: (context, index) {
                final video = videos[index];
                final locked = !video.isFreePreview && !widget.hasPaidAccess;
                return Card(
                  child: ListTile(
                    leading: Icon(
                      locked
                          ? Icons.lock_outline_rounded
                          : Icons.play_circle_outline,
                      color: locked ? Colors.grey : Colors.red,
                    ),
                    title: Text(video.title),
                    subtitle: Text(
                      [
                        '${video.year}',
                        if (video.summary.isNotEmpty) video.summary,
                        if (video.isFreePreview) 'FREE DEMO',
                      ].join(' · '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: video.isFreePreview
                        ? const _FreeDemoBadge()
                        : Icon(locked ? Icons.lock_outline : Icons.play_arrow),
                    onTap: () => widget.onOpen(video),
                  ),
                );
              },
            ),
          ),
        ],
      );
    },
  );
}

class _GroupCNotesTab extends StatelessWidget {
  const _GroupCNotesTab({
    required this.subjectId,
    required this.repository,
    required this.onOpen,
    required this.hasPaidAccess,
  });

  final String subjectId;
  final CrashCourseRepository repository;
  final ValueChanged<GroupCCrashCourseNote> onOpen;
  final bool hasPaidAccess;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<GroupCCrashCourseNote>>(
    stream: repository.notes(subjectId),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(
          message: 'Could not load revision notes.\n${snapshot.error}',
        );
      }
      if (!snapshot.hasData) return const LoadingState();
      final notes = snapshot.data!;
      final isHistory = subjectId == 'history';
      final chapters = groupCCourseChapterTitles(subjectId);
      if (notes.isEmpty && chapters == null) {
        return const EmptyState(
          message: 'या विषयाच्या नोट्स लवकरच अपलोड होतील.',
          icon: Icons.description_outlined,
        );
      }
      final slots = <(String?, GroupCCrashCourseNote?)>[
        if (chapters != null)
          for (var n = 1; n <= chapters.length; n++)
            (
              chapters[n - 1],
              notes
                  .where(
                    (x) =>
                        isHistory ? x.order == n : x.title == chapters[n - 1],
                  )
                  .firstOrNull,
            ),
        for (final note in notes)
          if (chapters == null ||
              (isHistory
                  ? note.order < 1 || note.order > chapters.length
                  : !chapters.contains(note.title)))
            (null, note),
      ];
      return ListView(
        key: const ValueKey('group-c-notes-list'),
        padding: const EdgeInsets.all(16),
        children: [
          for (final (chapterTitle, note) in slots)
            if (note == null)
              Card(
                child: ListTile(
                  enabled: false,
                  leading: const Icon(Icons.hourglass_empty_rounded),
                  title: Text(chapterTitle!),
                  subtitle: const Text('या प्रकरणाचा कंटेंट लवकरच अपलोड होईल'),
                ),
              )
            else
              Card(
                child: ListTile(
                  leading: Icon(
                    !note.isFreePreview && !note.isFreeDemo && !hasPaidAccess
                        ? Icons.lock_outline_rounded
                        : Icons.description_outlined,
                    color:
                        !note.isFreePreview &&
                            !note.isFreeDemo &&
                            !hasPaidAccess
                        ? Colors.grey
                        : null,
                  ),
                  title: Text(note.title),
                  subtitle: Text(
                    [
                      if (note.pdfUrl.isNotEmpty) 'PDF',
                      if (note.markdown.isNotEmpty) 'Text / Markdown',
                      if (note.isFreePreview || note.isFreeDemo) 'FREE DEMO',
                    ].join(' · '),
                  ),
                  trailing: note.isFreePreview || note.isFreeDemo
                      ? const _FreeDemoBadge()
                      : const Icon(Icons.chevron_right),
                  onTap: () => onOpen(note),
                ),
              ),
        ],
      );
    },
  );
}

class _GroupCPyqsTab extends StatelessWidget {
  const _GroupCPyqsTab({
    required this.subject,
    required this.hasPaidAccess,
    required this.onOpen,
    required this.onEnroll,
    required this.pyqRepository,
  });

  final GroupCCrashCourseSubject subject;
  final bool hasPaidAccess;
  final VoidCallback onOpen;
  final VoidCallback onEnroll;
  final PyqRepository pyqRepository;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<PyqItem>>(
    stream: pyqRepository.watchPublished(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(message: 'Could not load PYQs.\n${snapshot.error}');
      }
      if (!snapshot.hasData) return const LoadingState();
      final items = snapshot.data!
          .where(
            (item) =>
                item.examId == kGroupCPrelimsExamId &&
                subject.pyqSubjectIds.contains(item.subjectId),
          )
          .toList();
      if (items.isEmpty) {
        return const EmptyState(
          message: 'या विषयाचे मागील प्रश्न लवकरच अपलोड होतील.',
          icon: Icons.quiz_outlined,
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final item in items)
            Card(
              child: ListTile(
                leading: Icon(
                  !item.isFreePreview && !hasPaidAccess
                      ? Icons.lock_outline_rounded
                      : Icons.quiz_outlined,
                ),
                title: Text(item.title),
                subtitle: Text(
                  [
                    if (item.year != null) '${item.year}',
                    if (item.isFreePreview) 'FREE DEMO',
                  ].join(' · '),
                ),
                trailing: item.isFreePreview
                    ? const _FreeDemoBadge()
                    : const Icon(Icons.chevron_right),
                onTap: () {
                  if (item.isFreePreview || hasPaidAccess) {
                    onOpen();
                  } else {
                    onEnroll();
                  }
                },
              ),
            ),
        ],
      );
    },
  );
}

class _GroupCChapterTopicsPage extends StatelessWidget {
  const _GroupCChapterTopicsPage({
    required this.subject,
    required this.repository,
    this.classroomBuilder,
  });

  final CrashCourseItem subject;
  final CrashCourseRepository repository;
  final Widget Function(String topic)? classroomBuilder;

  @override
  Widget build(BuildContext context) => _CourseListPage(
    title: 'Chapters & Topics',
    emptyMessage: 'या विषयात अद्याप प्रकरणे नाहीत.',
    load: () => repository.chapters(subject.id),
    syllabusTitles: groupCCourseChapterTitles(subject.id),
    onOpen: (context, chapter) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _CourseListPage(
          title: chapter.title,
          emptyMessage: 'या प्रकरणात अद्याप टॉपिक नाहीत.',
          load: () => repository.topics(subject.id, chapter.id),
          onOpen: (context, topic) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  classroomBuilder?.call(topic.title) ??
                  AiTeacherHubScreen(initialTopic: topic.title),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CourseListPage extends StatefulWidget {
  const _CourseListPage({
    required this.title,
    required this.emptyMessage,
    required this.load,
    required this.onOpen,
    this.header,
    this.syllabusTitles,
  });

  final String title;
  final String emptyMessage;
  final Stream<List<CrashCourseItem>> Function() load;
  final void Function(BuildContext, CrashCourseItem) onOpen;
  final Widget? header;
  final List<String>? syllabusTitles;

  @override
  State<_CourseListPage> createState() => _CourseListPageState();
}

class _CourseListPageState extends State<_CourseListPage> {
  late Stream<List<CrashCourseItem>> _stream = widget.load();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: StreamBuilder<List<CrashCourseItem>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorState(
            message: 'अभ्यासक्रम लोड करता आला नाही.\n${snapshot.error}',
            onRetry: () => setState(() => _stream = widget.load()),
          );
        }
        if (!snapshot.hasData) return const LoadingState();
        final items = snapshot.data!;
        final titles = widget.syllabusTitles;
        if (items.isEmpty && titles == null && widget.header == null) {
          return EmptyState(message: widget.emptyMessage);
        }
        final rows = <(String, CrashCourseItem?)>[
          if (titles != null)
            for (final title in titles)
              (title, items.where((item) => item.title == title).firstOrNull),
          for (final item in items)
            if (titles == null) (item.title, item),
        ];
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length + (widget.header == null ? 0 : 1),
          itemBuilder: (context, index) {
            if (widget.header != null && index == 0) return widget.header!;
            final (title, item) = rows[index - (widget.header == null ? 0 : 1)];
            return Card(
              child: ListTile(
                title: Text(title),
                subtitle: item == null
                    ? const Text('या प्रकरणाचा कंटेंट लवकरच अपलोड होईल')
                    : item.isFreeDemo
                    ? const Text('FREE DEMO / मोफत डेमो')
                    : null,
                trailing: item != null ? const Icon(Icons.chevron_right) : null,
                onTap: item != null ? () => widget.onOpen(context, item) : null,
              ),
            );
          },
        );
      },
    ),
  );
}

class _GroupCNoteDetailScreen extends StatelessWidget {
  const _GroupCNoteDetailScreen({
    required this.note,
    this.uid,
    this.progress,
    this.canAccessPaidContent,
  });

  final GroupCCrashCourseNote note;
  final String? uid;
  final StudentProgressRepository? progress;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) => CourseTranslatedContent(
    id: 'course-note:${note.subjectId}:${note.id}',
    hideWhileLoading: true,
    original: {'title': note.title, 'markdown': note.markdown},
    english: {'title': note.titleEn, 'markdown': note.markdownEn},
    builder: (context, translated, translating) => Scaffold(
      appBar: AppBar(
        title: Text(translated['title']!),
        actions: [
          if (note.markdown.isNotEmpty)
            NotesPrintButton(
              title: translated['title']!,
              markdown: translated['markdown']!,
              uid: uid,
              enabled: !translating && translated['markdown']!.isNotEmpty,
              canAccessPaidContent: canAccessPaidContent,
            ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: CourseLanguageToggle(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const TranslatingIndicator(),
          if (translating &&
              translated['markdown']!.isEmpty &&
              note.markdown.isNotEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: TranslationShimmer(lines: 8),
              ),
            )
          else if (translated['markdown']!.isNotEmpty)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Card(
                  color: Theme.of(context).colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: _NoteMarkdown(data: translated['markdown']!),
                  ),
                ),
              ),
            ),
          if (note.pdfUrl.isNotEmpty) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => openExternalLink(context, note.pdfUrl),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Open PDF'),
            ),
          ],
          if (note.practiceQuestions.isNotEmpty) ...[
            const Divider(height: 32),
            _ChapterQuickPractice(note: note, uid: uid, progress: progress),
          ],
        ],
      ),
    ),
  );
}

class _NoteMarkdown extends StatelessWidget {
  const _NoteMarkdown({required this.data, this.textStyle});

  final String data;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) => NotesMarkdown(
    data: data,
    textStyle: textStyle,
    imageBuilder: (uri, title, alt) => _NoteImage(
      uri: uri,
      label: alt?.trim().isNotEmpty == true ? alt! : 'चित्र',
    ),
  );
}

class _NoteImage extends StatelessWidget {
  const _NoteImage({required this.uri, required this.label});

  final Uri uri;
  final String label;

  Widget _image() {
    if ((uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) {
      return const _NoteImageError();
    }
    return Image.network(
      uri.toString(),
      fit: BoxFit.contain,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      semanticLabel: label,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            ),
      errorBuilder: (context, error, stackTrace) => const _NoteImageError(),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label, मोठे करून पाहा',
    child: InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog.fullscreen(
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'बंद करा',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ),
                Expanded(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 6,
                    child: Center(child: _image()),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 420),
          child: _image(),
        ),
      ),
    ),
  );
}

class _NoteImageError extends StatelessWidget {
  const _NoteImageError();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 120,
    child: Center(child: Text('चित्र लोड करता आले नाही.')),
  );
}

/// "Chapter Quick Practice": answers and explanations stay hidden until the
/// student submits.
class _ChapterQuickPractice extends StatefulWidget {
  const _ChapterQuickPractice({required this.note, this.uid, this.progress});

  final GroupCCrashCourseNote note;
  final String? uid;
  final StudentProgressRepository? progress;

  @override
  State<_ChapterQuickPractice> createState() => _ChapterQuickPracticeState();
}

class _ChapterQuickPracticeState extends State<_ChapterQuickPractice> {
  final Map<int, int> _selected = {};
  bool _submitted = false;
  bool _saving = false;

  Future<void> _submit() async {
    if (_submitted) {
      setState(() {
        _selected.clear();
        _submitted = false;
      });
      return;
    }
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Answer at least one question first.')),
      );
      return;
    }
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to save your practice score.')),
      );
      return;
    }
    final questions = widget.note.practiceQuestions;
    final subject = groupCCrashCourseSubjects
        .where((item) => item.id == widget.note.subjectId)
        .firstOrNull;
    final results = [
      for (var i = 0; i < questions.length; i++)
        QuestionResult(
          question: questions[i].question,
          options: questions[i].options,
          correctIndex: questions[i].correctIndex,
          selectedIndex: _selected[i],
          explanation: questions[i].explanation,
          questionEn: questions[i].questionEn,
          optionsEn: questions[i].optionsEn,
          explanationEn: questions[i].explanationEn,
          subjectId: widget.note.subjectId,
          subjectTitle: subject?.title ?? '',
          chapterId: widget.note.id,
        ),
    ];
    final correct = results.where((q) => q.isCorrect).length;
    setState(() => _saving = true);
    try {
      await (widget.progress ?? studentProgressRepository).saveTestAttempt(
        uid,
        TestResult(
          testTitle: widget.note.title,
          dateTime: DateTime.now(),
          totalQuestions: questions.length,
          attempted: _selected.length,
          correct: correct,
          wrong: _selected.length - correct,
          score: correct.toDouble(),
          maxScore: questions.length.toDouble(),
          percentage: correct / questions.length * 100,
          timeTakenSeconds: 0,
          questionResults: results,
        ),
        kind: 'mcq',
        subjectId: widget.note.subjectId,
        chapterId: widget.note.id,
      );
      if (mounted) setState(() => _submitted = true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save practice score: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = widget.note.practiceQuestions;
    final score = [
      for (var i = 0; i < questions.length; i++)
        if (_selected[i] == questions[i].correctIndex) i,
    ].length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Chapter Quick Practice (${questions.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (_submitted)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Score: $score / ${questions.length}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        for (var i = 0; i < questions.length; i++)
          CourseTranslatedContent(
            id: 'course-note:${widget.note.subjectId}:${widget.note.id}:mcq:$i',
            hideWhileLoading: true,
            original: courseQuestionFields(
              questions[i].question,
              questions[i].options,
              questions[i].explanation,
            ),
            english: courseQuestionEnglish(
              questions[i].questionEn,
              questions[i].optionsEn,
              questions[i].explanationEn,
              questions[i].options.length,
            ),
            builder: (context, translated, translating) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                translating && translated['question']!.isEmpty
                    ? const TranslationShimmer(lines: 2)
                    : _NoteMarkdown(
                        data: '${i + 1}. ${translated['question']}',
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                const TranslatingIndicator(),
                RadioGroup<int>(
                  groupValue: _selected[i],
                  onChanged: (v) {
                    if (!_submitted && v != null) {
                      setState(() => _selected[i] = v);
                    }
                  },
                  child: Column(
                    children: [
                      for (final o in shuffledMcqOptionIndices(
                        questions[i].options,
                        seed: 'student-view-v1:${questions[i].question}',
                      ))
                        RadioListTile<int>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: o,
                          enabled: !_submitted,
                          title: translating && translated['option$o']!.isEmpty
                              ? const TranslationShimmer(lines: 1)
                              : _NoteMarkdown(
                                  data: translated['option$o']!,
                                  textStyle: TextStyle(
                                    color: !_submitted
                                        ? null
                                        : o == questions[i].correctIndex
                                        ? Colors.green.shade800
                                        : (_selected[i] == o
                                              ? Colors.red.shade700
                                              : null),
                                  ),
                                ),
                        ),
                    ],
                  ),
                ),
                if (_submitted && translated['explanation']!.isNotEmpty)
                  _NoteMarkdown(
                    data: 'स्पष्टीकरण: ${translated['explanation']}',
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_submitted ? 'Try again' : 'Submit & show answers'),
        ),
      ],
    );
  }
}

class _GroupCMcqTestsTab extends StatelessWidget {
  const _GroupCMcqTestsTab({
    required this.subjectId,
    required this.repository,
    required this.onOpen,
    required this.hasPaidAccess,
  });

  final String subjectId;
  final CrashCourseRepository repository;
  final ValueChanged<GroupCMcqTest> onOpen;
  final bool hasPaidAccess;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<GroupCMcqTest>>(
    stream: repository.watchPublishedMcqTests(subjectId),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(
          message: 'Could not load MCQ tests.\n${snapshot.error}',
        );
      }
      if (!snapshot.hasData) return const LoadingState();
      final tests = snapshot.data!;
      if (tests.isEmpty) {
        return const EmptyState(
          message: 'या विषयाच्या सराव चाचण्या लवकरच अपलोड होतील.',
          icon: Icons.quiz_outlined,
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final item in tests)
            Card(
              child: ListTile(
                leading: Icon(
                  !item.isFreePreview && !item.test.isFreeDemo && !hasPaidAccess
                      ? Icons.lock_outline_rounded
                      : Icons.quiz_outlined,
                ),
                title: Text(item.test.title),
                subtitle: Text(
                  '${item.test.questionCount} questions · answers shown after '
                  'submit',
                ),
                trailing: item.isFreePreview || item.test.isFreeDemo
                    ? const _FreeDemoBadge()
                    : const Icon(Icons.chevron_right),
                onTap: () => onOpen(item),
              ),
            ),
        ],
      );
    },
  );
}

class _FreeDemoBadge extends StatelessWidget {
  const _FreeDemoBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.green.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: const Text(
      'FREE DEMO',
      style: TextStyle(
        color: Colors.green,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
