import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/tests/tests_tab_screen.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';

void main() {
  test('root preview marker is preserved independently of demo metadata', () {
    final preview = TestItem.fromMap({'isFreePreview': true}, 'preview');
    expect(preview.isFreePreview, isTrue);
    expect(preview.isFreeDemo, isFalse);
    expect(preview.copyWith(title: 'Edited').toMap()['isFreePreview'], isTrue);
    expect(preview.toMap()['isFreeDemo'], isFalse);

    final demo = TestItem.fromMap({'isFreeDemo': true}, 'demo');
    expect(demo.isFreePreview, isFalse);
    expect(demo.toMap()['isFreeDemo'], isTrue);
    expect(
      TestItem.fromMap({'isFreePreview': 'true'}, 'invalid').isFreePreview,
      isFalse,
    );
  });

  testWidgets('Tests tab opens a root test explicitly marked as preview', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final test = _rootPreview();
    await tester.pumpWidget(
      MaterialApp(
        home: TestsTabScreen(
          repository: _PublishedTests(firestore, [test]),
          currentUid: () => null,
          canAccessPaidContent: (_) async => throw StateError('unexpected'),
          attemptProgressRepository: TestAttemptProgressRepository(
            firestore: firestore,
            uid: 'student',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Root preview'));
    await tester.pumpAndSettle();
    expect(find.byType(CbtTestScreen), findsOneWidget);
    expect(
      tester.widget<CbtTestScreen>(find.byType(CbtTestScreen)).test.isFreeDemo,
      isFalse,
    );
  });

  testWidgets('Mock Tests opens a root test explicitly marked as preview', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    await tester.pumpWidget(
      MaterialApp(
        home: MockTestsScreen(
          repository: _PublishedTests(firestore, [_rootPreview()]),
          attempts: TestAttemptProgressRepository(
            firestore: firestore,
            uid: 'student',
          ),
          uid: 'student',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Root preview'));
    await tester.pumpAndSettle();
    expect(find.byType(CbtTestScreen), findsOneWidget);
  });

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

    expect(
      find.textContaining(
        'Join today and start from Day 1.',
      ),
      findsOneWidget,
    );
    expect(find.byType(CbtTestScreen), findsNothing);
  });

  testWidgets(
    'Tests tab denies paid Group C without a user, enrollment, or on error',
    (tester) async {
      String? uid;
      var calls = 0;
      var shouldThrow = false;
      await _pumpTestsTab(
        tester,
        currentUid: () => uid,
        canAccess: (checkedUid) async {
          expect(checkedUid, 'student');
          calls++;
          if (shouldThrow) throw StateError('offline');
          return false;
        },
      );

      await tester.tap(find.text('Group C test'));
      await tester.pump();
      expect(find.text('Sign in to open this test.'), findsOneWidget);
      expect(calls, 0);
      expect(find.byType(CbtTestScreen), findsNothing);

      uid = 'student';
      await tester.tap(find.text('Group C test'));
      await tester.pump();
      expect(
        find.textContaining('Join today and start from Day 1'),
        findsOneWidget,
      );
      expect(calls, 1);
      expect(find.byType(CbtTestScreen), findsNothing);

      shouldThrow = true;
      await tester.tap(find.text('Group C test'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Could not verify course enrollment.'), findsOneWidget);
      expect(calls, 2);
      expect(find.byType(CbtTestScreen), findsNothing);
    },
  );

  testWidgets('Tests tab gates Group C target with no explicit free marker', (
    tester,
  ) async {
    var calls = 0;
    await _pumpTestsTab(
      tester,
      examId: kDefaultExamId,
      targetGroup: 'groupC',
      omitFreeMarker: true,
      currentUid: () => 'student',
      canAccess: (_) async {
        calls++;
        return false;
      },
    );
    await tester.tap(find.text('Group C test'));
    await tester.pump();
    expect(calls, 1);
    expect(find.byType(CbtTestScreen), findsNothing);
  });

  testWidgets(
    'Tests tab waits for enrollment and opens once for an enrolled user',
    (tester) async {
      final access = Completer<bool>();
      var calls = 0;
      await _pumpTestsTab(
        tester,
        currentUid: () => 'student',
        canAccess: (uid) {
          expect(uid, 'student');
          calls++;
          return access.future;
        },
      );
      await tester.tap(find.text('Group C test'));
      await tester.pump();
      await tester.tap(find.text('Group C test'));
      await tester.pump();
      expect(calls, 1);
      expect(find.byType(CbtTestScreen), findsNothing);

      access.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(CbtTestScreen), findsOneWidget);
    },
  );

  testWidgets('Tests tab rejects enrollment results for a previous user', (
    tester,
  ) async {
    final access = Completer<bool>();
    String? uid = 'first';
    await _pumpTestsTab(
      tester,
      currentUid: () => uid,
      canAccess: (_) => access.future,
    );
    await tester.tap(find.text('Group C test'));
    await tester.pump();
    uid = 'second';
    access.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(CbtTestScreen), findsNothing);
  });

  for (final entry in [
    ('Free Group C demo', kGroupCPrelimsExamId, 'groupC', true),
    ('Group B test', kGroupBCombinedExamId, 'groupB', false),
  ]) {
    testWidgets('Tests tab opens ${entry.$1} without a paid check', (
      tester,
    ) async {
      await _pumpTestsTab(
        tester,
        title: entry.$1,
        examId: entry.$2,
        targetGroup: entry.$3,
        isFreeDemo: entry.$4,
        currentUid: () => null,
        canAccess: (_) async => throw StateError('should not be called'),
      );
      await tester.tap(find.text(entry.$1));
      await tester.pumpAndSettle();
      expect(find.byType(CbtTestScreen), findsOneWidget);
    });
  }
}

Future<void> _pumpTestsTab(
  WidgetTester tester, {
  String title = 'Group C test',
  String examId = kGroupCPrelimsExamId,
  String targetGroup = 'groupB',
  bool isFreeDemo = false,
  bool omitFreeMarker = false,
  required String? Function() currentUid,
  required Future<bool> Function(String) canAccess,
}) async {
  final firestore = FakeFirebaseFirestore();
  final repository = TestRepository(firestore: firestore);
  final test = TestItem(
    id: '',
    title: title,
    subtitle: '',
    durationSeconds: 600,
    correctMarks: 1,
    negativeMarks: 0,
    order: 0,
    examId: examId,
    targetGroup: targetGroup,
    isFreeDemo: isFreeDemo,
    questions: const [
      TestQuestion(
        question: 'Question?',
        options: ['A', 'B'],
        correctIndex: 0,
        explanation: 'Answer',
      ),
    ],
  );
  if (omitFreeMarker) {
    final data = test.toMap()
      ..remove('isFreeDemo')
      ..remove('isFreePreview');
    await firestore.collection('tests').doc('missing-free-marker').set(data);
  } else {
    await repository.add(test);
  }

  await tester.pumpWidget(
    MaterialApp(
      home: TestsTabScreen(
        repository: repository,
        progressRepository: StudentProgressRepository(firestore: firestore),
        attemptProgressRepository: TestAttemptProgressRepository(
          firestore: firestore,
          uid: 'student',
        ),
        currentUid: currentUid,
        canAccessPaidContent: canAccess,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TestItem _rootPreview() => TestItem.fromMap({
  'title': 'Root preview',
  'examId': kGroupCPrelimsExamId,
  'targetGroup': 'groupC',
  'isFreePreview': true,
  'questions': [
    {
      'question': 'Question?',
      'options': ['A', 'B'],
      'correctIndex': 0,
      'explanation': 'Answer',
    },
  ],
}, 'preview');

class _PublishedTests extends TestRepository {
  _PublishedTests(FakeFirebaseFirestore firestore, this.tests)
    : super(firestore: firestore);

  final List<TestItem> tests;

  @override
  Stream<List<TestItem>> watchPublished({
    String? examId,
    String? subjectId,
    String? chapterId,
    String? courseSlotId,
    String? courseTestType,
  }) => Stream.value(tests);
}
