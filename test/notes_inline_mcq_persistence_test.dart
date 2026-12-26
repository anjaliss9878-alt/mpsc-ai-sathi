import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/mistake_book_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/services/teaching_slide_repository.dart';
import 'package:mpsc_combine_ai/widgets/notes_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'student';
}

class _Auth extends Fake implements AuthService {
  _Auth({this.signedIn = true});

  final bool signedIn;

  @override
  User? get currentUser => signedIn ? _User() : null;
}

class _FailAfterSaveOnce extends StudentProgressRepository {
  _FailAfterSaveOnce(FakeFirebaseFirestore db) : super(firestore: db);

  bool failed = false;
  final List<String?> attemptIds = [];

  @override
  Future<void> saveTestAttempt(
    String uid,
    TestResult result, {
    String? testId,
    String? attemptId,
    String kind = 'test',
    String subjectId = '',
    String chapterId = '',
    String areaId = '',
    bool recordMistakes = true,
  }) async {
    attemptIds.add(attemptId);
    await super.saveTestAttempt(
      uid,
      result,
      testId: testId,
      attemptId: attemptId,
      kind: kind,
      subjectId: subjectId,
      chapterId: chapterId,
      areaId: areaId,
      recordMistakes: recordMistakes,
    );
    if (!failed) {
      failed = true;
      throw StateError('Temporary failure');
    }
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openNote(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    StudentProgressRepository progress, {
    required bool paid,
    bool signedIn = true,
    String? answer = 'Wrong option',
    String markdown = '',
    ThemeData? theme,
  }) async {
    await db.collection('notes').doc('note').set({
      'subjectId': 'history',
      'chapterId': 'chapter',
      'title': 'Chapter note',
      'contentMarkdown': markdown,
      'published': true,
      'status': 'published',
      'mcqs': [
        {
          'question': 'Inline question',
          'options': ['Right option', 'Wrong option'],
          'correctIndex': 0,
          'explanation': 'Explanation',
        },
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: NotesDetailScreen(
          subjectTitle: 'History',
          chapter: const ChapterItem(
            id: 'chapter',
            subjectId: 'history',
            title: 'Chapter',
            order: 0,
          ),
          topicNumber: 1,
          repository: NotesRepository(firestore: db),
          mcqRepository: McqRepository(firestore: db),
          auth: _Auth(signedIn: signedIn),
          slideRepository: TeachingSlideRepository(firestore: db),
          pyqRepository: PyqRepository(firestore: db),
          progressRepository: progress,
          canAccessPaidContent: (_) async => paid,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (answer == null) return;
    await tester.scrollUntilVisible(
      find.text(answer),
      250,
      scrollable: find.descendant(
        of: find.byType(ResponsiveScrollView),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.tap(find.text(answer));
    await tester.pumpAndSettle();
  }

  testWidgets('notes heading remains readable in dark mode', (tester) async {
    final db = FakeFirebaseFirestore();
    final theme = ThemeData.dark();
    await openNote(
      tester,
      db,
      StudentProgressRepository(firestore: db),
      paid: false,
      answer: null,
      markdown: '## Section\n\nNotes body',
      theme: theme,
    );
    final heading = tester.widget<Text>(find.text('नोट्स'));
    expect(heading.style?.color, theme.colorScheme.onSurface);
  });

  testWidgets('paid inline answer is saved once, including after retry', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final progress = _FailAfterSaveOnce(db);
    await openNote(tester, db, progress, paid: true);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(progress.attemptIds, hasLength(2));
    expect(progress.attemptIds[0], progress.attemptIds[1]);
    final attempts = await progress.getTestAttempts('student');
    final mistakes = await MistakeBookRepository(firestore: db)
        .watch('student')
        .first;
    expect(attempts, hasLength(1));
    expect(attempts.single.wrong, 1);
    expect(mistakes, hasLength(1));
    expect(mistakes.single.mistakeCount, 1);
  });

  testWidgets('unpaid inline answer does not save an attempt or mistake', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    await openNote(tester, db, progress, paid: false);
    expect(await progress.getTestAttempts('student'), isEmpty);
    expect(await MistakeBookRepository(firestore: db).watch('student').first,
        isEmpty);
  });

  testWidgets('paid correct answer records an attempt without a mistake', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    await openNote(tester, db, progress, paid: true, answer: 'Right option');
    final attempts = await progress.getTestAttempts('student');
    expect(attempts, hasLength(1));
    expect(attempts.single.correct, 1);
    expect(await MistakeBookRepository(firestore: db).watch('student').first,
        isEmpty);
  });

  testWidgets('signed-out inline answer does not persist', (tester) async {
    final db = FakeFirebaseFirestore();
    final progress = StudentProgressRepository(firestore: db);
    await openNote(tester, db, progress, paid: true, signedIn: false);
    expect(await progress.getTestAttempts('student'), isEmpty);
    expect(await MistakeBookRepository(firestore: db).watch('student').first,
        isEmpty);
  });
}
