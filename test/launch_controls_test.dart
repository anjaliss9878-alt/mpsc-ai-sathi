import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/video_item.dart';
import 'package:mpsc_combine_ai/rag/rag_exceptions.dart';
import 'package:mpsc_combine_ai/services/daily_ai_usage_repository.dart';

void main() {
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
          .set({'courseId': kGroupCRevisionCourseId});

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
