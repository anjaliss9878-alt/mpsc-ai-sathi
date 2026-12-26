import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/mcq_practice_screen.dart';
import 'package:mpsc_combine_ai/screens/mistake_book_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/screens/planner/daily_planner_tab.dart';
import 'package:mpsc_combine_ai/screens/subject_notes_screen.dart';
import 'package:mpsc_combine_ai/screens/weakness/ai_weakness_tracker_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
import 'package:mpsc_combine_ai/widgets/mission_enroll/mission_enroll.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';

class GroupCRevisionCourseHeroCard extends StatelessWidget {
  const GroupCRevisionCourseHeroCard({super.key, this.uid, this.firestore});

  final String? uid;
  final FirebaseFirestore? firestore;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    elevation: 3,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.8)),
    ),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyLight],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.stars_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'FEATURED COURSE',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.gold,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              kGroupCRevisionCourseTitle,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 5),
            if (kIsWeb)
              const MissionWebOffer(onDark: true)
            else
              const CourseText(
                '30 दिवसांचा MPSC Group C क्रॅश कोर्स · आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा',
                english:
                    '30-Day MPSC Group C Crash Course · Join today and start from Day 1',
                style: TextStyle(color: Color(0xDBFFFFFF)),
              ),
            const SizedBox(height: 14),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              key: ValueKey(uid),
              stream: uid == null || uid!.isEmpty
                  ? null
                  : (firestore ?? FirebaseFirestore.instance)
                        .collection('users')
                        .doc(uid)
                        .snapshots(),
              builder: (context, snapshot) => FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const GroupCRevisionCourseScreen(),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.navyDark,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(
                  snapshot.hasError
                      ? 'Could not load course access'
                      : snapshot.data?.data()?['hasGroupCCourse'] == true
                      ? 'Continue Learning'
                      : 'Unlock for ₹99',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GroupCRevisionCourseScreen(),
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.gold,
                side: const BorderSide(color: AppColors.gold),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle(
                    style: TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w800,
                    ),
                    child: CourseText(
                      'अभ्यासक्रम / मोफत प्रीव्ह्यू पहा',
                      english: 'View syllabus / Free preview',
                    ),
                  ),
                  CourseText(
                    '३०-दिवसांचा स्मार्ट रिव्हिजन',
                    english: '30-Day Smart Revision',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class GroupCRevisionCourseScreen extends StatefulWidget {
  const GroupCRevisionCourseScreen({super.key, this.repository, this.uid});

  final GroupCRevisionCourseRepository? repository;
  final String? uid;

  @override
  State<GroupCRevisionCourseScreen> createState() =>
      _GroupCRevisionCourseScreenState();
}

class _GroupCRevisionCourseScreenState
    extends State<GroupCRevisionCourseScreen> {
  late final GroupCRevisionCourseRepository _repository;
  late final CrashCourseRepository _crashCourseRepository;
  late final NotesRepository _notesRepository;
  late final McqRepository _mcqRepository;
  late final TestRepository _testRepository;
  late final Stream<GroupCRevisionEnrollment?>? _enrollment;
  final ScrollController _planScrollController = ScrollController();

  String? get _uid {
    final suppliedUid = widget.uid;
    if (suppliedUid != null) {
      return suppliedUid.isEmpty ? null : suppliedUid;
    }
    return authService.currentUser?.uid;
  }

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? GroupCRevisionCourseRepository();
    _crashCourseRepository = CrashCourseRepository(
      firestore: _repository.firestore,
    );
    _notesRepository = NotesRepository(firestore: _repository.firestore);
    _mcqRepository = McqRepository(
      firestore: _repository.firestore,
      includeGroupCCourseContent: true,
    );
    _testRepository = TestRepository(firestore: _repository.firestore);
    final uid = _uid;
    _enrollment = uid == null ? null : _repository.watchEnrollment(uid);
  }

  @override
  void dispose() {
    _planScrollController.dispose();
    super.dispose();
  }

  void _showPaymentSetupNotice() {
    showEnrollmentOpensNotice(
      context,
      marathiMessage:
          'हा भाग अनलॉक करण्यासाठी वरील "आत्ताच जॉईन करा" बटणावर टॅप करा.',
      englishMessage: 'Tap "Enroll Now" above to unlock all 30 days.',
    );
    if (_planScrollController.hasClients) {
      _planScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openDay(GroupCRevisionDay day) async {
    late final Widget screen;
    switch (day.activity) {
      case GroupCRevisionActivity.study:
        return;
      case GroupCRevisionActivity.weaknessRepair:
        screen = _GroupCWeaknessRepairScreen(title: day.title, uid: _uid);
      case GroupCRevisionActivity.finalRevision:
        screen = _GroupCFinalRevisionScreen(
          repository: _crashCourseRepository,
          uid: _uid,
        );
      case GroupCRevisionActivity.fullLengthMock:
        screen = MockTestsScreen(
          title: '${day.title} · 100 Q / 60 min',
          examId: kGroupCPrelimsExamId,
          courseSlotId: 'mpsc_group_c_full_length_mock_${day.testNumber}',
          courseTestType: 'full_length',
          repository: TestRepository(firestore: _repository.firestore),
          attempts: TestAttemptProgressRepository(
            firestore: _repository.firestore,
            uid: _uid,
          ),
        );
    }
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Widget _lockedDayCard(
    GroupCRevisionDay day,
    VoidCallback onTap, {
    String? title,
  }) => Card(
    child: ListTile(
      leading: CircleAvatar(
        child: Icon(Icons.lock_outline_rounded, color: AppColors.gold),
      ),
      title: CourseDynamicText(title ?? _dayTitle(day)),
      subtitle: const CourseText(
        'लॉक · आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा',
        english: 'Locked · Join today and start from Day 1',
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(kGroupCRevisionCourseTitle),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(112),
            child: Column(
              children: [
                CourseLanguageToggle(),
                HeaderTabBar(
                  labels: [
                    CourseText('३०-दिवस प्लॅन (30-Day Plan)'),
                    CourseText('विषयनिहाय (Subject-Wise)'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [_buildPlanTab(uid), _buildSubjectWiseTab(uid)],
        ),
      ),
    );
  }

  Widget _buildPlanTab(String? uid) => _enrollment == null
      ? _buildPlanDays(uid, null)
      : StreamBuilder<GroupCRevisionEnrollment?>(
          stream: _enrollment,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Could not load course enrollment.\n${snapshot.error}',
                  ),
                ),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return _buildPlanDays(uid, snapshot.data);
          },
        );

  Widget _buildPlanDays(String? uid, GroupCRevisionEnrollment? enrollment) {
    final currentDay = enrollment?.dayNumber() ?? 0;
    return ListView(
      controller: _planScrollController,
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kGroupCRevisionCourseTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (kIsWeb) ...[
                  const CourseText(
                    '३० दिवस · ७ विषय · १४ विषय चाचण्या · ३ वीकनेस रिपेअर दिवस · '
                    '३ फुल-लेन्थ CBT मॉक',
                    english:
                        '30 days · 7 subjects · 14 subject tests · 3 weakness repair days · '
                        '3 full-length CBT mocks',
                  ),
                  const SizedBox(height: 12),
                  if (enrollment == null) const MissionWebOffer(),
                ] else ...[
                  const CourseText(
                    '३० दिवस · ७ विषय · १४ विषय चाचण्या · ३ वीकनेस रिपेअर दिवस · '
                    '३ फुल-लेन्थ CBT मॉक · आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा',
                    english:
                        '30 days · 7 subjects · 14 subject tests · 3 weakness repair days · '
                        '3 full-length CBT mocks · Join today and start from Day 1',
                  ),
                  const SizedBox(height: 12),
                  if (enrollment == null)
                    if (defaultTargetPlatform == TargetPlatform.android)
                      const PlayCourseOffer()
                    else
                      const EnrollmentOpensButton(),
                ],
                if (enrollment == null)
                  const SizedBox.shrink()
                else if (currentDay > kGroupCRevisionCourseLength)
                  const Text('Course complete · You can revisit any day below.')
                else
                  Text(
                    'Day ${currentDay.clamp(1, kGroupCRevisionCourseLength)} '
                    'of $kGroupCRevisionCourseLength · Starts '
                    '${enrollment.startedAt.toIso8601String().substring(0, 10)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final day in groupCRevisionCourseDays)
          if (enrollment == null && day.day > 2)
            _lockedDayCard(day, _showPaymentSetupNotice)
          else if (day.activity == GroupCRevisionActivity.study)
            _GroupCRevisionStudyDayContent(
              day: day,
              previewOnly: enrollment == null,
              courseRepository: _crashCourseRepository,
              notesRepository: _notesRepository,
              mcqRepository: _mcqRepository,
              testRepository: _testRepository,
              enrollmentRepository: _repository,
              fallback: _GroupCRevisionStudyDayCard(
                day: day,
                previewOnly: enrollment == null,
                courseRepository: _crashCourseRepository,
                enrollmentRepository: _repository,
                uid: uid,
                canAccessPaidContent: GroupCContentAccess(
                  enrollmentRepository: _repository,
                ).canAccessPaidContent,
              ),
              uid: uid,
              canAccessPaidContent: GroupCContentAccess(
                enrollmentRepository: _repository,
              ).canAccessPaidContent,
            )
          else
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${day.day}')),
                title: CourseDynamicText(_dayTitle(day)),
                subtitle: Text(_daySubtitle(day)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openDay(day),
              ),
            ),
        if (enrollment != null)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.timer_rounded)),
              title: const Text('Full-Length Test Series'),
              subtitle: const Text(
                '100 questions · 60 minutes · attempt status and '
                'subject-wise breakdown',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MockTestsScreen(
                    title: 'Group C Full-Length Test Series',
                    examId: kGroupCPrelimsExamId,
                    courseTestType: 'full_length',
                    repository: _testRepository,
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DailyPlannerTab()),
          ),
          icon: const Icon(Icons.calendar_month_rounded),
          label: const Text('Open Daily Planner'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AiWeaknessTrackerScreen(),
            ),
          ),
          icon: const Icon(Icons.track_changes_rounded),
          label: const Text('Open Weakness Tracker'),
        ),
      ],
    );
  }

  Widget _buildSubjectWiseTab(String? uid) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MockTestsScreen(
                  title: 'Subject & Mock Tests',
                  examId: kGroupCPrelimsExamId,
                  repository: _testRepository,
                  crashCourseRepository: _crashCourseRepository,
                  includeAllCrashCourseSubjects: true,
                  attempts: TestAttemptProgressRepository(
                    firestore: _repository.firestore,
                    uid: uid,
                  ),
                  uid: uid,
                  canAccessPaidContent: GroupCContentAccess(
                    enrollmentRepository: _repository,
                  ).canAccessPaidContent,
                ),
              ),
            ),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Subject / Mock Tests'),
          ),
        ),
      ),
      Expanded(
        child: SubjectNotesScreen(
          key: const ValueKey('mission-subject-wise-browser'),
          examId: kGroupCPrelimsExamId,
          stageId: kExamStagePrelims,
          paperId: kGroupCPrelimsPaper,
          embedded: true,
          repository: _notesRepository,
          uid: uid,
          canAccessPaidContent: GroupCContentAccess(
            enrollmentRepository: _repository,
          ).canAccessPaidContent,
        ),
      ),
    ],
  );
}

