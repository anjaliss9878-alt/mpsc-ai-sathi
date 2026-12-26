import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

enum PhoneOtpPurpose { signup, resetPassword }

class PhoneOtpScreen extends StatefulWidget {
  const PhoneOtpScreen({
    super.key,
    this.auth,
    this.purpose = PhoneOtpPurpose.signup,
  });

  final AuthService? auth;
  final PhoneOtpPurpose purpose;

  @override
  State<PhoneOtpScreen> createState() => _PhoneOtpScreenState();
}

class _PhoneOtpScreenState extends State<PhoneOtpScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  Timer? _resendTimer;
  PhoneVerificationSession? _session;
  String? _errorMessage;
  String _phoneNumber = '';
  int _resendSeconds = 0;
  bool _isSending = false;
  bool _isVerifying = false;
  bool _codeSent = false;
  bool _verified = false;
  bool _cannotComplete = false;
  int _verificationAttempt = 0;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    if (!_verified) (widget.auth ?? authService).phoneFlowActive.value = false;
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _sendOtp({bool resend = false}) async {
    if (_isSending || _isVerifying) return;
    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      setState(() {
        _errorMessage =
            'कृपया 10 अंकी मोबाईल नंबर टाका.\n(Enter a valid 10-digit mobile number.)';
      });
      return;
    }
    if (resend && _resendSeconds > 0) return;

    final phoneNumber = '+91$digits';
    final attempt = ++_verificationAttempt;
    (widget.auth ?? authService).phoneFlowActive.value = true;
    setState(() {
      _isSending = true;
      _errorMessage = null;
      _phoneNumber = phoneNumber;
    });
    try {
      final session = await (widget.auth ?? authService).sendPhoneOtp(
        phoneNumber,
        forceResendingToken: resend ? _session?.resendToken : null,
        onAutoVerified: (session) {
          if (mounted && attempt == _verificationAttempt) {
            unawaited(_completeSignIn(session, smsCode: ''));
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _phoneNumber = phoneNumber;
        _codeSent = !session.isAutomaticallyVerified;
        _otpController.clear();
      });
      if (session.isAutomaticallyVerified) {
        await _completeSignIn(session, smsCode: '');
      } else {
        _startResendTimer();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error is AuthException
            ? error.message
            : 'OTP पाठवता आला नाही. कृपया पुन्हा प्रयत्न करा.\n'
                  '(Could not send the OTP. Please retry.)';
      });
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _completeSignIn(
    PhoneVerificationSession session, {
    required String smsCode,
  }) async {
    if (_isVerifying || _verified) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });
    try {
      final service = widget.auth ?? authService;
      final result = await service.verifyPhoneOtp(
        session: session,
        smsCode: smsCode,
      );
      if (!mounted) return;
      setState(() => _verified = true);
      if (widget.purpose == PhoneOtpPurpose.resetPassword &&
          result.isNewUser == true) {
        setState(() => _cannotComplete = true);
        await result.user.delete();
        await service.signOut();
        service.phoneFlowActive.value = false;
        if (!mounted) return;
        setState(() {
          _verified = false;
          _cannotComplete = false;
          _codeSent = false;
          _errorMessage =
              'या नंबरवर खाते सापडले नाही. कृपया नोंदणी करा.\n'
              '(No account found for this number. Please sign up.)';
        });
        return;
      }
      if (result.isNewUser == null) {
        setState(() => _cannotComplete = true);
        await service.signOut();
        service.phoneFlowActive.value = false;
        if (!mounted) return;
        setState(() {
          _verified = false;
          _cannotComplete = false;
          _codeSent = false;
          _errorMessage = 'Could not verify whether this account exists. Please retry.';
        });
        return;
      }
      if (widget.purpose == PhoneOtpPurpose.signup) {
        setState(() => _cannotComplete = true);
        final hasPassword = result.user.providerData.any(
          (provider) => provider.providerId == 'password',
        );
        final canComplete = !hasPassword &&
            (result.isNewUser == true ||
                await service.canCompletePhoneSignup(_phoneNumber));
        if (!mounted) return;
        if (!canComplete) {
          await service.signOut();
          service.phoneFlowActive.value = false;
          if (!mounted) return;
          setState(() {
            _verified = false;
            _cannotComplete = false;
            _codeSent = false;
            _errorMessage =
                'हे खाते आधीच नोंदणीकृत आहे.\n'
                '(Account already registered. Log in or use Forgot Password.)';
          });
        } else {
          setState(() => _cannotComplete = false);
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error is AuthException
            ? error.message
            : 'लॉगिन पूर्ण करता आले नाही. कृपया पुन्हा प्रयत्न करा.\n'
                  '(Could not complete sign-in. Please retry.)';
      });
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _finish() async {
    if (_isVerifying) return;
    final service = widget.auth ?? authService;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });
    try {
      final mobile = _phoneNumber.substring(3);
      if (widget.purpose == PhoneOtpPurpose.signup) {
        await service.completePhoneSignup(
          mobile: mobile,
          name: _nameController.text,
          password: _passwordController.text,
        );
      } else {
        await service.resetPhonePassword(
          mobile: mobile,
          password: _passwordController.text,
        );
      }
      service.phoneFlowActive.value = false;
      if (!mounted) return;
      _verified = false;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error is AuthException
              ? error.message
              : 'माहिती जतन करता आली नाही. पुन्हा प्रयत्न करा.\n'
                    '(Could not save your account. Please retry.)';
        });
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _cancelVerified() async {
    setState(() => _isVerifying = true);
    try {
      final service = widget.auth ?? authService;
      await service.signOut();
      service.phoneFlowActive.value = false;
      if (!mounted) return;
      _verified = false;
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Could not sign out: $error');
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  void _verifyOtp() {
    final code = _otpController.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() {
        _errorMessage =
            'कृपया 6 अंकी OTP टाका.\n(Please enter the 6-digit OTP.)';
      });
      return;
    }
    final session = _session;
    if (session == null) {
      setState(() {
        _errorMessage =
            'OTP सत्र कालबाह्य झाले आहे. नवीन OTP मागवा.\n'
            '(The verification session expired. Request a new OTP.)';
      });
      return;
    }
    _completeSignIn(session, smsCode: code);
  }

  void _changePhoneNumber() {
    _verificationAttempt++;
    _resendTimer?.cancel();
    setState(() {
      _session = null;
      _codeSent = false;
      _resendSeconds = 0;
      _errorMessage = null;
      _otpController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isSending || _isVerifying;
    return PopScope(
      canPop: !_verified && !busy,
      child: Scaffold(
      appBar: AppBar(title: Text(widget.purpose == PhoneOtpPurpose.signup
          ? 'Sign up · OTP' : 'Forgot password · OTP')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.phone_android_rounded,
                        size: 42,
                        color: Color(0xFF0B2A4A),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _verified
                            ? (widget.purpose == PhoneOtpPurpose.signup
                                ? 'Complete sign up'
                                : 'Set a new password')
                            : _codeSent
                            ? 'Enter verification code'
                            : 'Verify your mobile number',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _verified
                            ? 'Verified: $_phoneNumber'
                            : _codeSent
                            ? 'We sent a 6-digit code to $_phoneNumber.'
                            : 'India (+91) mobile number वापरून सुरक्षित लॉगिन करा.',
                        textAlign: TextAlign.center,
                      ),
                      if (!_codeSent && !_verified) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Google verifies your phone number. SMS charges may apply.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (_verified) ...[
                        if (!_cannotComplete && widget.purpose == PhoneOtpPurpose.signup) ...[
                          if (!_cannotComplete) TextField(
                            controller: _nameController,
                            enabled: !busy,
                            decoration: const InputDecoration(labelText: 'Name / नाव'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (!_cannotComplete) ...[
                          TextField(
                            controller: _passwordController,
                            enabled: !busy,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Password (minimum 6 characters)',
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (!_cannotComplete) FilledButton(
                          onPressed: busy ? null : _finish,
                          child: Text(widget.purpose == PhoneOtpPurpose.signup
                              ? 'Create account' : 'Reset password'),
                        ),
                        TextButton(
                          onPressed: busy ? null : _cancelVerified,
                          child: const Text('Cancel and sign out'),
                        ),
                      ] else if (!_codeSent) ...[
                        TextField(
                          controller: _phoneController,
                          enabled: !busy,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            prefixText: '+91 ',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _sendOtp(),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy ? null : _sendOtp,
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Send OTP'),
                        ),
                      ] else ...[
                        TextField(
                          controller: _otpController,
                          enabled: !busy,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            labelText: '6-digit OTP',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _verifyOtp(),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy ? null : _verifyOtp,
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Verify & Continue'),
                        ),
                        TextButton(
                          onPressed: busy || _resendSeconds > 0
                              ? null
                              : () => _sendOtp(resend: true),
                          child: Text(
                            _resendSeconds > 0
                                ? 'Resend OTP in $_resendSeconds s'
                                : 'Resend OTP',
                          ),
                        ),
                        TextButton(
                          onPressed: busy ? null : _changePhoneNumber,
                          child: const Text('Change phone number'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
