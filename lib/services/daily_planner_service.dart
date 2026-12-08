import 'package:mpsc_combine_ai/data/student_onboarding.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/student_profile.dart';
import 'package:mpsc_combine_ai/services/adaptive_study_plan.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

export 'package:mpsc_combine_ai/services/adaptive_study_plan.dart'
    show PlannerPrefs, AdaptiveStudyPlanBuilder, adaptiveStudyPlanBuilder;

/// Builds an adaptive daily plan from published syllabus + weakness signals.
///
/// Deterministic (no extra Gemini call) so offline / empty-key environments
/// still produce a real plan from Firebase student data.
class DailyPlannerService {
  DailyPlannerService({
    SyllabusProgressTracker? syllabus,
    AiWeaknessTracker? weakness,
    StudentProgressRepository? progress,
    ProfileRepository? profiles,
    GroupCRevisionCourseRepository? groupCRevisionCourse,
  }) : _syllabusOverride = syllabus,
       _weaknessOverride = weakness,
       _progressOverride = progress,
       _profilesOverride = profiles,
       _groupCRevisionCourseOverride = groupCRevisionCourse;

  final SyllabusProgressTracker? _syllabusOverride;
  final AiWeaknessTracker? _weaknessOverride;
  final StudentProgressRepository? _progressOverride;
  final ProfileRepository? _profilesOverride;
  final GroupCRevisionCourseRepository? _groupCRevisionCourseOverride;

  SyllabusProgressTracker get _syllabus =>
      _syllabusOverride ?? syllabusProgressTracker;
  AiWeaknessTracker get _weakness => _weaknessOverride ?? aiWeaknessTracker;
  StudentProgressRepository get _progress =>
      _progressOverride ?? studentProgressRepository;
  ProfileRepository get _profiles => _profilesOverride ?? profileRepository;
  GroupCRevisionCourseRepository get _groupCRevisionCourse =>
      _groupCRevisionCourseOverride ?? GroupCRevisionCourseRepository();

  Future<void> refreshAfterDemo(String uid) async {
    final profile = await _profiles.getProfile(uid);
    if (profile == null || profile.targetExam.trim().isEmpty) {
      throw StateError('Set your target exam in your profile first.');
    }
    final plan = await generate(
      uid: uid,
      prefs: PlannerPrefs(
        targetExam: profile.targetExam,
        examDate: profile.examDate,
        dailyHours: profile.dailyStudyHours,
        assignedSubjectIds: profile.assignedSubjectIds,
        preparationDurationDays: profile.preparationDurationDays,
        preparationStage: profile.preparationStage,
        preferredLanguage: profile.preferredLanguage,
      ),
      save: true,
    );
    if (plan.tasks.isEmpty) {
      throw StateError('Not enough information to generate a study plan.');
    }
  }

