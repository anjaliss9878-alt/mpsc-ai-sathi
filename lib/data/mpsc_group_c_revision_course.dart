import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

// Keep this Firestore enrollment ID stable for existing students.
const String kGroupCRevisionCourseId = 'mpsc_group_c_revision_40_day';
const String kGroupCRevisionCourseTitle =
    'Mission 24 Jan: 30-Days Smart Revision';
const int kGroupCRevisionCourseLength = 30;
const int kGroupCRevisionCoursePrice = 99;

enum GroupCRevisionActivity {
  study,
  weaknessRepair,
  fullLengthMock,
  finalRevision,
}

enum GroupCChapterAllocation {
  firstHalf,
  remainingHalf,
  all,
  maths,
  reasoning,
  none,
}

class GroupCRevisionSubject {
  const GroupCRevisionSubject({
    required this.subjectKey,
    required this.courseSubjectId,
    required this.title,
    required this.startDay,
    required this.endDay,
  });

  final String subjectKey;
  final String courseSubjectId;
  final String title;
  final int startDay;
  final int endDay;

  GroupCPrelimsSubjectData get curriculumSubject => mpscGroupCPrelimsSubjects
      .firstWhere((subject) => subject.subjectKey == subjectKey);
}

class GroupCRevisionDay {
  const GroupCRevisionDay({
    required this.day,
    required this.title,
    required this.activity,
    this.subject,
    this.allocation = GroupCChapterAllocation.none,
    this.allocationIndex = 0,
    this.allocationDays = 1,
    this.testNumber,
  });

  final int day;
  final String title;
  final GroupCRevisionActivity activity;
  final GroupCRevisionSubject? subject;
  final GroupCChapterAllocation allocation;
  final int allocationIndex;
  final int allocationDays;
  final int? testNumber;
}

const List<GroupCRevisionSubject> kGroupCRevisionSubjects = [
  GroupCRevisionSubject(
    subjectKey: 'bhugol',
    courseSubjectId: 'geography',
    title: 'Geography',
    startDay: 1,
    endDay: 4,
  ),
  GroupCRevisionSubject(
    subjectKey: 'rajyashastra',
    courseSubjectId: 'polity',
    title: 'Polity',
    startDay: 5,
    endDay: 7,
  ),
  GroupCRevisionSubject(
    subjectKey: 'itihas',
    courseSubjectId: 'history',
    title: 'History',
    startDay: 9,
    endDay: 12,
  ),
  GroupCRevisionSubject(
    subjectKey: 'arthavyavastha',
    courseSubjectId: 'economy',
    title: 'Economics',
    startDay: 13,
    endDay: 15,
  ),
  GroupCRevisionSubject(
    subjectKey: 'samanya_vigyan',
    courseSubjectId: 'science',
    title: 'General Science',
    startDay: 17,
    endDay: 20,
  ),
  GroupCRevisionSubject(
    subjectKey: 'ankganit',
    courseSubjectId: 'aptitude',
    title: 'Mathematics / Reasoning',
    startDay: 21,
    endDay: 23,
  ),
  GroupCRevisionSubject(
    subjectKey: 'chalu_ghadamodi',
    courseSubjectId: 'current_affairs',
    title: 'Current Affairs',
    startDay: 24,
    endDay: 25,
  ),
];

String groupCRevisionSubjectIdForDay(GroupCRevisionDay day) {
  if (day.subject == null) return '';
  if (day.allocation == GroupCChapterAllocation.reasoning) {
    return mpscGroupCPrelimsSubjects
        .firstWhere((subject) => subject.subjectKey == 'buddhibatta')
        .id;
  }
  return day.subject!.curriculumSubject.id;
}

String groupCRevisionTestSubjectTitle(GroupCRevisionDay day) =>
    switch (day.allocation) {
      GroupCChapterAllocation.maths => 'Mathematics',
      GroupCChapterAllocation.reasoning => 'Reasoning / Buddhimatta',
      _ => day.subject!.title,
    };

String groupCRevisionChapterSubjectTitle(GroupCRevisionDay day) =>
    switch (day.allocation) {
      GroupCChapterAllocation.maths => 'Mathematics',
      GroupCChapterAllocation.reasoning => 'Reasoning / Buddhimatta',
      _ => day.subject?.title ?? 'MPSC Group C',
    };

List<List<T>> splitGroupCItemsEvenly<T>(List<T> items, int bucketCount) {
  if (bucketCount < 1) {
    throw ArgumentError.value(bucketCount, 'bucketCount', 'Must be positive.');
  }
  final buckets = <List<T>>[];
  final baseSize = items.length ~/ bucketCount;
  final extraItems = items.length % bucketCount;
  var offset = 0;
  for (var index = 0; index < bucketCount; index++) {
    final size = baseSize + (index < extraItems ? 1 : 0);
    buckets.add(items.sublist(offset, offset + size));
    offset += size;
  }
  return buckets;
}