String _dayTitle(GroupCRevisionDay day) {
  if (day.activity == GroupCRevisionActivity.fullLengthMock) {
    return 'Day ${day.day} · ${day.title}';
  }
  return 'Day ${day.day} · ${day.title}';
}

String _daySubtitle(GroupCRevisionDay day) {
  switch (day.activity) {
    case GroupCRevisionActivity.study:
      return [
        if (day.testNumber != null)
          'Topic MCQs + Subject Test ${day.testNumber} of 2',
        if (day.testNumber == null) 'Chapter notes + Topic MCQs',
      ].join(' · ');
    case GroupCRevisionActivity.weaknessRepair:
      return 'Auto Mistake Book + AI Weakness Tracker · No new chapters';
    case GroupCRevisionActivity.fullLengthMock:
      return '100 questions · 60 minutes · Error Analysis';
    case GroupCRevisionActivity.finalRevision:
      return 'No new study · Red-Zone Mistake Book + high-yield notes';
  }
}

class _GroupCRevisionStudyDayContent extends StatelessWidget {
  const _GroupCRevisionStudyDayContent({
    required this.day,
    required this.previewOnly,
    required this.courseRepository,
    required this.notesRepository,
    required this.mcqRepository,
    required this.testRepository,
    required this.enrollmentRepository,
    required this.fallback,
    required this.uid,
    required this.canAccessPaidContent,
  });

