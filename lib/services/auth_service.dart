import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';

/// Thrown by [AuthService] with a message that is safe to show directly to
/// the student (already translated into a friendly Marathi/English string).
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PhoneVerificationSession {
  const PhoneVerificationSession({
    this.verificationId,
    this.resendToken,
    this.confirmationResult,
    this.autoCredential,
  });

  final String? verificationId;
  final int? resendToken;
  final ConfirmationResult? confirmationResult;
  final PhoneAuthCredential? autoCredential;

  bool get isAutomaticallyVerified => autoCredential != null;
}

class PhoneOtpResult {
  const PhoneOtpResult({required this.user, required this.isNewUser});

  final User user;
  final bool? isNewUser;
}

const String _genericAuthError =
    'काहीतरी चुकले. कृपया पुन्हा प्रयत्न करा.\n'
    '(Something went wrong. Please try again.)';

/// Thin wrapper around [FirebaseAuth] used by the Login/Signup/Profile
/// screens. Kept as a single seam so the app's auth backend could be
/// swapped later without touching the UI.
class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore, bool? isWeb})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance,
      _isWeb = isWeb ?? kIsWeb;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final bool _isWeb;
  String? _pendingSignupUid;
  final ValueNotifier<bool> phoneFlowActive = ValueNotifier(false);

  static String normalizeIndianMobile(String mobile) {
    final input = mobile.trim();
    String digits;
    if (RegExp(r'^[0-9]{10}$').hasMatch(input)) {
      digits = input;
    } else if (RegExp(r'^\+?91[0-9]{10}$').hasMatch(input)) {
      digits = input.substring(input.length - 10);
    } else {
      throw const AuthException(
        'कृपया वैध 10 अंकी मोबाईल नंबर टाका.\n'
        '(Please enter a valid 10-digit mobile number.)',
      );
    }
    return '+91$digits';
  }

  static String syntheticEmailForMobile(String mobile) {
    return '${normalizeIndianMobile(mobile).substring(1)}@mpscaisaarthi.app';
  }

  static bool needsPhonePassword(User user) {
    final phone = user.phoneNumber;
    if (phone == null ||
        !RegExp(r'^\+91[0-9]{10}$').hasMatch(phone) ||
        user.email != null) {
      return false;
    }
    final providers = user.providerData;
    return providers.any((provider) => provider.providerId == 'phone') &&
        providers.every((provider) => provider.providerId == 'phone');
  }

  /// Emits sign-in state changes for billing and the admin gate.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Also emits provider changes, such as linking a phone account's password.
  Stream<User?> get userChanges => _auth.userChanges();

  User? get currentUser => _auth.currentUser;

  Future<User> signUp({required String email, required String password}) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException(
          'खाते तयार करता आले नाही. कृपया पुन्हा प्रयत्न करा.\n'
          '(Could not create the account. Please try again.)',
        );
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(_genericAuthError);
    }
  }

  Future<User> signIn({required String email, required String password}) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim().contains('@')
            ? email.trim()
            : syntheticEmailForMobile(email),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException(
          'लॉगिन करता आले नाही. कृपया पुन्हा प्रयत्न करा.\n'
          '(Could not log in. Please try again.)',
        );
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(_genericAuthError);
    }
  }

  Future<PhoneVerificationSession> sendPhoneOtp(
    String phoneNumber, {
    int? forceResendingToken,
    void Function(PhoneVerificationSession session)? onAutoVerified,
  }) async {
    if (!RegExp(r'^\+91[0-9]{10}$').hasMatch(phoneNumber)) {
      throw const AuthException(
        'कृपया वैध 10 अंकी मोबाईल नंबर टाका.\n'
        '(Please enter a valid 10-digit mobile number.)',
      );
    }
    try {
      if (_isWeb) {
        // Firebase Web creates its own invisible RecaptchaVerifier when none is passed.
        final confirmation = await _auth.signInWithPhoneNumber(phoneNumber);
        return PhoneVerificationSession(confirmationResult: confirmation);
      }

      final result = Completer<PhoneVerificationSession>();
      final verification = _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: forceResendingToken,
        verificationCompleted: (credential) {
          final session = PhoneVerificationSession(autoCredential: credential);
          if (!result.isCompleted) {
            result.complete(session);
          } else {
            onAutoVerified?.call(session);
          }
        },
        verificationFailed: (error) {
          if (!result.isCompleted) {
            result.completeError(
              AuthException(_messageFor(error, phone: true)),
            );
          }
        },
        codeSent: (verificationId, resendToken) {
          if (!result.isCompleted) {
            result.complete(
              PhoneVerificationSession(
                verificationId: verificationId,
                resendToken: resendToken,
              ),
            );
          }
        },
        codeAutoRetrievalTimeout: (verificationId) {
          if (!result.isCompleted) {
            result.complete(
              PhoneVerificationSession(verificationId: verificationId),
            );
          }
        },
      );
      final values = await Future.wait<PhoneVerificationSession?>([
        result.future,
        verification.then((_) => null),
      ]);
      return values.first!;
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error, phone: true));
    } on AuthException {
      rethrow;
    } catch (error) {
      debugPrint('Unexpected error sending phone OTP: ${error.runtimeType}');
      throw const AuthException(_genericAuthError);
    }
  }

  Future<User> signInWithPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async => (await verifyPhoneOtp(session: session, smsCode: smsCode)).user;

  Future<PhoneOtpResult> verifyPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async {
    if (!session.isAutomaticallyVerified &&
        !RegExp(r'^[0-9]{6}$').hasMatch(smsCode)) {
      throw const AuthException(
        'कृपया 6 अंकी OTP टाका.\n(Please enter the 6-digit OTP.)',
      );
    }
    try {
      final credential = session.autoCredential;
      final result = session.confirmationResult;
      late final UserCredential userCredential;
      if (credential != null) {
        userCredential = await _auth.signInWithCredential(credential);
      } else if (result != null) {
        userCredential = await result.confirm(smsCode);
      } else {
        final verificationId = session.verificationId;
        if (verificationId == null || verificationId.isEmpty) {
          throw const AuthException(
            'OTP सत्र कालबाह्य झाले आहे. नवीन OTP मागवा.\n'
            '(The verification session expired. Request a new OTP.)',
          );
        }
        userCredential = await _auth.signInWithCredential(
          PhoneAuthProvider.credential(
            verificationId: verificationId,
            smsCode: smsCode,
          ),
        );
      }
      final user = userCredential.user;
      if (user == null) {
        throw const AuthException(
          'फोन नंबरद्वारे लॉगिन करता आले नाही. कृपया पुन्हा प्रयत्न करा.\n'
          '(Could not sign in with this phone number. Please retry.)',
        );
      }
      return PhoneOtpResult(
        user: user,
        isNewUser: userCredential.additionalUserInfo?.isNewUser,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error, phone: true));
    } on AuthException {
      rethrow;
    } catch (error) {
      debugPrint('Unexpected error confirming phone OTP: ${error.runtimeType}');
      throw const AuthException(_genericAuthError);
    }
  }

  User _verifiedPhoneUser(String mobile) {
    final email = syntheticEmailForMobile(mobile);
    final user = _auth.currentUser;
    if (user == null || user.phoneNumber != normalizeIndianMobile(mobile)) {
      throw const AuthException(
        'मोबाईल नंबर पुन्हा पडताळा.\n(Please verify this mobile number again.)',
      );
    }
    if (user.email != null && user.email!.toLowerCase() != email) {
      throw const AuthException(
        'या नंबरचे खाते वेगळ्या ईमेलशी जोडलेले आहे.\n'
        '(This phone is linked to another email. Use email login or contact support.)',
      );
    }
    return user;
  }

  void _validatePassword(String password) {
    if (password.length < 6) {
      throw const AuthException(
        'पासवर्ड किमान 6 अक्षरांचा असावा.\n(Password must be at least 6 characters.)',
      );
    }
  }

  Future<bool> canCompletePhoneSignup(String mobile) async {
    final user = _verifiedPhoneUser(mobile);
    if (user.email != null ||
        user.providerData.any((provider) => provider.providerId != 'phone')) {
      return false;
    }
    final profile = await _firestore
        .collection(ProfileRepository.studentsCollection)
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));
    if (!profile.exists) return true;
    final data = profile.data();
    return data != null &&
        data['name'] == '' &&
        data['onboardingCompleted'] == false &&
        data['isBlocked'] != true;
  }

  Future<void> completePhoneSignup({
    required String mobile,
    required String name,
    required String password,
  }) async {
    final user = _verifiedPhoneUser(mobile);
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const AuthException('नाव टाका.\n(Please enter your name.)');
    }
    _validatePassword(password);
    try {
      if (_pendingSignupUid != user.uid) {
        if (user.providerData.any((provider) => provider.providerId == 'password')) {
          throw const AuthException(
            'हे खाते आधीच नोंदणीकृत आहे.\n'
            '(Account already registered. Log in or use Forgot Password.)',
          );
        }
        await user.linkWithCredential(
          EmailAuthProvider.credential(
            email: syntheticEmailForMobile(mobile),
            password: password,
          ),
        );
        _pendingSignupUid = user.uid;
      } else {
        await user.updatePassword(password);
      }
      await ProfileRepository(firestore: _firestore).completePhoneSignup(
        uid: user.uid,
        phoneNumber: normalizeIndianMobile(mobile),
        name: cleanName,
      );
      _pendingSignupUid = null;
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  Future<void> resetPhonePassword({
    required String mobile,
    required String password,
  }) async {
    final user = _verifiedPhoneUser(mobile);
    _validatePassword(password);
    try {
      if (user.providerData.any((provider) => provider.providerId == 'password')) {
        await user.updatePassword(password);
      } else {
        await user.linkWithCredential(
          EmailAuthProvider.credential(
            email: syntheticEmailForMobile(mobile),
            password: password,
          ),
        );
      }
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } catch (_) {
      throw const AuthException(_genericAuthError);
    }
  }

  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        'कृपया पुन्हा लॉगिन करून प्रयत्न करा.\n'
        '(Please log in again and retry.)',
      );
    }

    final profileRef = _firestore.collection('students').doc(user.uid);
    final userRef = _firestore.collection('users').doc(user.uid);
    try {
      final (profile, phoneProfile) = await _firestore.runTransaction((
        transaction,
      ) async {
        final student = (await transaction.get(profileRef)).data();
        final phone = (await transaction.get(userRef)).data();
        final hasPhoneProfile = phone != null &&
            phone.keys.any(
              (key) => {'role', 'phoneNumber', 'updatedAt'}.contains(key),
            );
        if (phone != null &&
            ((hasPhoneProfile &&
                (phone['role'] != 'student' ||
                phone['phoneNumber'] != user.phoneNumber ||
                phone['updatedAt'] is! String)) ||
                phone.keys.any(
                  (key) => !{
                    'role',
                    'phoneNumber',
                    'updatedAt',
                    'hasGroupCCourse',
                    'activeCourses',
                  }.contains(key),
                ))) {
          throw const AuthException(
            'हे खाते सुरक्षितपणे हटवण्यासाठी कृपया सहाय्य टीमशी संपर्क करा.\n'
            '(Please contact support to delete this account safely.)',
          );
        }
        transaction.delete(profileRef);
        if (phone != null) {
          if (phone.containsKey('hasGroupCCourse') ||
              phone.containsKey('activeCourses')) {
            if (hasPhoneProfile) {
              transaction.update(userRef, {
                'phoneNumber': FieldValue.delete(),
                'role': FieldValue.delete(),
                'updatedAt': FieldValue.delete(),
              });
            }
          } else {
            transaction.delete(userRef);
          }
        }
        return (student, phone);
      });
      try {
        await user.delete();
      } catch (error) {
        if (profile != null || phoneProfile != null) {
          try {
            final batch = _firestore.batch();
            if (profile != null) batch.set(profileRef, profile);
            if (phoneProfile != null) {
              if (phoneProfile.containsKey('hasGroupCCourse') ||
                  phoneProfile.containsKey('activeCourses')) {
                if (phoneProfile.containsKey('phoneNumber')) {
                  batch.set(userRef, {
                    'phoneNumber': phoneProfile['phoneNumber'],
                    'role': phoneProfile['role'],
                    'updatedAt': phoneProfile['updatedAt'],
                  }, SetOptions(merge: true));
                }
              } else {
                batch.set(userRef, phoneProfile);
              }
            }
            await batch.commit();
          } catch (error) {
            debugPrint('Profile restoration failed: ${error.runtimeType}');
            throw const AuthException(
              '(Could not restore your profiles. Please contact support.)',
            );
          }
        }
        if (error is FirebaseAuthException) {
          throw AuthException(_messageFor(error));
        }
        rethrow;
      }
      await _auth.signOut();
    } on AuthException {
      rethrow;
    } catch (error) {
      debugPrint('Unexpected error deleting account: ${error.runtimeType}');
      throw const AuthException(_genericAuthError);
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    _pendingSignupUid = null;
  }

  String _messageFor(FirebaseAuthException e, {bool phone = false}) {
    switch (e.code) {
      case 'email-already-in-use':
      case 'credential-already-in-use':
      case 'account-exists-with-different-credential':
      case 'provider-already-linked':
        return 'हा ईमेल आधीच नोंदणीकृत आहे. कृपया लॉगिन करा.\n'
            '(Account already registered. Log in or use Forgot Password.)';
      case 'invalid-email':
        return 'कृपया वैध ईमेल पत्ता टाका.\n'
            '(Please enter a valid email address.)';
      case 'weak-password':
        return 'पासवर्ड खूप कमजोर आहे. किमान 6 अक्षरे वापरा.\n'
            '(Password is too weak. Use at least 6 characters.)';
      case 'user-not-found':
        return 'या मोबाईल किंवा ईमेलसाठी खाते सापडले नाही.\n'
            '(No account found for this mobile number or email.)';
      case 'wrong-password':
        return 'चुकीचा मोबाईल/ईमेल किंवा पासवर्ड.\n'
            '(Incorrect mobile number/email or password.)';
      case 'invalid-credential':
        if (phone) {
          return 'OTP चुकीचा किंवा कालबाह्य आहे. कृपया तपासा किंवा नवीन OTP मागवा.\n'
              '(The OTP is incorrect or expired. Check it or request a new code.)';
        }
        return 'चुकीचा मोबाईल/ईमेल किंवा पासवर्ड.\n'
            '(Incorrect mobile number/email or password.)';
      case 'user-disabled':
        return 'हे खाते निष्क्रिय करण्यात आले आहे.\n'
            '(This account has been disabled.)';
      case 'too-many-requests':
        return 'खूप प्रयत्न झाले. कृपया थोड्या वेळाने पुन्हा प्रयत्न करा.\n'
            '(Too many attempts. Please try again later.)';
      case 'network-request-failed':
        return 'इंटरनेट कनेक्शन तपासा आणि पुन्हा प्रयत्न करा.\n'
            '(Please check your internet connection and retry.)';
      case 'invalid-phone-number':
      case 'missing-phone-number':
        return 'कृपया वैध +91 मोबाईल नंबर टाका.\n'
            '(Please enter a valid +91 mobile number.)';
      case 'invalid-verification-code':
        return 'OTP चुकीचा आहे. कृपया पुन्हा तपासा.\n'
            '(The OTP is incorrect. Please check and retry.)';
      case 'session-expired':
      case 'invalid-verification-id':
        return 'OTP कालबाह्य झाला आहे. नवीन OTP मागवा.\n'
            '(The OTP expired. Request a new code.)';
      case 'unauthorized-domain':
      case 'auth-domain-config-required':
        return 'या वेबसाइटवर फोन लॉगिन अधिकृत नाही. कृपया प्रशासकाशी संपर्क करा.\n'
            '(Phone login is not authorized for this website. Contact the administrator.)';
      case 'operation-not-allowed':
        return 'फोन लॉगिन सक्षम केलेले नाही. कृपया प्रशासकाशी संपर्क करा.\n'
            '(Phone login is not enabled. Contact the administrator.) '
            '(${e.code})';
      case 'captcha-check-failed':
      case 'web-context-cancelled':
        return 'वेब पडताळणी पूर्ण झाली नाही. कृपया पुन्हा प्रयत्न करा.\n'
            '(Web verification did not complete. Please retry.)';
      case 'quota-exceeded':
        return 'या नंबरसाठी SMS मर्यादा संपली आहे. थोड्या वेळाने पुन्हा प्रयत्न करा.\n'
            '(SMS quota exceeded for this number. Please retry later.)';
      case 'invalid-api-key':
      case 'api-key-not-valid':
      case 'configuration-not-found':
        return 'Firebase सेटअप अपूर्ण आहे. कृपया प्रशासकाशी संपर्क करा.\n'
            '(Firebase is not fully configured yet for this app.)';
      case 'requires-recent-login':
        return 'तुमच्या सुरक्षिततेसाठी कृपया पुन्हा पडताळणी करा.\n'
            '(For your security, log out and log in again, then retry.)';
      default:
        return e.message ?? e.code;
    }
  }
}

/// Shared instance used by the auth screens. Swap this single line if the
/// auth backend implementation ever changes.
final AuthService authService = AuthService();