bool _isMathsChapter(CrashCourseItem chapter) {
  final section = chapter.section?.trim().toLowerCase();
  if (section == 'math' || section == 'maths' || section == 'mathematics') {
    return true;
  }
  if (section == 'reasoning' || section == 'buddhimatta') return false;
  final id = chapter.id.toLowerCase();
  if (id.contains('arithmetic') || id.contains('math')) return true;
  if (id.contains('reason') || id.contains('buddhi')) return false;
  final title = chapter.title.trim().toLowerCase();
  final knownMathTitles = kGroupCMathsReasoningModules
      .take(5)
      .map((item) => item.trim().toLowerCase());
  return knownMathTitles.contains(title);
}

const _previewChapterIdsByDay = <int, List<(String, String)>>{
  1: [
    (
      'group_c_prelims_bhugol_group_c_prelims_bhugol-t1709533129',
      'grpc_note_geography_36ee2146ca2dcc2f',
    ),
    (
      'group_c_prelims_bhugol_group_c_prelims_bhugol-t2022100733',
      'grpc_note_geography_9c8d371484479f85',
    ),
    (
      'group_c_prelims_bhugol_group_c_prelims_bhugol-t973011968',
      'grpc_note_geography_0df0d72a44bf7084',
    ),
  ],
  2: [
    (
      'group_c_prelims_bhugol_group_c_prelims_bhugol-t1194479755',
      'grpc_note_geography_6f042fb85e9ab1c2',
    ),
    (
      'group_c_prelims_bhugol_group_c_prelims_bhugol-t1193866065',
      'grpc_note_geography_d14d59d106141433',
    ),
  ],
};

List<T> _previewChaptersForDay<T>(
  int day,
  List<T> chapters,
  String Function(T) chapterId,
) {
  final available = chapters.map(chapterId).toSet();
  final selected = <String>{
    for (final (rootId, noteId)
        in _previewChapterIdsByDay[day] ?? const <(String, String)>[])
      if (available.contains(rootId))
        rootId
      else if (available.contains(noteId))
        noteId,
  };
  return chapters
      .where((chapter) => selected.contains(chapterId(chapter)))
      .toList();
}

List<CrashCourseItem> groupCRevisionChaptersForDay({
  required GroupCRevisionDay day,
  required List<CrashCourseItem> orderedChapters,
  bool previewOnly = false,
}) {
  final subject = day.subject;
  if (subject == null || day.activity != GroupCRevisionActivity.study) {
    return const [];
  }
  if (previewOnly) {
    return _previewChaptersForDay(
      day.day,
      orderedChapters,
      (chapter) => chapter.id,
    );
  }
  var candidates = orderedChapters;
  if (day.allocation == GroupCChapterAllocation.maths) {
    candidates = orderedChapters.where(_isMathsChapter).toList();
  } else if (day.allocation == GroupCChapterAllocation.reasoning) {
    candidates = orderedChapters
        .where((chapter) => !_isMathsChapter(chapter))
        .toList();
  }
  final phaseItems = switch (day.allocation) {
    GroupCChapterAllocation.firstHalf =>
      candidates.take((candidates.length + 1) ~/ 2).toList(),
    GroupCChapterAllocation.remainingHalf =>
      candidates.skip((candidates.length + 1) ~/ 2).toList(),
    GroupCChapterAllocation.all ||
    GroupCChapterAllocation.maths ||
    GroupCChapterAllocation.reasoning => candidates,
    GroupCChapterAllocation.none => const <CrashCourseItem>[],
  };
  if (day.allocationDays == 1) return phaseItems;
  return splitGroupCItemsEvenly(
    phaseItems,
    day.allocationDays,
  )[day.allocationIndex];
}

