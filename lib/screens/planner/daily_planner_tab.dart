import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/data/student_onboarding.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/student_profile.dart';
import 'package:mpsc_combine_ai/widgets/target_exam_select_field.dart';
import 'package:mpsc_combine_ai/screens/mcq_practice_screen.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/screens/onboarding/diagnostic_flow_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_notes_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/daily_planner_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';

/// Today's personalized plan: prefs, generate, complete / skip / reschedule.
class DailyPlannerTab extends StatefulWidget {
  const DailyPlannerTab({super.key});

  @override
  State<DailyPlannerTab> createState() => _DailyPlannerTabState();
}

class _DailyPlannerTabState extends State<DailyPlannerTab> {
  String? _targetExam;
  DateTime? _examDate;
  double _hours = 4;
  int _durationDays = 90;
  List<String> _assignedSubjectIds = const [];
  bool _prefsReady = false;
  bool _generating = false;
  bool _autoTried = false;
  String? _actionError;
  StudentProfile? _profile;
  StreamSubscription<List<PersistedTestAttempt>>? _attemptsSub;

  String? get _uid => authService.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _watchAttempts();
  }

  @override
  void dispose() {
    _attemptsSub?.cancel();
    super.dispose();
  }

  // Regenerates today's plan as soon as a newer test attempt is saved.
  void _watchAttempts() {
    final uid = _uid;
    if (uid == null) return;
    _attemptsSub = studentProgressRepository.watchTestAttempts(uid).listen((
      attempts,
    ) async {
      if (!_prefsReady || !_autoTried || _generating || attempts.isEmpty) {
        return;
      }
      try {
        final existing = await studentProgressRepository.getDailyPlan(uid);
        final generatedAt = existing?.generatedAt;
        if (generatedAt != null &&
            !attempts.first.dateTime.isAfter(generatedAt)) {
          return;
        }
        if (mounted && (_targetExam ?? '').trim().isNotEmpty) {
          await _generate(force: true);
        }
      } catch (_) {}
    }, onError: (_) {});
  }

  Future<void> _loadPrefs() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final profile = await profileRepository.getProfile(uid);
      if (!mounted) return;
      if (profile == null) {
        setState(() {
          _prefsReady = true;
          _actionError = 'Complete your student profile to create a plan.';
        });
        return;
      }
      setState(() {
        _applyProfile(profile);
        _prefsReady = true;
      });
      await _autoGenerateIfNeeded();
    } catch (error) {
      if (mounted) {
        setState(() {
          _prefsReady = true;
          _actionError = 'Could not load planner preferences: $error';
        });
      }
    }
  }

  void _applyProfile(StudentProfile profile) {
    _profile = profile;
    _targetExam = profile.targetExam.isNotEmpty ? profile.targetExam : null;
    _hours = profile.dailyStudyHours.clamp(1, 12);
    _assignedSubjectIds = profile.assignedSubjectIds;
    _durationDays = profile.preparationDurationDays > 0
        ? profile.preparationDurationDays
        : 90;
    if (profile.examDate.isNotEmpty) {
      _examDate = DateTime.tryParse(profile.examDate);
    }
  }

  PlannerPrefs _prefs() => PlannerPrefs(
    targetExam: _targetExam ?? 'MPSC Combine',
    examDate: _examDate == null ? '' : DailyStudyPlan.dateKeyFor(_examDate),
    dailyHours: _hours,
    assignedSubjectIds: _assignedSubjectIds,
    preparationDurationDays: _durationDays,
    preparationStage: _profile?.preparationStage ?? '',
    preferredLanguage: _profile?.preferredLanguage ?? '',
  );

  Future<void> _savePrefs() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await profileRepository.updatePlannerPrefs(
        uid: uid,
        targetExam: _prefs().targetExam,
        examDate: _prefs().examDate,
        dailyStudyHours: _hours,
        preparationDurationDays: _durationDays,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not save preferences: $e');
    }
  }

  Future<void> _autoGenerateIfNeeded() async {
    final uid = _uid;
    if (uid == null || _autoTried) return;
    _autoTried = true;
    try {
      if (isGroupCPrelimsTargetExam(_targetExam ?? '')) {
        await _generate(force: true);
        return;
      }
      final existing = await studentProgressRepository.getDailyPlan(uid);
      if (existing == null || existing.tasks.isEmpty) {
        await _generate(force: true);
        return;
      }
      final attempts = await studentProgressRepository.getTestAttempts(uid);
      if (attempts.isEmpty || existing.generatedAt == null) return;
      if (attempts.first.dateTime.isAfter(existing.generatedAt!)) {
        await _generate(force: true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _actionError = 'Could not update today’s plan: $error');
      }
    }
  }

  Future<void> _generate({bool force = false}) async {
    final uid = _uid;
    if (uid == null) return;
    if (_targetExam == null || _targetExam!.trim().isEmpty) {
      setState(() => _actionError = 'Please choose a target exam.');
      return;
    }
    setState(() {
      _generating = true;
      _actionError = null;
    });
    try {
      await _savePrefs();
      if (!force) {
        final existing = await studentProgressRepository.getDailyPlan(uid);
        if (existing != null && existing.openTasks.isNotEmpty) {
          if (!mounted) return;
          final replace = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('A plan already exists for today'),
              content: const Text(
                'Generating again will replace incomplete tasks while keeping completed tasks.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('New plan'),
                ),
              ],
            ),
          );
          if (replace != true) return;
        }
      }
      final plan = await dailyPlannerService.generate(
        uid: uid,
        prefs: _prefs(),
      );
      if (plan.tasks.isEmpty) {
        if (!mounted) return;
        setState(() {
          _actionError = plan.adaptationNotes.isEmpty
              ? 'Not enough student data to build a personalized plan.'
              : plan.adaptationNotes.join('\n');
        });
        return;
      }
      await studentProgressRepository.saveDailyPlan(uid, plan);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Today’s study plan was saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError =
            'Could not generate the plan. Check your network and Firebase connection.\n$e';
      });
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _complete(DailyPlanTask task, String dateKey) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await studentProgressRepository.setTaskStatus(
        uid: uid,
        dateKey: dateKey,
        taskId: task.id,
        status: DailyPlanTaskStatus.completed,
      );
      final updated = await studentProgressRepository.getDailyPlan(
        uid,
        dateKey: dateKey,
      );
      if (updated != null && updated.openTasks.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Today is complete.')));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not mark the task complete: $e');
    }
  }

  Future<void> _uncomplete(DailyPlanTask task, String dateKey) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await studentProgressRepository.setTaskStatus(
        uid: uid,
        dateKey: dateKey,
        taskId: task.id,
        status: DailyPlanTaskStatus.pending,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _actionError = 'Could not update the task: $error');
      }
    }
  }

  Future<void> _skip(DailyPlanTask task, String dateKey) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await studentProgressRepository.setTaskStatus(
        uid: uid,
        dateKey: dateKey,
        taskId: task.id,
        status: DailyPlanTaskStatus.skipped,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not skip the task: $e');
    }
  }

  Future<void> _reschedule(DailyPlanTask task, String dateKey) async {
    final uid = _uid;
    if (uid == null) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
    );
    if (picked == null) return;
    final target = DailyStudyPlan.dateKeyFor(picked);
    if (target == dateKey) return;
    try {
      await studentProgressRepository.rescheduleTask(
        uid: uid,
        fromDateKey: dateKey,
        taskId: task.id,
        targetDateKey: target,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Task moved to $target.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not reschedule: $e');
    }
  }

  Future<void> _pickExamDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _examDate ?? DateTime.now().add(const Duration(days: 90)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked == null) return;
    setState(() => _examDate = picked);
    await _savePrefs();
  }

  Future<void> _openTask(DailyPlanTask task) async {
    Widget screen;
    switch (task.type) {
      case DailyPlanTaskType.revision:
        screen = await _notesScreenFor(task);
      case DailyPlanTaskType.practiceMcq:
        screen = McqPracticeScreen(
          subjectId: task.subjectId,
          chapterId: task.chapterId,
          examId: isGroupCPrelimsTargetExam(_targetExam ?? '')
              ? kGroupCPrelimsExamId
              : '',
        );
      case DailyPlanTaskType.pyq:
        screen = const PyqScreen();
      case DailyPlanTaskType.testQuiz:
        screen = isGroupCRevisionCourseTask(task)
            ? MockTestsScreen(
                title: task.topic,
                examId: kGroupCPrelimsExamId,
                subjectId: task.subjectId,
                courseSlotId: groupCRevisionCourseSlotIdForTask(task),
                courseTestType: isGroupCRevisionFullLengthTask(task)
                    ? 'full_length'
                    : null,
              )
            : const MockTestsScreen();
      case DailyPlanTaskType.study:
        screen = await _notesScreenFor(task);
    }
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<Widget> _notesScreenFor(DailyPlanTask task) async {
    if (task.reason == 'Group C course note' ||
        (task.reason == 'Weak topic' &&
            groupCCrashCourseSubjects.any(
              (subject) => subject.id == task.subjectId,
            ))) {
      return GroupCCrashCourseNoteScreen(
        subjectId: task.subjectId,
        noteId: task.chapterId,
      );
    }
    if (task.chapterId.isEmpty) {
      return SubjectNotesScreen(
        examId: isGroupCPrelimsTargetExam(_targetExam ?? '')
            ? kGroupCPrelimsExamId
            : '',
      );
    }
    try {
      final chapter = await notesRepository.getChapter(task.chapterId);
      if (chapter == null) {
        return const Scaffold(
          body: ErrorState(
            message: 'The linked chapter notes are not available.',
          ),
        );
      }
      return NotesDetailScreen(
        subjectTitle: task.subject,
        chapter: chapter,
        topicNumber: chapter.order,
      );
    } catch (error) {
      return Scaffold(
        body: ErrorState(message: 'Could not load chapter notes: $error'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) {
      return const ErrorState(message: 'Sign in to use the daily planner.');
    }

    return StreamBuilder<DailyStudyPlan?>(
      stream: studentProgressRepository.watchDailyPlan(uid),
      builder: (context, planSnap) {
        return StreamBuilder<WeeklyPlannerProgress>(
          stream: studentProgressRepository
              .watchDailyPlans(uid)
              .asyncMap((_) => studentProgressRepository.weeklyProgress(uid)),
          builder: (context, weekSnap) {
            if (planSnap.hasError) {
              return ErrorState(
                message:
                    'Could not load today’s plan. Check your connection if you are offline.\n${planSnap.error}',
                onRetry: () => setState(() {}),
              );
            }
            if (planSnap.connectionState == ConnectionState.waiting &&
                !planSnap.hasData) {
              return const LoadingState();
            }
            final plan = planSnap.data;
            final weekly =
                weekSnap.data ??
                const WeeklyPlannerProgress(
                  completedTasks: 0,
                  totalTasks: 0,
                  daysWithPlan: 0,
                );
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _PrefsCard(
                  targetExam: _targetExam,
                  examDate: _examDate,
                  hours: _hours,
                  durationDays: _durationDays,
                  prefsReady: _prefsReady,
                  onExamChanged: (v) {
                    setState(() => _targetExam = v);
                    _savePrefs();
                  },
                  onHoursChanged: (v) => setState(() => _hours = v),
                  onHoursChangeEnd: (_) => _savePrefs(),
                  onDurationChanged: (days) {
                    setState(() => _durationDays = days);
                    _savePrefs();
                  },
                  onPickDate: _pickExamDate,
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.flag_rounded),
                    title: const Text(kGroupCRevisionCourseTitle),
                    subtitle: const CourseText(
                      'मिशन २४ जाने · ३० दिवस · २३ डिसेंबरपासून',
                      english: 'Mission 24 Jan · 30 days · Starts 23 Dec',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const GroupCRevisionCourseScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _ProgressCard(
                  daily: plan?.progress ?? 0,
                  weekly: weekly.progress,
                  remaining: plan?.remainingTasks.length ?? 0,
                  completed: plan?.completedCount ?? 0,
                  weekDays: weekly.daysWithPlan,
                  syllabusPercent: plan?.syllabusPercent ?? 0,
                  topicsCompleted: plan?.topicsCompleted ?? 0,
                  topicsTotal: plan?.topicsTotal ?? 0,
                  daysRemaining: plan?.daysRemaining ?? 0,
                  trackStatus: plan?.trackStatusLabel ?? 'On track',
                ),
                StreamBuilder<List<DailyStudyPlan>>(
                  stream: studentProgressRepository.watchDailyPlans(uid),
                  builder: (context, streakSnapshot) {
                    if (streakSnapshot.hasError) {
                      return Text(
                        'Could not load study streak: ${streakSnapshot.error}',
                      );
                    }
                    if (!streakSnapshot.hasData) return const SizedBox.shrink();
                    final streak = dailyPlannerStreak(streakSnapshot.data!);
                    return Text('Study streak: $streak days');
                  },
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _generating ? null : () => _generate(),
                  icon: _generating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome_rounded),
                  label: Text(
                    _generating
                        ? 'Building plan…'
                        : (plan == null
                              ? 'Create today’s plan'
                              : 'Rebuild plan'),
                  ),
                ),
                if (_actionError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _actionError!,
                    style: const TextStyle(color: Colors.red, height: 1.4),
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _profile == null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  DiagnosticFlowScreen(profile: _profile!),
                            ),
                          );
                        },
                  icon: const Icon(Icons.quiz_outlined),
                  label: const Text('Re-diagnostic / compare scores'),
                ),
                const SizedBox(height: 8),
                _WeeklyReviewCard(weekly: weekly),
                const SizedBox(height: 16),
                if (plan == null)
                  const EmptyState(
                    icon: Icons.event_note_rounded,
                    message:
                        'Create today’s plan. It uses your published syllabus, completed and pending topics, test scores, and weak topics from the AI Weakness Tracker — not a generic timetable.',
                  )
                else ...[
                  if (plan.adaptationNotes.isNotEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Why this plan',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            for (final n in plan.adaptationNotes)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: CourseDynamicText(
                                  '• $n',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            Text(
                              'Study ${plan.totalStudyMinutes} min · '
                              'Revision ${plan.totalRevisionMinutes} min · '
                              'Practice ${plan.totalPracticeMinutes} min',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    "Today's plan",
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (plan.remainingTasks.isEmpty)
                    const EmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      message: 'No remaining tasks for today.',
                    )
                  else
                    for (final task in plan.remainingTasks)
                      DailyPlannerTaskCard(
                        task: task,
                        onOpen: () => _openTask(task),
                        onComplete: () => _complete(task, plan.dateKey),
                        onSkip: () => _skip(task, plan.dateKey),
                        onReschedule: () => _reschedule(task, plan.dateKey),
                      ),
                  const SizedBox(height: 12),
                  Text(
                    'Completed tasks',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (plan.completedTasks.isEmpty)
                    const Text(
                      'Nothing completed yet.',
                      style: TextStyle(color: AppColors.textSecondary),
                    )
                  else
                    for (final task in plan.completedTasks)
                      DailyPlannerTaskCard(
                        task: task,
                        done: true,
                        onComplete: () => _uncomplete(task, plan.dateKey),
                      ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class PlannerHistoryTab extends StatelessWidget {
  const PlannerHistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = authService.currentUser?.uid;
    if (uid == null) {
      return const ErrorState(message: 'Sign in to view planner history.');
    }
    final today = DailyStudyPlan.dateKeyFor();
    return StreamBuilder<List<DailyStudyPlan>>(
      stream: studentProgressRepository.watchDailyPlans(uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorState(
            message: 'Could not load previous plans.\n${snapshot.error}',
          );
        }
        if (!snapshot.hasData) return const LoadingState();
        final plans = snapshot.data!.where((p) => p.dateKey != today).toList();
        if (plans.isEmpty) {
          return const EmptyState(
            icon: Icons.history_rounded,
            message: 'Plans from previous days will appear here.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: plans.length,
          itemBuilder: (context, i) {
            final plan = plans[i];
            return Card(
              child: ExpansionTile(
                title: Text(
                  plan.dateKey,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${plan.completedCount}/${plan.actionableCount} complete · '
                  '${(plan.progress * 100).round()}%',
                ),
                children: [
                  for (final task in plan.tasks)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        task.isDone
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: task.isDone ? Colors.green : AppColors.navy,
                      ),
                      title: CourseDynamicText('${task.typeLabel}: ${task.topic}'),
                      subtitle: CourseDynamicText(
                        '${task.subject} · ${task.durationMinutes} min'
                        '${task.status == DailyPlanTaskStatus.skipped ? ' · skip' : ''}'
                        '${task.status == DailyPlanTaskStatus.rescheduled ? ' → ${task.rescheduledToDateKey}' : ''}',
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PrefsCard extends StatelessWidget {
  const _PrefsCard({
    required this.targetExam,
    required this.examDate,
    required this.hours,
    required this.durationDays,
    required this.prefsReady,
    required this.onExamChanged,
    required this.onHoursChanged,
    required this.onHoursChangeEnd,
    required this.onDurationChanged,
    required this.onPickDate,
  });

  final String? targetExam;
  final DateTime? examDate;
  final double hours;
  final int durationDays;
  final bool prefsReady;
  final ValueChanged<String?> onExamChanged;
  final ValueChanged<double> onHoursChanged;
  final ValueChanged<double> onHoursChangeEnd;
  final ValueChanged<int> onDurationChanged;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final examItems = {
      ...targetExamOptions,
      if (targetExam != null && targetExam!.isNotEmpty) targetExam!,
    }.toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your preparation',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose target exam, exam date, and daily hours. The plan uses your real Firebase progress and weakness analysis.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TargetExamSelectField(
              key: ValueKey(targetExam),
              label: 'Target exam',
              requiredField: false,
              value: examItems.contains(targetExam) ? targetExam : null,
              enabled: prefsReady,
              onChanged: (id) => onExamChanged(id),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded, color: AppColors.navy),
              title: const Text('Exam date'),
              subtitle: Text(
                examDate == null
                    ? 'Optional — or pick a 30/60/90/120/180 day duration'
                    : DailyStudyPlan.dateKeyFor(examDate),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onPickDate,
            ),
            if (examDate == null) ...[
              const SizedBox(height: 8),
              const Text('Preparation duration (if no exam date)'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final days in kPreparationDurationDayOptions)
                    ChoiceChip(
                      label: Text('$days days'),
                      selected: durationDays == days,
                      onSelected: prefsReady
                          ? (_) => onDurationChanged(days)
                          : null,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Text('Daily study hours: ${hours.toStringAsFixed(1)}'),
            Slider(
              value: hours,
              min: 1,
              max: 12,
              divisions: 22,
              label: '${hours.toStringAsFixed(1)} h',
              onChanged: onHoursChanged,
              onChangeEnd: onHoursChangeEnd,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.daily,
    required this.weekly,
    required this.remaining,
    required this.completed,
    required this.weekDays,
    this.syllabusPercent = 0,
    this.topicsCompleted = 0,
    this.topicsTotal = 0,
    this.daysRemaining = 0,
    this.trackStatus = 'On track',
  });

  final double daily;
  final double weekly;
  final int remaining;
  final int completed;
  final int weekDays;
  final double syllabusPercent;
  final int topicsCompleted;
  final int topicsTotal;
  final int daysRemaining;
  final String trackStatus;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Today',
                    value: '${(daily * 100).round()}%',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Week',
                    value: '${(weekly * 100).round()}%',
                    subtitle: '$weekDays days',
                  ),
                ),
                Expanded(
                  child: _MiniStat(label: 'Left', value: '$remaining'),
                ),
                Expanded(
                  child: _MiniStat(label: 'Done', value: '$completed'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Syllabus Progress: ${syllabusPercent.round()}%  ·  '
                'Topics Completed: $topicsCompleted / $topicsTotal  ·  '
                'Days Remaining: $daysRemaining  ·  $trackStatus',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: daily,
                minHeight: 8,
                backgroundColor: AppColors.navy.withValues(alpha: 0.08),
                color: AppColors.sky,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.subtitle});

  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: AppColors.navy,
          ),
        ),
        Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        if (subtitle != null)
          Text(
            subtitle!,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class DailyPlannerTaskCard extends StatelessWidget {
  const DailyPlannerTaskCard({
    super.key,
    required this.task,
    this.done = false,
    this.onOpen,
    this.onComplete,
    this.onSkip,
    this.onReschedule,
  });

  final DailyPlanTask task;
  final bool done;
  final VoidCallback? onOpen;
  final VoidCallback? onComplete;
  final VoidCallback? onSkip;
  final VoidCallback? onReschedule;

  @override
  Widget build(BuildContext context) {
    return CourseTranslatedContent(
      id: 'planner-task:${task.id}',
      original: {'topic': task.topic, 'subject': task.subject, 'reason': task.reason},
      english: {'subject': localizeCourseText(task.subject) == task.subject
          ? '' : localizeCourseText(task.subject)},
      builder: (context, text, _) => Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Checkbox(
                value: done,
                onChanged: onComplete == null ? null : (_) => onComplete!(),
              ),
              title: Text(
                '${task.typeLabel} · ${text['topic']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${text['subject']} · ${task.durationMinutes} min · ${task.priorityLabel}'
                ' · ${task.statusLabel}'
                '${task.reason.isEmpty ? '' : ' · ${text['reason']}'}',
              ),
              onTap: onOpen,
            ),
            const TranslatingIndicator(),
            if (!done)
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: onSkip, child: const Text('Skip')),
                  TextButton(
                    onPressed: onReschedule,
                    child: const Text('Reschedule'),
                  ),
                  FilledButton(
                    onPressed: onComplete,
                    child: const Text('Complete'),
                  ),
                ],
              ),
          ],
        ),
      ),
    ));
  }
}

class _WeeklyReviewCard extends StatelessWidget {
  const _WeeklyReviewCard({required this.weekly});

  final WeeklyPlannerProgress weekly;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Weekly review',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Tasks completed: ${weekly.completedTasks}/${weekly.totalTasks}  ·  '
              'MCQs: ${weekly.mcqCompleted}  ·  PYQs: ${weekly.pyqCompleted}  ·  '
              'Missed: ${weekly.missedTasks}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
            if (weekly.weakSubjects.isNotEmpty)
              CourseDynamicText(
                'Weak: ${weekly.weakSubjects.join(', ')}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            if (weekly.strongSubjects.isNotEmpty)
              CourseDynamicText(
                'Strong: ${weekly.strongSubjects.join(', ')}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            if (weekly.nextPriorities.isNotEmpty)
              CourseDynamicText(
                'Next week: ${weekly.nextPriorities.join(', ')}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}
