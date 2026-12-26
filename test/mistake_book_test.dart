import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/mistake_book_screen.dart';
import 'package:mpsc_combine_ai/services/mistake_book_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';

class _SavingResults extends Fake implements TestResultRepository {
  _SavingResults(this.progress);
  final StudentProgressRepository progress;

  @override
  Future<void> saveResult(
    TestResult result, {
    String? testId,
    String kind = 'test',
    String subjectId = '',
    String chapterId = '',
    bool recordMistakes = true,
  }) => progress.saveTestAttempt(
    'student',
    result,
    testId: testId,
    kind: kind,
    subjectId: subjectId,
    chapterId: chapterId,
    recordMistakes: recordMistakes,
  );
}

class _DeniedResults extends Fake implements TestResultRepository {
  @override
  Future<void> saveResult(
    TestResult result, {
    String? testId,
    String kind = 'test',
    String subjectId = '',
    String chapterId = '',
    bool recordMistakes = true,
  }) async {
    throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
  }
}

QuestionResult _question({
  String text = 'भारताची राजधानी? / Capital of India?',
  int? selected,
  List<String> options = const ['Delhi / दिल्ली', 'Mumbai / मुंबई'],
  int correct = 0,
  int? year,
  String questionEn = '',
  List<String> optionsEn = const [],
  String explanationEn = '',
}) => QuestionResult(
  question: text,
  options: options,
  correctIndex: correct,
  selectedIndex: selected,
  explanation: 'दिल्ली ही राजधानी आहे. / Delhi is the capital.',
  questionEn: questionEn,
  optionsEn: optionsEn,
  explanationEn: explanationEn,
  subjectId: 'group_c_starter_polity',
  subjectTitle: 'Polity',
  examYear: year,
);

TestResult _result(List<QuestionResult> questions, DateTime time) => TestResult(
  testTitle: 'Practice',
  dateTime: time,
  totalQuestions: questions.length,
  attempted: questions.where((q) => q.isAttempted).length,
  correct: questions.where((q) => q.isCorrect).length,
  wrong: questions.where((q) => q.isAttempted && !q.isCorrect).length,
  score: 0,
  maxScore: questions.length.toDouble(),
  percentage: 0,
  timeTakenSeconds: 30,
  questionResults: questions,
);