  final GroupCRevisionDay day;
  final bool previewOnly;
  final CrashCourseRepository courseRepository;
  final NotesRepository notesRepository;
  final McqRepository mcqRepository;
  final TestRepository testRepository;
  final GroupCRevisionCourseRepository enrollmentRepository;
  final Widget fallback;
  final String? uid;
  final Future<bool> Function(String uid) canAccessPaidContent;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ChapterItem>>(
    stream: notesRepository.watchPublishedChapters(
      groupCRevisionSubjectIdForDay(day),
    ),
    builder: (context, snapshot) {
      final chapters = snapshot.data ?? const <ChapterItem>[];
      if (snapshot.hasError || chapters.isEmpty) return fallback;
      return _LegacyGroupCRevisionStudyDayCard(
        day: day,
        previewOnly: previewOnly,
        chapters: chapters,
        courseRepository: courseRepository,
        notesRepository: notesRepository,
        mcqRepository: mcqRepository,
        testRepository: testRepository,
        enrollmentRepository: enrollmentRepository,
        uid: uid,
        canAccessPaidContent: canAccessPaidContent,
      );
    },
  );
}

class _LegacyGroupCRevisionStudyDayCard extends StatelessWidget {
  const _LegacyGroupCRevisionStudyDayCard({
    required this.day,
    required this.previewOnly,
    required this.chapters,
    required this.courseRepository,
    required this.notesRepository,
    required this.mcqRepository,
    required this.testRepository,
    required this.enrollmentRepository,
    required this.uid,
    required this.canAccessPaidContent,
  });

