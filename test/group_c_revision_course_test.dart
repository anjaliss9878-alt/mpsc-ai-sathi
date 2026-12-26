import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_notes_screen.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/daily_planner_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';

Future<void> _grantMission(FakeFirebaseFirestore firestore, String uid) =>
    firestore.collection('entitlements').doc('${uid}_$kMissionBatchId').set({
      'uid': uid,
      'batchId': kMissionBatchId,
      'unlocked': true,
    });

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

class _PermissionDeniedProgressRepository
    extends GroupCRevisionCourseRepository {
  _PermissionDeniedProgressRepository(FirebaseFirestore firestore)
    : super(firestore: firestore);

  @override
  Stream<Set<String>> watchDayChecklist(String uid, int day) => Stream.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
}

void main() {
  testWidgets('home course card updates when the user entitlement changes', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GroupCRevisionCourseHeroCard(uid: 'student', firestore: firestore),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Unlock for ₹99'), findsOneWidget);
    await firestore.doc('users/student').set({'hasGroupCCourse': true});
    await tester.pumpAndSettle();
    expect(find.text('Continue Learning'), findsOneWidget);
    expect(find.text('Unlock for ₹99'), findsNothing);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GroupCRevisionCourseHeroCard(uid: 'other', firestore: firestore),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Unlock for ₹99'), findsOneWidget);
    expect(find.text('Continue Learning'), findsNothing);
  });

  test('duplicate legacy and course chapter aliases share one day entry', () {
    const title = 'प्रकरण १: महाराष्ट्राचे स्थान व विस्तार';
    const rootId = 'group_c_prelims_bhugol_group_c_prelims_bhugol-t1709533129';
    const noteId = 'grpc_note_geography_36ee2146ca2dcc2f';
    final chapters = [
      const ChapterItem(id: noteId, subjectId: 'geo', title: title, order: 0),
      const ChapterItem(id: rootId, subjectId: 'geo', title: title, order: 1),
      const ChapterItem(id: 'another', subjectId: 'geo', title: 'प्रकरण २', order: 2),
    ];
    final assigned = [
      for (final day in groupCRevisionCourseDays.where(
        (day) => day.subject?.courseSubjectId == 'geography',
      ))
        ...groupCRevisionLegacyChaptersForDay(day: day, orderedChapters: chapters),
    ];
    expect(assigned.map((chapter) => chapter.id), [rootId, 'another']);
  });

  for (final hasQuestions in [true, false]) {
    testWidgets('day 1 ${hasQuestions ? 'links note MCQs' : 'hides empty MCQs'}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await courseLanguageController.select(CourseLanguage.marathi);
      final firestore = FakeFirebaseFirestore();
      final course = GroupCRevisionCourseRepository(firestore: firestore);
      await course.startCourse('student');
      await _grantMission(firestore, 'student');
      const chapterId = 'group_c_prelims_bhugol_group_c_prelims_bhugol-t1709533129';
      const noteId = 'grpc_note_geography_36ee2146ca2dcc2f';
      const title = 'प्रकरण १: महाराष्ट्राचे स्थान व विस्तार';
      await firestore.collection('chapters').doc(chapterId).set(
        const ChapterItem(
          id: chapterId,
          subjectId: 'group_c_prelims_bhugol',
          title: title,
          order: 1,
          examId: kGroupCPrelimsExamId,
        ).toMap(),
      );
      await CrashCourseRepository(firestore: firestore).saveNote(
        id: noteId,
        subjectId: 'geography',
        subjectTitle: 'Geography',
        subjectOrder: 0,
        title: title,
        chapterTitle: title,
        markdown: 'Notes',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: true,
        order: 0,
        practiceQuestions: hasQuestions
            ? const [
                TestQuestion(
                  question: 'Geography topic question?',
                  options: ['A', 'B'],
                  correctIndex: 0,
                  explanation: 'A',
                ),
              ]
            : const [],
      );
      await tester.pumpWidget(MaterialApp(
        home: GroupCRevisionCourseScreen(repository: course, uid: 'student'),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 1 · Geography Part 1'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      final button = find.text('Topic MCQ / PYQ');
      if (hasQuestions) {
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('No MCQ sets yet'), findsNothing);
        expect(find.text('MCQ Practice'), findsWidgets);
        expect(find.text(title), findsOneWidget);
      } else {
        expect(button, findsNothing);
      }
    });
  }

  test(
    'enrollment requires a matching paid entitlement and valid status',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repository = GroupCRevisionCourseRepository(firestore: firestore);
      final enrollment = firestore
          .collection('students')
          .doc('student')
          .collection('revisionCourses')
          .doc(kGroupCRevisionCourseId);
      await enrollment.set({'startedAt': '2026-12-23T00:00:00.000'});
      expect(await repository.getEnrollment('student'), isNull);
      expect(await repository.watchEnrollment('student').first, isNull);

      await _grantMission(firestore, 'student');
      await enrollment.update({'status': 'PENDING'});
      expect(await repository.getEnrollment('student'), isNull);
      expect(await repository.watchEnrollment('student').first, isNull);

      await enrollment.update({'status': null});
      expect(await repository.getEnrollment('student'), isNull);

      await enrollment.update({'status': 'PAID'});
      expect(await repository.getEnrollment('student'), isNotNull);
      expect(await repository.watchEnrollment('student').first, isNotNull);

      await firestore
          .collection('entitlements')
          .doc('student_$kMissionBatchId')
          .update({'status': 'FAILED'});
      expect(await repository.getEnrollment('student'), isNull);
      expect(await repository.watchEnrollment('student').first, isNull);
      await firestore
          .collection('entitlements')
          .doc('student_$kMissionBatchId')
          .update({'status': null});
      expect(await repository.getEnrollment('student'), isNull);
    },
  );

  testWidgets('free users see only the preview and cannot self-enroll', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await courseLanguageController.select(CourseLanguage.marathi);
    addTearDown(() => courseLanguageController.select(CourseLanguage.marathi));
    final firestore = FakeFirebaseFirestore();
    final repository = GroupCRevisionCourseRepository(firestore: firestore);
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCRevisionCourseScreen(
          repository: repository,
          uid: 'free-student',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Marathi'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.textContaining('Admin'), findsNothing);
    expect(find.text('Unlock for ₹99'), findsNothing);
    expect(find.text('आत्ताच जॉईन करा'), findsOneWidget);
    expect(find.text('आधी खरेदी केली? रिस्टोअर करा'), findsOneWidget);
    expect(find.text('FREE DEMO · Practice note and mini test'), findsNothing);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Enroll Now'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(await repository.getEnrollment('free-student'), isNull);
  });

  testWidgets('locked day shows a readable notice and returns to the offer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await courseLanguageController.select(CourseLanguage.marathi);
    addTearDown(() => courseLanguageController.select(CourseLanguage.marathi));
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCRevisionCourseScreen(
          repository: GroupCRevisionCourseRepository(
            firestore: FakeFirebaseFirestore(),
          ),
          uid: 'free-student',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final day = find.text('Day 3 · Geography Part 2');
    final scroll = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(day, 300, scrollable: scroll);
    expect(find.text('Day 3 · Day 3 · Geography Part 2'), findsNothing);
    await tester.tap(day);
    await tester.pumpAndSettle();
    final notice = find.text(
      'हा भाग अनलॉक करण्यासाठी वरील "आत्ताच जॉईन करा" बटणावर टॅप करा.',
    );
    expect(notice, findsOneWidget);
    expect(tester.widget<Text>(notice).style?.color, Colors.white);
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
      isNotNull,
    );
    expect(tester.state<ScrollableState>(scroll).position.pixels, 0);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(day, 300, scrollable: scroll);
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(
      find.text('Tap "Enroll Now" above to unlock all 30 days.'),
      findsOneWidget,
    );
    expect(tester.state<ScrollableState>(scroll).position.pixels, 0);
  });

  testWidgets(
    'revision course tabs are readable white boxes in Marathi and English',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await courseLanguageController.select(CourseLanguage.marathi);
      addTearDown(
        () => courseLanguageController.select(CourseLanguage.marathi),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(
            repository: GroupCRevisionCourseRepository(
              firestore: FakeFirebaseFirestore(),
            ),
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final language in ['Marathi', 'English']) {
        await tester.tap(find.text(language));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final bar = find.byType(HeaderTabBar);
        expect(bar, findsOneWidget);
        expect(
          find.descendant(
            of: bar,
            matching: find.textContaining('Subject-Wise'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: bar,
            matching: find.textContaining('30-Day Plan'),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.textContaining('Subject-Wise'));
      await tester.pumpAndSettle();
      expect(find.text('Subject / Mock Tests'), findsWidgets);
    },
  );

  test('every revision subject maps to its Group C upload subject', () {
    expect(kGroupCRevisionSubjects.map((subject) => subject.courseSubjectId), [
      'geography',
      'polity',
      'history',
      'economy',
      'science',
      'aptitude',
      'current_affairs',
    ]);
  });

  test('legacy uploaded chapters split into day assignments without drops', () {
    final chapters = [
      for (var index = 0; index < 37; index++)
        ChapterItem(
          id: 'legacy-geography-$index',
          subjectId: 'group_c_prelims_bhugol',
          title: 'Legacy chapter $index',
          order: index,
        ),
    ];
    final geographyDays = groupCRevisionCourseDays
        .where(
          (day) =>
              day.subject?.courseSubjectId == 'geography' &&
              day.activity == GroupCRevisionActivity.study,
        )
        .toList();
    final assignments = [
      for (final day in geographyDays)
        ...groupCRevisionLegacyChaptersForDay(
          day: day,
          orderedChapters: chapters,
        ),
    ];

    expect(assignments, hasLength(chapters.length));
    expect(assignments.map((chapter) => chapter.id).toSet(), {
      for (final chapter in chapters) chapter.id,
    });
    expect(
      geographyDays
          .map(
            (day) => groupCRevisionLegacyChaptersForDay(
              day: day,
              orderedChapters: chapters,
            ).length,
          )
          .reduce((a, b) => a + b),
      chapters.length,
    );
  });

  testWidgets(
    'Mission screen exposes the plan and the existing subject-wise browser',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 4000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final firestore = FakeFirebaseFirestore();
      final course = GroupCRevisionCourseRepository(firestore: firestore);
      await course.startCourse('student');
      await _grantMission(firestore, 'student');

      final subject = SubjectItem(
        id: 'group_c_prelims_bhugol',
        title: 'Geography',
        subtitle: 'Uploaded Group C Geography',
        iconName: 'public',
        order: 0,
        examId: kGroupCPrelimsExamId,
        stageId: kExamStagePrelims,
        paperId: kGroupCPrelimsPaper,
      );
      await firestore
          .collection('exams')
          .doc(kGroupCPrelimsExamId)
          .set(ExamItem.groupCPrelims().toMap());
      final subjectData = subject.toMap()
        ..remove('examId')
        ..remove('stageId')
        ..remove('paperId')
        ..remove('published');
      await firestore.collection('subjects').doc(subject.id).set(subjectData);
      final chapter = ChapterItem(
        id: 'legacy-geography-chapter',
        subjectId: subject.id,
        title: 'Existing Firestore Geography Chapter',
        order: 0,
        examId: kGroupCPrelimsExamId,
      );
      await firestore
          .collection('chapters')
          .doc(chapter.id)
          .set(
            chapter.toMap()
              ..remove('examId')
              ..remove('published'),
          );
      final note =
          NoteItem(
              id: 'legacy-geography-note',
              subjectId: subject.id,
              chapterId: chapter.id,
              importantPoints: const ['Existing printable note'],
              revisionSummary: const [],
              examId: kGroupCPrelimsExamId,
              title: 'Existing Geography Note',
              contentMarkdown: 'Existing note content',
            ).toMap()
            ..remove('examId')
            ..remove('published')
            ..remove('status');
      await firestore
          .collection('notes')
          .doc('legacy-geography-note')
          .set(note);
      await firestore.collection('mcqs').doc('legacy-geography-mcq').set({
        'setTitle': 'Existing Geography MCQ Set',
        'subject': 'Geography',
        'subjectId': subject.id,
        'chapterId': chapter.id,
        'question': 'Existing topic MCQ?',
        'options': ['One', 'Two'],
        'correctIndex': 1,
        'explanation': 'Existing answer',
        'order': 0,
      });
      await TestRepository(firestore: firestore).add(
        TestItem(
          id: '',
          title: 'Existing Geography Subject Test',
          subtitle: '',
          durationSeconds: 600,
          correctMarks: 1,
          negativeMarks: 0,
          questions: const [
            TestQuestion(
              question: 'Existing subject test question?',
              options: ['A', 'B'],
              correctIndex: 0,
              explanation: 'Answer',
            ),
          ],
          order: 0,
          examId: kGroupCPrelimsExamId,
          subjectId: subject.id,
          chapterId: chapter.id,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(repository: course, uid: 'student'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('३०-दिवस प्लॅन (30-Day Plan)'), findsOneWidget);
      expect(find.text('विषयनिहाय (Subject-Wise)'), findsOneWidget);

      await tester.tap(find.text('Day 1 · Geography Part 1'));
      await tester.pumpAndSettle();
      expect(find.text('Existing Firestore Geography Chapter'), findsOneWidget);
      expect(find.text('Printable Notes'), findsOneWidget);
      expect(find.text('Topic MCQ / PYQ'), findsOneWidget);
      expect(find.text('Topic Tests'), findsOneWidget);
      await tester.tap(find.text('Topic MCQ / PYQ'));
      await tester.pumpAndSettle();
      expect(find.text('Existing Geography MCQ Set'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Topic Tests'));
      await tester.pumpAndSettle();
      expect(find.text('Existing Geography Subject Test'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      final uploadedTests = await firestore.collection('tests').get();
      for (final doc in uploadedTests.docs) {
        await doc.reference.delete();
      }
      await tester.pumpAndSettle();
      expect(find.text('Topic Tests'), findsNothing);
      await tester.ensureVisible(find.text('Day 2 · Geography Part 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 2 · Geography Part 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Subject Test 1 of 2'), findsOneWidget);

      await tester.tap(find.text('विषयनिहाय (Subject-Wise)'));
      await tester.pumpAndSettle();
      expect(find.text('Geography'), findsOneWidget);
      expect(find.text('Subject / Mock Tests'), findsOneWidget);
      await tester.tap(find.text('Geography').last);
      await tester.pumpAndSettle();
      expect(find.text('Existing Firestore Geography Chapter'), findsOneWidget);
    },
  );

  testWidgets('course uploader content appears in Subject-Wise and tests', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final crash = CrashCourseRepository(firestore: firestore);
    await firestore
        .collection('exams')
        .doc(kGroupCPrelimsExamId)
        .set(ExamItem.groupCPrelims().toMap());
    const question = TestQuestion(
      question: 'Course uploaded question?',
      options: ['A', 'B'],
      correctIndex: 1,
      explanation: 'Course answer',
      subjectId: 'group_c_prelims_bhugol',
      subjectTitle: 'Geography',
    );
    await crash.saveNote(
      subjectId: 'geography',
      subjectTitle: 'Geography',
      subjectOrder: 0,
      title: 'Uploaded Geography Notes',
      chapterTitle: 'Course-only Geography Chapter',
      markdown: 'Course-only printable content',
      pdfUrl: '',
      pdfFileName: '',
      isFreePreview: true,
      practiceQuestions: const [question],
    );
    await crash.saveMcqTest(
      id: 'course-geography-test',
      subjectId: 'geography',
      subjectTitle: 'Geography',
      subjectOrder: 0,
      test: const TestItem(
        id: 'course-geography-test',
        title: 'Course Geography Subject Test',
        subtitle: '',
        durationSeconds: 600,
        correctMarks: 1,
        negativeMarks: 0,
        questions: [question],
        order: 0,
        examId: kGroupCPrelimsExamId,
        subjectId: 'geography',
      ),
      isFreePreview: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SubjectNotesScreen(
          examId: kGroupCPrelimsExamId,
          stageId: kExamStagePrelims,
          paperId: kGroupCPrelimsPaper,
          repository: NotesRepository(firestore: firestore),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('भूगोल'), findsOneWidget);
    expect(find.textContaining('No published subjects yet'), findsNothing);
    await tester.tap(find.text('भूगोल'));
    await tester.pumpAndSettle();
    expect(find.text('Course-only Geography Chapter'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('mock-tests'),
        home: MockTestsScreen(
          title: 'Subject & Mock Tests',
          examId: kGroupCPrelimsExamId,
          repository: TestRepository(firestore: firestore),
          crashCourseRepository: crash,
          includeAllCrashCourseSubjects: true,
          attempts: TestAttemptProgressRepository(
            firestore: firestore,
            uid: 'student',
          ),
          uid: 'student',
          canAccessPaidContent: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Course Geography Subject Test'), findsOneWidget);
  });

  testWidgets(
    'permission-denied progress falls back to 0% without hiding a day card',
    (tester) async {
      final firestore = FakeFirebaseFirestore();
      final repository = _PermissionDeniedProgressRepository(firestore);
      await repository.startCourse('student');
      await _grantMission(firestore, 'student');
      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(
            repository: repository,
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 1 · Geography Part 1'));
      await tester.pumpAndSettle();

      expect(find.textContaining('0 / 0 complete · 0%'), findsOneWidget);
      expect(find.textContaining('Could not load day progress'), findsNothing);
      expect(
        find.text('No uploaded chapters are assigned to this day yet.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unauthenticated users get default day progress without blocking',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final firestore = FakeFirebaseFirestore();
      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(
            repository: GroupCRevisionCourseRepository(firestore: firestore),
            uid: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in to enroll in this course.'), findsNothing);
      await tester.ensureVisible(find.text('Day 1 · Geography Part 1'));
      await tester.tap(find.text('Day 1 · Geography Part 1'));
      await tester.pumpAndSettle();

      expect(find.textContaining('0 / 0 complete · 0%'), findsOneWidget);
      expect(
        find.text('No uploaded chapters are assigned to this day yet.'),
        findsOneWidget,
      );
    },
  );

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
      await _grantMission(firestore, 'student');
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
      await crash.course
          .collection('subjects')
          .doc('geography')
          .collection('chapters')
          .doc('geography_upload')
          .set({'title': 'Geography uploaded chapter', 'order': 0});
      await crash.course
          .collection('subjects')
          .doc('history')
          .collection('chapters')
          .doc('history_upload')
          .set({'title': 'History uploaded chapter', 'order': 0});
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
        ('Day 1 · Geography Part 1', 'Geography uploaded chapter'),
        ('Day 9 · History Part 1', 'History uploaded chapter'),
      ]) {
        await tester.tap(find.text(day));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(title));
        expect(find.text(title), findsOneWidget);
        await tester.tap(find.text('Printable Notes').first);
        await tester.pumpAndSettle();
        expect(find.text('Uploaded chapter content'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Day 2 · Geography Part 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open Subject Test 1'));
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
      await tester.tap(find.text('Day 4 · Geography Part 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open Subject Test 2').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('GM2'), findsOneWidget);
      expect(find.text('Existing slot test'), findsNothing);
      expect(find.textContaining('HM1'), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 12 · History Part 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open Subject Test 2').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('HM1'), findsOneWidget);
      expect(find.textContaining('GM2'), findsNothing);
    },
  );

  testWidgets('revision tests require an explicit free preview or enrollment', (
    tester,
  ) async {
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
    await tester.tap(find.text('Day 2 · Geography Part 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open Subject Test 1'));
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
    expect(find.text('Preview question?'), findsNothing);
    final uploaded = await crash.mcqTests(subject.id).get();
    await crash.setMcqTestFreePreview(
      subject.id,
      uploaded.docs.single.id,
      true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('GM1'));
    await tester.pumpAndSettle();
    expect(find.text('Preview question?'), findsOneWidget);
  });

  test('Mission 24 Jan has the exact 30-day milestones and tests', () {
    final days = groupCRevisionCourseDays;
    expect(days, hasLength(kGroupCRevisionCourseLength));
    expect(
      days.map((day) => day.day),
      List<int>.generate(kGroupCRevisionCourseLength, (i) => i + 1),
    );
    expect(
      kGroupCRevisionCourseTitle,
      'Mission 24 Jan: 30-Days Smart Revision',
    );
    expect(kGroupCRevisionCoursePrice, 99);
    expect(
      days
          .where(
            (day) =>
                day.activity == GroupCRevisionActivity.study &&
                day.testNumber != null,
          )
          .map((day) => day.day),
      [2, 4, 6, 7, 10, 12, 14, 15, 18, 20, 22, 23, 24, 25],
    );
    expect(
      days
          .where((day) => day.activity == GroupCRevisionActivity.weaknessRepair)
          .map((day) => day.day),
      [8, 16, 26],
    );
    expect(
      days
          .where((day) => day.activity == GroupCRevisionActivity.fullLengthMock)
          .map((day) => day.day),
      [27, 28, 29],
    );
    expect(days[7].title, contains('Geography + Polity'));
    expect(days[15].title, contains('History + Economics'));
    expect(days[25].title, contains('Science + Aptitude + Current Affairs'));
    expect(days[26].title, contains('Mock 1'));
    expect(days[26].title, contains('CBT'));
    expect(days[29].title, contains('Red-Zone Mistake Book'));
    expect(
      days.where(
        (day) =>
            day.activity == GroupCRevisionActivity.study &&
            day.testNumber != null,
      ),
      hasLength(14),
    );
  });

  test(
    'all seven uploaded subjects split large ordered chapter sets without loss',
    () {
      final chapterCounts = [0, 1, 2, 7, 35, 80, 121];
      for (
        var subjectIndex = 0;
        subjectIndex < kGroupCRevisionSubjects.length;
        subjectIndex++
      ) {
        final subject = kGroupCRevisionSubjects[subjectIndex];
        final count = chapterCounts[subjectIndex];
        final chapters = [
          for (var index = 0; index < count; index++)
            CrashCourseItem(
              id: 'subject_${subject.courseSubjectId}_chapter_$index',
              title: 'Chapter $index',
              order: index,
              section: subject.courseSubjectId == 'aptitude'
                  ? (index < (count + 1) ~/ 2 ? 'maths' : 'reasoning')
                  : null,
            ),
        ];
        final scheduleDays = groupCRevisionCourseDays
            .where(
              (day) =>
                  day.subject?.courseSubjectId == subject.courseSubjectId &&
                  day.activity == GroupCRevisionActivity.study,
            )
            .toList();
        final assigned = [
          for (final day in scheduleDays)
            ...groupCRevisionChaptersForDay(
              day: day,
              orderedChapters: chapters,
            ),
        ];
        expect(
          assigned.map((chapter) => chapter.id).toList(),
          chapters.map((chapter) => chapter.id).toList(),
          reason:
              '${subject.courseSubjectId}: no chapter may be dropped or reordered',
        );
        expect(
          assigned.map((chapter) => chapter.id).toSet(),
          hasLength(chapters.length),
          reason: '${subject.courseSubjectId}: chapters must not be duplicated',
        );
        final allocationTypes = scheduleDays
            .map((day) => day.allocation)
            .toSet();
        for (final allocation in allocationTypes) {
          final allocatedDays = scheduleDays
              .where((day) => day.allocation == allocation)
              .toList();
          if (allocatedDays.length < 2) continue;
          final allocations = allocatedDays
              .map(
                (day) => groupCRevisionChaptersForDay(
                  day: day,
                  orderedChapters: chapters,
                ).length,
              )
              .toList();
          expect(
            allocations.reduce((a, b) => a > b ? a : b) -
                allocations.reduce((a, b) => a < b ? a : b),
            lessThanOrEqualTo(1),
            reason: '${subject.courseSubjectId}: $allocation must be balanced',
          );
        }
      }
    },
  );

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
      day: 8,
      dateKey: '2026-12-01',
      weakness: weakness,
    );
    expect(revision.first.type, DailyPlanTaskType.revision);
    expect(revision.last.type, DailyPlanTaskType.practiceMcq);
    expect(revision.last.chapterId, 'geo_rivers');
    expect(revision.last.priority, greaterThanOrEqualTo(80));
    expect(revision.last.topic, contains('Maharashtra Rivers'));

    final noSignals = groupCRevisionTasksForDay(
      day: 8,
      dateKey: '2026-12-01',
      weakness: const WeaknessSnapshot(signals: []),
    ).single;
    expect(noSignals.type, DailyPlanTaskType.revision);
    expect(noSignals.topic, contains('Weakness Repair Day 1'));
  });

  test('enrollment date is created once and stays user-scoped', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = GroupCRevisionCourseRepository(firestore: firestore);
    final first = await repository.startCourse(
      'student-a',
      now: DateTime(2026, 12, 1, 18),
    );
    await _grantMission(firestore, 'student-a');
    final second = await repository.startCourse(
      'student-a',
      now: DateTime(2026, 12, 5),
    );
    expect(first.startedAt, DateTime(2026, 12, 1));
    expect(second.startedAt, first.startedAt);
    expect(second.dayNumber(DateTime(2026, 12, 3)), 3);
    expect(second.dayDate(1), DateTime(2026, 12, 1));
    expect(second.dayDate(30), DateTime(2026, 12, 30));
    expect(second.isCompleteAt(DateTime(2026, 12, 30)), isFalse);
    expect(second.isCompleteAt(DateTime(2026, 12, 31)), isTrue);
    await repository.setDayChecklistItem(
      uid: 'student-a',
      day: 1,
      itemId: 'chapter:geography-1',
      complete: true,
    );
    expect(
      await repository.watchDayChecklist('student-a', 1).first,
      contains('chapter:geography-1'),
    );
    expect(await repository.watchDayChecklist('', 1).first, isEmpty);
    await repository.setDayChecklistItem(
      uid: 'student-a',
      day: 1,
      itemId: 'chapter:geography-1',
      complete: false,
    );
    expect(await repository.watchDayChecklist('student-a', 1).first, isEmpty);
    final userProgress = firestore
        .collection('users')
        .doc('student-a')
        .collection('revisionCourses')
        .doc(kGroupCRevisionCourseId);
    expect(
      (await userProgress.collection('dayProgress').doc('1').get()).exists,
      isTrue,
    );
    expect(
      (await firestore
              .collection('students')
              .doc('student-a')
              .collection('revisionCourses')
              .doc(kGroupCRevisionCourseId)
              .collection('dayProgress')
              .get())
          .docs,
      isEmpty,
    );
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
      await _grantMission(firestore, 'student-a');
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
        now: DateTime(2026, 12, 2),
        save: true,
      );
      final task = plan.tasks.singleWhere(
        (item) => isGroupCRevisionCourseTask(item),
      );
      expect(task.topic, 'Geography — Subject Test 1 of 2');
      expect(
        plan.adaptationNotes.join(' '),
        contains(kGroupCRevisionCourseTitle),
      );
      expect(
        (await progress.getDailyPlan(
          'student-a',
          dateKey: '2026-12-02',
        ))?.tasks.any(isGroupCRevisionCourseTask),
        isTrue,
      );
    },
  );

  test(
    'planner includes uploaded chapters, weakest topics and daily MCQs',
    () async {
      final firestore = FakeFirebaseFirestore();
      final progress = StudentProgressRepository(firestore: firestore);
      final course = GroupCRevisionCourseRepository(firestore: firestore);
      final crash = CrashCourseRepository(firestore: firestore);
      await course.startCourse('student-a', now: DateTime(2026, 12, 1));
      await _grantMission(firestore, 'student-a');
      for (var i = 0; i < 5; i++) {
        await crash.course
            .collection('subjects')
            .doc('geography')
            .collection('chapters')
            .doc('uploaded_$i')
            .set({'title': 'Uploaded chapter $i', 'order': i});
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
        weakness: _FixedWeakness(
          const WeaknessSnapshot(
            signals: [
              WeakTopicSignal(
                label: 'Third',
                scorePercent: 55,
                source: 'mcq',
                subjectId: 's',
                chapterId: '3',
              ),
              WeakTopicSignal(
                label: 'First',
                scorePercent: 10,
                source: 'mcq',
                subjectId: 's',
                chapterId: '1',
              ),
              WeakTopicSignal(
                label: 'Second',
                scorePercent: 30,
                source: 'mcq',
                subjectId: 's',
                chapterId: '2',
              ),
            ],
          ),
        ),
        progress: progress,
        profiles: ProfileRepository(firestore: firestore),
        groupCRevisionCourse: course,
      );
      final plan = await service.generate(
        uid: 'student-a',
        prefs: const PlannerPrefs(
          targetExam: 'MPSC Combine Group C Prelims',
          examDate: '',
          dailyHours: 1,
        ),
        now: DateTime(2026, 12, 1),
      );
      expect(
        plan.tasks
            .where((t) => t.reason == 'Group C course chapter')
            .map((t) => t.topic),
        ['Uploaded chapter 0', 'Uploaded chapter 1'],
      );
      expect(
        plan.tasks.where((t) => t.reason == 'Weak topic').map((t) => t.topic),
        ['First', 'Second'],
      );
      expect(
        plan.tasks.where((t) => t.type == DailyPlanTaskType.practiceMcq),
        hasLength(1),
      );
    },
  );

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

  test(
    'legacy Group C tests without examId or published remain visible',
    () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('tests').doc('legacy-geography-test').set({
        'title': 'Legacy Geography Test',
        'subtitle': '',
        'durationSeconds': 600,
        'correctMarks': 1,
        'negativeMarks': 0,
        'questions': [],
        'order': 0,
        'subjectId': 'group_c_prelims_bhugol',
      });

      final tests = await TestRepository(
        firestore: firestore,
      ).watchPublished(examId: kGroupCPrelimsExamId).first;

      expect(tests.map((test) => test.title), ['Legacy Geography Test']);
    },
  );

  test('revision-course rules restrict access to the owner and admins', () {
    final rules = File(
      'firestore.rules',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    final match = RegExp(
      r'match /revisionCourses/\{courseId\} \{([\s\S]*?)\n\s*\}',
    ).firstMatch(rules);
    expect(match, isNotNull);
    final block = match!.group(1)!;
    expect(block, contains('allow read: if isOwner(uid) || isAdmin();'));
    expect(block, contains('allow write: if isAdmin();'));
    final usersBlock = RegExp(
      r'match /users/\{uid\} \{([\s\S]*?)\n\s*\n\s*match /students/',
    ).firstMatch(rules);
    expect(usersBlock, isNotNull);
    expect(
      usersBlock!.group(1),
      contains(
        'match /revisionCourses/{courseId}/dayProgress/{dayId} {\n'
        '        allow read, write: if isOwner(uid);',
      ),
    );
  });
}