void main() {
  test('economy formulas are readable without changing other notation', () {
    expect(
      readableMistakeFormula(r'$NNP_{FC}$ = $NNP_{MP}$ - tax; x_{1}'),
      'NNP (FC) = NNP (MP) - tax; x_{1}',
    );
    expect(readableMistakeFormula(r'NNP_{fc}'), 'NNP (FC)');
  });

  testWidgets('mistake review and practice show readable economy formulas', (tester) async {
    final db = FakeFirebaseFirestore();
    final repo = MistakeBookRepository(firestore: db);
    await StudentProgressRepository(firestore: db).saveTestAttempt(
      'student',
      _result([
        _question(
          text: r'Compare $NNP_{FC}$',
          options: const [r'$NNP_{MP}$', 'Other'],
          selected: 1,
        ),
      ], DateTime(2026, 1, 1)),
      attemptId: 'economy',
    );
    await tester.pumpWidget(MaterialApp(
      home: MistakeBookScreen(
        uid: 'student',
        repository: repo,
        canAccessPaidContent: (_) async => true,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Compare NNP (FC)'), findsOneWidget);
    await tester.ensureVisible(find.text('Compare NNP (FC)'));
    await tester.tap(find.text('Compare NNP (FC)'));
    await tester.pumpAndSettle();
    expect(find.text('A. NNP (MP)'), findsOneWidget);
    await tester.ensureVisible(find.text('Practice Mistakes (Re-test) · 1'));
    await tester.tap(find.text('Practice Mistakes (Re-test) · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Compare NNP (FC)'), findsOneWidget);
    expect(find.text('A. NNP (MP)'), findsOneWidget);
    expect((await repo.watch('student').first).single.questionText,
        r'Compare $NNP_{FC}$');
  });

  test('Mistake Book preserves English fields and reads old Marathi-only docs', () async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    final repo = MistakeBookRepository(firestore: db);
    final bilingual = _question(
      selected: 1,
      questionEn: 'What is the capital of India?',
      optionsEn: const ['Delhi', 'Mumbai'],
      explanationEn: 'Delhi is the capital.',
    );
    await progress.saveTestAttempt(
      'student',
      _result([bilingual], DateTime(2026, 1, 1)),
      attemptId: 'bilingual',
    );
    final bilingualItem = (await repo.watch('student').first).single;
    expect(bilingualItem.questionEn, 'What is the capital of India?');
    expect(bilingualItem.optionsEn, ['Delhi', 'Mumbai']);
    expect(bilingualItem.explanationEn, 'Delhi is the capital.');

    await db.collection('students').doc('old').collection('mistakeBook').doc('old-one').set({
      'questionText': 'जुना मराठी प्रश्न',
      'options': ['एक', 'दोन'],
      'correctIndex': 0,
      'lastSelectedIndex': 1,
      'explanation': 'पुराना कारण',
      'subjectId': 'polity',
      'subjectName': 'Polity',
      'status': 'wrong',
      'mistakeCount': 1,
      'isMastered': false,
    });
    final oldItem = (await repo.watch('old').first).single;
    expect(oldItem.questionText, 'जुना मराठी प्रश्न');
    expect(oldItem.questionEn, '');
    expect(oldItem.optionsEn, isEmpty);
  });

  test('mistake book and retry markers are owner-only in Firestore rules', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, contains('match /mistakeBook/{questionId}'));
    expect(rules, contains('match /mistakeBookChunks/{chunkId}'));
    final mistakeRule = rules
        .split('match /mistakeBook/{questionId}')
        .last
        .split('}')
        .first;
    expect(mistakeRule, contains('allow read, write: if isOwner(uid);'));
  });

  testWidgets('CBT submit records wrong and skipped questions', (tester) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    final repo = MistakeBookRepository(firestore: db);
    const test = TestItem(
      id: 'demo',
      title: 'Demo',
      subtitle: '',
      durationSeconds: 600,
      correctMarks: 1,
      negativeMarks: 0,
      order: 0,
      questions: [
        TestQuestion(
          question: 'Wrong / चूक',
          options: ['Yes', 'No'],
          correctIndex: 0,
          explanation: 'First',
        ),
        TestQuestion(
          question: 'Skipped / वगळले',
          options: ['One', 'Two'],
          correctIndex: 1,
          explanation: 'Second',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CbtTestScreen(
          test: test,
          attemptProgressRepository: TestAttemptProgressRepository(
            firestore: db,
            uid: 'student',
          ),
          testResultRepository: _SavingResults(progress),
          saveMistakes: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    final items = await repo.watch('student').first;
    expect(
      items.map((item) => item.status),
      unorderedEquals(['wrong', 'skipped']),
    );
    expect(items.map((item) => item.questionText), contains('Skipped / वगळले'));
  });

  test(
    'saving attempts records wrong and skipped, deduplicates retries and shuffled options',
    () async {
      final db = FakeFirebaseFirestore();
      final progress = StudentProgressRepository(firestore: db);
      final repo = MistakeBookRepository(firestore: db);
      final wrong = _question(selected: 1, year: 2022);
      final skipped = _question(text: 'Skipped / वगळलेला प्रश्न');
      final correct = _question(text: 'Correct / बरोबर', selected: 0);
      final first = _result([wrong, skipped, correct], DateTime(2026, 1, 1));
      await progress.saveTestAttempt('student', first, attemptId: 'one');
      await progress.saveTestAttempt('student', first, attemptId: 'one');
      var items = await repo.watch('student').first;
      expect(items, hasLength(2));
      final wrongItem = items.singleWhere(
        (item) => item.questionText == wrong.question,
      );
      expect(wrongItem.status, 'wrong');
      expect(wrongItem.mistakeCount, 1);
      expect(wrongItem.examYear, 2022);
      expect(wrongItem.explanation, wrong.explanation);
      final skippedItem = items.singleWhere(
        (item) => item.questionText == skipped.question,
      );
      expect(skippedItem.status, 'skipped');
      expect(skippedItem.lastSelectedIndex, isNull);
      final shuffled = _question(
        options: ['Mumbai / मुंबई', 'Delhi / दिल्ली'],
        correct: 1,
        selected: 0,
        year: 2022,
      );
      expect(mistakeQuestionId(wrong), mistakeQuestionId(shuffled));
      await progress.saveTestAttempt(
        'student',
        _result([shuffled], DateTime(2026, 1, 2)),
        attemptId: 'two',
      );
      items = await repo.watch('student').first;
      expect(items, hasLength(2));
      final repeated = items.singleWhere(
        (item) => item.questionText == wrong.question,
      );
      expect(repeated.mistakeCount, 2);
      expect(repeated.options[repeated.correctIndex], 'Delhi / दिल्ली');
      expect(repeated.options[repeated.lastSelectedIndex!], 'Mumbai / मुंबई');
      expect(await repo.watch('other-student').first, isEmpty);
    },
  );

  testWidgets(
    'correct revision marks a question mastered and updates pending count',
    (tester) async {
      final db = FakeFirebaseFirestore();
      final repo = MistakeBookRepository(firestore: db);
      await StudentProgressRepository(firestore: db).saveTestAttempt(
        'student',
        _result([_question(selected: 1)], DateTime(2026, 1, 1)),
        attemptId: 'one',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MistakeBookScreen(
            uid: 'student',
            repository: repo,
            canAccessPaidContent: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Practice Mistakes (Re-test) · 1'), findsOneWidget);
      await tester.tap(find.text('Practice Mistakes (Re-test) · 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A. Delhi / दिल्ली'));
      await tester.pumpAndSettle();
      expect(find.text('Correct · Mastered'), findsOneWidget);
      final mastered = (await repo.watch('student').first).single;
      expect(mastered.isMastered, isTrue);
      expect(mastered.mistakeCount, 1);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Practice Mistakes (Re-test) · 0'), findsOneWidget);
      await tester.tap(find.text('Mastered'));
      await tester.pumpAndSettle();
      expect(find.text('भारताची राजधानी? / Capital of India?'), findsOneWidget);
      await StudentProgressRepository(firestore: db).saveTestAttempt(
        'student',
        _result([_question(selected: 1)], DateTime(2026, 1, 2)),
        attemptId: 'again',
      );
      final missedAgain = (await repo.watch('student').first).single;
      expect(missedAgain.isMastered, isFalse);
      expect(missedAgain.mistakeCount, 2);
    },
  );

  test('free attempts are not added to Auto Mistake Book', () async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    final mistakes = MistakeBookRepository(firestore: db);

    await progress.saveTestAttempt(
      'free-student',
      _result([_question(selected: 1)], DateTime(2026, 1, 1)),
      recordMistakes: false,
    );

    expect(await mistakes.watch('free-student').first, isEmpty);
    final attempts = await progress.getTestAttempts('free-student');
    expect(attempts, hasLength(1));
    expect(attempts.single.wrong, 1);
  });

  testWidgets('unpaid CBT saves its attempt without saving mistakes', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    const test = TestItem(
      id: 'preview',
      title: 'Preview',
      subtitle: '',
      durationSeconds: 600,
      correctMarks: 1,
      negativeMarks: 0,
      order: 0,
      isFreePreview: true,
      questions: [
        TestQuestion(
          question: 'Preview question',
          options: ['Correct', 'Wrong'],
          correctIndex: 0,
          explanation: 'Explanation',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CbtTestScreen(
          test: test,
          attemptProgressRepository: TestAttemptProgressRepository(
            firestore: db,
            uid: 'student',
          ),
          testResultRepository: _SavingResults(progress),
          saveMistakes: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wrong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    final attempts = await progress.getTestAttempts('student');
    expect(attempts, hasLength(1));
    expect(attempts.single.wrong, 1);
    expect(await MistakeBookRepository(firestore: db).watch('student').first,
        isEmpty);
  });

  testWidgets('CBT reports permission denial without leaving the test', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    await tester.pumpWidget(
      MaterialApp(
        home: CbtTestScreen(
          test: const TestItem(
            id: 'preview',
            title: 'Preview',
            subtitle: '',
            durationSeconds: 600,
            correctMarks: 1,
            negativeMarks: 0,
            order: 0,
            isFreePreview: true,
            questions: [
              TestQuestion(
                question: 'Preview question',
                options: ['Correct', 'Wrong'],
                correctIndex: 0,
                explanation: '',
              ),
            ],
          ),
          attemptProgressRepository: TestAttemptProgressRepository(
            firestore: db,
            uid: 'student',
          ),
          testResultRepository: _DeniedResults(),
          saveMistakes: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(find.textContaining('permission denied'), findsOneWidget);
    expect(find.byType(CbtTestScreen), findsOneWidget);
  });

  testWidgets('free users cannot review Auto Mistake Book questions', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final mistakes = MistakeBookRepository(firestore: db);
    await StudentProgressRepository(firestore: db).saveTestAttempt(
      'student',
      _result([_question(selected: 1)], DateTime(2026, 1, 1)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MistakeBookScreen(
          uid: 'student',
          repository: mistakes,
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'ऑटो मिस्टेक बुक मिशन २४ जाने बॅचमध्ये समाविष्ट आहे. आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('₹'), findsNothing);
    expect(find.text('Practice Mistakes (Re-test) · 1'), findsNothing);
  });

  test('stale revision cannot master a newly missed question', () async {
    final db = FakeFirebaseFirestore();
    final repo = MistakeBookRepository(firestore: db);
    final progress = StudentProgressRepository(firestore: db);
    final question = _question(selected: 1);
    await progress.saveTestAttempt(
      'student',
      _result([question], DateTime(2026, 1, 1)),
      attemptId: 'first',
    );
    final stale = (await repo.watch('student').first).single;
    await progress.saveTestAttempt(
      'student',
      _result([question], DateTime(2026, 1, 2)),
      attemptId: 'second',
    );
    await expectLater(repo.revise('student', stale, 0), throwsStateError);
    expect((await repo.watch('student').first).single.isMastered, isFalse);
  });
}
