import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/answer_analysis_screen.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/result_screen.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SavingResults extends Fake implements TestResultRepository {
  _SavingResults(this.progress);

  final StudentProgressRepository progress;
  TestResult? result;

  @override
  Future<void> saveResult(
    TestResult result, {
    String? testId,
    String kind = 'test',
    String subjectId = '',
    String chapterId = '',
    bool recordMistakes = true,
  }) async {
    this.result = result;
    await progress.saveTestAttempt(
      'student',
      result,
      testId: testId,
      kind: kind,
      subjectId: subjectId,
      chapterId: chapterId,
      recordMistakes: recordMistakes,
    );
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await courseLanguageController.select(CourseLanguage.marathi);
  });

  test('TestItem preserves titleEn through map and copyWith', () {
    const original = TestItem(
      id: 'title-en',
      title: 'मराठी नाव',
      titleEn: 'English title',
      subtitle: '',
      durationSeconds: 3600,
      correctMarks: 1,
      negativeMarks: 0.25,
      order: 0,
      questions: [],
    );
    final map = original.toMap();
    final restored = TestItem.fromMap(map, 'title-en');
    expect(restored.titleEn, 'English title');
    expect(restored.copyWith(titleEn: 'Updated title').titleEn, 'Updated title');
  });

  testWidgets(
    'CBT switches languages without changing shuffled scoring or saved answers',
    (tester) async {
      final db = FakeFirebaseFirestore();
      final progress = StudentProgressRepository(firestore: db);
      final results = _SavingResults(progress);
      const test = TestItem(
        id: 'bilingual',
        title: 'Bilingual test',
        subtitle: '',
        durationSeconds: 600,
        correctMarks: 2,
        negativeMarks: 0.5,
        order: 0,
        questions: [
          TestQuestion(
            question: 'मराठी प्रश्न',
            options: ['पहिला', 'दुसरा', 'तिसरा'],
            correctIndex: 2,
            explanation: 'मराठी स्पष्टीकरण',
            questionEn: 'English question',
            optionsEn: ['First', 'Second', 'Third'],
            explanationEn: 'English explanation',
          ),
          TestQuestion(
            question: 'फक्त मराठी प्रश्न',
            options: ['बरोबर', 'चूक'],
            correctIndex: 0,
            explanation: 'मराठी कारण',
            questionEn: ' ',
            optionsEn: ['Incomplete'],
            explanationEn: '',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CbtTestScreen(
            test: test,
            shuffleOptions: true,
            saveMistakes: true,
            attemptProgressRepository: TestAttemptProgressRepository(
              firestore: db,
              uid: 'student',
            ),
            testResultRepository: results,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('मराठी प्रश्न'), findsOneWidget);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('English question'), findsOneWidget);
      expect(find.text('मराठी प्रश्न'), findsNothing);
      await tester.tap(find.text('Third'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marathi'));
      await tester.pumpAndSettle();
      expect(find.text('तिसरा'), findsOneWidget);
      expect(
        tester.widget<RadioGroup<int>>(find.byType(RadioGroup<int>)).groupValue,
        2,
      );
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('फक्त मराठी प्रश्न'), findsOneWidget);
      expect(find.text('Incomplete'), findsNothing);
      await tester.tap(find.text('चूक'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      final result = results.result!;
      expect(result.correct, 1);
      expect(result.wrong, 1);
      expect(result.score, 1.5);
      expect(result.questionResults[0].isCorrect, isTrue);
      expect(result.questionResults[1].isCorrect, isFalse);
      expect(
        result.questionResults[0].options[result
            .questionResults[0]
            .correctIndex],
        'तिसरा',
      );
      final attempts = await progress.getTestAttempts('student');
      expect(attempts, hasLength(1));
      expect(attempts.single.questionResults.first.question, 'मराठी प्रश्न');
      final raw = await db
          .collection('students')
          .doc('student')
          .collection('testAttempts')
          .get();
      final savedQuestion =
          (raw.docs.single.data()['questionResults'] as List).first as Map;
      expect(savedQuestion.containsKey('questionEn'), isTrue);
      expect(savedQuestion['questionEn'], 'English question');
      final mistakes = await db
          .collection('students')
          .doc('student')
          .collection('mistakeBook')
          .get();
      expect(mistakes.docs, hasLength(1));
      expect(mistakes.docs.single.data()['questionText'], 'फक्त मराठी प्रश्न');

      await tester.scrollUntilVisible(
        find.text('View Answer Analysis'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(ResultScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('View Answer Analysis'));
      await tester.pumpAndSettle();
      expect(find.text('Q1. English question'), findsOneWidget);
      expect(find.text('Explanation: English explanation'), findsOneWidget);
      final first = result.questionResults.first;
      expect(
        find.text('Correct answer: (${first.correctIndex + 1}) Third'),
        findsOneWidget,
      );
      final reviewScroll = find
          .descendant(
            of: find.byType(AnswerAnalysisScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Q2. फक्त मराठी प्रश्न'),
        250,
        scrollable: reviewScroll,
      );
      expect(find.text('Explanation: मराठी कारण'), findsOneWidget);
      await tester.tap(find.text('Marathi'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Q1. मराठी प्रश्न'),
        -250,
        scrollable: reviewScroll,
      );
      expect(find.text('स्पष्टीकरण: मराठी स्पष्टीकरण'), findsOneWidget);
      expect(find.text('Q1. English question'), findsNothing);
    },
  );

  testWidgets('review falls back for missing English fields', (tester) async {
    await courseLanguageController.select(CourseLanguage.english);
    final result = TestResult(
      testTitle: 'Legacy',
      dateTime: DateTime(2026),
      totalQuestions: 1,
      attempted: 1,
      correct: 1,
      wrong: 0,
      score: 1,
      maxScore: 1,
      percentage: 100,
      timeTakenSeconds: 0,
      questionResults: const [
        QuestionResult(
          question: 'जुना प्रश्न',
          options: ['उत्तर'],
          correctIndex: 0,
          selectedIndex: 0,
          explanation: 'जुने कारण',
          questionEn: ' ',
          optionsEn: [],
          explanationEn: ' ',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(home: AnswerAnalysisScreen(result: result)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Q1. जुना प्रश्न'), findsOneWidget);
    expect(find.text('Correct answer: (1) उत्तर'), findsOneWidget);
    expect(find.text('Explanation: जुने कारण'), findsOneWidget);
  });
}
