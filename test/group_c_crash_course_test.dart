import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_crash_course_seeder.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_free_demo_seeder.dart';
import 'package:mpsc_combine_ai/admin/seed/mpsc_curriculum_seeder.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/theme/app_theme.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';

void main() {
  testWidgets('Android offer appears only without paid course access', (
    tester,
  ) async {
    final repository = CrashCourseRepository(firestore: FakeFirebaseFirestore());

    await tester.pumpWidget(MaterialApp(
      home: GroupCCrashCourseScreen(
        repository: repository,
        uid: 'student',
        canAccessPaidContent: (_) async => false,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: GroupCCrashCourseScreen(
        repository: repository,
        uid: 'student',
        canAccessPaidContent: (_) async => true,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('course offer stays hidden when access verification fails', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: GroupCCrashCourseScreen(
        repository: CrashCourseRepository(firestore: FakeFirebaseFirestore()),
        uid: 'student',
        canAccessPaidContent: (_) async => throw StateError('unavailable'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsNothing);
    expect(find.text('Could not verify course enrollment.'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('course offer stays hidden on non-Android platforms', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: GroupCCrashCourseScreen(
        repository: CrashCourseRepository(firestore: FakeFirebaseFirestore()),
        uid: 'student',
        canAccessPaidContent: (_) async => false,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('regular MCQ documents round-trip explicit preview metadata', () {
    final item = McqItem.fromMap(const {
      'question': 'Question',
      'options': ['A', 'B'],
      'correctIndex': 0,
      'isFreePreview': true,
    }, 'mcq');
    expect(item.isFreePreview, isTrue);
    expect(item.copyWith(isFreePreview: false).isFreePreview, isFalse);
    expect(item.toMap()['isFreePreview'], isTrue);
    expect(
      McqItem.fromMap(const {
        'question': 'Legacy',
        'options': [],
        'correctIndex': 0,
      }, 'legacy').isFreePreview,
      isFalse,
    );
  });

  test('flattened course MCQs retain explicit parent preview flags', () async {
    final firestore = FakeFirebaseFirestore();
    final course = CrashCourseRepository(firestore: firestore);
    final repository = McqRepository(
      firestore: firestore,
      includeGroupCCourseContent: true,
    );
    await course.saveNote(
      id: 'free-note',
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      title: 'Free note',
      markdown: 'Content',
      pdfUrl: '',
      pdfFileName: '',
      isFreePreview: true,
      practiceQuestions: const [
        TestQuestion(
          question: 'Note question',
          options: ['A', 'B'],
          correctIndex: 0,
          explanation: '',
        ),
      ],
    );
    await course.saveMcqTest(
      id: 'paid-test',
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      isFreePreview: false,
      test: TestItem(
        id: 'paid-test',
        title: 'Paid test',
        subtitle: '',
        durationSeconds: 60,
        correctMarks: 1,
        negativeMarks: 0,
        order: 0,
        questions: const [
          TestQuestion(
            question: 'Test question',
            options: ['A', 'B'],
            correctIndex: 0,
            explanation: '',
          ),
        ],
      ),
    );

    final questions = await repository
        .watchForSubjectId('group_c_starter_polity')
        .firstWhere((items) => items.length == 2);
    expect(
      questions
          .singleWhere((item) => item.question == 'Note question')
          .isFreePreview,
      isTrue,
    );
    expect(
      questions
          .singleWhere((item) => item.question == 'Test question')
          .isFreePreview,
      isFalse,
    );
  });

  test('free demo seeding is idempotent and preserves edits', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    expect(await seedGroupCFreeDemo(firestore: firestore), 4);
    final module = repository.course
        .collection('subjects')
        .doc(groupCFreeDemoId);
    final note = module.collection('revisionNotes').doc('revision_note');
    final test = module.collection('mcqTests').doc('mini_practice');
    expect((await module.get()).data()?['isFreeDemo'], isTrue);
    expect(
      (await repository.watchPublishedMcqTests(groupCFreeDemoId).first)
          .single
          .test
          .questions,
      hasLength(10),
    );
    await note.update({'title': 'Admin edit'});
    await test.update({'subtitle': 'Admin edit'});
    expect(await seedGroupCFreeDemo(firestore: firestore), 0);
    expect((await note.get()).data()?['title'], 'Admin edit');
    expect((await test.get()).data()?['subtitle'], 'Admin edit');
  });

  testWidgets('demo items remain accessible without inheriting parent access', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    await seedGroupCFreeDemo(firestore: firestore);
    final module = repository.course
        .collection('subjects')
        .doc(groupCFreeDemoId);
    await module.collection('revisionNotes').doc('child').set({
      'subjectId': groupCFreeDemoId,
      'title': 'Child note',
      'markdown': 'Child content',
      'order': 2,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCCrashCourseScreen(
          repository: repository,
          uid: 'student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text(groupCFreeDemoTitle)).dy,
      lessThan(tester.getTopLeft(find.text('Polity')).dy),
    );
    await tester.tap(find.text(groupCFreeDemoTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Child note'));
    await tester.pumpAndSettle();
    expect(find.text('Child content'), findsNothing);
    expect(find.byType(PlayCourseOffer), findsOneWidget);
  });

  testWidgets('individual free demo note opens but paid note stays locked', (
    tester,
  ) async {
    var paidAccess = false;
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    for (final (id, isDemo) in [
      ('free', true),
      ('paid', false),
      ('chapter', false),
    ]) {
      await repository.saveNote(
        id: id,
        subjectId: 'polity',
        subjectTitle: 'Polity',
        subjectOrder: 0,
        title: '$id note',
        markdown: '$id content',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: false,
        isFreeDemo: isDemo,
      );
    }
    await repository.course
        .collection('subjects')
        .doc('polity')
        .collection('chapters')
        .doc('demo')
        .set({'title': 'Demo chapter', 'order': 1, 'isFreeDemo': true});
    await repository.revisionNotes('polity').doc('chapter').update({
      'chapterId': 'demo',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCCrashCourseScreen(
          repository: repository,
          uid: 'student',
          canAccessPaidContent: (_) async => paidAccess,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Polity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('free note'));
    await tester.pumpAndSettle();
    expect(find.text('free content'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('chapter note'));
    await tester.pumpAndSettle();
    expect(find.text('chapter content'), findsNothing);
    expect(find.byType(PlayCourseOffer), findsOneWidget);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('paid note'));
    await tester.tap(find.text('paid note'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsOneWidget);
    expect(find.text('paid content'), findsNothing);
    paidAccess = true;
    tester.widget<PlayCourseOffer>(find.byType(PlayCourseOffer)).onVerified!();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('paid note'));
    await tester.pumpAndSettle();
    expect(find.text('paid content'), findsOneWidget);
  });

  test(
    'isolated seed is repeatable and preserves existing documents',
    () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('subjects').doc('curriculum').set({
        'title': 'Existing',
      });
      await firestore.collection('chapters').doc('curriculum').set({
        'title': 'Existing',
      });
      await firestore.collection('ragChunks').doc('existing').set({
        'text': 'unchanged',
      });

      final first = await seedGroupCCrashCourse(firestore: firestore);
      expect(first.created, 88);
      expect(first.existing, 0);
      final repository = CrashCourseRepository(firestore: firestore);
      expect(repository.course.path, 'crashCourses/group_c');
      expect(
        (await repository.course.get()).data()?['title'],
        kGroupCRevisionCourseTitle,
      );
      expect((await repository.course.get()).data()?['sellingPrice'], 99);
      final subjects = await repository.subjects().first;
      expect(subjects.map((subject) => subject.id), [
        'history',
        'polity',
        'economy',
        'science',
        'current_affairs',
        'aptitude',
        'geography',
      ]);
      for (final subject in subjects) {
        final chapters = await repository.chapters(subject.id).first;
        expect(chapters, hasLength(3));
        for (final chapter in chapters) {
          expect(
            await repository.topics(subject.id, chapter.id).first,
            isNotEmpty,
          );
        }
      }
      expect(
        await repository.topics('history', 'modern_india').first,
        hasLength(2),
      );
      final edited = repository.course.collection('subjects').doc('history');
      final deleted = edited
          .collection('chapters')
          .doc('modern_india')
          .collection('topics')
          .doc('congress');
      await edited.update({'title': 'Admin edit'});
      await deleted.delete();

      final second = await seedGroupCCrashCourse(firestore: firestore);
      expect(second.created, 1);
      expect(second.existing, 87);
      expect((await edited.get()).data()?['title'], 'Admin edit');
      expect((await deleted.get()).exists, isTrue);
      expect((await firestore.collection('subjects').get()).docs, hasLength(1));
      expect((await firestore.collection('chapters').get()).docs, hasLength(1));
      expect(
        (await firestore.collection('ragChunks').doc('existing').get()).data(),
        {'text': 'unchanged'},
      );
    },
  );

  test('upgrade preserves all original course documents', () async {
    final firestore = FakeFirebaseFirestore();
    final course = CrashCourseRepository(firestore: firestore).course;
    final original = <String, Map<String, dynamic>>{
      '': {'title': 'Admin course edit'},
      'subjects/history': {'title': 'Admin history edit', 'order': 0},
      'subjects/history/chapters/modern_india': {
        'title': 'आधुनिक भारत',
        'order': 0,
      },
      'subjects/history/chapters/modern_india/topics/congress': {
        'title': 'Admin topic edit',
        'order': 0,
      },
      'subjects/history/chapters/modern_india/topics/quit_india': {
        'title': 'भारत छोडो आंदोलन',
        'order': 1,
      },
      'subjects/polity': {'title': 'राज्यशास्त्र', 'order': 1},
      'subjects/polity/chapters/constitution': {
        'title': 'भारतीय संविधान',
        'order': 0,
      },
      'subjects/polity/chapters/constitution/topics/commencement': {
        'title': 'भारतीय संविधान अंमलात येणे',
        'order': 0,
      },
      'subjects/polity/chapters/constitution/topics/drafting_committee': {
        'title': 'संविधानाची मसुदा समिती',
        'order': 1,
      },
      'subjects/economy': {'title': 'अर्थव्यवस्था', 'order': 2},
      'subjects/economy/chapters/banking': {
        'title': 'भारतीय बँकिंग',
        'order': 0,
      },
      'subjects/economy/chapters/banking/topics/rbi_establishment': {
        'title': 'भारतीय रिझर्व्ह बँकेची स्थापना',
        'order': 0,
      },
      'subjects/economy/chapters/banking/topics/monetary_policy': {
        'title': 'भारतीय रिझर्व्ह बँक आणि चलनविषयक धोरण',
        'order': 1,
      },
      'subjects/science': {'title': 'सामान्य विज्ञान', 'order': 3},
      'subjects/science/chapters/biology': {
        'title': 'मूलभूत जीवशास्त्र',
        'order': 0,
      },
      'subjects/science/chapters/biology/topics/photosynthesis': {
        'title': 'वनस्पतींमधील प्रकाशसंश्लेषण',
        'order': 0,
      },
      'subjects/science/chapters/biology/topics/circulation': {
        'title': 'हृदय आणि रक्ताभिसरण',
        'order': 1,
      },
    };
    for (final entry in original.entries) {
      final ref = entry.key.isEmpty
          ? course
          : firestore.doc('${course.path}/${entry.key}');
      await ref.set(entry.value);
    }

    final result = await seedGroupCCrashCourse(firestore: firestore);
    expect(result.created, 71);
    expect(result.existing, 17);
    for (final entry in original.entries) {
      final ref = entry.key.isEmpty
          ? course
          : firestore.doc('${course.path}/${entry.key}');
      expect((await ref.get()).data(), entry.value);
    }
    final repeat = await seedGroupCCrashCourse(firestore: firestore);
    expect(repeat.created, 0);
    expect(repeat.existing, 88);
  });

  test('existing seeded curriculum is unchanged', () async {
    final firestore = FakeFirebaseFirestore();
    await seedMpscCurriculumStructure(
      repository: NotesRepository(firestore: firestore),
    );
    Future<Map<String, Map<String, dynamic>>> snapshot(
      String collection,
    ) async {
      final documents = await firestore.collection(collection).get();
      return {for (final doc in documents.docs) doc.id: doc.data()};
    }

    final subjects = await snapshot('subjects');
    final chapters = await snapshot('chapters');
    final exams = await snapshot('exams');
    expect(chapters.length, greaterThanOrEqualTo(144));
    await seedGroupCCrashCourse(firestore: firestore);
    expect(await snapshot('subjects'), subjects);
    expect(await snapshot('chapters'), chapters);
    expect(await snapshot('exams'), exams);
  });

  testWidgets('Group C course card is available while AI feature is disabled', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    await seedGroupCCrashCourse(firestore: firestore);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCCrashCourseCard(
            repository: CrashCourseRepository(firestore: firestore),
          ),
        ),
      ),
    );
    expect(enableAiVideoFeature, isFalse);
    expect(find.text(kGroupCRevisionCourseTitle), findsOneWidget);
    await tester.tap(find.text(kGroupCRevisionCourseTitle));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets('subject tabs have readable contrast and ordered notes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(theme.brightness),
          theme: theme,
          home: GroupCCrashCourseScreen(
            repository: CrashCourseRepository(
              firestore: FakeFirebaseFirestore(),
            ),
            uid: 'student-1',
            canAccessPaidContent: (_) async => false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      final tabs = tester.widget<HeaderTabBar>(find.byType(HeaderTabBar));
      expect(tabs.labels.map((tab) => (tab as Text).data), [
        'PYQ Videos',
        'Revision Notes',
        'PYQ Questions',
        'MCQ Tests',
      ]);
      expect(find.text('Chapters'), findsNothing);
      expect(
        find.byTooltip('Chapter topics'),
        enableAiVideoFeature ? findsOneWidget : findsNothing,
      );
      // Tab labels sit in white boxes, so they must contrast with white.
      double contrast(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        return (la > lb ? la + 0.05 : lb + 0.05) /
            (la > lb ? lb + 0.05 : la + 0.05);
      }

      expect(
        contrast(HeaderTabBar.textColor, Colors.white),
        greaterThanOrEqualTo(4.5),
      );
      await tester.tap(find.text('Revision Notes'));
      await tester.pumpAndSettle();
      expect(find.text(kGroupCHistoryChapters[0]), findsOneWidget);
      expect(find.text(kGroupCHistoryChapters[1]), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(kGroupCHistoryChapters[1])).dy,
        greaterThan(tester.getTopLeft(find.text(kGroupCHistoryChapters[0])).dy),
      );
      await tester.tap(find.text('MCQ Tests'));
      await tester.pumpAndSettle();
      expect(
        find.text('या विषयाच्या सराव चाचण्या लवकरच अपलोड होतील.'),
        findsOneWidget,
      );
    }
  });

  testWidgets('an unseeded course shows the syllabus and empty state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GroupCCrashCourseScreen(
          repository: CrashCourseRepository(firestore: FakeFirebaseFirestore()),
          uid: 'student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('या विषयाचे व्हिडिओ लवकरच अपलोड होतील.'), findsOneWidget);
  });

  test('malformed subject documents surface an error from Firestore', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    await repository.course.collection('subjects').doc('bad').set({
      'title': '',
      'order': 0,
    });
    await expectLater(repository.subjects().first, throwsFormatException);
  });

  test('seed reports denied reads instead of succeeding', () async {
    final firestore = FakeFirebaseFirestore(
      securityRules: '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read: if false;
      allow write: if false;
    }
  }
}''',
    );
    await expectLater(
      seedGroupCCrashCourse(firestore: firestore),
      throwsException,
    );
  });

  test(
    'course rules restrict writes to admins and reads to signed-in users',
    () {
      final rules = File('firestore.rules').readAsStringSync();
      final alternateStart = rules.indexOf(
        'match /group_c_crash_courses/{document=**}',
      );
      final start = rules.indexOf('match /crashCourses/group_c');
      final end = rules.indexOf('\n    match /chapters/', start);
      expect(alternateStart, greaterThanOrEqualTo(0));
      expect(start, greaterThan(alternateStart));
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final alternate = rules.substring(alternateStart, start);
      expect(alternate, contains('hasGroupCEntitlement()'));
      expect(alternate, contains('isExplicitlyFree()'));
      expect(alternate, contains('allow write: if isAdmin();'));
      final course = rules.substring(start, end);
      expect(course, contains('hasGroupCEntitlement()'));
      expect(course, contains('isExplicitlyFree()'));
      expect(
        RegExp(r'allow write: if isAdmin\(\);').allMatches(course),
        hasLength(7),
      );
      expect(course, contains('match /pyqVideos/{videoId}'));
      expect(course, contains('match /revisionNotes/{noteId}'));
      expect(course, contains('match /mcqTests/{testId}'));
    },
  );
}