List<ChapterItem> groupCRevisionLegacyChaptersForDay({
  required GroupCRevisionDay day,
  required List<ChapterItem> orderedChapters,
  bool previewOnly = false,
}) {
  if (day.subject == null || day.activity != GroupCRevisionActivity.study) {
    return const [];
  }
  final candidates = orderedChapters
      .where((chapter) => chapter.published && !chapter.isGroupingChapter)
      .toList();
  if (previewOnly) {
    return _previewChaptersForDay(day.day, candidates, (chapter) => chapter.id);
  }
  final rootIds = candidates.map((chapter) => chapter.id).toSet();
  final duplicateNoteIds = <String>{
    for (final pairs in _previewChapterIdsByDay.values)
      for (final (rootId, noteId) in pairs)
        if (rootIds.contains(rootId)) noteId,
  };
  final seenTitles = <String>{};
  candidates.removeWhere((chapter) {
    if (duplicateNoteIds.contains(chapter.id)) return true;
    final title = chapter.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return title.isNotEmpty &&
        !seenTitles.add('${chapter.parentChapterId}\u0000$title');
  });
  final phaseItems = switch (day.allocation) {
    GroupCChapterAllocation.firstHalf =>
      candidates.take((candidates.length + 1) ~/ 2).toList(),
    GroupCChapterAllocation.remainingHalf =>
      candidates.skip((candidates.length + 1) ~/ 2).toList(),
    GroupCChapterAllocation.all ||
    GroupCChapterAllocation.maths ||
    GroupCChapterAllocation.reasoning => candidates,
    GroupCChapterAllocation.none => const <ChapterItem>[],
  };
  if (day.allocationDays == 1) return phaseItems;
  return splitGroupCItemsEvenly(
    phaseItems,
    day.allocationDays,
  )[day.allocationIndex];
}

List<TestItem> groupCRevisionSubjectTestsForDay({
  required GroupCRevisionDay day,
  required List<TestItem> orderedTests,
}) {
  final testNumber = day.testNumber;
  if (testNumber == null || day.subject == null) return const [];
  final eligible = orderedTests
      .where(
        (test) =>
            test.isStudentVisible && test.courseTestType != 'full_length',
      )
      .toList();
  return splitGroupCItemsEvenly(eligible, 2)[testNumber - 1];
}

GroupCRevisionDay _studyDay({
  required int day,
  required String title,
  required GroupCRevisionSubject subject,
  required GroupCChapterAllocation allocation,
  int allocationIndex = 0,
  int allocationDays = 1,
  int? testNumber,
}) => GroupCRevisionDay(
  day: day,
  title: title,
  activity: GroupCRevisionActivity.study,
  subject: subject,
  allocation: allocation,
  allocationIndex: allocationIndex,
  allocationDays: allocationDays,
  testNumber: testNumber,
);

