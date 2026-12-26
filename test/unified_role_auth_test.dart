import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/auth/auth_gate.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';

class _FakeAuth extends Fake implements AuthService {
  _FakeAuth(this.events);

  final _AuthEvents events;
  String? savedPassword;

  @override
  final ValueNotifier<bool> phoneFlowActive = ValueNotifier(false);

  @override
  Stream<User?> get userChanges => events.stream;

  @override
  Future<void> signOut() async => events.emit(null);

  @override
  Future<PhoneVerificationSession> sendPhoneOtp(
    String phoneNumber, {
    int? forceResendingToken,
    void Function(PhoneVerificationSession session)? onAutoVerified,
  }) async => const PhoneVerificationSession(verificationId: 'id');

  @override
  Future<PhoneOtpResult> verifyPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async => PhoneOtpResult(
    user: _User('student-uid', phoneNumber: '+919876543210', providers: ['phone']),
    isNewUser: false,
  );

  @override
  Future<void> resetPhonePassword({
    required String mobile,
    required String password,
  }) async {
    savedPassword = password;
    events.emit(_User(
      'student-uid',
      phoneNumber: '+919876543210',
      email: '919876543210@mpscaisaarthi.app',
      providers: ['phone', 'password'],
    ));
  }
}

class _Provider extends Fake implements UserInfo {
  _Provider(this.providerId);

  @override
  final String providerId;
}

class _User extends Fake implements User {
  _User(this.uid, {this.phoneNumber, this.email, this.providers = const []});

  @override
  final String uid;

  @override
  final String? phoneNumber;

  @override
  final String? email;

  final List<String> providers;

  @override
  List<UserInfo> get providerData =>
      providers.map((provider) => _Provider(provider)).toList();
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
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Student Home'), findsNothing);
  });

  testWidgets('student accounts route home and logout to login', (
    tester,
  ) async {
    final auth = _AuthEvents(_User('admin-uid'));
    addTearDown(auth.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.doc('students/admin-uid').set({'name': 'Student'});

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

    expect(find.text('Admin Dashboard'), findsNothing);
    expect(find.text('Student Home'), findsOneWidget);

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

  testWidgets('student routing checks the account role', (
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
  });

  testWidgets('phone profile sync blocks routing and can be retried', (
    tester,
  ) async {
    final auth = _AuthEvents(
      _User(
        'student-uid',
        phoneNumber: '+919876543210',
        providers: ['phone', 'password'],
      ),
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

  testWidgets('restarted phone-only signup requires OTP and password', (
    tester,
  ) async {
    final auth = _AuthEvents(
      _User('student-uid', phoneNumber: '+919876543210', providers: ['phone']),
    );
    final service = _FakeAuth(auth);
    addTearDown(auth.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.doc('students/student-uid').set({'name': 'Existing'});
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          auth: service,
          isAdmin: (_) async => false,
          profiles: ProfileRepository(firestore: firestore),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Student Home'), findsNothing);
    expect(find.textContaining('set a password to finish signup'), findsOneWidget);

    await tester.tap(find.text('Verify and set password'));
    await tester.pumpAndSettle();
    final otp = tester.widget<PhoneOtpScreen>(find.byType(PhoneOtpScreen));
    expect(otp.purpose, PhoneOtpPurpose.resetPassword);
    expect(find.text('Send OTP'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'newsecret');
    await tester.tap(find.text('Reset password'));
    await tester.pumpAndSettle();
    expect(service.savedPassword, 'newsecret');
    expect(find.text('Student Home'), findsOneWidget);
    expect(
      (await firestore.doc('students/student-uid').get()).data()?['name'],
      'Existing',
    );
  });

  testWidgets('phone-only admin still routes to admin', (tester) async {
    final auth = _AuthEvents(
      _User('admin-uid', phoneNumber: '+919876543210', providers: ['phone']),
    );
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          authStateChanges: auth.stream,
          isAdmin: (_) async => true,
          adminChild: const Text('Admin Home'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Admin Home'), findsOneWidget);
    expect(find.text('Verify and set password'), findsNothing);
  });

  testWidgets('phone-only signup recovery can sign out', (tester) async {
    final events = _AuthEvents(
      _User('student-uid', phoneNumber: '+919876543210', providers: ['phone']),
    );
    addTearDown(events.close);
    final service = _FakeAuth(events);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student Home'),
          auth: service,
          isAdmin: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
