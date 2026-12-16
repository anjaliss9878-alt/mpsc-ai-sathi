import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';

void main() {
  testWidgets('full-length CBT mocks are gated for non-enrolled students', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final tests = TestRepository(firestore: firestore);
    await tests.add(
      const TestItem(
        id: '',
        title: 'Mission Full Mock 1',
        subtitle: '',
        durationSeconds: 3600,
        correctMarks: 1,
        negativeMarks: 0,
        order: 0,
        examId: kGroupCPrelimsExamId,
        courseTestType: 'full_length',
        questions: [
          TestQuestion(
            question: 'Question?',
            options: ['A', 'B'],
            correctIndex: 0,
            explanation: 'Answer',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MockTestsScreen(
          title: 'Full-Length Tests',
          examId: kGroupCPrelimsExamId,
          courseTestType: 'full_length',
          repository: tests,
          attempts: TestAttemptProgressRepository(
            firestore: firestore,
            uid: 'free-student',
          ),
          uid: 'free-student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mission Full Mock 1'));
    await tester.pump();

    expect(find.textContaining('Enrollment opens on 22 December! Batch starts 23 Dec.'), findsOneWidget);
    expect(find.byType(CbtTestScreen), findsNothing);
  });
}