final List<GroupCRevisionDay> groupCRevisionCourseDays = [
  _studyDay(
    day: 1,
    title: 'Geography Part 1',
    subject: kGroupCRevisionSubjects[0],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 2,
    title: 'Geography Part 1',
    subject: kGroupCRevisionSubjects[0],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 3,
    title: 'Geography Part 2',
    subject: kGroupCRevisionSubjects[0],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 4,
    title: 'Geography Part 2',
    subject: kGroupCRevisionSubjects[0],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 2,
  ),
  _studyDay(
    day: 5,
    title: 'Polity Part 1',
    subject: kGroupCRevisionSubjects[1],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 6,
    title: 'Polity Part 1',
    subject: kGroupCRevisionSubjects[1],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 7,
    title: 'Polity Part 2',
    subject: kGroupCRevisionSubjects[1],
    allocation: GroupCChapterAllocation.remainingHalf,
    testNumber: 2,
  ),
  const GroupCRevisionDay(
    day: 8,
    title: 'Weakness Repair Day 1 · Geography + Polity',
    activity: GroupCRevisionActivity.weaknessRepair,
  ),
  _studyDay(
    day: 9,
    title: 'History Part 1',
    subject: kGroupCRevisionSubjects[2],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 10,
    title: 'History Part 1',
    subject: kGroupCRevisionSubjects[2],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 11,
    title: 'History Part 2',
    subject: kGroupCRevisionSubjects[2],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 12,
    title: 'History Part 2',
    subject: kGroupCRevisionSubjects[2],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 2,
  ),
  _studyDay(
    day: 13,
    title: 'Economics Part 1',
    subject: kGroupCRevisionSubjects[3],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 14,
    title: 'Economics Part 1',
    subject: kGroupCRevisionSubjects[3],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 15,
    title: 'Economics Part 2',
    subject: kGroupCRevisionSubjects[3],
    allocation: GroupCChapterAllocation.remainingHalf,
    testNumber: 2,
  ),
  const GroupCRevisionDay(
    day: 16,
    title: 'Weakness Repair Day 2 · History + Economics',
    activity: GroupCRevisionActivity.weaknessRepair,
  ),
  _studyDay(
    day: 17,
    title: 'General Science Part 1 · Biology / Health',
    subject: kGroupCRevisionSubjects[4],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 18,
    title: 'General Science Part 1 · Biology / Health',
    subject: kGroupCRevisionSubjects[4],
    allocation: GroupCChapterAllocation.firstHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 19,
    title: 'General Science Part 2 · Physics / Chemistry',
    subject: kGroupCRevisionSubjects[4],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 20,
    title: 'General Science Part 2 · Physics / Chemistry',
    subject: kGroupCRevisionSubjects[4],
    allocation: GroupCChapterAllocation.remainingHalf,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 2,
  ),
  _studyDay(
    day: 21,
    title: 'Mathematics',
    subject: kGroupCRevisionSubjects[5],
    allocation: GroupCChapterAllocation.maths,
    allocationIndex: 0,
    allocationDays: 2,
  ),
  _studyDay(
    day: 22,
    title: 'Mathematics',
    subject: kGroupCRevisionSubjects[5],
    allocation: GroupCChapterAllocation.maths,
    allocationIndex: 1,
    allocationDays: 2,
    testNumber: 1,
  ),
  _studyDay(
    day: 23,
    title: 'Reasoning / Buddhimatta',
    subject: kGroupCRevisionSubjects[5],
    allocation: GroupCChapterAllocation.reasoning,
    testNumber: 2,
  ),
  _studyDay(
    day: 24,
    title: 'Current Affairs Part 1',
    subject: kGroupCRevisionSubjects[6],
    allocation: GroupCChapterAllocation.firstHalf,
    testNumber: 1,
  ),
  _studyDay(
    day: 25,
    title: 'Current Affairs Part 2',
    subject: kGroupCRevisionSubjects[6],
    allocation: GroupCChapterAllocation.remainingHalf,
    testNumber: 2,
  ),
  const GroupCRevisionDay(
    day: 26,
    title: 'Weakness Repair Day 3 · Science + Aptitude + Current Affairs',
    activity: GroupCRevisionActivity.weaknessRepair,
  ),
  const GroupCRevisionDay(
    day: 27,
    title: 'Full-Length CBT Mock 1',
    activity: GroupCRevisionActivity.fullLengthMock,
    testNumber: 1,
  ),
  const GroupCRevisionDay(
    day: 28,
    title: 'Full-Length CBT Mock 2',
    activity: GroupCRevisionActivity.fullLengthMock,
    testNumber: 2,
  ),
  const GroupCRevisionDay(
    day: 29,
    title: 'Full-Length CBT Mock 3',
    activity: GroupCRevisionActivity.fullLengthMock,
    testNumber: 3,
  ),
  const GroupCRevisionDay(
    day: 30,
    title: 'Final Revision Day · Red-Zone Mistake Book + High-Yield Notes',
    activity: GroupCRevisionActivity.finalRevision,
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
  if (schedule.activity == GroupCRevisionActivity.study &&
      schedule.testNumber != null) {
    final testSubjectTitle = groupCRevisionTestSubjectTitle(schedule);
    return [
      _courseTask(
        id: '${prefix}_day_$day',
        type: DailyPlanTaskType.testQuiz,
        subject: testSubjectTitle,
        subjectId: groupCRevisionSubjectIdForDay(schedule),
        topic: '$testSubjectTitle — Subject Test ${schedule.testNumber} of 2',
        minutes: 30,
      ),
    ];
  }
  switch (schedule.activity) {
    case GroupCRevisionActivity.study:
      return const [];
    case GroupCRevisionActivity.weaknessRepair:
      final weakTopics = weakness.weakTopics.take(2).toList();
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.revision,
          subject: 'MPSC Group C',
          topic: schedule.title,
          minutes: 30,
          priority: 80,
        ),
        for (var i = 0; i < weakTopics.length; i++)
          _courseTask(
            id: '${prefix}_day_${day}_weak_$i',
            type: DailyPlanTaskType.practiceMcq,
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
          topic:
              'Day $day: Full-Length CBT Mock ${schedule.testNumber} of 3 · 100 Q / 60 min + Error Analysis',
          minutes: 60,
        ),
      ];
    case GroupCRevisionActivity.finalRevision:
      return [
        _courseTask(
          id: '${prefix}_day_$day',
          type: DailyPlanTaskType.revision,
          subject: 'MPSC Group C',
          topic: 'Red-Zone Mistake Book + quick high-yield notes review',
          minutes: 30,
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
  final subject = kGroupCRevisionSubjects.firstWhere(
    (item) =>
        item.curriculumSubject.id == task.subjectId ||
        (item.courseSubjectId == 'aptitude' &&
            task.subjectId ==
                mpscGroupCPrelimsSubjects
                    .firstWhere((entry) => entry.subjectKey == 'buddhibatta')
                    .id),
    orElse: () =>
        throw StateError('No revision course subject matches task ${task.id}.'),
  );
  return groupCRevisionCourseSlotId(subject, int.parse(number.group(1)!));
}

bool isGroupCRevisionFullLengthTask(DailyPlanTask task) =>
    isGroupCRevisionCourseTask(task) &&
    task.topic.toLowerCase().contains('full-length cbt mock');
