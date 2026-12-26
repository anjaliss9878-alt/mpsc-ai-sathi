import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/subject_mcq_bank_screen.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';

class _MemoryMcqRepository extends Fake implements McqRepository {
  _MemoryMcqRepository(this.items);

  final List<McqItem> items;

  @override
  Stream<List<McqItem>> watchPublished() => Stream.value(items);
}

McqItem _question(int index, {bool isFreePreview = false}) => McqItem(
  id: 'question-$index',
  setTitle: 'Uploaded set ${index ~/ 25 + 1}',
  subject: 'Polity',
  difficulty: 'Medium',
  question: 'Question $index?',
  options: const ['A', 'B', 'C', 'D'],
  correctIndex: index % 4,
  explanation: 'Explanation $index',
  order: index,
  subjectId: 'group_c_starter_polity',
  examId: kGroupCPrelimsExamId,
  isFreePreview: isFreePreview,
);

void main() {
  test('500 subject MCQs are retained in 20 sequential 25-question sets', () {
    final bank = [for (var index = 0; index < 500; index++) _question(index)];

    final questions = subjectMcqBankQuestions(
      items: bank,
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectNameEn: 'Polity',
      examId: kGroupCPrelimsExamId,
    );
    final sets = buildSubjectMcqSets(questions);

    expect(questions, hasLength(500));
    expect(sets, hasLength(20));
    expect(sets.every((set) => set.questions.length == 25), isTrue);
    expect(
      sets.expand((set) => set.questions).map((item) => item.id).toSet(),
      hasLength(500),
    );
    expect(
      quickRandomSubjectMcqs(questions, random: Random(24)),
      hasLength(25),
    );
  });

  testWidgets('subject bank renders the total, all sets, and random practice', (
    tester,
  ) async {
    final bank = [for (var index = 0; index < 500; index++) _question(index)];
    await tester.pumpWidget(
      MaterialApp(
        home: SubjectMcqBankScreen(
          subject: const SubjectItem(
            id: 'polity',
            title: 'Polity',
            subtitle: '',
            iconName: 'book',
            order: 0,
            nameEn: 'Polity',
          ),
          examId: kGroupCPrelimsExamId,
          repository: _MemoryMcqRepository(bank),
          uid: 'student',
          canAccessPaidContent: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Marathi'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.textContaining('Admin'), findsNothing);
    expect(find.text('500 MCQs · 20 practice sets'), findsOneWidget);
    expect(find.text('MCQ Set 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('MCQ Set 20'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('MCQ Set 20'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-random-25')), findsOneWidget);
  });

  testWidgets('unpaid students see only explicitly free course questions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SubjectMcqBankScreen(
          subject: const SubjectItem(
            id: 'polity',
            title: 'Polity',
            subtitle: '',
            iconName: 'book',
            order: 0,
          ),
          examId: kGroupCPrelimsExamId,
          repository: _MemoryMcqRepository([
            _question(1, isFreePreview: true),
            _question(2),
          ]),
          uid: 'student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 MCQs · 1 practice sets'), findsOneWidget);
  });
}