  Future<DailyStudyPlan> generate({
    required String uid,
    required PlannerPrefs prefs,
    DateTime? now,
    List<DailyStudyPlan> recentPlans = const [],
    bool save = false,
    bool preserveCompleted = true,
  }) async {
    final clock = now ?? DateTime.now();
    final dateKey = DailyStudyPlan.dateKeyFor(clock);
    var syllabus = await _syllabus.load(uid);
    final StudentProfile? profile = await _profiles.getProfile(uid);
    final assigned = List<String>.from(prefs.assignedSubjectIds);
    if (assigned.isEmpty) {
      assigned.addAll(profile?.assignedSubjectIds ?? const []);
    }
    syllabus = resolveSyllabus(
      syllabus,
      prefs: PlannerPrefs(
        targetExam: prefs.targetExam,
        examDate: prefs.examDate,
        dailyHours: prefs.dailyHours,
        assignedSubjectIds: assigned,
        preparationDurationDays: prefs.preparationDurationDays,
        preparationStage: prefs.preparationStage,
        preferredLanguage: prefs.preferredLanguage,
      ),
    );
    var resolvedPrefs = prefs;
    if (prefs.preparationDurationDays <= 0 &&
        (profile?.preparationDurationDays ?? 0) > 0) {
      resolvedPrefs = PlannerPrefs(
        targetExam: prefs.targetExam,
        examDate: prefs.examDate,
        dailyHours: prefs.dailyHours,
        assignedSubjectIds: prefs.assignedSubjectIds,
        preparationDurationDays: profile!.preparationDurationDays,
        preparationStage: prefs.preparationStage.isEmpty
            ? (profile.preparationStage)
            : prefs.preparationStage,
        preferredLanguage: prefs.preferredLanguage.isEmpty
            ? profile.preferredLanguage
            : prefs.preferredLanguage,
      );
    }
    final weakness = await _weakness.load(uid, syllabus: syllabus, now: clock);
    var history = recentPlans;
    if (history.isEmpty) {
      history = await _progress.getRecentDailyPlans(uid, limit: 21);
    }
    var plan = buildPlan(
      uid: uid,
      prefs: resolvedPrefs,
      dateKey: dateKey,
      syllabus: syllabus,
      weakness: weakness,
      recentPlans: history,
      now: clock,
    );
    if (isGroupCPrelimsTargetExam(prefs.targetExam)) {
      final enrollment = await _groupCRevisionCourse.getEnrollment(uid);
      final courseDay = enrollment?.dayNumber(clock) ?? 0;
      final tasks = <DailyPlanTask>[];
      if (courseDay >= 1 && courseDay <= 40) {
        final day = groupCRevisionCourseDays[courseDay - 1];
        final subject = day.subject;
        if (subject != null) {
          final courseSubject = groupCCrashCourseSubjectForCurriculumId(
            subject.curriculumSubject.id,
          );
          final notes = await CrashCourseRepository(
            firestore: _groupCRevisionCourse.firestore,
          ).notes(courseSubject.id).first;
          final days = subject.endDay - subject.startDay + 1;
          final offset = courseDay - subject.startDay;
          for (var i = 0; i < notes.length; i++) {
            if (i % days != offset) continue;
            final note = notes[i];
            tasks.add(DailyPlanTask(
              id: '${dateKey}_${kGroupCRevisionCourseId}_${courseSubject.id}_${note.id}',
              type: DailyPlanTaskType.revision,
              subject: courseSubject.title,
              subjectId: courseSubject.id,
              chapterId: note.id,
              topic: note.title,
              durationMinutes: 25,
              revisionMinutes: 25,
              reason: 'Group C course note',
            ));
          }
        }
        if (day.activity != GroupCRevisionActivity.subjectRevision &&
            day.activity != GroupCRevisionActivity.weaknessDrill) {
          tasks.addAll(groupCRevisionTasksForDay(
            day: courseDay,
            dateKey: dateKey,
            weakness: weakness,
          ));
        }
      }
      for (final weak in weakness.weakTopics.take(2)) {
        tasks.add(DailyPlanTask(
          id: '${dateKey}_weak_${weak.subjectId}_${weak.chapterId}',
          type: DailyPlanTaskType.revision,
          subject: weak.subjectTitle,
          subjectId: weak.subjectId,
          chapterId: weak.chapterId,
          topic: weak.label,
          durationMinutes: 20,
          revisionMinutes: 20,
          reason: 'Weak topic',
        ));
      }
      tasks.add(DailyPlanTask(
        id: '${dateKey}_daily_mcq',
        type: DailyPlanTaskType.practiceMcq,
        subject: 'MPSC Group C',
        topic: 'Daily MCQ practice',
        durationMinutes: 20,
        practiceMinutes: 20,
      ));
      plan = plan.copyWith(
        tasks: tasks,
        adaptationNotes: [
          if (courseDay >= 1 && courseDay <= 40)
            '40-day Group C revision course: day $courseDay.',
          if (enrollment == null)
            'Start the 40-day Group C course to add its scheduled chapters.',
        ],
      );
    }
    if (preserveCompleted) {
      final existing = await _progress.getDailyPlan(uid, dateKey: dateKey);
      if (existing != null && existing.completedTasks.isNotEmpty) {
        plan = mergeKeepingCompleted(existing, plan);
      }
    }
    if (save && plan.tasks.isNotEmpty) {
      await _progress.saveDailyPlan(uid, plan);
    }
    return plan;
  }

  DailyStudyPlan mergeKeepingCompleted(
    DailyStudyPlan existing,
    DailyStudyPlan next,
  ) {
    final done = existing.completedTasks;
    final doneKeys = {
      for (final t in done) '${t.type.name}|${t.chapterId}|${t.topic}',
    };
    final open = [
      for (final t in next.tasks)
        if (!doneKeys.contains('${t.type.name}|${t.chapterId}|${t.topic}')) t,
    ];
    return next.copyWith(
      tasks: [...done, ...open],
      adaptationNotes: [
        'Updated from latest weakness, MCQ, and PYQ results.',
        ...next.adaptationNotes,
      ],
    );
  }

  /// Same syllabus source as [generate]: assigned-subject filter, then the
  /// existing Group B in-memory curriculum when Firestore chapters are empty.
  SyllabusProgressSnapshot resolveSyllabus(
    SyllabusProgressSnapshot loaded, {
    required PlannerPrefs prefs,
  }) {
    var syllabus = loaded;
    if (prefs.assignedSubjectIds.isNotEmpty) {
      syllabus = syllabus.forSubjectIds(prefs.assignedSubjectIds);
    }
    if (!syllabus.hasSyllabus && isGroupBCombinedTargetExam(prefs.targetExam)) {
      syllabus = groupBFallbackSyllabus();
    }

    return syllabus;
  }

  DailyStudyPlan buildPlan({
    required String uid,
    required PlannerPrefs prefs,
    required String dateKey,
    required SyllabusProgressSnapshot syllabus,
    required WeaknessSnapshot weakness,
    List<DailyStudyPlan> recentPlans = const [],
    DateTime? now,
  }) {
    return adaptiveStudyPlanBuilder.build(
      uid: uid,
      prefs: prefs,
      dateKey: dateKey,
      syllabus: resolveSyllabus(syllabus, prefs: prefs),
      weakness: weakness,
      recentPlans: recentPlans,
      now: now,
    );
  }

  List<DailyStudyPlan> previewHorizon({
    required String uid,
    required PlannerPrefs prefs,
    required SyllabusProgressSnapshot syllabus,
    required WeaknessSnapshot weakness,
    DateTime? now,
    int days = 7,
    List<DailyStudyPlan> recentPlans = const [],
  }) {
    return adaptiveStudyPlanBuilder.previewHorizon(
      uid: uid,
      prefs: prefs,
      syllabus: resolveSyllabus(syllabus, prefs: prefs),
      weakness: weakness,
      start: now ?? DateTime.now(),
      days: days,
      recentPlans: recentPlans,
    );
  }
}

final DailyPlannerService dailyPlannerService = DailyPlannerService();
