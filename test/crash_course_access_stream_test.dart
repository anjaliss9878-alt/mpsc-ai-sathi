import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

class _User extends Fake implements User {
  _User(this.uid);

  @override
  final String uid;
}

class _Auth extends Fake implements FirebaseAuth {
  final _changes = StreamController<User?>.broadcast(sync: true);
  User? current;
  int activeListeners = 0;
  int totalListeners = 0;

  void switchTo(String? uid) {
    current = uid == null ? null : _User(uid);
    _changes.add(current);
  }

  @override
  Stream<User?> userChanges() => Stream<User?>.multi((controller) {
    activeListeners++;
    totalListeners++;
    final subscription = _changes.stream.listen(controller.add);
    controller.add(current);
    controller.onCancel = () async {
      activeListeners--;
      await subscription.cancel();
    };
  });

  Future<void> dispose() => _changes.close();
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 300; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for stream state');
}

void main() {
  test('access listeners are shared, cancelled, and restarted safely', () async {
    final firestore = FakeFirebaseFirestore();
    final auth = _Auth()..current = _User('paid');
    final repository = CrashCourseRepository(firestore: firestore, auth: auth);
    final notes = repository.revisionNotes('history');
    await notes.doc('free').set({'isFreePreview': true});
    await notes.doc('paid').set({'isFreePreview': false});
    await firestore
        .doc('students/paid/revisionCourses/mpsc_group_c_revision_40_day')
        .set({'startedAt': '2026-01-01T00:00:00.000Z'});
    await firestore.doc('entitlements/paid_mission-24-jan-99').set({
      'uid': 'paid',
      'batchId': 'mission-24-jan-99',
      'unlocked': true,
    });

    final events = <List<String>>[];
    final first = repository.watchAccessibleDocuments(notes).listen(
      (documents) => events.add(documents.map((doc) => doc.id).toList()),
    );
    final second = repository.watchAccessibleDocuments(notes).listen((_) {});
    await _waitFor(() => events.any((event) => event.contains('paid')));
    expect(auth.activeListeners, 1);
    expect(auth.totalListeners, 1);

    final revokeIndex = events.length;
    await firestore
        .doc('entitlements/paid_mission-24-jan-99')
        .update({'status': null});
    await _waitFor(
      () => events.length > revokeIndex && events.last.contains('free'),
    );
    expect(events[revokeIndex], isEmpty);
    expect(
      events.skip(revokeIndex).any((event) => event.contains('paid')),
      isFalse,
    );
    await firestore
        .doc('entitlements/paid_mission-24-jan-99')
        .update({'status': 'PAID'});
    await _waitFor(() => events.last.contains('paid'));

    final switchIndex = events.length;
    auth.switchTo('unpaid');
    await _waitFor(
      () => events.length > switchIndex && events.last.contains('free'),
    );
    expect(events[switchIndex], isEmpty);
    expect(
      events.skip(switchIndex).any((event) => event.contains('paid')),
      isFalse,
    );

    await first.cancel();
    expect(auth.activeListeners, 1);
    await second.cancel();
    await _waitFor(() => auth.activeListeners == 0);

    final restarted = <List<String>>[];
    final third = repository.watchAccessibleDocuments(notes).listen(
      (documents) => restarted.add(documents.map((doc) => doc.id).toList()),
    );
    await _waitFor(() => restarted.any((event) => event.contains('free')));
    expect(auth.totalListeners, 2);
    expect(restarted.any((event) => event.contains('paid')), isFalse);
    await third.cancel();
    await _waitFor(() => auth.activeListeners == 0);
    await auth.dispose();
  });
}