  final GroupCRevisionDay day;
  final bool previewOnly;
  final List<ChapterItem> chapters;
  final CrashCourseRepository courseRepository;
  final NotesRepository notesRepository;
  final McqRepository mcqRepository;
  final TestRepository testRepository;
  final GroupCRevisionCourseRepository enrollmentRepository;
  final String? uid;
  final Future<bool> Function(String uid) canAccessPaidContent;

  Future<void> _toggleItem(
    BuildContext context,
    String itemId,
    bool complete,
  ) async {
    final userId = uid;
    if (userId == null || userId.isEmpty) return;
    try {
      await enrollmentRepository.setDayChecklistItem(
        uid: userId,
        day: day.day,
        itemId: itemId,
        complete: complete,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save day progress: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => GroupCChapterNoteTitles(
    repository: courseRepository,
    subjectId: day.subject!.courseSubjectId,
    builder: _buildWithNotes,
  );

  Widget _buildWithNotes(
    BuildContext context,
    List<GroupCCrashCourseNote> courseNotes,
  ) {
    final assigned = groupCRevisionLegacyChaptersForDay(
      day: day,
      orderedChapters: chapters,
      previewOnly: previewOnly,
    );
    final subjectTests = day.testNumber == null
        ? Stream.value(const <TestItem>[])
        : testRepository.watchPublished(
            examId: kGroupCPrelimsExamId,
            subjectId: groupCRevisionSubjectIdForDay(day),
          );
    return StreamBuilder<List<TestItem>>(
      stream: subjectTests,
      builder: (context, testSnapshot) {
        final assignedTests = groupCRevisionSubjectTestsForDay(
          day: day,
          orderedTests: testSnapshot.data ?? const <TestItem>[],
        );
        return StreamBuilder<Set<String>>(
          stream: enrollmentRepository.watchDayChecklist(uid ?? '', day.day),
          builder: (context, progressSnapshot) {
            final completed = progressSnapshot.data ?? const <String>{};
            final total = assigned.length + (day.testNumber == null ? 0 : 1);
            final doneCount =
                assigned
                    .where(
                      (chapter) => completed.contains('chapter:${chapter.id}'),
                    )
                    .length +
                (day.testNumber != null &&
                        completed.contains('subject-test:${day.testNumber}')
                    ? 1
                    : 0);
            final progress = total == 0 ? 0.0 : doneCount / total;
            return Card(
              child: ExpansionTile(
                leading: CircleAvatar(child: Text('${day.day}')),
                title: CourseDynamicText(_dayTitle(day)),
                subtitle: Text(
                  '$doneCount / $total complete · ${(progress * 100).round()}% · '
                  '${assigned.length} chapters'
                  '${day.testNumber == null ? '' : ' · Subject Test ${day.testNumber}'}',
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LinearProgressIndicator(value: progress),
                  ),
                  if (assigned.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No uploaded chapters are assigned to this day yet.',
                      ),
                    ),
                  for (var index = 0; index < assigned.length; index++)
                    StreamBuilder<NoteItem?>(
                      stream: notesRepository.watchPublishedNoteForChapter(
                        assigned[index].id,
                        chapterTitle: assigned[index].title,
                        subjectId: assigned[index].subjectId,
                      ),
                      builder: (context, noteSnapshot) => _legacyChapterTile(
                        context,
                        assigned[index],
                        noteSnapshot.data,
                        index + 1,
                        completed.contains('chapter:${assigned[index].id}'),
                        courseNotes: courseNotes,
                        noteError: noteSnapshot.hasError
                            ? '${noteSnapshot.error}'
                            : null,
                      ),
                    ),
                  if (day.testNumber case final testNumber?)
                    CheckboxListTile(
                      value: completed.contains('subject-test:$testNumber'),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        '${groupCRevisionTestSubjectTitle(day)} · Subject Test '
                        '$testNumber of 2',
                      ),
                      subtitle: const Text(
                        'Open existing subject and mock tests',
                      ),
                      secondary: IconButton(
                        tooltip: 'Open Subject Test $testNumber',
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MockTestsScreen(
                              title:
                                  '${groupCRevisionTestSubjectTitle(day)} · '
                                  'Subject Test $testNumber',
                              examId: kGroupCPrelimsExamId,
                              subjectId: groupCRevisionSubjectIdForDay(day),
                              testIds: [
                                for (final test in assignedTests) test.id,
                              ],
                              repository: testRepository,
                              crashCourseRepository: courseRepository,
                              crashCourseSubjectId:
                                  day.subject?.courseSubjectId,
                              attempts: TestAttemptProgressRepository(
                                firestore: enrollmentRepository.firestore,
                                uid: uid,
                              ),
                              uid: uid,
                              canAccessPaidContent: canAccessPaidContent,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new),
                      ),
                      onChanged: uid == null
                          ? null
                          : (value) => _toggleItem(
                              context,
                              'subject-test:$testNumber',
                              value ?? false,
                            ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _legacyChapterTile(
    BuildContext context,
    ChapterItem chapter,
    NoteItem? note,
    int topicNumber,
    bool completed, {
    required List<GroupCCrashCourseNote> courseNotes,
    String? noteError,
  }) {
    final subjectId = chapter.subjectId;
    final canOpenNotes =
        note != null ||
        chapter.pdfUrl.isNotEmpty ||
        chapter.revisionNotes.isNotEmpty ||
        chapter.aiSummary.isNotEmpty;
    return CheckboxListTile(
      value: completed,
      controlAffinity: ListTileControlAffinity.leading,
      title: CourseText(
        chapter.title,
        english: groupCChapterEnglishTitle(
          chapterId: chapter.id,
          chapterTitle: chapter.title,
          chapterTitleEn: chapter.titleEn,
          notes: courseNotes,
          noteTitle: note?.title ?? '',
          noteTitleEn: note?.titleEn ?? '',
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: canOpenNotes
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              note?.source ==
                                  'crashCourses/$groupCCrashCourseId'
                              ? GroupCCrashCourseNoteScreen(
                                  subjectId: day.subject!.courseSubjectId,
                                  noteId: note!.id,
                                  repository: courseRepository,
                                  uid: uid,
                                  canAccessPaidContent: canAccessPaidContent,
                                )
                              : NotesDetailScreen(
                                  subjectTitle: day.subject!.title,
                                  chapter: chapter,
                                  topicNumber: topicNumber,
                                  repository: notesRepository,
                                  mcqRepository: mcqRepository,
                                ),
                        ),
                      )
                    : null,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Printable Notes'),
              ),
              StreamBuilder<List<McqItem>>(
                stream: mcqRepository.watchPublished(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text('Could not load topic MCQs: ${snapshot.error}');
                  }
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final chapterIds = [
                    chapter.id,
                    if (note?.chapterId.isNotEmpty == true) note!.chapterId,
                  ];
                  final matchingId = chapterIds.where((id) => snapshot.data!.any(
                    (q) => q.examId == kGroupCPrelimsExamId &&
                        (q.chapterId == id || q.topicId == id) &&
                        (!previewOnly || q.isFreePreview),
                  )).firstOrNull;
                  if (matchingId == null && (note?.mcqs.isEmpty ?? true)) {
                    return const SizedBox.shrink();
                  }
                  return OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => matchingId != null
                            ? McqPracticeScreen(
                                subjectId: subjectId,
                                chapterId: matchingId,
                                examId: kGroupCPrelimsExamId,
                                repository: mcqRepository,
                                uid: uid,
                                canAccessPaidContent: canAccessPaidContent,
                              )
                            : note!.source == 'crashCourses/$groupCCrashCourseId'
                                ? GroupCCrashCourseNoteScreen(
                                    subjectId: day.subject!.courseSubjectId,
                                    noteId: note.id,
                                    repository: courseRepository,
                                    uid: uid,
                                    canAccessPaidContent: canAccessPaidContent,
                                  )
                                : NotesDetailScreen(
                                    subjectTitle: day.subject!.title,
                                    chapter: chapter,
                                    topicNumber: topicNumber,
                                    repository: notesRepository,
                                    mcqRepository: mcqRepository,
                                  ),
                      ),
                    ),
                    icon: const Icon(Icons.quiz_outlined),
                    label: const Text('Topic MCQ / PYQ'),
                  );
                },
              ),
              StreamBuilder<List<TestItem>>(
                stream: testRepository.watchPublished(
                  examId: kGroupCPrelimsExamId,
                  subjectId: subjectId,
                  chapterId: chapter.id,
                ),
                builder: (context, topicTestsSnapshot) {
                  if (topicTestsSnapshot.hasError) {
                    return Text(
                      'Could not load topic tests: '
                      '${topicTestsSnapshot.error}',
                    );
                  }
                  if (topicTestsSnapshot.data?.isNotEmpty != true) {
                    return const SizedBox.shrink();
                  }
                  return OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MockTestsScreen(
                          title: '${chapter.title} · Topic Tests',
                          examId: kGroupCPrelimsExamId,
                          subjectId: subjectId,
                          chapterId: chapter.id,
                          repository: testRepository,
                          attempts: TestAttemptProgressRepository(
                            firestore: enrollmentRepository.firestore,
                            uid: uid,
                          ),
                          uid: uid,
                          canAccessPaidContent: canAccessPaidContent,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Topic Tests'),
                  );
                },
              ),
            ],
          ),
          if (!canOpenNotes)
            const Text(
              'Printable notes have not been uploaded for this chapter.',
            ),
          if (noteError != null)
            Text('Could not load chapter notes: $noteError'),
        ],
      ),
      onChanged: uid == null
          ? null
          : (value) =>
                _toggleItem(context, 'chapter:${chapter.id}', value ?? false),
    );
  }
}

class _GroupCRevisionStudyDayCard extends StatelessWidget {
  const _GroupCRevisionStudyDayCard({
    required this.day,
    required this.previewOnly,
    required this.courseRepository,
    required this.enrollmentRepository,
    required this.uid,
    required this.canAccessPaidContent,
  });

