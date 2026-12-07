import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/daily_planner_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';

class _EmptySyllabus extends SyllabusProgressTracker {
  @override
  Future<SyllabusProgressSnapshot> load(String uid) async =>
      const SyllabusProgressSnapshot(topics: []);
}

class _FixedWeakness extends AiWeaknessTracker {
  _FixedWeakness(this.snapshot);

  final WeaknessSnapshot snapshot;

  @override
  Future<WeaknessSnapshot> load(
    String uid, {
    SyllabusProgressSnapshot? syllabus,
    DateTime? now,
  }) async => snapshot;
}

void main() {
  test('every revision subject maps to its Group C upload subject', () {
    expect(
      kGroupCRevisionSubjects.map(
        (subject) => groupCCrashCourseSubjectForCurriculumId(
          subject.curriculumSubject.id,
        ).id,
      ),
      [
        'geography',
        'history',
        'polity',
        'economy',
        'science',
        'current_affairs',
        'aptitude',
      ],
    );
  });

  testWidgets(
    'revision days open uploaded notes and both test days show live banks',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 5000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final firestore = FakeFirebaseFirestore();
      final course = GroupCRevisionCourseRepository(firestore: firestore);
      final crash = CrashCourseRepository(firestore: firestore);
      final importer = GroupCWordImporter(firestore: firestore, repo: crash);
      await course.startCourse('student');
      final geography = groupCCrashCourseSubjects.singleWhere(
        (s) => s.id == 'geography',
      );
      final history = groupCCrashCourseSubjects.singleWhere(
        (s) => s.id == 'history',
      );
      const notes = GroupCNotesResult(
        markdown: 'Uploaded chapter content',
        practice: [],
        headingCount: 0,
        tableCount: 0,
        warnings: [],
      );
      await importer.importNotes(
        notes,
        subject: geography,
        chapterTitle: 'Geography uploaded chapter',
        isFreePreview: true,
      );
      await importer.importNotes(
        notes,
        subject: history,
        chapterTitle: 'History uploaded chapter',
        isFreePreview: true,
      );
      const question = GroupCMcq(
        number: 1,
        question: 'Question?',
        options: ['A', 'B'],
        correctIndex: 0,
        explanation: 'Answer',
      );
      await importer.importMcqBank(
        [question],
        subject: geography,
        bankName: 'GM1',
        testSize: 10,
        isFreePreview: true,
      );
      await importer.importMcqBank(
        [question],
        subject: history,
        bankName: 'HM1',
        testSize: 10,
        isFreePreview: true,
      );
      final bankId = GroupCWordImporter.mcqTestDocId('geography', 'GM1', 1);
      final bankDoc = await crash.mcqTests('geography').doc(bankId).get();
      expect(bankDoc.data()!['published'], isTrue);
      expect(bankDoc.data()!['isPublished'], isTrue);
      expect(bankDoc.data()!['subjectId'], 'geography');
      final revisionSubject = kGroupCRevisionSubjects.first;
      await TestRepository(firestore: firestore).add(
        TestItem(
          id: '',
          title: 'Existing slot test',
          subtitle: '',
          durationSeconds: 60,
          correctMarks: 1,
          negativeMarks: 0,
          questions: const [],
          order: 0,
          examId: kGroupCPrelimsExamId,
          subjectId: revisionSubject.curriculumSubject.id,
          courseSlotId: groupCRevisionCourseSlotId(revisionSubject, 1),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(repository: course, uid: 'student'),
        ),
      );
      await tester.pumpAndSettle();
      for (final (day, title) in [
        ('Day 1 · Geography', 'Geography uploaded chapter'),
        ('Day 5 · History', 'History uploaded chapter'),
      ]) {
        await tester.tap(find.text(day));
        await tester.pumpAndSettle();
        if (day == 'Day 1 · Geography') {
          await importer.importNotes(
            notes,
            subject: geography,
            chapterTitle: 'New geography upload',
            isFreePreview: true,
          );
          await tester.pumpAndSettle();
          expect(find.text('New geography upload'), findsOneWidget);
        }
        await tester.ensureVisible(find.text(title));
        expect(find.text(title), findsOneWidget);
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.text('Uploaded chapter content'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Day 3 · Geography Test 1 of 2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('GM1'), findsOneWidget);
      expect(find.text('Existing slot test'), findsOneWidget);
      expect(find.textContaining('HM1'), findsNothing);
      await importer.importMcqBank(
        [question],
        subject: geography,
        bankName: 'GM2',
        testSize: 10,
        isFreePreview: true,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('GM2'), findsOneWidget);
      await crash.mcqTests('geography').doc(bankId).update({
        'isPublished': FieldValue.delete(),
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('GM1'), findsOneWidget);
      await crash.mcqTests('geography').doc(bankId).update({
        'isPublished': false,
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('GM1'), findsNothing);
      await crash.mcqTests('geography').doc(bankId).update({
        'isPublished': true,
        'published': false,
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('GM1'), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 4 · Geography Test 2 of 2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('GM2'), findsOneWidget);
      expect(find.text('Existing slot test'), findsNothing);
      expect(find.textContaining('HM1'), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 8 · History Test 2 of 2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('HM1'), findsOneWidget);
      expect(find.textContaining('GM2'), findsNothing);
    },
  );

  testWidgets('revision tests respect free preview and enrollment', (
    tester,
  ) async {
    openAccessForTesting = false;
    addTearDown(() => openAccessForTesting = true);
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final course = GroupCRevisionCourseRepository(firestore: firestore);
    final crash = CrashCourseRepository(firestore: firestore);
    final importer = GroupCWordImporter(firestore: firestore, repo: crash);
    final subject = groupCCrashCourseSubjects.singleWhere(
      (s) => s.id == 'geography',
    );
    const question = GroupCMcq(
      number: 1,
      question: 'Preview question?',
      options: ['A', 'B'],
      correctIndex: 0,
      explanation: 'Answer',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCRevisionCourseScreen(repository: course, uid: 'student'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day 3 · Geography Test 1 of 2'));
    await tester.pumpAndSettle();
    expect(
      find.text('या विषयाच्या सराव चाचण्या लवकरच अपलोड होतील.'),
      findsOneWidget,
    );
    await importer.importMcqBank(
      [question],
      subject: subject,
      bankName: 'GM1',
      testSize: 10,
      isFreePreview: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('GM1'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('available to enrolled students'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final id = GroupCWordImporter.mcqTestDocId('geography', 'GM1', 1);
    await crash.setMcqTestFreePreview('geography', id, true);
    await tester.pumpAndSettle();
    expect(find.textContaining('FREE DEMO'), findsOneWidget);
    await tester.tap(find.textContaining('GM1'));
    await tester.pumpAndSettle();
    expect(find.text('Preview question?'), findsOneWidget);
  });

  test('40-day catalog matches all specified phases and test counts', () {
    final days = groupCRevisionCourseDays;
    expect(days, hasLength(40));
    expect(days.map((day) => day.day), List<int>.generate(40, (i) => i + 1));
    expect(kGroupCRevisionSubjects.map((s) => s.title), [
      'Geography',
      'History',
      'Indian Polity & Governance',
      'Economics',
      'General Science',
      'Current Affairs',
      'Arithmetic & Reasoning',
    ]);
    expect(kGroupCRevisionSubjects.map((s) => [s.startDay, s.endDay]), [
      [1, 4],
      [5, 8],
      [9, 12],
      [13, 16],
      [17, 20],
      [21, 22],
      [23, 26],
    ]);
    expect(
      days.where((day) => day.activity == GroupCRevisionActivity.subjectTest),
      hasLength(14),
    );
    for (final subject in kGroupCRevisionSubjects) {
      expect(subject.testDays, hasLength(2), reason: subject.title);
    }
    expect(
      days.where((day) => day.activity == GroupCRevisionActivity.yearWisePyq),
      hasLength(8),
    );
    expect(
      days.where((day) => day.activity == GroupCRevisionActivity.weaknessDrill),
      hasLength(3),
    );
    expect(
      days.where(
        (day) => day.activity == GroupCRevisionActivity.fullLengthMock,
      ),
      hasLength(3),
    );
  });

  test('weakness days create live re-attempt tasks from tracker signals', () {
    const weakness = WeaknessSnapshot(
      signals: [
        WeakTopicSignal(
          label: 'Maharashtra Rivers',
          subjectTitle: 'Geography',
          subjectId: 'group_c_prelims_bhugol',
          chapterId: 'geo_rivers',
          scorePercent: 35,
          source: 'test',
          priority: 40,
        ),
      ],
    );
    final revision = groupCRevisionTasksForDay(
      day: 35,
      dateKey: '2026-12-01',
      weakness: weakness,
    ).single;
    final mcq = groupCRevisionTasksForDay(
      day: 36,
      dateKey: '2026-12-02',
      weakness: weakness,
    ).single;
    final pyq = groupCRevisionTasksForDay(
      day: 37,
      dateKey: '2026-12-03',
      weakness: weakness,
    ).single;
    expect(revision.type, DailyPlanTaskType.revision);
    expect(mcq.type, DailyPlanTaskType.practiceMcq);
    expect(pyq.type, DailyPlanTaskType.pyq);
    expect(revision.chapterId, 'geo_rivers');
    expect(revision.priority, greaterThanOrEqualTo(80));
    expect(revision.topic, contains('Maharashtra Rivers'));

    final noSignals = groupCRevisionTasksForDay(
      day: 35,
      dateKey: '2026-12-01',
      weakness: const WeaknessSnapshot(signals: []),
    ).single;
    expect(noSignals.type, DailyPlanTaskType.testQuiz);
    expect(noSignals.topic, contains('re-attempt queue'));
  });

  test('enrollment date is created once and stays user-scoped', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = GroupCRevisionCourseRepository(firestore: firestore);
    final first = await repository.startCourse(
      'student-a',
      now: DateTime(2026, 12, 1, 18),
    );
    final second = await repository.startCourse(
      'student-a',
      now: DateTime(2026, 12, 5),
    );
    expect(first.startedAt, DateTime(2026, 12, 1));
    expect(second.startedAt, first.startedAt);
    expect(second.dayNumber(DateTime(2026, 12, 3)), 3);
    expect(
      (await firestore
              .collection('students')
              .doc('student-a')
              .collection('revisionCourses')
              .get())
          .docs,
      hasLength(1),
    );
    expect(
      (await firestore
              .collection('students')
              .doc('student-b')
              .collection('revisionCourses')
              .get())
          .docs,
      isEmpty,
    );
  });

  test(
    'enrollment adds the current course day to the saved planner output',
    () async {
      final firestore = FakeFirebaseFirestore();
      final progress = StudentProgressRepository(firestore: firestore);
      final course = GroupCRevisionCourseRepository(firestore: firestore);
      await course.startCourse('student-a', now: DateTime(2026, 12, 1));
      final service = DailyPlannerService(
        syllabus: _EmptySyllabus(),
        weakness: _FixedWeakness(const WeaknessSnapshot(signals: [])),
        progress: progress,
        profiles: ProfileRepository(firestore: firestore),
        groupCRevisionCourse: course,
      );

      final plan = await service.generate(
        uid: 'student-a',
        prefs: const PlannerPrefs(
          targetExam: 'MPSC Combine Group C Prelims',
          examDate: '',
          dailyHours: 8,
        ),
        now: DateTime(2026, 12, 3),
        save: true,
      );
      final task = plan.tasks.singleWhere(
        (item) => isGroupCRevisionCourseTask(item),
      );
      expect(task.topic, 'Geography — Subject Test 1 of 2');
      expect(plan.adaptationNotes.join(' '), contains('40-day Group C'));
      expect(
        (await progress.getDailyPlan(
          'student-a',
          dateKey: '2026-12-03',
        ))?.tasks.any(isGroupCRevisionCourseTask),
        isTrue,
      );
    },
  );

  test('planner includes uploaded chapters, weakest topics and daily MCQs', () async {
    final firestore = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: firestore);
    final course = GroupCRevisionCourseRepository(firestore: firestore);
    final crash = CrashCourseRepository(firestore: firestore);
    await course.startCourse('student-a', now: DateTime(2026, 12, 1));
    for (var i = 0; i < 5; i++) {
      await crash.saveNote(
        subjectId: 'geography',
        subjectTitle: 'Geography',
        subjectOrder: 0,
        title: 'Uploaded chapter $i',
        markdown: 'Content',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: true,
        order: i + 1,
      );
    }
    final service = DailyPlannerService(
      syllabus: _EmptySyllabus(),
      weakness: _FixedWeakness(const WeaknessSnapshot(signals: [
        WeakTopicSignal(label: 'Third', scorePercent: 55, source: 'mcq', subjectId: 's', chapterId: '3'),
        WeakTopicSignal(label: 'First', scorePercent: 10, source: 'mcq', subjectId: 's', chapterId: '1'),
        WeakTopicSignal(label: 'Second', scorePercent: 30, source: 'mcq', subjectId: 's', chapterId: '2'),
      ])),
      progress: progress,
      profiles: ProfileRepository(firestore: firestore),
      groupCRevisionCourse: course,
    );
    final plan = await service.generate(
      uid: 'student-a',
      prefs: const PlannerPrefs(targetExam: 'MPSC Combine Group C Prelims', examDate: '', dailyHours: 1),
      now: DateTime(2026, 12, 1),
    );
    expect(plan.tasks.where((t) => t.reason == 'Group C course note').map((t) => t.topic),
        ['Uploaded chapter 0', 'Uploaded chapter 4']);
    expect(plan.tasks.where((t) => t.reason == 'Weak topic').map((t) => t.topic),
        ['First', 'Second']);
    expect(plan.tasks.where((t) => t.type == DailyPlanTaskType.practiceMcq), hasLength(1));
  });

  test(
    'mock test queries can scope published tests to exam and subject',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repository = TestRepository(firestore: firestore);
      await repository.add(
        const TestItem(
          id: '',
          title: 'Group C Geography Test 1',
          subtitle: '',
          durationSeconds: 600,
          correctMarks: 2,
          negativeMarks: 0.5,
          questions: [],
          order: 0,
          examId: 'mpsc_group_c_prelims',
          subjectId: 'group_c_prelims_bhugol',
        ),
      );
      await repository.add(
        const TestItem(
          id: '',
          title: 'Other test',
          subtitle: '',
          durationSeconds: 600,
          correctMarks: 2,
          negativeMarks: 0.5,
          questions: [],
          order: 1,
          examId: 'mpsc_group_b_combined',
          subjectId: 'mpsc_group_b_prelims_general_ability_test',
        ),
      );

      final tests = await repository
          .watchPublished(
            examId: 'mpsc_group_c_prelims',
            subjectId: 'group_c_prelims_bhugol',
          )
          .first;
      expect(tests.map((test) => test.title), ['Group C Geography Test 1']);
    },
  );

  test('revision-course rules restrict access to the owner and admins', () {
    final rules = File('firestore.rules').readAsStringSync();
    final match = RegExp(
      r'match /revisionCourses/\{courseId\} \{([\s\S]*?)\n\s*\}',
    ).firstMatch(rules);
    expect(match, isNotNull);
    final block = match!.group(1)!;
    expect(block, contains('allow read, write: if isOwner(uid) || isAdmin();'));
  });
}
