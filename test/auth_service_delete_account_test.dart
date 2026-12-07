import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid, {this.deleteError});

  @override
  final String uid;

  final FirebaseAuthException? deleteError;
  bool deleteCalled = false;

  @override
  Future<void> delete() async {
    deleteCalled = true;
    if (deleteError case final error?) throw error;
  }
}

class _FakeAuth extends Fake implements FirebaseAuth {
  _FakeAuth(this._user);

  User? _user;
  bool signedOut = false;

  @override
  User? get currentUser => _user;

  @override
  Future<void> signOut() async {
    signedOut = true;
    _user = null;
  }
}

void main() {
  test('deletes the profile and auth user, then signs out', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _FakeUser('student-1');
    final auth = _FakeAuth(user);
    final service = AuthService(auth: auth, firestore: firestore);
    final profile = firestore.doc('students/${user.uid}');
    await profile.set({'name': 'Student'});

    await service.deleteAccount();

    expect((await profile.get()).exists, isFalse);
    expect(user.deleteCalled, isTrue);
    expect(auth.signedOut, isTrue);
  });

  test('explains recent-login errors in clear language', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _FakeUser(
      'student-1',
      deleteError: FirebaseAuthException(code: 'requires-recent-login'),
    );
    final auth = _FakeAuth(user);
    final service = AuthService(auth: auth, firestore: firestore);
    final profile = firestore.doc('students/${user.uid}');
    await profile.set({'name': 'Student'});

    await expectLater(
      service.deleteAccount(),
      throwsA(
        isA<AuthException>().having(
          (error) => error.message,
          'message',
          contains('log out and log in again'),
        ),
      ),
    );
    expect((await profile.get()).data(), {'name': 'Student'});
    expect(auth.signedOut, isFalse);
  });
}