  final GroupCRevisionDay day;
  final bool previewOnly;
  final CrashCourseRepository courseRepository;
  final GroupCRevisionCourseRepository enrollmentRepository;
  final String? uid;
  final Future<bool> Function(String uid) canAccessPaidContent;

  Future<void> _toggleItem(
    BuildContext context,
    String itemId,
    bool complete,
  ) async {
    final userId = uid;
    if (userId == null || userId.isEmpty) return;
    try {
      await enrollmentRepository.setDayChecklistItem(
        uid: userId,
        day: day.day,
        itemId: itemId,
        complete: complete,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save day progress: $error')),
      );
    }
  }

  GroupCCrashCourseNote? _noteForChapter(
    List<GroupCCrashCourseNote> notes,
    CrashCourseItem chapter,
  ) => notes.where((note) {
    final title = chapter.title.trim().toLowerCase();
    return note.isStudentVisible &&
        (note.id == chapter.id ||
            note.chapterId == chapter.id ||
            note.chapterTitle.trim().toLowerCase() == title ||
            note.title.trim().toLowerCase() == title);
  }).firstOrNull;

  String _curriculumSubjectId() => groupCRevisionSubjectIdForDay(day);

  @override
  Widget build(BuildContext context) {
    final subject = day.subject!;
    return StreamBuilder<List<CrashCourseItem>>(
      stream: courseRepository.chapters(subject.courseSubjectId),
      builder: (context, chapterSnapshot) {
        if (chapterSnapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: CourseDynamicText('Day ${day.day} · ${day.title}'),
              subtitle: Text(
                'Could not load chapters: ${chapterSnapshot.error}',
              ),
            ),
          );
        }
        if (!chapterSnapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final chapters = groupCRevisionChaptersForDay(
          day: day,
          orderedChapters: chapterSnapshot.data!,
          previewOnly: previewOnly,
        );
        return StreamBuilder<List<GroupCCrashCourseNote>>(
          stream: courseRepository.notes(subject.courseSubjectId),
          builder: (context, noteSnapshot) {
            if (noteSnapshot.hasError) {
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: CourseDynamicText('Day ${day.day} · ${day.title}'),
                  subtitle: Text('Could not load notes: ${noteSnapshot.error}'),
                ),
              );
            }
            if (!noteSnapshot.hasData) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            final notes = noteSnapshot.data!;
            return StreamBuilder<Set<String>>(
              stream: enrollmentRepository.watchDayChecklist(
                uid ?? '',
                day.day,
              ),
              builder: (context, progressSnapshot) {
                final completed = progressSnapshot.data ?? const <String>{};
                final total =
                    chapters.length + (day.testNumber == null ? 0 : 1);
                final doneCount =
                    chapters
                        .where(
                          (chapter) =>
                              completed.contains('chapter:${chapter.id}'),
                        )
                        .length +
                    (day.testNumber != null &&
                            completed.contains('subject-test:${day.testNumber}')
                        ? 1
                        : 0);
                final progress = total == 0 ? 0.0 : doneCount / total;
                return Card(
                  child: ExpansionTile(
                    leading: CircleAvatar(child: Text('${day.day}')),
                    title: CourseDynamicText(_dayTitle(day)),
                    subtitle: Text(
                      '$doneCount / $total complete · ${(progress * 100).round()}% · '
                      '${chapters.length} chapters'
                      '${day.testNumber == null ? '' : ' · Subject Test ${day.testNumber}'}',
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: LinearProgressIndicator(value: progress),
                      ),
                      if (chapters.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No uploaded chapters are assigned to this day yet.',
                          ),
                        ),
                      for (final chapter in chapters)
                        _chapterChecklistTile(
                          context: context,
                          chapter: chapter,
                          note: _noteForChapter(notes, chapter),
                          completed: completed.contains(
                            'chapter:${chapter.id}',
                          ),
                        ),
                      if (day.testNumber case final testNumber?)
                        _subjectTestChecklistTile(
                          context: context,
                          subject: subject,
                          testNumber: testNumber,
                          completed: completed.contains(
                            'subject-test:$testNumber',
                          ),
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _chapterChecklistTile({
    required BuildContext context,
    required CrashCourseItem chapter,
    required GroupCCrashCourseNote? note,
    required bool completed,
  }) => CheckboxListTile(
    value: completed,
    controlAffinity: ListTileControlAffinity.leading,
    title: CourseText(
      chapter.title,
      english: groupCChapterEnglishTitle(
        chapterId: chapter.id,
        chapterTitle: chapter.title,
        chapterTitleEn: chapter.nameEn,
        notes: note == null ? const [] : [note],
      ),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: note == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GroupCCrashCourseNoteScreen(
                          subjectId: day.subject!.courseSubjectId,
                          noteId: note.id,
                          repository: courseRepository,
                          uid: uid,
                          canAccessPaidContent: canAccessPaidContent,
                        ),
                      ),
                    ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Printable Notes'),
            ),
            if (note != null && note.practiceQuestions.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupCCrashCourseNoteScreen(
                    subjectId: day.subject!.courseSubjectId,
                    noteId: note.id,
                    repository: courseRepository,
                    uid: uid,
                    canAccessPaidContent: canAccessPaidContent,
                  ),
                ),
              ),
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('Topic MCQ / PYQ'),
            ),
          ],
        ),
        if (note == null)
          const Text(
            'Printable notes have not been uploaded for this chapter.',
          ),
      ],
    ),
    onChanged: uid == null
        ? null
        : (value) =>
              _toggleItem(context, 'chapter:${chapter.id}', value ?? false),
  );

