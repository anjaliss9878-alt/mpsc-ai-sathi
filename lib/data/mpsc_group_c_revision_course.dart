import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';

const String kGroupCRevisionCourseId = 'mpsc_group_c_revision_40_day';
const String kGroupCRevisionCourseTitle =
    '40-Day MPSC Group C Revision + PYQ Course';

enum GroupCRevisionActivity {
  subjectRevision,
  subjectTest,
  yearWisePyq,
  weaknessDrill,
  fullLengthMock,
}

class GroupCRevisionSubject {
  const GroupCRevisionSubject({
    required this.subjectKey,
    required this.title,
    required this.startDay,
    required this.endDay,
  });

  final String subjectKey;
  final String title;
  final int startDay;
  final int endDay;

  GroupCPrelimsSubjectData get curriculumSubject => mpscGroupCPrelimsSubjects
      .firstWhere((subject) => subject.subjectKey == subjectKey);

  List<int> get testDays =>
      endDay - startDay == 1 ? [startDay, endDay] : [endDay - 1, endDay];
}

class GroupCRevisionDay {
  const GroupCRevisionDay({
    required this.day,
    required this.title,
    required this.activity,
    this.subject,
    this.testNumber,
  });

  final int day;
  final String title;
  final GroupCRevisionActivity activity;
  final GroupCRevisionSubject? subject;
  final int? testNumber;
}

const List<GroupCRevisionSubject> kGroupCRevisionSubjects = [
  GroupCRevisionSubject(
    subjectKey: 'bhugol',
    title: 'Geography',
    startDay: 1,
    endDay: 4,
  ),
  GroupCRevisionSubject(
    subjectKey: 'itihas',
    title: 'History',
    startDay: 5,
    endDay: 8,
  ),
  GroupCRevisionSubject(
    subjectKey: 'rajyashastra',
    title: 'Indian Polity & Governance',
    startDay: 9,
    endDay: 12,
  ),
  GroupCRevisionSubject(
    subjectKey: 'arthavyavastha',
    title: 'Economics',
    startDay: 13,
    endDay: 16,
  ),
  GroupCRevisionSubject(
    subjectKey: 'samanya_vigyan',
    title: 'General Science',
    startDay: 17,
    endDay: 20,
  ),
  GroupCRevisionSubject(
    subjectKey: 'chalu_ghadamodi',
    title: 'Current Affairs',
    startDay: 21,
    endDay: 22,
  ),
  GroupCRevisionSubject(
    subjectKey: 'ankganit',
    title: 'Arithmetic & Reasoning',
    startDay: 23,
    endDay: 26,
  ),
];

List<GroupCRevisionDay> get groupCRevisionCourseDays => [
  for (final subject in kGroupCRevisionSubjects)
    for (var day = subject.startDay; day <= subject.endDay; day++)
      GroupCRevisionDay(
        day: day,
        title: subject.title,
        activity: subject.testDays.contains(day)
            ? GroupCRevisionActivity.subjectTest
            : GroupCRevisionActivity.subjectRevision,
        subject: subject,
        testNumber: subject.testDays.indexOf(day) + 1,
      ),
  for (var day = 27; day <= 34; day++)
    GroupCRevisionDay(
      day: day,
      title: 'Year-wise PYQs',
      activity: GroupCRevisionActivity.yearWisePyq,
    ),
  for (var day = 35; day <= 37; day++)
    GroupCRevisionDay(
      day: day,
      title: 'Weakness Drill & Re-attempt Queue',
      activity: GroupCRevisionActivity.weaknessDrill,
    ),
  for (var day = 38; day <= 40; day++)
    GroupCRevisionDay(
      day: day,
      title: 'Full-Length Mock Test',
      activity: GroupCRevisionActivity.fullLengthMock,
      testNumber: day - 37,
    ),
];

