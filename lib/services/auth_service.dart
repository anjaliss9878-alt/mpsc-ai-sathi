import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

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

const String _genericAuthError =
    'काहीतरी चुकले. कृपया पुन्हा प्रयत्न करा.\n'
    '(Something went wrong. Please try again.)';

/// Thin wrapper around [FirebaseAuth] used by the Login/Signup/Profile
/// screens. Kept as a single seam so the app's auth backend could be
/// swapped later without touching the UI.
class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// Emits the current [User] (or `null` when signed out) — drives
  /// [AuthGate]'s logged-in/logged-out routing.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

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
        email: email.trim(),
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
  }) async {
    try {
      if (kIsWeb) {
        final confirmation = await _auth.signInWithPhoneNumber(phoneNumber);
        return PhoneVerificationSession(confirmationResult: confirmation);
      }

      final result = Completer<PhoneVerificationSession>();
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: forceResendingToken,
        verificationCompleted: (credential) {
          if (!result.isCompleted) {
            result.complete(
              PhoneVerificationSession(autoCredential: credential),
            );
          }
        },
        verificationFailed: (error) {
          if (!result.isCompleted) {
            result.completeError(AuthException(_messageFor(error)));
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
      return await result.future;
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(_genericAuthError);
    }
  }

  Future<User> signInWithPhoneOtp({
    required PhoneVerificationSession session,
    String smsCode = '',
  }) async {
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
      return user;
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(_genericAuthError);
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
    try {
      final profile = await profileRef.get();
      await profileRef.delete();
      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (profile.exists) {
          final data = profile.data();
          if (data == null) {
            throw const AuthException(
              '(Could not restore your student profile. Please contact support.)',
            );
          }
          try {
            await profileRef.set(data);
          } catch (_) {
            throw const AuthException(
              '(Could not restore your student profile. Please contact support.)',
            );
          }
        }
        throw AuthException(_messageFor(e));
      }
      await _auth.signOut();
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(_genericAuthError);
    }
  }

  Future<void> signOut() => _auth.signOut();

  String _messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'हा ईमेल आधीच नोंदणीकृत आहे. कृपया लॉगिन करा.\n'
            '(This email is already registered. Please log in.)';
      case 'invalid-email':
        return 'कृपया वैध ईमेल पत्ता टाका.\n'
            '(Please enter a valid email address.)';
      case 'weak-password':
        return 'पासवर्ड खूप कमजोर आहे. किमान 6 अक्षरे वापरा.\n'
            '(Password is too weak. Use at least 6 characters.)';
      case 'user-not-found':
        return 'या ईमेलसाठी कोणतेही खाते सापडले नाही.\n'
            '(No account found for this email.)';
      case 'wrong-password':
      case 'invalid-credential':
        return 'चुकीचा ईमेल किंवा पासवर्ड.\n'
            '(Incorrect email or password.)';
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
        return 'OTP कालबाह्य झाला आहे. नवीन OTP मागवा.\n'
            '(The OTP expired. Request a new code.)';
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
        return 'तुमच्या सुरक्षिततेसाठी, कृपया लॉगआउट करून पुन्हा लॉगिन करा आणि खाते हटवण्याचा पुन्हा प्रयत्न करा.\n'
            '(For your security, log out and log in again, then retry deleting your account.)';
      default:
        return e.message ?? e.code;
    }
  }
}

/// Shared instance used by the auth screens. Swap this single line if the
/// auth backend implementation ever changes.
final AuthService authService = AuthService();