  Widget _subjectTestChecklistTile({
    required BuildContext context,
    required GroupCRevisionSubject subject,
    required int testNumber,
    required bool completed,
  }) => CheckboxListTile(
    value: completed,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(
      '${groupCRevisionTestSubjectTitle(day)} · Subject Test $testNumber of 2',
    ),
    subtitle: const Text('Open published subject test and record completion'),
    secondary: IconButton(
      tooltip: 'Open Subject Test $testNumber',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MockTestsScreen(
            title:
                '${groupCRevisionTestSubjectTitle(day)} · Subject Test $testNumber of 2',
            examId: kGroupCPrelimsExamId,
            subjectId: _curriculumSubjectId(),
            courseSlotId: groupCRevisionCourseSlotId(subject, testNumber),
            repository: TestRepository(firestore: courseRepository.firestore),
            attempts: TestAttemptProgressRepository(
              firestore: courseRepository.firestore,
              uid: uid,
            ),
            crashCourseRepository: courseRepository,
            crashCourseSubjectId: subject.courseSubjectId,
            uid: uid,
            canAccessPaidContent: canAccessPaidContent,
          ),
        ),
      ),
      icon: const Icon(Icons.open_in_new),
    ),
    onChanged: uid == null
        ? null
        : (value) =>
              _toggleItem(context, 'subject-test:$testNumber', value ?? false),
  );
}

class _GroupCWeaknessRepairScreen extends StatelessWidget {
  const _GroupCWeaknessRepairScreen({required this.title, required this.uid});

  final String title;
  final String? uid;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'No new chapters today. Repair weak areas and review errors.',
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Auto Mistake Book'),
            subtitle: const Text('Review wrong and skipped questions'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MistakeBookScreen(uid: uid),
              ),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.track_changes_rounded),
            title: const Text('AI Weakness Tracker'),
            subtitle: const Text('Review subject-wise weak topics'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AiWeaknessTrackerScreen(),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _GroupCFinalRevisionScreen extends StatelessWidget {
  const _GroupCFinalRevisionScreen({
    required this.repository,
    required this.uid,
  });

  final CrashCourseRepository repository;
  final String? uid;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Final Revision Day · Day 30')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'No new study today. Review your Red-Zone Mistake Book and quick high-yield notes.',
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Red-Zone Mistake Book'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MistakeBookScreen(uid: uid),
              ),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Open all subject notes'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    GroupCCrashCourseScreen(repository: repository, uid: uid),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
