import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/planner/daily_planner_tab.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/screens/weakness/ai_weakness_tracker_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';

class GroupCRevisionCourseHeroCard extends StatelessWidget {
  const GroupCRevisionCourseHeroCard({super.key});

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
              'MPSC Combine Group C Prelims',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'PYQ & Revision Course · 40-day guided plan',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.86),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GroupCRevisionCourseScreen(),
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navyDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Start Course',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text('अभ्यास सुरू करा', style: TextStyle(fontSize: 12)),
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
  late final Stream<GroupCRevisionEnrollment?>? _enrollment;
  bool _starting = false;
  String? _error;

  String? get _uid => widget.uid ?? authService.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? GroupCRevisionCourseRepository();
    _crashCourseRepository = CrashCourseRepository(
      firestore: _repository.firestore,
    );
    final uid = _uid;
    _enrollment = uid == null ? null : _repository.watchEnrollment(uid);
  }

  Future<void> _startCourse() async {
    final uid = _uid;
    if (uid == null) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await _repository.startCourse(uid);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not start course: $error');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _openDay(GroupCRevisionDay day) async {
    final subject = day.subject;
    late final Widget screen;
    switch (day.activity) {
      case GroupCRevisionActivity.subjectRevision:
        screen = GroupCCrashCourseNotesScreen(
          subject: groupCCrashCourseSubjectForCurriculumId(
            subject!.curriculumSubject.id,
          ),
          repository: _crashCourseRepository,
          uid: _uid,
          canAccessPaidContent: GroupCContentAccess(
            enrollmentRepository: _repository,
          ).canAccessPaidContent,
        );
      case GroupCRevisionActivity.subjectTest:
        screen = MockTestsScreen(
          title: '${subject!.title} · Subject Test ${day.testNumber} of 2',
          examId: kGroupCPrelimsExamId,
          subjectId: subject.curriculumSubject.id,
          courseSlotId: groupCRevisionCourseSlotId(subject, day.testNumber!),
          repository: TestRepository(firestore: _repository.firestore),
          attempts: TestAttemptProgressRepository(
            firestore: _repository.firestore,
            uid: _uid,
          ),
          crashCourseRepository: _crashCourseRepository,
          crashCourseSubjectId: groupCCrashCourseSubjectForCurriculumId(
            subject.curriculumSubject.id,
          ).id,
          uid: _uid,
          canAccessPaidContent: GroupCContentAccess(
            enrollmentRepository: _repository,
          ).canAccessPaidContent,
        );
      case GroupCRevisionActivity.yearWisePyq:
        screen = const PyqScreen();
      case GroupCRevisionActivity.weaknessDrill:
        screen = const AiWeaknessTrackerScreen();
      case GroupCRevisionActivity.fullLengthMock:
        screen = const MockTestsScreen(
          title: 'Group C Full-Length Test Series',
          examId: kGroupCPrelimsExamId,
          subjectId: '',
          courseTestType: 'full_length',
        );
    }
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null || _enrollment == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('40-Day Group C Revision')),
        body: const Center(child: Text('Sign in to enroll in this course.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('40-Day Group C Revision')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.lock_open_rounded),
              title: const Text('Free Demo / मोफत डेमो चाचणी'),
              subtitle: const Text('FREE DEMO · Practice note and mini test'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupCFreeDemoScreen(
                    repository: _crashCourseRepository,
                    uid: uid,
                    canAccessPaidContent: GroupCContentAccess(
                      enrollmentRepository: _repository,
                    ).canAccessPaidContent,
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(child: StreamBuilder<GroupCRevisionEnrollment?>(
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
          final enrollment = snapshot.data;
          final currentDay = enrollment?.dayNumber() ?? 0;
          return ListView(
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
                      const Text(
                        '7 subjects · 14 subject-wise tests · 8 year-wise PYQ days · '
                        '3 weakness-drill days · 3 full-length mock days',
                      ),
                      const SizedBox(height: 12),
                      if (enrollment == null)
                        FilledButton.icon(
                          onPressed: _starting ? null : _startCourse,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(
                            _starting ? 'Starting…' : 'Start 40-day course',
                          ),
                        )
                      else if (currentDay > 40)
                        const Text(
                          'Course complete · You can revisit any day below.',
                        )
                      else
                        Text(
                          'Day ${currentDay.clamp(1, 40)} of 40 · '
                          'Started ${enrollment.startedAt.toIso8601String().substring(0, 10)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final day in groupCRevisionCourseDays)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${day.day}')),
                    title: Text(_dayTitle(day)),
                    subtitle: Text(_daySubtitle(day)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openDay(day),
                  ),
                ),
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
                      builder: (_) => const MockTestsScreen(
                        title: 'Group C Full-Length Test Series',
                        examId: kGroupCPrelimsExamId,
                        courseTestType: 'full_length',
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DailyPlannerTab(),
                  ),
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
        },
      )),
      ]),
    );
  }
}

String _dayTitle(GroupCRevisionDay day) {
  final subject = day.subject;
  if (day.activity == GroupCRevisionActivity.subjectTest) {
    return 'Day ${day.day} · ${subject!.title} Test ${day.testNumber} of 2';
  }
  if (day.activity == GroupCRevisionActivity.fullLengthMock) {
    return 'Day ${day.day} · Full-Length Mock ${day.testNumber} of 3';
  }
  return 'Day ${day.day} · ${day.title}';
}

String _daySubtitle(GroupCRevisionDay day) {
  return switch (day.activity) {
    GroupCRevisionActivity.subjectRevision => 'Subject revision',
    GroupCRevisionActivity.subjectTest =>
      'Open published ${day.subject!.title} tests',
    GroupCRevisionActivity.yearWisePyq => 'Practice available PYQs by year',
    GroupCRevisionActivity.weaknessDrill =>
      'Re-attempt topics ranked by your Weakness Tracker',
    GroupCRevisionActivity.fullLengthMock =>
      'Open published Group C full-length tests',
  };
}
