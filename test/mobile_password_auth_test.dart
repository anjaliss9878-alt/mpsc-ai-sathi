import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

class _Provider extends Fake implements UserInfo {
  _Provider(this.providerId);
  @override
  final String providerId;
}

class _User extends Fake implements User {
  _User({this.email, this.passwordLinked = false});

  @override
  String get uid => 'student';
  @override
  String? get phoneNumber => '+919876543210';
  @override
  String? email;
  bool passwordLinked;
  EmailAuthCredential? linked;
  String? newPassword;
  String? linkError;

  @override
  List<UserInfo> get providerData => [
    _Provider('phone'),
    if (passwordLinked) _Provider('password'),
  ];

  @override
  Future<UserCredential> linkWithCredential(AuthCredential credential) async {
    if (linkError != null) throw FirebaseAuthException(code: linkError!);
    linked = credential as EmailAuthCredential;
    email = linked!.email;
    passwordLinked = true;
    return _Credential(this);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    this.newPassword = newPassword;
  }
}

class _Credential extends Fake implements UserCredential {
  _Credential(this.user);
  @override
  final User? user;
}

class _Auth extends Fake implements FirebaseAuth {
  _Auth(this.user);
  final _User user;
  String? email;
  String? password;
  String? errorCode;
  int otpCalls = 0;

  @override
  User? get currentUser => user;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    this.email = email;
    this.password = password;
    if (errorCode != null) throw FirebaseAuthException(code: errorCode!);
    return _Credential(user);
  }

  @override
  Future<ConfirmationResult> signInWithPhoneNumber(
    String phoneNumber, [
    RecaptchaVerifier? verifier,
  ]) async {
    otpCalls++;
    throw StateError('Login must not send OTP');
  }
}

