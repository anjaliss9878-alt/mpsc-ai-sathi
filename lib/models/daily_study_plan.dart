import 'package:mpsc_combine_ai/models/study_goal.dart';
import 'package:mpsc_combine_ai/utils/json_list.dart';

/// One scheduled block inside a student's daily plan.
///
/// Stored inside `students/{uid}/studyPlans/{yyyy-MM-dd}` (same collection
/// as the existing weekly [StudyPlan] docs, distinguished by [kind]).
enum DailyPlanTaskType { study, revision, practiceMcq, pyq, testQuiz }

enum DailyPlanTaskStatus {
  pending,
  completed,
  skipped,
  rescheduled,
  carriedForward,
}

class DailyPlanTask {
  const DailyPlanTask({
    required this.id,
    required this.type,
    required this.subject,
    required this.topic,
    required this.durationMinutes,
    this.subjectId = '',
    this.chapterId = '',
    this.studyMinutes = 0,
    this.revisionMinutes = 0,
    this.practiceMinutes = 0,
    this.status = DailyPlanTaskStatus.pending,
    this.reason = '',
    this.rescheduledToDateKey = '',
    this.priority = 0,
  });

  final String id;
  final DailyPlanTaskType type;
  final String subject;
  final String topic;
  final String subjectId;
  final String chapterId;

  /// Minutes the student should spend on this block.
  final int durationMinutes;

  /// Split of this block (study / revision / MCQ practice). Unused kinds stay 0.
  final int studyMinutes;
  final int revisionMinutes;
  final int practiceMinutes;

  final DailyPlanTaskStatus status;
  final String reason;
  final String rescheduledToDateKey;

  /// Higher values run first. Weak-topic work is scored above routine study.
  final int priority;

  bool get isOpen =>
      status == DailyPlanTaskStatus.pending ||
      status == DailyPlanTaskStatus.carriedForward;
  bool get isDone => status == DailyPlanTaskStatus.completed;
  bool get isCarriedForward => status == DailyPlanTaskStatus.carriedForward;

  String get typeLabel => switch (type) {
        DailyPlanTaskType.study => 'Study',
        DailyPlanTaskType.revision => 'Revision',
        DailyPlanTaskType.practiceMcq => 'Targeted MCQs',
        DailyPlanTaskType.pyq => 'Related PYQs',
        DailyPlanTaskType.testQuiz => 'Test / Quiz',
      };

  String get priorityLabel {
    if (priority >= 80) return 'Very High';
    if (priority >= 50) return 'High';
    if (priority >= 25) return 'Medium';
    return 'Maintenance';
  }

  String get statusLabel => switch (status) {
        DailyPlanTaskStatus.completed => 'Completed',
        DailyPlanTaskStatus.carriedForward => 'Carried forward',
        DailyPlanTaskStatus.skipped => 'Skipped',
        DailyPlanTaskStatus.rescheduled => 'Rescheduled',
        DailyPlanTaskStatus.pending => 'Pending',
      };

  String get goalTaskKey => switch (type) {
        DailyPlanTaskType.study => 'notes',
        DailyPlanTaskType.revision => 'revision',
        DailyPlanTaskType.practiceMcq => 'mcqs',
        DailyPlanTaskType.pyq => 'mcqs',
        DailyPlanTaskType.testQuiz => 'test',
      };

