import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/video_item.dart';
import 'package:mpsc_combine_ai/rag/rag_exceptions.dart';
import 'package:mpsc_combine_ai/services/daily_ai_usage_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';

void main() {
  test('paid access is locked unless a student is enrolled', () async {
    final access = GroupCContentAccess(
      enrollmentRepository: GroupCRevisionCourseRepository(
        firestore: FakeFirebaseFirestore(),
      ),
    );
    expect(await access.canAccessPaidContent('anyone'), isFalse);
  });

  test('only an enrolled student gets paid access', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = GroupCRevisionCourseRepository(firestore: firestore);
    final access = GroupCContentAccess(enrollmentRepository: repository);

    expect(await access.canAccessPaidContent('student'), isFalse);
    await repository.startCourse('student');
    expect(await access.canAccessPaidContent('student'), isFalse);
    await firestore
        .collection('entitlements')
        .doc('student_$kMissionBatchId')
        .set({'uid': 'student', 'batchId': kMissionBatchId, 'unlocked': true});
    expect(await access.canAccessPaidContent('student'), isTrue);
  });

  test('course enrollment cannot be self-granted by Firestore clients', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, contains('match /revisionCourses/{courseId} {'));
    expect(rules, contains('allow read: if isOwner(uid) || isAdmin();'));
    expect(rules, contains('allow write: if isAdmin();'));
  });

  test('saved test attempt stores normalized sync fields', () async {
    final firestore = FakeFirebaseFirestore();
    final repo = StudentProgressRepository(firestore: firestore);
    await repo.saveTestAttempt(
      'u1',
      TestResult(
        testTitle: 'T',
        dateTime: DateTime(2026, 12, 7),
        totalQuestions: 2,
        attempted: 2,
        correct: 1,
        wrong: 1,
        score: 1,
        maxScore: 2,
        percentage: 50,
        timeTakenSeconds: 0,
        questionResults: const [
          QuestionResult(
            question: 'a',
            options: ['x', 'y'],
            correctIndex: 0,
            selectedIndex: 0,
            subjectId: 'polity',
            subjectTitle: 'Polity',
            chapterId: 'c1',
          ),
          QuestionResult(
            question: 'b',
            options: ['x', 'y'],
            correctIndex: 0,
            selectedIndex: 1,
            subjectId: 'polity',
            subjectTitle: 'Polity',
            chapterId: 'c2',
          ),
        ],
      ),
    );
    final docs = await firestore
        .collection('students')
        .doc('u1')
        .collection('testAttempts')
        .get();
    final data = docs.docs.single.data();
    expect(data['subjectId'], 'polity');
    expect(data['subjectName'], 'Polity');
    expect(data['chapterId'], 'c1');
    expect(data['accuracy'], 50.0);
    expect(data['weakTopics'], ['c2']);
    expect(data.containsKey('timestamp'), isTrue);
  });

  group('free preview flags', () {
    test('round-trip through note, PYQ, and video maps', () {
      final note = NoteItem.fromMap({'isFreePreview': true}, 'note-1');
      final pyq = PyqItem.fromMap({'isFreePreview': true}, 'pyq-1');
      final video = VideoItem.fromMap({'isFreePreview': true}, 'video-1');

      expect(note.toMap()['isFreePreview'], isTrue);
      expect(pyq.toMap()['isFreePreview'], isTrue);
      expect(video.toMap()['isFreePreview'], isTrue);
    });
  });

  group('daily AI usage', () {
    final date = DateTime(2026, 12, 5);
    late FakeFirebaseFirestore firestore;
    late DailyAiUsageRepository repository;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      repository = DailyAiUsageRepository(firestore: firestore);
    });

    test('allows five daily queries for a free user', () async {
      await firestore.collection('students').doc('free-user').set({
        'isPremium': false,
      });

      for (var i = 0; i < 5; i++) {
        await repository.consumeQuery('free-user', now: date);
      }

      await expectLater(
        repository.consumeQuery('free-user', now: date),
        throwsA(
          isA<RagException>().having(
            (error) => error.code,
            'code',
            'daily_ai_limit',
          ),
        ),
      );
      final usage = await firestore
          .collection('students')
          .doc('free-user')
          .collection('dailyAiUsage')
          .doc('2026-12-05')
          .get();
      expect(usage.data()?['count'], 5);
      expect(usage.data()?['limit'], 5);
    });

    test('allows 25 daily queries for a Group C enrollee', () async {
      final studentRef = firestore.collection('students').doc('enrolled-user');
      await studentRef.set({'isPremium': false});
      await studentRef
          .collection('revisionCourses')
          .doc(kGroupCRevisionCourseId)
          .set({
            'courseId': kGroupCRevisionCourseId,
            'startedAt': '2026-12-01T00:00:00.000',
          });
      await firestore
          .collection('entitlements')
          .doc('enrolled-user_$kMissionBatchId')
          .set({
            'uid': 'enrolled-user',
            'batchId': kMissionBatchId,
            'unlocked': true,
          });

      for (var i = 0; i < 25; i++) {
        await repository.consumeQuery('enrolled-user', now: date);
      }

      await expectLater(
        repository.consumeQuery('enrolled-user', now: date),
        throwsA(isA<RagException>()),
      );
      final usage = await studentRef
          .collection('dailyAiUsage')
          .doc('2026-12-05')
          .get();
      expect(usage.data()?['count'], 25);
      expect(usage.data()?['limit'], 25);
    });

    test('starts a new counter on the next day', () async {
      await firestore.collection('students').doc('daily-user').set({
        'isPremium': false,
      });
      await repository.consumeQuery('daily-user', now: date);
      await repository.consumeQuery('daily-user', now: DateTime(2026, 12, 6));

      final usage = await firestore
          .collection('students')
          .doc('daily-user')
          .collection('dailyAiUsage')
          .doc('2026-12-06')
          .get();
      expect(usage.data()?['count'], 1);
    });
  });
}
