import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_batch_seeder.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_chapter_docx_parser.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/result_screen.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';

class _RecordingResults extends Fake implements TestResultRepository {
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
  }
}

void main() {
  testWidgets('demo submission saves once before reporting planner failure', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final progress = TestAttemptProgressRepository(
      firestore: firestore,
      uid: 'student',
    );
    final results = _RecordingResults();
    var refreshes = 0;
    final test = _testItem('Demo practice', [
      const TestQuestion(
        question: 'Practice',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: 'Explanation',
      ),
    ]).copyWith(id: 'demo', isFreeDemo: true);
    await tester.pumpWidget(
      MaterialApp(
        home: CbtTestScreen(
          test: test,
          attemptProgressRepository: progress,
          testResultRepository: results,
          saveMistakes: false,
          refreshDemoPlanner: () async {
            expect(results.result, isNotNull);
            refreshes++;
            throw StateError('planner unavailable');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    expect(results.result!.questionResults.single.isCorrect, isTrue);
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(
      find.textContaining(
        'Result saved, but the Daily Planner could not be updated',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'bank shuffle preserves existing and newly saved answer indices',
    (tester) async {
      final firestore = FakeFirebaseFirestore();
      final progress = TestAttemptProgressRepository(
        firestore: firestore,
        uid: 'student',
      );
      final results = _RecordingResults();
      const options = ['Correct', 'Wrong one', 'Wrong two', 'Wrong three'];
      final question = List.generate(100, (i) => 'Question $i').firstWhere(
        (text) =>
            shuffledMcqOptionIndices(
              options,
              seed: 'student-view-v1:$text',
            ).indexOf(0) >
            0,
      );
      final test =
          _testItem('Bank', [
            TestQuestion(
              question: question,
              options: options,
              correctIndex: 0,
              explanation: '',
            ),
          ]).copyWith(
            id: 'existing-bank',
            examId: kGroupCPrelimsExamId,
            courseTestType: 'mcq_bank',
          );
      await progress.save(
        testId: test.id,
        answers: [0],
        currentQuestion: 0,
        remainingSeconds: 600,
      );
      Widget screen() => MaterialApp(
        home: CbtTestScreen(
          test: test,
          attemptProgressRepository: progress,
          testResultRepository: results,
          saveMistakes: false,
        ),
      );
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      final radios = tester
          .widgetList<RadioListTile<int>>(find.byType(RadioListTile<int>))
          .toList();
      expect(radios.first.value, isNot(0));
      expect(
        tester.widget<RadioGroup<int>>(find.byType(RadioGroup<int>)).groupValue,
        0,
      );
      await tester.tap(find.text('Wrong one'));
      await tester.pumpAndSettle();
      expect((await progress.load(test.id))?.answers, [1]);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(
        tester.widget<RadioGroup<int>>(find.byType(RadioGroup<int>)).groupValue,
        1,
      );
      expect(
        tester
            .widgetList<RadioListTile<int>>(find.byType(RadioListTile<int>))
            .map((radio) => radio.value),
        radios.map((radio) => radio.value),
      );
      await tester.tap(find.text('Correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      final result = results.result!.questionResults.single;
      expect(result.correctIndex, greaterThan(0));
      expect(result.options[result.correctIndex], 'Correct');
      expect(result.options[result.selectedIndex!], 'Correct');
      expect(result.isCorrect, isTrue);
    },
  );

  testWidgets('legacy subject banks shuffle without bank metadata', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final progress = TestAttemptProgressRepository(
      firestore: firestore,
      uid: 'student',
    );
    final results = _RecordingResults();
    const options = ['Correct', 'Wrong one', 'Wrong two', 'Wrong three'];
    final question = List.generate(100, (i) => 'Legacy question $i').firstWhere(
      (text) =>
          shuffledMcqOptionIndices(
            options,
            seed: 'student-view-v1:$text',
          ).indexOf(0) >
          0,
    );
    final test = _testItem('Legacy bank', [
      TestQuestion(
        question: question,
        options: options,
        correctIndex: 0,
        explanation: '',
      ),
    ]).copyWith(id: 'legacy-bank');
    await tester.pumpWidget(
      MaterialApp(
        home: CbtTestScreen(
          test: test,
          attemptProgressRepository: progress,
          testResultRepository: results,
          shuffleOptions: true,
          saveMistakes: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<RadioListTile<int>>(find.byType(RadioListTile<int>))
          .first
          .value,
      isNot(0),
    );
    await tester.tap(find.text('Correct'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(results.result!.questionResults.single.isCorrect, isTrue);
    expect(
      tester.widget<ResultScreen>(find.byType(ResultScreen)).shuffleOptions,
      isTrue,
    );
  });

  test('parses DOCX chapter sections, 2018-2025 PYQs, and 25 MCQs', () {
    final subject = mpscGroupCPrelimsSubjects.first;
    final bundle = const GroupCChapterDocxParser().parse(
      bytes: _docxBytes(),
      subjectKey: subject.subjectKey,
      chapterTitle: subject.topics.first,
      fileName: 'H 1.docx',
    );

    expect(
      bundle.note.contentMarkdown,
      contains('Bilingual notes for section 1'),
    );
    expect(bundle.pyqs, hasLength(8));
    expect(bundle.pyqs.map((pyq) => pyq.year), [
      2018,
      2019,
      2020,
      2021,
      2022,
      2023,
      2024,
      2025,
    ]);
    expect(bundle.pyqs.first.explanation, contains('Explanation'));
    expect(bundle.mcqs, hasLength(25));
    expect(bundle.mcqs.first.options, hasLength(4));
  });

  test('rejects a chapter DOCX missing a required PYQ year', () {
    final subject = mpscGroupCPrelimsSubjects.first;
    expect(
      () => const GroupCChapterDocxParser().parse(
        bytes: _docxBytes(skipYear: 2018),
        subjectKey: subject.subjectKey,
        chapterTitle: subject.topics.first,
      ),
      throwsFormatException,
    );
  });

  test('parses bilingual subject MCQs with common column labels', () {
    const csv =
        'subjectKey,chapterTitle,Question Marathi,Question English,'
        'Option A Marathi,Option A English,Option B Marathi,Option B English,'
        'Option C Marathi,Option C English,Option D Marathi,Option D English,'
        'Answer,Explanation Marathi,Explanation English\n'
        'itihas,"प्रकरण १: ब्रिटिश सत्तेचा विस्तार, गव्हर्नर जनरल, जमीन महसूल पद्धती आणि १८५७ चा उठाव",प्रश्न,Question,अ,Option A,ब,Option B,'
        'क,Option C,ड,Option D,B,स्पष्टीकरण,Explanation\n';
    final questions = parseGroupCSubjectMcqCsv(utf8.encode(csv));
    expect(questions, hasLength(1));
    expect(questions.single.question, 'प्रश्न\nQuestion');
    expect(questions.single.options[0], 'अ\nOption A');
    expect(questions.single.correctIndex, 1);
    expect(questions.single.explanation, 'स्पष्टीकरण\nExplanation');
  });

  test('parses a bilingual XLSX subject MCQ worksheet', () {
    final questions = parseGroupCSubjectMcqFile('mcqs.xlsx', _xlsxBytes());
    expect(questions, hasLength(1));
    expect(questions.single.subjectKey, 'itihas');
    expect(questions.single.question, 'प्रश्न\nQuestion');
    expect(questions.single.correctIndex, 1);
  });

  test('bulk MCQ import preserves deterministic records on rerun', () async {
    final firestore = FakeFirebaseFirestore();
    final subject = mpscGroupCPrelimsSubjects.firstWhere(
      (item) => item.subjectKey == 'itihas',
    );
    final question = GroupCPreparedMcq(
      subjectKey: subject.subjectKey,
      chapterTitle: subject.topics.first,
      question: 'Unique prepared question',
      options: const ['A', 'B', 'C', 'D'],
      correctIndex: 2,
      explanation: 'Prepared explanation',
    );
    final first = await importGroupCSubjectMcqs(
      firestore: firestore,
      questions: [question, question],
    );
    expect(first.created, 1);
    expect(first.existing, 1);

    final second = await importGroupCSubjectMcqs(
      firestore: firestore,
      questions: [question],
    );
    expect(second.created, 0);
    expect(second.existing, 1);
    expect((await firestore.collection('mcqs').get()).docs, hasLength(1));
  });

  test('seeds 14 subject tests and 3 full mocks idempotently', () async {
    final firestore = FakeFirebaseFirestore();
    final subjectTests = [
      for (final revisionSubject in kGroupCRevisionSubjects)
        for (var testNumber = 1; testNumber <= 2; testNumber++)
          GroupCRevisionTestBundle(
            subjectKey: revisionSubject.subjectKey,
            testNumber: testNumber,
            test: _testItem(
              'Subject ${revisionSubject.subjectKey} $testNumber',
              [_questionFor(revisionSubject.curriculumSubject)],
            ),
          ),
    ];
    final fullLengthTests = [
      for (var testNumber = 1; testNumber <= 3; testNumber++)
        _testItem('Full Mock $testNumber', [
          for (var index = 0; index < 100; index++)
            _questionFor(
              kGroupCRevisionSubjects[index % kGroupCRevisionSubjects.length]
                  .curriculumSubject,
            ),
        ], durationSeconds: 3600),
    ];

    final first = await seedGroupCRevisionTests(
      firestore: firestore,
      subjectTests: subjectTests,
      fullLengthTests: fullLengthTests,
    );
    expect(first.subjectTestsCreated, 14);
    expect(first.fullLengthTestsCreated, 3);
    final storedTests = await firestore.collection('tests').get();
    expect(storedTests.docs, hasLength(17));
    final fullMock = storedTests.docs.firstWhere(
      (doc) => doc.data()['courseTestType'] == 'full_length',
    );
    expect(fullMock.data()['durationSeconds'], 3600);
    expect(fullMock.data()['questions'], hasLength(100));
    expect(
      (fullMock.data()['questions'] as List).first['subjectTitle'],
      isNotEmpty,
    );

    final rerun = await seedGroupCRevisionTests(
      firestore: firestore,
      subjectTests: subjectTests,
      fullLengthTests: fullLengthTests,
    );
    expect(rerun.subjectTestsCreated, 0);
    expect(rerun.fullLengthTestsCreated, 0);
    expect((await firestore.collection('tests').get()).docs, hasLength(17));
  });

  test('persists in-progress CBT state per student and test', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = TestAttemptProgressRepository(
      firestore: firestore,
      uid: 'student-a',
    );
    await repository.save(
      testId: 'group_c_full_length_mock_1',
      answers: [2, null, 0],
      currentQuestion: 2,
      remainingSeconds: 1800,
    );

    final restored = await repository.load('group_c_full_length_mock_1');
    expect(restored?.answers, [2, null, 0]);
    expect(restored?.currentQuestion, 2);
    expect(restored?.remainingSeconds, lessThanOrEqualTo(1800));
    expect(
      await TestAttemptProgressRepository(
        firestore: firestore,
        uid: 'student-b',
      ).load('group_c_full_length_mock_1'),
      isNull,
    );
  });
}

TestItem _testItem(
  String title,
  List<TestQuestion> questions, {
  int durationSeconds = 600,
}) {
  return TestItem(
    id: '',
    title: title,
    subtitle: '',
    durationSeconds: durationSeconds,
    correctMarks: 2,
    negativeMarks: 0.5,
    questions: questions,
    order: 0,
  );
}

TestQuestion _questionFor(GroupCPrelimsSubjectData subject) {
  final chapter = subject.topics.first;
  final chapterId = groupCPrelimsChapterId(
    subject: subject,
    topicTitle: chapter,
    order: 0,
  );
  return TestQuestion(
    question: 'Sample question',
    options: const ['A', 'B', 'C', 'D'],
    correctIndex: 0,
    explanation: 'Sample explanation',
    subjectId: subject.id,
    chapterId: chapterId,
  );
}

List<int> _docxBytes({int? skipYear}) {
  final paragraphs = <String>[];
  for (var section = 1; section <= 4; section++) {
    paragraphs
      ..add('Section $section: Notes')
      ..add('Bilingual notes for section $section');
  }
  paragraphs.add('Section 5: PYQs');
  for (var year = 2018; year <= 2025; year++) {
    if (year == skipYear) continue;
    paragraphs
      ..add('$year')
      ..add('1. PYQ $year')
      ..add('A) Answer')
      ..add('B) Option B')
      ..add('C) Option C')
      ..add('D) Option D')
      ..add('Answer: A')
      ..add('Explanation: Explanation for $year');
  }
  paragraphs.add('Section 6: Practice MCQs');
  for (var index = 1; index <= 25; index++) {
    paragraphs
      ..add('$index. Practice question $index')
      ..add('A) Answer')
      ..add('B) Option B')
      ..add('C) Option C')
      ..add('D) Option D')
      ..add('Answer: A')
      ..add('Explanation: Practice explanation $index');
  }

  final xml =
      '<w:document xmlns:w="urn:test"><w:body>'
      '${paragraphs.map((text) => '<w:p><w:r><w:t>${_xmlEscape(text)}</w:t>'
          '</w:r></w:p>').join()}'
      '</w:body></w:document>';
  final content = utf8.encode(xml);
  final archive = Archive()
    ..addFile(ArchiveFile('word/document.xml', content.length, content));
  return ZipEncoder().encode(archive);
}

List<int> _xlsxBytes() {
  const rows = [
    [
      'subjectKey',
      'chapterTitle',
      'Question Marathi',
      'Question English',
      'Option A Marathi',
      'Option A English',
      'Option B Marathi',
      'Option B English',
      'Option C Marathi',
      'Option C English',
      'Option D Marathi',
      'Option D English',
      'Answer',
      'Explanation Marathi',
      'Explanation English',
    ],
    [
      'itihas',
      'प्रकरण १: ब्रिटिश सत्तेचा विस्तार, गव्हर्नर जनरल, जमीन महसूल पद्धती आणि १८५७ चा उठाव',
      'प्रश्न',
      'Question',
      'अ',
      'Option A',
      'ब',
      'Option B',
      'क',
      'Option C',
      'ड',
      'Option D',
      'B',
      'स्पष्टीकरण',
      'Explanation',
    ],
  ];
  final worksheet =
      '<worksheet><sheetData>'
      '${rows.asMap().entries.map((row) {
        final rowNumber = row.key + 1;
        return '<row r="$rowNumber">${row.value.asMap().entries.map((cell) {
          final reference = '${_columnName(cell.key)}$rowNumber';
          return '<c r="$reference" t="inlineStr"><is><t>'
              '${_xmlEscape(cell.value)}'
              '</t></is></c>';
        }).join()}</row>';
      }).join()}'
      '</sheetData></worksheet>';
  final content = utf8.encode(worksheet);
  final archive = Archive()
    ..addFile(ArchiveFile('xl/worksheets/sheet1.xml', content.length, content));
  return ZipEncoder().encode(archive);
}

String _columnName(int index) {
  var number = index + 1;
  final output = StringBuffer();
  while (number > 0) {
    final remainder = (number - 1) % 26;
    output.writeCharCode(65 + remainder);
    number = (number - 1) ~/ 26;
  }
  return output.toString().split('').reversed.join();
}

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');