  DailyPlanTask copyWith({
    DailyPlanTaskStatus? status,
    String? rescheduledToDateKey,
    int? priority,
  }) {
    return DailyPlanTask(
      id: id,
      type: type,
      subject: subject,
      topic: topic,
      durationMinutes: durationMinutes,
      subjectId: subjectId,
      chapterId: chapterId,
      studyMinutes: studyMinutes,
      revisionMinutes: revisionMinutes,
      practiceMinutes: practiceMinutes,
      status: status ?? this.status,
      reason: reason,
      rescheduledToDateKey: rescheduledToDateKey ?? this.rescheduledToDateKey,
      priority: priority ?? this.priority,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.name,
        'subject': subject,
        'topic': topic,
        'subjectId': subjectId,
        'chapterId': chapterId,
        'durationMinutes': durationMinutes,
        'studyMinutes': studyMinutes,
        'revisionMinutes': revisionMinutes,
        'practiceMinutes': practiceMinutes,
        'status': status.name,
        'reason': reason,
        'rescheduledToDateKey': rescheduledToDateKey,
        'priority': priority,
      };

  factory DailyPlanTask.fromMap(Map<String, dynamic> map, {String? fallbackId}) {
    return DailyPlanTask(
      id: map['id'] as String? ?? fallbackId ?? '',
      type: dailyPlanTaskTypeFrom(map['type'] as String?),
      subject: map['subject'] as String? ?? '',
      topic: map['topic'] as String? ?? '',
      subjectId: map['subjectId'] as String? ?? '',
      chapterId: map['chapterId'] as String? ?? '',
      durationMinutes: asInt(map['durationMinutes']),
      studyMinutes: asInt(map['studyMinutes']),
      revisionMinutes: asInt(map['revisionMinutes']),
      practiceMinutes: asInt(map['practiceMinutes']),
      status: dailyPlanTaskStatusFrom(map['status'] as String?),
      reason: map['reason'] as String? ?? '',
      rescheduledToDateKey: map['rescheduledToDateKey'] as String? ?? '',
      priority: asInt(map['priority']),
    );
  }
}

DailyPlanTaskType dailyPlanTaskTypeFrom(String? raw) {
  switch ((raw ?? '').trim()) {
    case 'revision':
      return DailyPlanTaskType.revision;
    case 'practiceMcq':
    case 'mcq':
    case 'practice':
      return DailyPlanTaskType.practiceMcq;
    case 'pyq':
      return DailyPlanTaskType.pyq;
    case 'testQuiz':
    case 'test':
    case 'quiz':
      return DailyPlanTaskType.testQuiz;
    default:
      return DailyPlanTaskType.study;
  }
}

DailyPlanTaskStatus dailyPlanTaskStatusFrom(String? raw) {
  switch ((raw ?? '').trim()) {
    case 'completed':
      return DailyPlanTaskStatus.completed;
    case 'skipped':
      return DailyPlanTaskStatus.skipped;
    case 'rescheduled':
      return DailyPlanTaskStatus.rescheduled;
    case 'carriedForward':
      return DailyPlanTaskStatus.carriedForward;
    default:
      return DailyPlanTaskStatus.pending;
  }
}

/// Personalized day plan. Document id is [dateKey] (`yyyy-MM-dd`).
class DailyStudyPlan {
  const DailyStudyPlan({
    required this.dateKey,
    required this.uid,
    required this.targetExam,
    required this.dailyHours,
    required this.tasks,
    this.examDate = '',
    this.adaptationNotes = const [],
    this.generatedAt,
    this.dayNumber = 1,
    this.horizonDays = 0,
    this.syllabusPercent = 0,
    this.topicsCompleted = 0,
    this.topicsTotal = 0,
    this.daysRemaining = 0,
    this.trackStatus = '',
    this.carriedForwardCount = 0,
  });

  static const String kind = 'daily';

  final String dateKey;
  final String uid;
  final String targetExam;
  final String examDate;
  final double dailyHours;
  final List<DailyPlanTask> tasks;
  final List<String> adaptationNotes;
  final DateTime? generatedAt;
  final int dayNumber;
  final int horizonDays;
  final double syllabusPercent;
  final int topicsCompleted;
  final int topicsTotal;
  final int daysRemaining;
  final String trackStatus;
  final int carriedForwardCount;

  String get trackStatusLabel => switch (trackStatus) {
        'behind' => 'Behind schedule',
        'at_risk' => 'At risk',
        'on_track' => 'On track',
        _ => trackStatus.isEmpty ? 'On track' : trackStatus,
      };

  List<DailyPlanTask> get openTasks =>
      tasks.where((t) => t.isOpen).toList(growable: false);

  List<DailyPlanTask> get completedTasks =>
      tasks.where((t) => t.isDone).toList(growable: false);

  List<DailyPlanTask> get remainingTasks {
    final list = openTasks.toList();
    list.sort((a, b) => b.priority.compareTo(a.priority));
    return list;
  }

  int get completedCount => completedTasks.length;

  int get actionableCount =>
      tasks.where((t) => t.status != DailyPlanTaskStatus.rescheduled).length;

  double get progress {
    if (actionableCount == 0) return 0;
    return completedCount / actionableCount;
  }

  int get totalStudyMinutes =>
      tasks.fold(0, (s, t) => s + t.studyMinutes);
  int get totalRevisionMinutes =>
      tasks.fold(0, (s, t) => s + t.revisionMinutes);
  int get totalPracticeMinutes =>
      tasks.fold(0, (s, t) => s + t.practiceMinutes);

