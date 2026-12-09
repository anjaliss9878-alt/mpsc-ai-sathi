import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_video_player_screen.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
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
