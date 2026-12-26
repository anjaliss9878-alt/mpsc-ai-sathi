import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';

class _User extends Fake implements User {
  int deletes = 0;
  @override
  String get uid => 'phone-user';
  @override
  String? get phoneNumber => '+919876543210';
  @override
  List<UserInfo> get providerData => [];
  @override
  Future<void> delete() async {
    deletes++;
  }
}

class _UserCredential extends Fake implements UserCredential {
  @override
  User? get user => _User();

  @override
  AdditionalUserInfo? get additionalUserInfo => null;
}

class _Confirmation extends Fake implements ConfirmationResult {
  String? code;
  String? errorCode;

  @override
  Future<UserCredential> confirm(String verificationCode) async {
    code = verificationCode;
    if (errorCode != null) throw FirebaseAuthException(code: errorCode!);
    return _UserCredential();
  }
}

class _FirebaseAuth extends Fake implements FirebaseAuth {
  final confirmation = _Confirmation();
  String? phone;
  String? errorCode;
  int? resendToken;
  PhoneVerificationCompleted? autoComplete;
  AuthCredential? signedCredential;

  @override
  Future<ConfirmationResult> signInWithPhoneNumber(
    String phoneNumber, [
    RecaptchaVerifier? verifier,
  ]) async {
    phone = phoneNumber;
    if (errorCode != null) throw FirebaseAuthException(code: errorCode!);
    return confirmation;
  }

  @override
  Future<void> verifyPhoneNumber({
    String? phoneNumber,
    PhoneMultiFactorInfo? multiFactorInfo,
    required PhoneVerificationCompleted verificationCompleted,
    required PhoneVerificationFailed verificationFailed,
    required PhoneCodeSent codeSent,
    required PhoneCodeAutoRetrievalTimeout codeAutoRetrievalTimeout,
    String? autoRetrievedSmsCodeForTesting,
    Duration timeout = const Duration(seconds: 30),
    int? forceResendingToken,
    MultiFactorSession? multiFactorSession,
  }) async {
    phone = phoneNumber;
    resendToken = forceResendingToken;
    autoComplete = verificationCompleted;
    if (errorCode != null) {
      verificationFailed(FirebaseAuthException(code: errorCode!));
    } else {
      codeSent('verification-id', 42);
    }
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    signedCredential = credential;
    if (errorCode != null) throw FirebaseAuthException(code: errorCode!);
    return _UserCredential();
  }
}

class _ScreenAuth extends Fake implements AuthService {
  @override
  final ValueNotifier<bool> phoneFlowActive = ValueNotifier(false);
  final sent = <String>[];
  int? resendToken;
  int confirmations = 0;
  String? login;
  String? completedName;
  String? completedPassword;
  String? resetPassword;
  int signOuts = 0;
  final verifiedUser = _User();
  bool? isNewUser = false;
  void Function(PhoneVerificationSession)? autoVerified;

  @override
  Future<PhoneVerificationSession> sendPhoneOtp(
    String phoneNumber, {
    int? forceResendingToken,
    void Function(PhoneVerificationSession session)? onAutoVerified,
  }) async {
    sent.add(phoneNumber);
    resendToken = forceResendingToken;
    autoVerified = onAutoVerified;
    return const PhoneVerificationSession(
      verificationId: 'id',
      resendToken: 42,
    );
  }

  @override
  Future<User> signInWithPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async {
    confirmations++;
    return _User();
  }

  @override
  Future<PhoneOtpResult> verifyPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async {
    confirmations++;
    return PhoneOtpResult(user: verifiedUser, isNewUser: isNewUser);
  }

  @override
  Future<User> signIn({required String email, required String password}) async {
    login = email;
    return _User();
  }

  @override
  Future<void> completePhoneSignup({
    required String mobile,
    required String name,
    required String password,
  }) async {
    completedName = name;
    completedPassword = password;
  }

  @override
  Future<void> resetPhonePassword({
    required String mobile,
    required String password,
  }) async {
    resetPassword = password;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
  }
}

