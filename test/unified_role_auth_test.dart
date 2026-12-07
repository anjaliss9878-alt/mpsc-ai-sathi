import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/auth/auth_gate.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';

class _User extends Fake implements User {
  _User(this.uid, {this.phoneNumber});

  @override
  final String uid;

  @override
  final String? phoneNumber;
}

class _RetryProfiles extends ProfileRepository {
  _RetryProfiles(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  int attempts = 0;

  @override
  Future<void> ensurePhoneProfile({
    required String uid,
    required String phoneNumber,
  }) async {
    if (attempts++ == 0) throw StateError('offline');
    await super.ensurePhoneProfile(uid: uid, phoneNumber: phoneNumber);
  }
}

class _AuthEvents {
  _AuthEvents(this._current);

  final StreamController<User?> _controller =
      StreamController<User?>.broadcast();
  User? _current;

  Stream<User?> get stream => Stream<User?>.multi((output) {
    output.add(_current);
    final subscription = _controller.stream.listen(
      output.add,
      onError: output.addError,
    );
    output.onCancel = subscription.cancel;
  });

  void emit(User? user) {
    _current = user;
    _controller.add(user);
  }

  Future<void> close() => _controller.close();
}

void main() {
  testWidgets('signed-out users see the shared login screen', (tester) async {
    final auth = _AuthEvents(null);
    addTearDown(auth.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          authStateChanges: auth.stream,
          isAdmin: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Student Home'), findsNothing);
  });

  testWidgets('admin accounts route to the admin portal and logout to login', (
    tester,
  ) async {
    final auth = _AuthEvents(_User('admin-uid'));
    addTearDown(auth.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          adminChild: const Text('Admin Dashboard'),
          authStateChanges: auth.stream,
          isAdmin: (uid) async => uid == 'admin-uid',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin Dashboard'), findsOneWidget);
    expect(find.text('Student Home'), findsNothing);

    auth.emit(null);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Admin Dashboard'), findsNothing);
  });

  testWidgets('non-admin accounts route to the student dashboard', (
    tester,
  ) async {
    final auth = _AuthEvents(_User('student-uid'));
    addTearDown(auth.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('students').doc('student-uid').set({
      'name': 'Student',
      'email': 'student@example.test',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          authStateChanges: auth.stream,
          isAdmin: (_) async => false,
          profiles: ProfileRepository(firestore: firestore),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Student Home'), findsOneWidget);
    expect(find.text('Admin Dashboard'), findsNothing);
  });

  testWidgets('role lookup errors fail closed and can be retried', (
    tester,
  ) async {
    final auth = _AuthEvents(_User('student-uid'));
    addTearDown(auth.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('students').doc('student-uid').set({
      'name': 'Student',
      'email': 'student@example.test',
    });
    var attempts = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          authStateChanges: auth.stream,
          isAdmin: (_) async {
            if (attempts++ == 0) throw StateError('offline');
            return false;
          },
          profiles: ProfileRepository(firestore: firestore),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not verify the account role'),
      findsOneWidget,
    );
    expect(find.text('Student Home'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Student Home'), findsOneWidget);
  });

  testWidgets('phone profile sync blocks routing and can be retried', (
    tester,
  ) async {
    final auth = _AuthEvents(
      _User('student-uid', phoneNumber: '+919876543210'),
    );
    addTearDown(auth.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.doc('students/student-uid').set({'name': 'Student'});
    final profiles = _RetryProfiles(firestore);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          authStateChanges: auth.stream,
          isAdmin: (_) async => false,
          profiles: profiles,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not save your phone profile'),
      findsOneWidget,
    );
    expect(find.text('Student Home'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Student Home'), findsOneWidget);
    expect(
      (await firestore.doc('users/student-uid').get()).data()?['phoneNumber'],
      '+919876543210',
    );
  });
}
