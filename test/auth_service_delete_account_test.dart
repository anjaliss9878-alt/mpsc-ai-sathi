import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid, {this.deleteError, this.phoneNumber});

  @override
  final String uid;

  @override
  final String? phoneNumber;

  final Object? deleteError;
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

  test('deletes the phone profile with the account', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _FakeUser('student-1', phoneNumber: '+919876543210');
    final service = AuthService(auth: _FakeAuth(user), firestore: firestore);
    final phoneProfile = firestore.doc('users/${user.uid}');
    await phoneProfile.set({
      'phoneNumber': user.phoneNumber,
      'role': 'student',
      'updatedAt': 'now',
    });

    await service.deleteAccount();
    expect((await phoneProfile.get()).exists, isFalse);
    expect(user.deleteCalled, isTrue);
  });

  test('restores phone profile when auth deletion fails', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _FakeUser(
      'student-1',
      phoneNumber: '+919876543210',
      deleteError: FirebaseAuthException(code: 'requires-recent-login'),
    );
    final service = AuthService(auth: _FakeAuth(user), firestore: firestore);
    final phoneProfile = firestore.doc('users/${user.uid}');
    final data = {
      'phoneNumber': user.phoneNumber,
      'role': 'student',
      'updatedAt': 'now',
    };
    await phoneProfile.set(data);

    await expectLater(service.deleteAccount(), throwsA(isA<AuthException>()));
    expect((await phoneProfile.get()).data(), data);
  });

  test('restores profiles after an unexpected auth deletion failure', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _FakeUser(
      'student-1',
      phoneNumber: '+919876543210',
      deleteError: StateError('offline'),
    );
    final service = AuthService(auth: _FakeAuth(user), firestore: firestore);
    final phoneProfile = firestore.doc('users/${user.uid}');
    final data = {
      'phoneNumber': user.phoneNumber,
      'role': 'student',
      'updatedAt': 'now',
    };
    await phoneProfile.set(data);

    await expectLater(service.deleteAccount(), throwsA(isA<AuthException>()));
    expect((await phoneProfile.get()).data(), data);
  });

  test(
    'does not delete an admin role that cannot be safely restored',
    () async {
      final firestore = FakeFirebaseFirestore();
      final user = _FakeUser('admin-1', phoneNumber: '+919876543210');
      final service = AuthService(auth: _FakeAuth(user), firestore: firestore);
      final phoneProfile = firestore.doc('users/${user.uid}');
      await phoneProfile.set({
        'phoneNumber': user.phoneNumber,
        'role': 'admin',
        'updatedAt': 'now',
      });

      await expectLater(
        service.deleteAccount(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('support'),
          ),
        ),
      );
      expect((await phoneProfile.get()).data()?['role'], 'admin');
      expect(user.deleteCalled, isFalse);
    },
  );
}
