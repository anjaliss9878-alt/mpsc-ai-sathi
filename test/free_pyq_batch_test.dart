import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/group_c_course_upload_screen.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_year_pyq_parser.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_video_player_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/content_translator_service.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lesson_progress_repository.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/mistake_book_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/utils/pyq_subjects.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
import 'package:mpsc_combine_ai/widgets/free_pyq_batch_home_card.dart';
import 'package:mpsc_combine_ai/widgets/home_featured_cards.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryPyqRepository extends Fake implements PyqRepository {
  _MemoryPyqRepository(this.items) : _firestore = FakeFirebaseFirestore();

  final List<PyqItem> items;
  final FakeFirebaseFirestore _firestore;
  int watchCount = 0;

  @override
  FakeFirebaseFirestore get firestore => _firestore;

  @override
  Stream<List<PyqItem>> watchPublished() {
    watchCount++;
    return Stream.value(items);
  }
}

class _MemoryPyqVideoRepository extends Fake implements PyqVideoRepository {
  _MemoryPyqVideoRepository(this.items) : _firestore = FakeFirebaseFirestore();

  final List<PyqVideoItem> items;
  final FakeFirebaseFirestore _firestore;

  @override
  FakeFirebaseFirestore get firestore => _firestore;

  @override
  Stream<List<PyqVideoItem>> watchPublished() => Stream.value(items);
}

class _RecordingTestResultRepository extends Fake
    implements TestResultRepository {
  List<QuestionResult>? savedQuestions;
  bool? recordMistakes;

  @override
  Future<void> savePracticeAttempt({
    required String title,
    required List<QuestionResult> questionResults,
    String kind = 'mcq',
    String subjectId = '',
    String chapterId = '',
    DateTime? completedAt,
    bool recordMistakes = true,
  }) async {
    savedQuestions = questionResults;
    this.recordMistakes = recordMistakes;
  }
}

class _PersistingTestResultRepository extends Fake implements TestResultRepository {
  _PersistingTestResultRepository(this.progress);
  final StudentProgressRepository progress;

  @override
  Future<void> savePracticeAttempt({
    required String title,
    required List<QuestionResult> questionResults,
    String kind = 'mcq',
    String subjectId = '',
    String chapterId = '',
    DateTime? completedAt,
    bool recordMistakes = true,
  }) async {
    final attempted = questionResults.where((q) => q.isAttempted).length;
    final correct = questionResults.where((q) => q.isCorrect).length;
    await progress.saveTestAttempt(
      'student',
      TestResult(
        testTitle: title,
        dateTime: completedAt ?? DateTime.now(),
        totalQuestions: questionResults.length,
        attempted: attempted,
        correct: correct,
        wrong: attempted - correct,
        score: correct.toDouble(),
        maxScore: questionResults.length.toDouble(),
        percentage: 0,
        timeTakenSeconds: 0,
        questionResults: questionResults,
      ),
      kind: kind,
      subjectId: subjectId,
      chapterId: chapterId,
      recordMistakes: recordMistakes,
    );
  }
}

PyqItem _pyq({
  required String id,
  required String subject,
  required int year,
  required int order,
}) => PyqItem(
  id: id,
  title: id,
  subtitle: '',
  fileUrl: '',
  order: order,
  year: year,
  examName: 'MPSC Combine',
  question: 'Question $id?',
  options: const ['Correct', 'Incorrect'],
  correctIndex: 0,
  answer: 'Correct',
  explanation: 'Answer for $id',
  subject: subject,
  subjectId: subject.toLowerCase(),
  targetGroup: 'groupC',
  isFreePreview: true,
);