void main() {
  test('web sends +91 number and confirms the six-digit code', () async {
    final auth = _FirebaseAuth();
    final service = AuthService(
      auth: auth,
      firestore: FakeFirebaseFirestore(),
      isWeb: true,
    );
    final session = await service.sendPhoneOtp('+919876543210');
    expect(auth.phone, '+919876543210');
    expect(
      (await service.signInWithPhoneOtp(
        session: session,
        smsCode: '123456',
      )).uid,
      'phone-user',
    );
    expect(auth.confirmation.code, '123456');
  });

  test(
    'mobile passes resend token and constructs the phone credential',
    () async {
      final auth = _FirebaseAuth();
      final service = AuthService(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
        isWeb: false,
      );
      PhoneVerificationSession? auto;
      final session = await service.sendPhoneOtp(
        '+919876543210',
        forceResendingToken: 7,
        onAutoVerified: (value) => auto = value,
      );
      expect(auth.resendToken, 7);
      expect(session.verificationId, 'verification-id');
      expect(session.resendToken, 42);
      await service.signInWithPhoneOtp(session: session, smsCode: '123456');
      final credential = auth.signedCredential as PhoneAuthCredential;
      expect(credential.verificationId, 'verification-id');
      expect(credential.smsCode, '123456');
      final autoCredential = PhoneAuthProvider.credential(
        verificationId: 'auto-id',
        smsCode: '654321',
      );
      auth.autoComplete!(autoCredential);
      expect(auto?.autoCredential, same(autoCredential));
    },
  );

  test(
    'rejects invalid numbers and codes without contacting Firebase',
    () async {
      final auth = _FirebaseAuth();
      final service = AuthService(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
        isWeb: true,
      );
      await expectLater(
        service.sendPhoneOtp('+91123'),
        throwsA(isA<AuthException>()),
      );
      expect(auth.phone, isNull);
      await expectLater(
        service.signInWithPhoneOtp(
          session: PhoneVerificationSession(
            confirmationResult: auth.confirmation,
          ),
          smsCode: '12',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('6-digit OTP'),
          ),
        ),
      );
      expect(auth.confirmation.code, isNull);
    },
  );

  for (final entry in {
    'invalid-verification-code': 'incorrect',
    'invalid-credential': 'incorrect or expired',
    'session-expired': 'expired',
    'too-many-requests': 'Too many attempts',
  }.entries) {
    test('shows a useful phone error for ${entry.key}', () async {
      final auth = _FirebaseAuth();
      auth.confirmation.errorCode = entry.key;
      final service = AuthService(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
        isWeb: true,
      );
      final session = await service.sendPhoneOtp('+919876543210');
      await expectLater(
        service.signInWithPhoneOtp(session: session, smsCode: '123456'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains(entry.value),
          ),
        ),
      );
    });
  }

  test('explains unauthorized web domains', () async {
    final auth = _FirebaseAuth()..errorCode = 'unauthorized-domain';
    final service = AuthService(
      auth: auth,
      firestore: FakeFirebaseFirestore(),
      isWeb: true,
    );
    await expectLater(
      service.sendPhoneOtp('+919876543210'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          contains('not authorized'),
        ),
      ),
    );
  });

  test('maps mobile verification failures', () async {
    final auth = _FirebaseAuth()..errorCode = 'too-many-requests';
    final service = AuthService(
      auth: auth,
      firestore: FakeFirebaseFirestore(),
      isWeb: false,
    );
    await expectLater(
      service.sendPhoneOtp('+919876543210'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          contains('Too many attempts'),
        ),
      ),
    );
  });

  test(
    'creates phone profiles and preserves existing role and student fields',
    () async {
      final firestore = FakeFirebaseFirestore();
      final profiles = ProfileRepository(firestore: firestore);
      await profiles.ensurePhoneProfile(
        uid: 'new',
        phoneNumber: '+919876543210',
      );
      final newUser = (await firestore.doc('users/new').get()).data()!;
      expect(newUser['role'], 'student');
      expect(newUser['phoneNumber'], '+919876543210');
      expect(newUser['updatedAt'], isA<String>());
      expect(
        (await firestore.doc('students/new').get())
            .data()?['onboardingCompleted'],
        isFalse,
      );

      await firestore.doc('users/admin').set({
        'role': 'admin',
        'other': 'keep',
      });
      await firestore.doc('students/admin').set({
        'name': 'Existing',
        'mobile': 'alternate',
        'isBlocked': true,
        'assignedSubjectIds': ['history'],
      });
      await profiles.ensurePhoneProfile(
        uid: 'admin',
        phoneNumber: '+919876543210',
      );
      final admin = (await firestore.doc('users/admin').get()).data()!;
      expect(admin['role'], 'admin');
      expect(admin['other'], 'keep');
      expect(admin['phoneNumber'], '+919876543210');
      expect((await firestore.doc('students/admin').get()).data(), {
        'name': 'Existing',
        'mobile': 'alternate',
        'isBlocked': true,
        'assignedSubjectIds': ['history'],
      });

      await firestore.doc('users/legacy').set({'other': 'keep'});
      await profiles.ensurePhoneProfile(
        uid: 'legacy',
        phoneNumber: '+919876543210',
      );
      final legacy = (await firestore.doc('users/legacy').get()).data()!;
      expect(legacy['role'], 'student');
      expect(legacy['other'], 'keep');
    },
  );

  testWidgets('mobile password login is available on the shared login screen', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('Mobile number (+91)'), findsOneWidget);
    expect(find.text('Continue with Phone (OTP)'), findsNothing);
  });

  testWidgets('signup is visible on a small screen and opens OTP', (tester) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = _ScreenAuth();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 400),
            padding: EdgeInsets.only(top: 24, bottom: 24),
          ),
          child: LoginScreen(auth: auth),
        ),
      ),
    );
    final button = find.widgetWithText(
      OutlinedButton,
      'खाते नाही? नवीन नोंदणी करा\nNew user? Sign Up',
    );
    final heading = find.text('Log In');
    expect(heading, findsOneWidget);
    expect(button, findsOneWidget);
    expect(tester.getRect(heading).bottom, lessThan(tester.getRect(button).top));
    expect(tester.getRect(button).bottom, lessThanOrEqualTo(376));
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(PhoneOtpScreen), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });

  testWidgets('validates OTP and enforces the resend countdown', (
    tester,
  ) async {
    final auth = _ScreenAuth();
    await tester.pumpWidget(MaterialApp(home: PhoneOtpScreen(auth: auth)));
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(find.textContaining('10-digit mobile number'), findsOneWidget);
    expect(auth.sent, isEmpty);

    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(auth.sent, ['+919876543210']);
    expect(find.text('Resend OTP in 60 s'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    expect(find.textContaining('6-digit OTP'), findsWidgets);
    expect(auth.confirmations, 0);

    await tester.pump(const Duration(seconds: 60));
    await tester.tap(find.text('Resend OTP'));
    await tester.pump();
    expect(auth.sent, ['+919876543210', '+919876543210']);
    expect(auth.resendToken, 42);
  });

  testWidgets('ignores late automatic verification after changing number', (
    tester,
  ) async {
    final auth = _ScreenAuth();
    await tester.pumpWidget(MaterialApp(home: PhoneOtpScreen(auth: auth)));
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    final lateCallback = auth.autoVerified!;
    await tester.tap(find.text('Change phone number'));
    await tester.pump();
    lateCallback(
      PhoneVerificationSession(
        autoCredential: PhoneAuthProvider.credential(
          verificationId: 'old',
          smsCode: '123456',
        ),
      ),
    );
    await tester.pump();
    expect(auth.confirmations, 0);
    expect(find.text('Send OTP'), findsOneWidget);
  });

  testWidgets('mobile login uses password without sending an OTP', (
    tester,
  ) async {
    final auth = _ScreenAuth();
    await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
    await tester.enterText(find.byType(TextFormField).first, '9876543210');
    await tester.enterText(find.byType(TextFormField).last, 'secret');
    await tester.ensureVisible(find.text('लॉगिन करा').last);
    await tester.tap(find.text('लॉगिन करा').last);
    await tester.pump();
    expect(auth.login, '9876543210');
    expect(auth.sent, isEmpty);
  });

  testWidgets('mobile login accepts the Indian country prefix', (tester) async {
    final auth = _ScreenAuth();
    await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
    await tester.enterText(find.byType(TextFormField).first, '+919185004694');
    await tester.enterText(find.byType(TextFormField).last, 'secret');
    await tester.ensureVisible(find.text('लॉगिन करा').last);
    await tester.tap(find.text('लॉगिन करा').last);
    await tester.pump();
    expect(auth.login, '+919185004694');
    expect(auth.sent, isEmpty);
  });

  for (final purpose in PhoneOtpPurpose.values) {
    testWidgets('$purpose requires OTP before password form', (tester) async {
      final auth = _ScreenAuth()
        ..isNewUser = purpose == PhoneOtpPurpose.signup;
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneOtpScreen(auth: auth, purpose: purpose),
        ),
      );
      expect(find.text('Password (minimum 6 characters)'), findsNothing);
      await tester.enterText(find.byType(TextField), '9876543210');
      await tester.tap(find.text('Send OTP'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text('Verify & Continue'));
      await tester.pump();
      expect(auth.confirmations, 1);
      expect(auth.phoneFlowActive.value, isTrue);
      expect(find.text('Password (minimum 6 characters)'), findsOneWidget);
      if (purpose == PhoneOtpPurpose.signup) {
        await tester.enterText(find.byType(TextField).first, 'Student');
      }
      await tester.enterText(find.byType(TextField).last, 'newsecret');
      await tester.tap(
        find.text(
          purpose == PhoneOtpPurpose.signup
              ? 'Create account'
              : 'Reset password',
        ),
      );
      await tester.pump();
      expect(auth.phoneFlowActive.value, isFalse);
      if (purpose == PhoneOtpPurpose.signup) {
        expect(auth.completedName, 'Student');
        expect(auth.completedPassword, 'newsecret');
      } else {
        expect(auth.resetPassword, 'newsecret');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('password reset refuses and removes a newly created phone user', (
    tester,
  ) async {
    final auth = _ScreenAuth()..isNewUser = true;
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneOtpScreen(
          auth: auth,
          purpose: PhoneOtpPurpose.resetPassword,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    expect(auth.verifiedUser.deletes, 1);
    expect(auth.signOuts, 1);
    expect(auth.phoneFlowActive.value, isFalse);
    expect(find.textContaining('No account found'), findsOneWidget);
    expect(find.text('Reset password'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('existing phone users are directed to login or reset', (tester) async {
    final auth = _ScreenAuth()..isNewUser = false;
    await tester.pumpWidget(MaterialApp(home: PhoneOtpScreen(auth: auth)));
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    expect(auth.signOuts, 1);
    expect(find.textContaining('Log in or use Forgot Password'), findsOneWidget);
    expect(find.text('Create account'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