List<DailyPlanTask> groupCRevisionTasksForDay({
  required int day,
  required String dateKey,
  required WeaknessSnapshot weakness,
}) {
  if (day < 1 || day > groupCRevisionCourseDays.length) return const [];
  final schedule = groupCRevisionCourseDays[day - 1];
  final prefix = '${dateKey}_$kGroupCRevisionCourseId';
  switch (schedule.activity) {
    case GroupCRevisionActivity.subjectRevision:
      final subject = schedule.subject!;
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.revision,
          subject: subject.title,
          subjectId: subject.curriculumSubject.id,
          topic: 'Day $day: ${subject.title} revision',
          minutes: 25,
        ),
      ];
    case GroupCRevisionActivity.subjectTest:
      final subject = schedule.subject!;
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.testQuiz,
          subject: subject.title,
          subjectId: subject.curriculumSubject.id,
          topic: '${subject.title} — Subject Test ${schedule.testNumber} of 2',
          minutes: 30,
        ),
      ];
    case GroupCRevisionActivity.yearWisePyq:
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.pyq,
          subject: 'MPSC Group C',
          topic: 'Day $day: Year-wise PYQ practice',
          minutes: 30,
        ),
      ];
    case GroupCRevisionActivity.weaknessDrill:
      final weakTopics = weakness.weakTopics.take(2).toList();
      if (weakTopics.isEmpty) {
        return [
          _courseTask(
            id: '${prefix}_day_$day',
            type: DailyPlanTaskType.testQuiz,
            subject: 'MPSC Group C',
            topic: 'Day $day: Complete a test to build the re-attempt queue',
            minutes: 30,
            priority: 80,
          ),
        ];
      }
      final type = switch (day) {
        35 => DailyPlanTaskType.revision,
        36 => DailyPlanTaskType.practiceMcq,
        _ => DailyPlanTaskType.pyq,
      };
      return [
        for (var i = 0; i < weakTopics.length; i++)
          _courseTask(
            id: '${prefix}_day_${day}_weak_$i',
            type: type,
            subject: weakTopics[i].subjectTitle.isEmpty
                ? 'MPSC Group C'
                : weakTopics[i].subjectTitle,
            subjectId: weakTopics[i].subjectId,
            chapterId: weakTopics[i].chapterId,
            topic: 'Re-attempt: ${weakTopics[i].label}',
            minutes: 20,
            priority: weakTopics[i].priority.clamp(80, 100),
          ),
      ];
    case GroupCRevisionActivity.fullLengthMock:
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.testQuiz,
          subject: 'MPSC Group C',
          topic: 'Day $day: Full-Length Mock ${schedule.testNumber} of 3',
          minutes: 45,
        ),
      ];
  }
}

DailyPlanTask _courseTask({
  required String id,
  required DailyPlanTaskType type,
  required String subject,
  required String topic,
  required int minutes,
  String subjectId = '',
  String chapterId = '',
  int priority = 50,
}) {
  return DailyPlanTask(
    id: id,
    type: type,
    subject: subject,
    topic: topic,
    subjectId: subjectId,
    chapterId: chapterId,
    durationMinutes: minutes,
    studyMinutes: type == DailyPlanTaskType.revision ? minutes : 0,
    revisionMinutes: type == DailyPlanTaskType.revision ? minutes : 0,
    practiceMinutes: type == DailyPlanTaskType.revision ? 0 : minutes,
    reason: '$kGroupCRevisionCourseTitle · Day ${id.split('_day_').last}',
    priority: priority,
  );
}

bool isGroupCRevisionCourseTask(DailyPlanTask task) =>
    task.id.contains(kGroupCRevisionCourseId);

String groupCRevisionCourseSlotId(GroupCRevisionSubject subject, int number) =>
    '${kGroupCRevisionCourseId}_${subject.subjectKey}_test_$number';

String? groupCRevisionCourseSlotIdForTask(DailyPlanTask task) {
  if (!isGroupCRevisionCourseTask(task)) return null;
  final number = RegExp(
    r'Subject Test (\d+)',
    caseSensitive: false,
  ).firstMatch(task.topic);
  if (number == null) return null;
  for (final subject in kGroupCRevisionSubjects) {
    if (subject.curriculumSubject.id == task.subjectId) {
      return groupCRevisionCourseSlotId(subject, int.parse(number.group(1)!));
    }
  }
  return null;
}

bool isGroupCRevisionFullLengthTask(DailyPlanTask task) =>
    isGroupCRevisionCourseTask(task) &&
    task.topic.toLowerCase().contains('full-length mock');