void main() {
  testWidgets(
    'legacy bilingual PYQs display each language without translation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await courseLanguageController.select(CourseLanguage.marathi);
      var calls = 0;
      contentTranslatorService.translatorOverride = (fields) async {
        calls++;
        throw StateError('Unexpected translation');
      };
      addTearDown(() async {
        contentTranslatorService.translatorOverride = null;
        await courseLanguageController.select(CourseLanguage.marathi);
      });
      final item = PyqItem.fromMap({
        'year': 2025,
        'question': 'प्रश्न\nQuestion',
        'options': ['एक\nOne', 'दोन\nTwo'],
        'correctIndex': 0,
        'explanation': 'कारण\nReason',
      }, 'legacy');
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqQuizScreen(
            set: FreePyqSet(
              subject: 'History',
              year: 2025,
              examName: 'MPSC',
              questions: [item],
            ),
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1. प्रश्न'), findsOneWidget);
      expect(find.text('A. एक'), findsOneWidget);
      expect(find.textContaining('One'), findsNothing);
      await tester.tap(find.text('English'));
      await tester.pump();
      expect(find.text('1. Question'), findsOneWidget);
      expect(find.text('A. One'), findsOneWidget);
      expect(find.text('B. Two'), findsOneWidget);
      expect(find.textContaining('प्रश्न'), findsNothing);
      expect(find.text('Retry English'), findsNothing);
      expect(calls, 0);
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqResultScreen(
            title: 'History',
            hasPaidAccess: true,
            answers: [FreePyqAnswer(item: item, selectedIndex: 0)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Explanation: Reason'), findsOneWidget);
      expect(find.text('Retry English'), findsNothing);
      expect(calls, 0);
    },
  );

  test('year imports separate and merge bilingual fields', () async {
    final db = FakeFirebaseFirestore();
    final importer = GroupCWordImporter(
      firestore: db,
      repo: CrashCourseRepository(firestore: db),
    );
    final subject = groupCCrashCourseSubjects.first;
    Future<void> write(
      String question,
      List<String> options,
      String explanation,
    ) async {
      await importer.importYearPyq(
        YearPyqPaper(
          detectedYear: 2025,
          questions: [
            YearPyqQuestion(
              number: 1,
              question: question,
              options: options,
              correctIndex: 0,
              explanation: explanation,
            ),
          ],
        ),
        year: 2025,
        subjects: {1: subject},
        isFreePreview: true,
      );
    }

    await write('प्रश्न', ['एक', 'दोन', 'तीन', 'चार'], 'कारण');
    await write('Question', ['One', 'Two', 'Three', 'Four'], 'Reason');
    final data = (await db.doc('pyqs/grpc_year_pyq_2025_1').get()).data()!;
    expect(data['question'], 'प्रश्न');
    expect(data['questionEn'], 'Question');
    expect(data['options'], ['एक', 'दोन', 'तीन', 'चार']);
    expect(data['optionsEn'], ['One', 'Two', 'Three', 'Four']);
    expect(data['explanation'], 'कारण');
    expect(data['explanationEn'], 'Reason');
  });

  test('a bilingual Word table stores separate language fields', () async {
    final paper = parseYearPyqBlocks([
      const DocxTable([
        ['No', 'Question', 'A', 'B', 'C', 'D', 'Answer', 'Explanation'],
        [
          '1',
          'प्रश्न\nQuestion',
          'एक\nOne',
          'दोन\nTwo',
          'तीन\nThree',
          'चार\nFour',
          'A',
          'कारण\nReason',
        ],
      ]),
    ], fileName: '2023.docx');
    final db = FakeFirebaseFirestore();
    final importer = GroupCWordImporter(
      firestore: db,
      repo: CrashCourseRepository(firestore: db),
    );
    await importer.importYearPyq(
      paper,
      year: 2023,
      subjects: {1: groupCCrashCourseSubjects.first},
      isFreePreview: true,
    );
    final data = (await db.doc('pyqs/grpc_year_pyq_2023_1').get()).data()!;
    expect(data['question'], 'प्रश्न');
    expect(data['questionEn'], 'Question');
    expect(data['options'], ['एक', 'दोन', 'तीन', 'चार']);
    expect(data['optionsEn'], ['One', 'Two', 'Three', 'Four']);
    expect(data['explanation'], 'कारण');
    expect(data['explanationEn'], 'Reason');
  });
  test(
    'PYQs are dynamically grouped by subject/year without dropping rows',
    () {
      final uploaded = [
        for (var subject = 0; subject < 7; subject++)
          for (var question = 0; question < 24; question++)
            _pyq(
              id: 's${subject}_q$question',
              subject: 'Subject $subject',
              year: 2020 + question % 3,
              order: question,
            ),
      ];

      final sets = groupFreePyqSets(uploaded);

      expect(sets, hasLength(21));
      expect(
        sets.fold<int>(0, (total, set) => total + set.questions.length),
        168,
      );
      expect(sets.first.subject, 'Subject 0');
      expect(sets.first.year, 2022);
    },
  );

  testWidgets('Home PYQ card opens live subject/year sets from PyqRepository', (
    tester,
  ) async {
    final repository = _MemoryPyqRepository([
      _pyq(id: 'history-2023', subject: 'History', year: 2023, order: 0),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FreePyqBatchHomeCard(
            repository: repository,
            uid: 'student',
            canAccessPaidContent: (_) async => false,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('home-free-pyq-batch-card')));
    await tester.pumpAndSettle();

    expect(find.byType(FreePyqBatchScreen), findsOneWidget);
    expect(find.text('2023 Paper'), findsOneWidget);
    expect(repository.watchCount, 1);
  });

  testWidgets('Free PYQ excludes regular MCQ, notes, and test collections', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('mcqs').doc('regular-mcq').set({
      'setTitle': 'Regular MCQ Set',
      'subject': 'Geography',
      'question': 'Chapter practice question?',
      'options': ['Yes', 'No'],
      'correctIndex': 0,
    });
    await firestore.collection('notes').doc('regular-notes').set({
      'title': 'Chapter notes',
      'mcqs': [
        {
          'question': 'Notes embedded question?',
          'options': ['A', 'B'],
          'correctIndex': 0,
        },
      ],
    });
    await firestore.collection('tests').doc('regular-test').set({
      'title': 'Chapter Test',
    });
    final pyqs = _MemoryPyqRepository(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqBatchScreen(
          repository: pyqs,
          videoRepository: _MemoryPyqVideoRepository(const []),
          uid: 'student',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PYQ संच लवकरच अपलोड केले जातील'), findsOneWidget);
    expect(find.text('Regular MCQ Set'), findsNothing);
    expect(find.text('Chapter notes'), findsNothing);
    expect(find.text('Chapter Test'), findsNothing);
  });

  testWidgets('Free PYQ batch includes demos but excludes paid items', (
    tester,
  ) async {
    final freeQuestion = _pyq(
      id: 'free-question',
      subject: 'History',
      year: 2023,
      order: 0,
    );
    final paidQuestion = _pyq(
      id: 'paid-question',
      subject: 'History',
      year: 2024,
      order: 1,
    ).copyWith(isFreePreview: false);
    final demoQuestion = _pyq(
      id: 'demo-question',
      subject: 'History',
      year: 2022,
      order: 2,
    ).copyWith(isFreePreview: false, isFreeDemo: true);
    final videos = [
      const PyqVideoItem(
        id: 'free-video',
        title: 'Free video',
        subject: 'History',
        videoUrl: 'https://example.invalid/free',
        isFreePreview: true,
      ),
      const PyqVideoItem(
        id: 'demo-video',
        title: 'Demo video',
        subject: 'History',
        videoUrl: 'https://example.invalid/demo',
        isFreeDemo: true,
      ),
      const PyqVideoItem(
        id: 'paid-video',
        title: 'Paid video',
        subject: 'History',
        videoUrl: 'https://example.invalid/paid',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqBatchScreen(
          repository: _MemoryPyqRepository([
            freeQuestion,
            paidQuestion,
            demoQuestion,
          ]),
          videoRepository: _MemoryPyqVideoRepository(videos),
          uid: 'student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2023 Paper'), findsOneWidget);
    expect(find.text('2022 Paper'), findsOneWidget);
    expect(find.text('2024 Paper'), findsNothing);
    await tester.tap(find.text('PYQ व्हिडिओ'));
    await tester.pumpAndSettle();
    expect(find.text('Free video'), findsOneWidget);
    expect(find.text('Demo video'), findsOneWidget);
    expect(find.text('Paid video'), findsNothing);
  });

  testWidgets(
    'PYQ batch tabs are white boxes with navy text in both languages',
    (tester) async {
      addTearDown(
        () => courseLanguageController.select(CourseLanguage.marathi),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqBatchScreen(
            repository: _MemoryPyqRepository(const []),
            videoRepository: _MemoryPyqVideoRepository(const []),
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();

      void expectBoxes(int selected) {
        final boxes = find.descendant(
          of: find.byType(HeaderTabBar),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration,
          ),
        );
        expect(boxes, findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          final decoration =
              tester.widget<Container>(boxes.at(i)).decoration!
                  as BoxDecoration;
          expect(decoration.borderRadius, BorderRadius.circular(10));
          expect(
            decoration.color,
            i == selected ? Colors.white : const Color(0xFFF1F5F9),
          );
        }
        final style = DefaultTextStyle.of(
          tester.element(find.text('PYQ व्हिडिओ').first),
        ).style;
        expect(style.color, HeaderTabBar.textColor);
        expect(style.fontWeight, FontWeight.w700);
      }

      expect(find.text('PYQ व्हिडिओ'), findsOneWidget);
      expectBoxes(0);
      await tester.tap(find.text('PYQ व्हिडिओ'));
      await tester.pumpAndSettle();
      expectBoxes(1);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(HeaderTabBar), findsOneWidget);
    },
  );

  testWidgets('admin PYQs and videos load without exam-id filtering', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('pyqs').doc('group-c-pyq').set({
      'title': 'Group C History 2024',
      'subtitle': '',
      'fileUrl': '',
      'order': 0,
      'year': 2024,
      'examName': 'MPSC Combine Group C Prelims',
      'question': 'Admin-uploaded Group C question?',
      'answer': 'A',
      'explanation': 'Group C answer explanation',
      'videoUrl': 'https://youtu.be/abc123XYZ00',
      'subjectId': 'group_c_starter_history',
      'subject': 'History',
      'options': ['Correct', 'Incorrect'],
      'correctIndex': 0,
      'published': true,
      'status': 'published',
      'examId': 'mpsc_group_c_prelims',
      'isFreePreview': true,
    });
    await firestore.collection('pyqs').doc('legacy-pyq').set({
      'title': 'Legacy History 2023',
      'subtitle': '',
      'fileUrl': '',
      'order': 1,
      'year': 2023,
      'examName': 'MPSC Combine',
      'question': 'Admin-uploaded legacy question?',
      'answer': 'B',
      'explanation': 'Legacy answer explanation',
      'subjectId': 'group_c_starter_history',
      'subject': 'History',
      'options': ['Incorrect', 'Correct'],
      'correctIndex': 1,
      'published': true,
      'status': 'published',
      'isFreeDemo': true,
    });
    await firestore.collection('pyq_videos').doc('history-video').set({
      'title': 'Admin History Video',
      'subject': 'History',
      'year': 2024,
      'topic': 'Modern India',
      'description': 'Video explanation',
      'videoUrl': 'https://youtube.com/shorts/abc123XYZ00',
      'published': true,
      'status': 'published',
      'isFreeDemo': true,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqBatchScreen(
          repository: PyqRepository(firestore: firestore),
          videoRepository: PyqVideoRepository(firestore: firestore),
          uid: 'student',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2024 Paper'), findsOneWidget);
    expect(find.text('2023 Paper'), findsOneWidget);
    await tester.tap(find.text('PYQ व्हिडिओ'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Admin History Video'));
    expect(find.text('Admin History Video'), findsOneWidget);
  });

  testWidgets(
    'Free users see score, answer key, explanation, and upgrade CTA',
    (tester) async {
      final item =
          _pyq(
            id: 'history-2024',
            subject: 'History',
            year: 2024,
            order: 0,
          ).copyWith(
            explanation: 'Detailed source explanation',
            videoUrl: 'https://youtu.be/abc123XYZ00',
          );
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqQuizScreen(
            set: FreePyqSet(
              subject: 'History',
              year: 2024,
              examName: 'MPSC Combine',
              questions: [item],
            ),
            uid: 'student',
            canAccessPaidContent: (_) async => false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('A. Correct'));
      await tester.tap(find.text('Submit PYQ Set'));
      await tester.pumpAndSettle();

      expect(find.text('Score: 1 / 1'), findsOneWidget);
      expect(find.text('Accuracy: 100.0%'), findsOneWidget);
      expect(find.text('Correct answer: Correct'), findsOneWidget);
      expect(
        find.text('स्पष्टीकरण: Detailed source explanation'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('free-pyq-upgrade-cta')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('watch-pyq-video-history-2024')),
        findsOneWidget,
      );
    },
  );

  testWidgets('paid PYQ result is free of upgrade CTA', (tester) async {
    final item = _pyq(
      id: 'polity-2024',
      subject: 'Polity',
      year: 2024,
      order: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqResultScreen(
          title: 'Polity · 2024',
          answers: [FreePyqAnswer(item: item, selectedIndex: 0)],
          hasPaidAccess: true,
        ),
      ),
    );

    expect(find.text('Score: 1 / 1'), findsOneWidget);
    expect(find.text('Correct answer: Correct'), findsOneWidget);
    expect(find.byKey(const ValueKey('free-pyq-upgrade-cta')), findsNothing);
  });

  testWidgets('PYQ Videos tab lists uploaded videos and opens the player', (
    tester,
  ) async {
    final video = PyqVideoItem(
      id: 'history-video',
      title: 'History PYQ Explanation',
      subject: 'History',
      isFreePreview: true,
      year: 2023,
      videoUrl: 'https://www.youtube.com/shorts/abc123XYZ00',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqBatchScreen(
          repository: _MemoryPyqRepository(const []),
          videoRepository: _MemoryPyqVideoRepository([video]),
          uid: 'student',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('PYQ व्हिडिओ'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('History PYQ Explanation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History PYQ Explanation'));
    await tester.pumpAndSettle();

    expect(find.text('Watch on YouTube'), findsOneWidget);
    expect(find.text('History · 2023'), findsOneWidget);
  });

  testWidgets('video player launches the supplied YouTube URL', (tester) async {
    String? openedUrl;
    final video = PyqVideoItem(
      id: 'geography-video',
      title: 'Geography PYQ Explanation',
      subject: 'Geography',
      year: 2024,
      videoUrl: 'https://youtu.be/abc123XYZ00',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PyqVideoPlayerScreen(
          video: video,
          openVideo: (_, url) async => openedUrl = url,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-pyq-youtube')));
    await tester.pump();

    expect(openedUrl, video.videoUrl);
  });

  testWidgets('paired Home cards fit a phone-width layout', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: HomeFeaturedCards(),
            ),
          ),
        ),
      ),
    );

    expect(find.text('PYQ बॅच FREE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'free users can submit a set and see score, accuracy, answer key and CTA',
    (tester) async {
      final results = _RecordingTestResultRepository();
      final set = groupFreePyqSets([
        _pyq(id: 'one', subject: 'Polity', year: 2024, order: 0),
        _pyq(id: 'two', subject: 'Polity', year: 2024, order: 1),
      ]).single;
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqQuizScreen(
            set: set,
            uid: 'student',
            canAccessPaidContent: (_) async => false,
            testResultRepository: results,
          ),
        ),
      );

      await tester.tap(find.text('A. Correct').first);
      await tester.tap(find.text('B. Incorrect').last);
      await tester.tap(find.text('Submit PYQ Set'));
      await tester.pumpAndSettle();

      expect(find.text('Score: 1 / 2'), findsOneWidget);
      expect(find.text('Accuracy: 50.0%'), findsOneWidget);
      expect(find.text('Answer Key'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('Your answer: Incorrect'), findsOneWidget);
      expect(find.text('Correct answer: Correct'), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey('free-pyq-upgrade-cta')),
        findsOneWidget,
      );
      expect(find.textContaining('तुमचे 1 प्रश्न चुकले आहेत'), findsOneWidget);
      expect(results.savedQuestions, hasLength(2));
      expect(results.savedQuestions!.last.selectedIndex, 1);
      expect(results.recordMistakes, isTrue);
    },
  );

  testWidgets('paid users see the answer key without the upgrade CTA', (
    tester,
  ) async {
    final results = _RecordingTestResultRepository();
    final set = groupFreePyqSets([
      _pyq(id: 'one', subject: 'Geography', year: 2022, order: 0),
    ]).single;
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqQuizScreen(
          set: set,
          uid: 'paid-student',
          canAccessPaidContent: (_) async => true,
          testResultRepository: results,
        ),
      ),
    );
    await tester.tap(find.text('Submit PYQ Set'));
    await tester.pumpAndSettle();

    expect(find.text('Answer Key'), findsOneWidget);
    expect(find.text('Correct answer: Correct'), findsOneWidget);
    expect(find.byKey(const ValueKey('free-pyq-upgrade-cta')), findsNothing);
    expect(results.savedQuestions, hasLength(1));
    expect(results.recordMistakes, isTrue);
  });

  testWidgets('free PYQ mistakes are persisted and feed weakness analysis', (tester) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    final set = groupFreePyqSets([
      _pyq(id: 'one', subject: 'Geography', year: 2022, order: 0),
    ]).single;
    await tester.pumpWidget(MaterialApp(
      home: FreePyqQuizScreen(
        set: set,
        uid: 'student',
        canAccessPaidContent: (_) async => false,
        testResultRepository: _PersistingTestResultRepository(progress),
      ),
    ));
    await tester.tap(find.text('B. Incorrect'));
    await tester.tap(find.text('Submit PYQ Set'));
    await tester.pumpAndSettle();
    final mistakes = await MistakeBookRepository(firestore: db).watch('student').first;
    expect(mistakes, hasLength(1));
    expect(mistakes.single.questionText, 'Question one?');
    final tracker = FirestoreAiWeaknessTracker(
      progress: progress,
      classroom: LessonProgressRepository(firestore: db),
      profiles: ProfileRepository(firestore: db),
    );
    final snapshot = await tracker.load(
      'student',
      syllabus: const SyllabusProgressSnapshot(topics: []),
    );
    expect(snapshot.analysis?.overallWrong, 1);
    expect(snapshot.analysis?.subjects.any((subject) => subject.wrong == 1), isTrue);
  });

  for (final timeout in [false, true]) {
    testWidgets(
      timeout
          ? 'free results remain available when access lookup times out'
          : 'free results remain available when access lookup fails',
      (tester) async {
        final results = _RecordingTestResultRepository();
        final set = groupFreePyqSets([
          _pyq(id: 'one', subject: 'Polity', year: 2024, order: 0),
        ]).single;
        await tester.pumpWidget(
          MaterialApp(
            home: FreePyqQuizScreen(
              set: set,
              uid: 'student',
              canAccessPaidContent: (_) => timeout
                  ? Completer<bool>().future
                  : Future<bool>.error(StateError('offline')),
              testResultRepository: results,
            ),
          ),
        );
        await tester.tap(find.text('A. Correct'));
        await tester.tap(find.text('Submit PYQ Set'));
        await tester.pump();
        if (timeout) await tester.pump(const Duration(seconds: 11));
        await tester.pumpAndSettle();
        expect(find.text('Score: 1 / 1'), findsOneWidget);
        expect(find.text('Answer Key'), findsOneWidget);
        expect(find.textContaining('प्रवेश तपासता आला नाही'), findsOneWidget);
        expect(find.byKey(const ValueKey('free-pyq-upgrade-cta')), findsNothing);
        expect(results.savedQuestions, hasLength(1));
        expect(results.recordMistakes, isTrue);
      },
    );
  }

  group('Year-wise PYQ papers', () {
    const subjects = [
      'History',
      'Polity',
      'Geography',
      'Economics',
      'Science',
      'Maths / Reasoning',
      'Current Affairs',
    ];

    test(
      'every playable PYQ lands in exactly one paper, latest year first',
      () {
        var order = 0;
        final uploaded = [
          for (final year in [2018, 2019, 2021, 2022, 2023])
            for (final subject in subjects)
              for (var q = 0; q < 3; q++)
                _pyq(
                  id: '$year-$subject-$q',
                  subject: subject,
                  year: year,
                  order: order++,
                ),
          const PyqItem(
            id: 'undated',
            title: 'undated',
            subtitle: '',
            fileUrl: '',
            order: 0,
            question: 'Undated question?',
            options: ['a', 'b'],
            subject: 'History',
            subjectId: 'history',
          ),
        ];

        final papers = groupFreePyqYearPapers(uploaded);

        expect(papers.map((paper) => paper.title), [
          '2023 Paper',
          '2022 Paper',
          '2021 Paper',
          '2019 Paper',
          '2018 Paper',
          'Year not specified',
        ]);
        expect(
          papers.fold<int>(0, (total, paper) => total + paper.questions.length),
          uploaded.length,
        );
        expect(papers.first.questions, hasLength(21));
        expect(papers.first.subjectCount, 7);

        final polity = groupFreePyqYearPapers(uploaded, subjectId: 'polity');
        expect(polity.map((paper) => paper.title).take(2), [
          '2023 Paper · Polity',
          '2022 Paper · Polity',
        ]);
        expect(polity.every((paper) => paper.questions.length == 3), isTrue);
        expect(
          groupFreePyqYearPapers(
            uploaded,
            subjectId: 'aptitude',
          ).first.questions,
          hasLength(3),
        );
        expect(kPyqSubjects, hasLength(7));
      },
    );

    testWidgets(
      'lists papers newest first, filters by subject and solves a paper',
      (tester) async {
        tester.view.physicalSize = const Size(900, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _MemoryPyqRepository([
          _pyq(id: 'p1', subject: 'Polity', year: 2023, order: 1),
          _pyq(id: 'p2', subject: 'Polity', year: 2023, order: 2),
          _pyq(id: 'h1', subject: 'History', year: 2023, order: 3),
          _pyq(id: 'g1', subject: 'Geography', year: 2022, order: 4),
          _pyq(id: 'p0', subject: 'Polity', year: 2018, order: 5),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: FreePyqBatchScreen(
              repository: repository,
              videoRepository: _MemoryPyqVideoRepository(const []),
              uid: 'student',
              canAccessPaidContent: (_) async => false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ChoiceChip), findsNWidgets(8));
        expect(find.text('सर्व विषय'), findsOneWidget);
        for (final subject in kPyqSubjects) {
          expect(find.text(subject.label), findsOneWidget);
        }
        double top(String title) => tester.getTopLeft(find.text(title)).dy;
        expect(top('2023 Paper'), lessThan(top('2022 Paper')));
        expect(top('2022 Paper'), lessThan(top('2018 Paper')));
        expect(find.text('3 questions · 2 subjects · FREE'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('pyq-subject-chip-polity')));
        await tester.pumpAndSettle();
        expect(find.text('2023 Paper · Polity'), findsOneWidget);
        expect(find.text('2018 Paper · Polity'), findsOneWidget);
        expect(find.text('2022 Paper · Polity'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('pyq-subject-chip-all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pyq-year-paper-2023')));
        await tester.pumpAndSettle();
        expect(find.text('Free PYQ Practice'), findsOneWidget);

        await tester.tap(find.text('A. Correct').first);
        await tester.tap(find.text('B. Incorrect').at(1));
        await tester.tap(find.text('Submit PYQ Set'));
        await tester.pumpAndSettle();

        expect(find.text('Score: 1 / 3'), findsOneWidget);
        expect(find.text('Accuracy: 50.0%'), findsOneWidget);
        expect(find.text('स्पष्टीकरण: Answer for p1'), findsOneWidget);
        expect(find.text('Not attempted'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('free-pyq-upgrade-cta')),
          findsOneWidget,
        );
      },
    );
  });

  group('Year-wise per-subject PYQ videos', () {
    Future<FakeFirebaseFirestore> seeded() async {
      final firestore = FakeFirebaseFirestore();
      // Uploaded earlier through the Group C course uploader.
      await CrashCourseRepository(firestore: firestore).saveVideo(
        subjectId: 'polity',
        subjectTitle: 'Polity',
        subjectOrder: 0,
        title: 'MPSC COMBINE POLITY PYQ 2018',
        year: 2018,
        videoUrl: 'https://youtu.be/abc123XYZ00',
        videoId: 'abc123XYZ00',
        summary: '',
        isFreePreview: true,
      );
      Future<void> shared(
        String title,
        String subject,
        String subjectId,
        int year, {
        bool published = true,
      }) => firestore.collection('pyq_videos').add({
        'title': title,
        'subject': subject,
        'subjectId': subjectId,
        'year': year,
        'videoUrl': 'https://www.youtube.com/watch?v=abc123XYZ01',
        'published': published,
        'status': published ? 'published' : 'draft',
        'isFreePreview': true,
      });
      await shared('Geography 2023 PYQ', 'Geography', 'geography', 2023);
      await shared('History 2023 PYQ', 'History', 'history', 2023);
      await shared('Polity 2023 PYQ', 'Polity', 'polity', 2023);
      await shared('Hidden draft', 'Polity', 'polity', 2023, published: false);
      return firestore;
    }

    testWidgets(
      'groups videos by year, then by subject, including legacy uploads',
      (tester) async {
        tester.view.physicalSize = const Size(900, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final firestore = await seeded();
        await tester.pumpWidget(
          MaterialApp(
            home: FreePyqBatchScreen(
              repository: _MemoryPyqRepository(const []),
              videoRepository: PyqVideoRepository(firestore: firestore),
              uid: 'student',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('PYQ व्हिडिओ'));
        await tester.pumpAndSettle();

        double top(Key key) => tester.getTopLeft(find.byKey(key)).dy;
        expect(
          top(const ValueKey('pyq-video-year-2023')),
          lessThan(top(const ValueKey('pyq-video-year-2018'))),
        );
        // Subjects follow the standard order inside a year.
        expect(
          top(const ValueKey('pyq-video-2023-polity')),
          lessThan(top(const ValueKey('pyq-video-2023-geography'))),
        );
        expect(
          top(const ValueKey('pyq-video-2023-geography')),
          lessThan(top(const ValueKey('pyq-video-2023-history'))),
        );
        expect(
          find.byKey(const ValueKey('pyq-video-2018-polity')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('pyq-video-2018-geography')),
          findsNothing,
        );
        expect(find.text('MPSC COMBINE POLITY PYQ 2018'), findsOneWidget);
        expect(find.text('Geography 2023 PYQ'), findsOneWidget);
        expect(find.text('Hidden draft'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('pyq-subject-chip-polity')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('pyq-video-2023-polity')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('pyq-video-2018-polity')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('pyq-video-2023-geography')),
          findsNothing,
        );

        await tester.tap(find.text('MPSC COMBINE POLITY PYQ 2018'));
        await tester.pumpAndSettle();
        expect(find.text('Watch on YouTube'), findsOneWidget);
      },
    );

    test(
      'shared videos also reach the course subject and legacy ones can be deleted',
      () async {
        final firestore = await seeded();
        final repository = PyqVideoRepository(firestore: firestore);
        final course = CrashCourseRepository(firestore: firestore);

        final polity = await course
            .videos('polity')
            .firstWhere((videos) => videos.length == 2);
        expect(polity.map((video) => video.title), [
          'Polity 2023 PYQ',
          'MPSC COMBINE POLITY PYQ 2018',
        ]);
        expect(
          (await course
                  .videos('geography')
                  .firstWhere((videos) => videos.isNotEmpty))
              .map((video) => video.title),
          ['Geography 2023 PYQ'],
        );

        final all = await repository.watchAll().firstWhere(
          (videos) => videos.length == 5,
        );
        expect(all.where((video) => video.isLegacy), hasLength(1));
        await repository.deleteItem(all.firstWhere((video) => video.isLegacy));
        final remaining = await repository.watchAll().firstWhere(
          (videos) => videos.length == 4,
        );
        expect(remaining.any((video) => video.isLegacy), isFalse);
        expect(
          (await firestore.collection('pyq_videos').get()).docs,
          hasLength(4),
        );
      },
    );

    testWidgets(
      'admin tab writes to pyq_videos and lists legacy videos by year and subject',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 3500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final firestore = FakeFirebaseFirestore();
        final course = CrashCourseRepository(firestore: firestore);
        await course.saveVideo(
          subjectId: 'polity',
          subjectTitle: 'Polity',
          subjectOrder: 0,
          title: 'MPSC COMBINE POLITY PYQ 2018',
          year: 2018,
          videoUrl: 'https://youtu.be/abc123XYZ00',
          videoId: 'abc123XYZ00',
          summary: '',
          isFreePreview: false,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: AdminGroupCCourseUploadScreen(
              repository: course,
              pyqs: PyqRepository(firestore: firestore),
              videoRepository: PyqVideoRepository(firestore: firestore),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('MPSC COMBINE POLITY PYQ 2018'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('admin-pyq-video-year-2018')),
          findsOneWidget,
        );
        expect(find.text('Polity (1)'), findsOneWidget);

        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2024').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Geography').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('pyq-video-title')),
          'Geography PYQ 2024',
        );
        await tester.enterText(
          find.byKey(const ValueKey('pyq-video-url')),
          'https://www.youtube.com/shorts/abc123XYZ00',
        );
        await tester.tap(find.byType(SwitchListTile));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pyq-video-save')));
        await tester.pumpAndSettle();

        final saved = (await firestore.collection('pyq_videos').get()).docs;
        expect(saved, hasLength(1));
        final data = saved.single.data();
        expect(data['title'], 'Geography PYQ 2024');
        expect(data['subject'], 'Geography');
        expect(data['subjectId'], 'geography');
        expect(data['year'], 2024);
        expect(data['videoUrl'], 'https://www.youtube.com/shorts/abc123XYZ00');
        expect(data['published'], isTrue);
        expect(data['isFreePreview'], isTrue);
        // The earlier course upload is read in place, never copied or removed.
        expect((await course.pyqVideos('polity').get()).docs, hasLength(1));
        expect(
          find.byKey(const ValueKey('admin-pyq-video-year-2024')),
          findsOneWidget,
        );
        expect(find.text('Geography PYQ 2024'), findsOneWidget);
      },
    );
  });
}