  DailyStudyPlan copyWith({
    List<DailyPlanTask>? tasks,
    List<String>? adaptationNotes,
    DateTime? generatedAt,
    int? dayNumber,
    int? horizonDays,
    double? syllabusPercent,
    int? topicsCompleted,
    int? topicsTotal,
    int? daysRemaining,
    String? trackStatus,
    int? carriedForwardCount,
  }) {
    return DailyStudyPlan(
      dateKey: dateKey,
      uid: uid,
      targetExam: targetExam,
      examDate: examDate,
      dailyHours: dailyHours,
      tasks: tasks ?? this.tasks,
      adaptationNotes: adaptationNotes ?? this.adaptationNotes,
      generatedAt: generatedAt ?? this.generatedAt,
      dayNumber: dayNumber ?? this.dayNumber,
      horizonDays: horizonDays ?? this.horizonDays,
      syllabusPercent: syllabusPercent ?? this.syllabusPercent,
      topicsCompleted: topicsCompleted ?? this.topicsCompleted,
      topicsTotal: topicsTotal ?? this.topicsTotal,
      daysRemaining: daysRemaining ?? this.daysRemaining,
      trackStatus: trackStatus ?? this.trackStatus,
      carriedForwardCount: carriedForwardCount ?? this.carriedForwardCount,
    );
  }

  DailyStudyPlan withTask(DailyPlanTask updated) {
    return copyWith(
      tasks: [
        for (final t in tasks)
          if (t.id == updated.id) updated else t,
      ],
    );
  }

  Map<String, dynamic> toMap() => {
        'kind': kind,
        'dateKey': dateKey,
        'uid': uid,
        'targetExam': targetExam,
        'examDate': examDate,
        'dailyHours': dailyHours,
        'tasks': tasks.map((t) => t.toMap()).toList(),
        'adaptationNotes': adaptationNotes,
        'generatedAt': (generatedAt ?? DateTime.now()).toIso8601String(),
        'dayNumber': dayNumber,
        'horizonDays': horizonDays,
        'syllabusPercent': syllabusPercent,
        'topicsCompleted': topicsCompleted,
        'topicsTotal': topicsTotal,
        'daysRemaining': daysRemaining,
        'trackStatus': trackStatus,
        'carriedForwardCount': carriedForwardCount,
      };

  factory DailyStudyPlan.fromMap(Map<String, dynamic> map, String dateKey) {
    final rawTasks = asMapList(map['tasks']);
    return DailyStudyPlan(
      dateKey: map['dateKey'] as String? ?? dateKey,
      uid: map['uid'] as String? ?? '',
      targetExam: map['targetExam'] as String? ?? '',
      examDate: map['examDate'] as String? ?? '',
      dailyHours: (map['dailyHours'] as num?)?.toDouble() ?? 4,
      tasks: [
        for (var i = 0; i < rawTasks.length; i++)
          DailyPlanTask.fromMap(rawTasks[i], fallbackId: 'task_$i'),
      ],
      adaptationNotes: asStringList(map['adaptationNotes']),
      generatedAt: DateTime.tryParse(map['generatedAt'] as String? ?? ''),
      dayNumber: asInt(map['dayNumber'], defaultValue: 1),
      horizonDays: asInt(map['horizonDays']),
      syllabusPercent: (map['syllabusPercent'] as num?)?.toDouble() ?? 0,
      topicsCompleted: asInt(map['topicsCompleted']),
      topicsTotal: asInt(map['topicsTotal']),
      daysRemaining: asInt(map['daysRemaining']),
      trackStatus: map['trackStatus'] as String? ?? '',
      carriedForwardCount: asInt(map['carriedForwardCount']),
    );
  }

  static String dateKeyFor([DateTime? now]) => StudyGoal.todayKey(now);

  static bool isDailyDoc(String id, [Map<String, dynamic>? data]) {
    if (data != null && (data['kind'] as String?) == kind) return true;
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(id);
  }
}

class WeeklyPlannerProgress {
  const WeeklyPlannerProgress({
    required this.completedTasks,
    required this.totalTasks,
    required this.daysWithPlan,
    this.mcqCompleted = 0,
    this.pyqCompleted = 0,
    this.missedTasks = 0,
    this.weakSubjects = const [],
    this.strongSubjects = const [],
    this.nextPriorities = const [],
    this.syllabusPercent = 0,
    this.topicsCompleted = 0,
  });

  final int completedTasks;
  final int totalTasks;
  final int daysWithPlan;
  final int mcqCompleted;
  final int pyqCompleted;
  final int missedTasks;
  final List<String> weakSubjects;
  final List<String> strongSubjects;
  final List<String> nextPriorities;
  final double syllabusPercent;
  final int topicsCompleted;

  double get progress => totalTasks == 0 ? 0 : completedTasks / totalTasks;
}

/// Consecutive calendar days with at least one completed planner task.
int dailyPlannerStreak(List<DailyStudyPlan> plans, {DateTime? now}) {
  final completed = {
    for (final plan in plans)
      if (plan.completedCount > 0) plan.dateKey,
  };
  final clock = now ?? DateTime.now();
  var cursor = DateTime(clock.year, clock.month, clock.day);
  if (!completed.contains(DailyStudyPlan.dateKeyFor(cursor))) {
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  var count = 0;
  while (completed.contains(DailyStudyPlan.dateKeyFor(cursor))) {
    count++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return count;
}
