import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

class TestInProgressSnapshot {
  const TestInProgressSnapshot({
    required this.answers,
    required this.currentQuestion,
    required this.remainingSeconds,
  });

  final List<int?> answers;
  final int currentQuestion;
  final int remainingSeconds;

  factory TestInProgressSnapshot.fromMap(Map<String, dynamic> map) {
    final rawAnswers = map['answers'];
    final answers = rawAnswers is Iterable
        ? rawAnswers
              .map((value) => value is num ? value.toInt() : null)
              .toList()
        : <int?>[];
    final savedAt = DateTime.tryParse(map['savedAt'] as String? ?? '');
    final elapsed = savedAt == null
        ? 0
        : DateTime.now().difference(savedAt).inSeconds.clamp(0, 3600);
    final remaining =
        ((map['remainingSeconds'] as num?)?.toInt() ?? 0) - elapsed;
    return TestInProgressSnapshot(
      answers: answers,
      currentQuestion: (map['currentQuestion'] as num?)?.toInt() ?? 0,
      remainingSeconds: remaining.clamp(0, 3600),
    );
  }
}

class TestAttemptDisplayStatus {
  const TestAttemptDisplayStatus({
    this.attemptCount = 0,
    this.latestPercentage,
    this.inProgress,
  });

  final int attemptCount;
  final double? latestPercentage;
  final TestInProgressSnapshot? inProgress;

  String get label {
    final active = inProgress;
    if (active != null) {
      final answered = active.answers.where((answer) => answer != null).length;
      return 'Resume · $answered questions answered';
    }
    if (attemptCount > 0) {
      return 'Attempted $attemptCount time${attemptCount == 1 ? '' : 's'}'
          '${latestPercentage == null ? '' : ' · latest ${latestPercentage!.toStringAsFixed(0)}%'}';
    }
    return 'Not attempted';
  }
}

class TestAttemptProgressRepository {
  TestAttemptProgressRepository({this._firestore, String? uid})
    : _uidOverride = uid;

  final FirebaseFirestore? _firestore;
  final String? _uidOverride;

  String? get _uid => _uidOverride ?? authService.currentUser?.uid;

  FirebaseFirestore get _database => _firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>>? _progressRef(String testId) {
    final uid = _uid;
    if (uid == null || testId.isEmpty) return null;
    return _database
        .collection('students')
        .doc(uid)
        .collection('testInProgress')
        .doc(testId);
  }

  Future<TestInProgressSnapshot?> load(String testId) async {
    final ref = _progressRef(testId);
    if (ref == null) return null;
    final snapshot = await ref.get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    final progress = TestInProgressSnapshot.fromMap(data);
    if (progress.remainingSeconds <= 0) {
      await ref.delete();
      return null;
    }
    return progress;
  }

  Future<void> save({
    required String testId,
    required List<int?> answers,
    required int currentQuestion,
    required int remainingSeconds,
  }) async {
    final ref = _progressRef(testId);
    if (ref == null) return;
    await ref.set({
      'answers': answers,
      'currentQuestion': currentQuestion,
      'remainingSeconds': remainingSeconds,
      'savedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> clear(String testId) async {
    final ref = _progressRef(testId);
    if (ref == null) return;
    await ref.delete();
  }

  Future<TestAttemptDisplayStatus> loadStatus(String testId) async {
    final uid = _uid;
    if (uid == null || testId.isEmpty) {
      return const TestAttemptDisplayStatus();
    }
    final studentRef = _database.collection('students').doc(uid);
    final results = await Future.wait([
      studentRef
          .collection('testAttempts')
          .where('testId', isEqualTo: testId)
          .get(),
      load(testId),
    ]);
    final attempts = results.first as QuerySnapshot<Map<String, dynamic>>;
    final progress = results.last as TestInProgressSnapshot?;
    final ordered = attempts.docs.toList()
      ..sort((left, right) {
        final leftDate = left.data()['dateTime'] as String? ?? '';
        final rightDate = right.data()['dateTime'] as String? ?? '';
        return rightDate.compareTo(leftDate);
      });
    final latestPercentage = ordered.isEmpty
        ? null
        : (ordered.first.data()['percentage'] as num?)?.toDouble();
    return TestAttemptDisplayStatus(
      attemptCount: attempts.docs.length,
      latestPercentage: latestPercentage,
      inProgress: progress,
    );
  }
}