void main() {
  test('normalizes Indian numbers without stripping a ten-digit 91 prefix', () {
    expect(AuthService.syntheticEmailForMobile('9876543210'),
        '919876543210@mpscaisaarthi.app');
    for (final value in ['9185004694', '919185004694', '+919185004694']) {
      expect(AuthService.normalizeIndianMobile(value), '+919185004694');
      expect(AuthService.syntheticEmailForMobile(value),
          '919185004694@mpscaisaarthi.app');
    }
    for (final value in ['+9185004694', '123456789', '987654321a', '']) {
      expect(() => AuthService.syntheticEmailForMobile(value),
          throwsA(isA<AuthException>()));
    }
  });

  test('mobile password login maps the number without requesting OTP', () async {
    final auth = _Auth(_User());
    final service = AuthService(auth: auth, firestore: FakeFirebaseFirestore());
    await service.signIn(email: '9876543210', password: 'secret');
    expect(auth.email, '919876543210@mpscaisaarthi.app');
    expect(auth.password, 'secret');
    expect(auth.otpCalls, 0);
    await service.signIn(email: 'admin@example.com', password: 'secret');
    expect(auth.email, 'admin@example.com');
  });

  test('mobile password login preserves a ten-digit number starting with 91', () async {
    final auth = _Auth(_User());
    final service = AuthService(auth: auth, firestore: FakeFirebaseFirestore());
    for (final mobile in ['9185004694', '919185004694', '+919185004694']) {
      await service.signIn(email: mobile, password: 'secret');
      expect(auth.email, '919185004694@mpscaisaarthi.app');
      expect(auth.password, 'secret');
    }
    expect(auth.otpCalls, 0);
  });

  for (final code in ['wrong-password', 'invalid-credential', 'user-not-found']) {
    test('login reports $code', () async {
      final auth = _Auth(_User())..errorCode = code;
      final service = AuthService(auth: auth, firestore: FakeFirebaseFirestore());
      await expectLater(
        service.signIn(email: '9876543210', password: 'incorrect'),
        throwsA(isA<AuthException>().having(
          (e) => e.message,
          'message',
          contains(code == 'user-not-found' ? 'No account found' : 'Incorrect'),
        )),
      );
    });
  }

  test('signup links verified phone to password and preserves student fields', () async {
    final user = _User();
    final db = FakeFirebaseFirestore();
    await db.collection('students').doc('student').set({
      'isBlocked': true,
      'assignedSubjectIds': ['history'],
    });
    final service = AuthService(auth: _Auth(user), firestore: db);
    await service.completePhoneSignup(
      mobile: '9876543210',
      name: ' Student ',
      password: 'secret',
    );
    expect(user.linked!.email, '919876543210@mpscaisaarthi.app');
    expect(user.linked!.password, 'secret');
    final profile = (await db.collection('students').doc('student').get()).data()!;
    expect(profile['name'], 'Student');
    expect(profile['phoneNumber'], '+919876543210');
    expect(profile['role'], 'student');
    expect(profile['isBlocked'], true);
    expect(profile['assignedSubjectIds'], ['history']);
    final account = (await db.collection('users').doc('student').get()).data()!;
    expect(account['phoneNumber'], '+919876543210');
    expect(account['role'], 'student');
  });

  test('signup rejects an already linked or conflicting credential', () async {
    final linked = _User(email: '919876543210@mpscaisaarthi.app', passwordLinked: true);
    final service = AuthService(auth: _Auth(linked), firestore: FakeFirebaseFirestore());
    await expectLater(
      service.completePhoneSignup(mobile: '9876543210', name: 'A', password: 'secret'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Forgot Password'))),
    );
    final conflicting = _User()..linkError = 'credential-already-in-use';
    final other = AuthService(auth: _Auth(conflicting), firestore: FakeFirebaseFirestore());
    await expectLater(
      other.completePhoneSignup(mobile: '9876543210', name: 'A', password: 'secret'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Forgot Password'))),
    );
  });

  test('only incomplete phone-only accounts can resume signup', () async {
    final user = _User();
    final db = FakeFirebaseFirestore();
    final service = AuthService(auth: _Auth(user), firestore: db);
    expect(await service.canCompletePhoneSignup('9876543210'), isTrue);

    final profile = db.collection('students').doc('student');
    await profile.set({
      'name': '',
      'onboardingCompleted': false,
    });
    expect(await service.canCompletePhoneSignup('9876543210'), isTrue);

    await profile.update({'isBlocked': true});
    expect(await service.canCompletePhoneSignup('9876543210'), isFalse);
    await profile.set({'name': 'Existing', 'onboardingCompleted': false});
    expect(await service.canCompletePhoneSignup('9876543210'), isFalse);
    await profile.set({'name': ''});
    expect(await service.canCompletePhoneSignup('9876543210'), isFalse);

    await profile.delete();
    user.passwordLinked = true;
    expect(await service.canCompletePhoneSignup('9876543210'), isFalse);
  });

  test('only phone-only users require password setup after restart', () {
    expect(AuthService.needsPhonePassword(_User()), isTrue);
    expect(AuthService.needsPhonePassword(_User(passwordLinked: true)), isFalse);
    expect(
      AuthService.needsPhonePassword(_User(email: 'student@example.com')),
      isFalse,
    );
  });

  test('OTP password reset updates linked users and links phone-only users', () async {
    final linked = _User(email: '919876543210@mpscaisaarthi.app', passwordLinked: true);
    final service = AuthService(auth: _Auth(linked), firestore: FakeFirebaseFirestore());
    await service.resetPhonePassword(mobile: '9876543210', password: 'newsecret');
    expect(linked.newPassword, 'newsecret');
    expect(linked.linked, isNull);

    final phoneOnly = _User();
    final other = AuthService(auth: _Auth(phoneOnly), firestore: FakeFirebaseFirestore());
    await other.resetPhonePassword(mobile: '9876543210', password: 'newsecret');
    expect(phoneOnly.linked!.email, '919876543210@mpscaisaarthi.app');
    expect(phoneOnly.linked!.password, 'newsecret');
  });

  test('reset rejects other linked emails and invalid passwords', () async {
    final user = _User(email: 'admin@example.com', passwordLinked: true);
    final service = AuthService(auth: _Auth(user), firestore: FakeFirebaseFirestore());
    await expectLater(
      service.resetPhonePassword(mobile: '9876543210', password: 'secret'),
      throwsA(isA<AuthException>()),
    );
    expect(user.newPassword, isNull);
    final phoneOnly = _User();
    final other = AuthService(auth: _Auth(phoneOnly), firestore: FakeFirebaseFirestore());
    await expectLater(
      other.resetPhonePassword(mobile: '9876543210', password: 'short'),
      throwsA(isA<AuthException>()),
    );
    expect(phoneOnly.linked, isNull);
  });
}
