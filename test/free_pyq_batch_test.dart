import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/widgets/free_pyq_batch_home_card.dart';
import 'package:mpsc_combine_ai/widgets/home_featured_cards.dart';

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

class _MemoryMcqRepository extends Fake implements McqRepository {
  _MemoryMcqRepository(this.items);

  final List<McqItem> items;

  @override
  Stream<List<McqItem>> watchPublished() => Stream.value(items);
}

class _MemoryTestRepository extends Fake implements TestRepository {
  _MemoryTestRepository(this.items);

  final List<TestItem> items;

  @override
  Stream<List<TestItem>> watchPublished({
    String? examId,
    String? subjectId,
    String? chapterId,
    String? courseSlotId,
    String? courseTestType,
  }) => Stream.value(items);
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
);

void main() {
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

  test('MCQ and chapter-test fallback rows form free subject/year sets', () {
    final mcq = McqItem(
      id: 'legacy-mcq',
      setTitle: 'Polity PYQ 2024',
      subject: 'Polity',
      difficulty: 'Medium',
      question: 'Legacy MCQ question?',
      options: const ['Wrong', 'Right'],
      correctIndex: 1,
      explanation: 'Legacy answer',
      order: 0,
      subjectId: 'polity',
      chapterId: 'polity-chapter',
      examId: 'mpsc_group_c_prelims',
      targetGroup: 'groupC',
    );
    final test = TestItem(
      id: 'chapter-test',
      title: 'History Chapter Test 2023',
      subtitle: '',
      durationSeconds: 600,
      correctMarks: 1,
      negativeMarks: 0,
      questions: const [
        TestQuestion(
          question: 'Chapter question?',
          options: ['A', 'B'],
          correctIndex: 0,
          explanation: 'Test answer',
          subjectId: 'history',
          subjectTitle: 'History',
          chapterId: 'history-chapter',
          examYear: 2023,
        ),
      ],
      order: 0,
      subjectId: 'history',
      examId: 'mpsc_group_c_prelims',
    );
    final mock = test.copyWith(
      id: 'full-mock',
      title: 'Full Mock 2025',
      courseTestType: 'full_length',
    );
    final chapterNotes = NoteItem(
      id: 'legacy-notes',
      subjectId: 'geography',
      chapterId: 'geography-chapter',
      importantPoints: const [],
      revisionSummary: const [],
      title: 'Geography 2024 Chapter Notes',
      mcqs: const [
        NoteMcq(
          question: 'Embedded notes MCQ?',
          options: ['A', 'B'],
          correctIndex: 1,
        ),
      ],
    );

    final items = buildFreePyqPracticeItems(
      pyqs: const [],
      mcqs: [mcq],
      notes: [chapterNotes],
      tests: [test, mock],
    );
    final sets = groupFreePyqSets(items);

    expect(sets, hasLength(3));
    expect(
      sets.map((set) => set.title),
      contains('geography · 2024 · Geography 2024 Chapter Notes'),
    );
    expect(sets.fold<int>(0, (total, set) => total + set.questions.length), 3);
  });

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
    expect(find.text('History · 2023 · MPSC Combine'), findsOneWidget);
    expect(repository.watchCount, 1);
  });

  testWidgets('Free PYQ screen falls back to existing MCQ and test uploads', (
    tester,
  ) async {
    final pyqs = _MemoryPyqRepository(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: FreePyqBatchScreen(
          repository: pyqs,
          mcqRepository: _MemoryMcqRepository([
            McqItem(
              id: 'uploaded-mcq',
              setTitle: 'Uploaded MCQ Set',
              subject: 'Geography',
              difficulty: 'Easy',
              question: 'Uploaded MCQ question?',
              options: const ['Yes', 'No'],
              correctIndex: 0,
              explanation: 'Answer',
              order: 0,
              subjectId: 'geography',
            ),
          ]),
          testRepository: _MemoryTestRepository([
            TestItem(
              id: 'uploaded-test',
              title: 'Uploaded Chapter Test',
              subtitle: '',
              durationSeconds: 600,
              correctMarks: 1,
              negativeMarks: 0,
              questions: const [
                TestQuestion(
                  question: 'Uploaded test question?',
                  options: ['A', 'B'],
                  correctIndex: 1,
                  explanation: 'Answer',
                  subjectId: 'history',
                  subjectTitle: 'History',
                  examYear: 2022,
                ),
              ],
              order: 0,
              subjectId: 'history',
            ),
          ]),
          uid: 'student',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Geography · Year not specified · Uploaded MCQ Set'),
      findsOneWidget,
    );
    expect(find.text('History · 2022 · Uploaded Chapter Test'), findsOneWidget);
    expect(
      find.textContaining('Published PYQ sets will appear here'),
      findsNothing,
    );
  });

  test(
    'Free PYQ combines legacy MCQs and Crash Course practice without duplicates',
    () async {
      final firestore = FakeFirebaseFirestore();
      final crash = CrashCourseRepository(firestore: firestore);
      await crash.saveNote(
        subjectId: 'geography',
        subjectTitle: 'Geography',
        subjectOrder: 0,
        title: 'Uploaded Geography Notes',
        chapterTitle: 'Uploaded Geography Chapter',
        markdown: 'Course notes',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: true,
        practiceQuestions: const [
          TestQuestion(
            question: 'Shared course question?',
            options: ['A', 'B'],
            correctIndex: 1,
            explanation: 'Course answer',
          ),
        ],
      );
      await firestore.collection('mcqs').doc('legacy-polity-question').set({
        'setTitle': 'Polity PYQ 2023',
        'subject': 'Polity',
        'subjectId': 'group_c_starter_polity',
        'chapterId': 'polity-chapter',
        'question': 'Legacy Polity question?',
        'options': ['Incorrect', 'Correct'],
        'correctIndex': 1,
        'explanation': 'Legacy answer',
        'order': 0,
      });

      final visibleMcqs =
          await McqRepository(
                firestore: firestore,
                includeGroupCCourseContent: true,
              )
              .watchPublished()
              .firstWhere(
                (items) =>
                    items.any(
                      (item) => item.question == 'Shared course question?',
                    ) &&
                    items.any(
                      (item) => item.question == 'Legacy Polity question?',
                    ),
              )
              .timeout(const Duration(seconds: 5));
      final visibleNotes = await NotesRepository(firestore: firestore)
          .watchPublishedNotes()
          .firstWhere(
            (items) =>
                items.any((item) => item.title == 'Uploaded Geography Notes'),
          )
          .timeout(const Duration(seconds: 5));
      final practice = buildFreePyqPracticeItems(
        pyqs: const [],
        mcqs: visibleMcqs,
        notes: visibleNotes,
        tests: const [],
      );
      expect(
        practice.where((item) => item.question == 'Shared course question?'),
        hasLength(1),
      );
      expect(
        practice.where((item) => item.question == 'Legacy Polity question?'),
        hasLength(1),
      );
    },
  );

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
      expect(find.text('Your answer: Incorrect'), findsOneWidget);
      expect(find.text('Correct answer: Correct'), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey('free-pyq-upgrade-cta')),
        findsOneWidget,
      );
      expect(find.textContaining('तुमचे 1 प्रश्न चुकले आहेत'), findsOneWidget);
      expect(results.savedQuestions, isNull);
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
}
