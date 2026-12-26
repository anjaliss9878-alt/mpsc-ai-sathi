import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/auth/forgot_password_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/signup_screen.dart';
import 'package:mpsc_combine_ai/screens/legal/legal_policies_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/theme/app_brand.dart';
import 'package:mpsc_combine_ai/widgets/auth_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.auth});

  final AuthService? auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await (widget.auth ?? authService).signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      // AuthGate listens to authStateChanges and will switch to Home
      // automatically once sign-in succeeds — no manual navigation needed.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e is AuthException ? e.message : e.toString();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: kAppName,
      subtitle: 'तुमच्या खात्यात लॉगिन करा',
      icon: Icons.school_rounded,
      showBrandLogo: true,
      topAction: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Log In',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _isLoading
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PhoneOtpScreen(auth: widget.auth),
                      ),
                    ),
            child: const Text(
              'खाते नाही? नवीन नोंदणी करा\nNew user? Sign Up',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: _isLoading
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EmailSignupScreen(auth: widget.auth),
                    ),
                  ),
            child: const Text('ईमेलने नोंदणी करा / Sign up with email'),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null) ...[
              AuthErrorBanner(message: _errorMessage!),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.text,
              enabled: !_isLoading,
              decoration: const InputDecoration(
                labelText: 'Mobile number (+91) / Email',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: _validateLogin,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              enabled: !_isLoading,
              decoration: InputDecoration(
                labelText: 'पासवर्ड',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (value) =>
                  (value == null || value.isEmpty) ? 'पासवर्ड टाका' : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isLoading
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _emailController.text.contains('@')
                                ? const ForgotPasswordScreen()
                                : PhoneOtpScreen(
                                    auth: widget.auth,
                                    purpose: PhoneOtpPurpose.resetPassword,
                                  ),
                          ),
                        ),
                child: const Text('पासवर्ड विसरलात?'),
              ),
            ),
            const SizedBox(height: 8),
            AuthSubmitButton(
              label: 'लॉगिन करा',
              isLoading: _isLoading,
              onPressed: _submit,
            ),
            const LegalPoliciesEntryLink(),
          ],
        ),
      ),
    );
  }
}

String? _validateLogin(String? value) {
  if (value == null || value.trim().isEmpty) return 'मोबाईल नंबर किंवा ईमेल टाका';
  if (!value.contains('@')) {
    try {
      AuthService.normalizeIndianMobile(value);
      return null;
    } on AuthException {
      return 'Enter a valid 10-digit mobile number';
    }
  }
  final regex = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');
  if (!regex.hasMatch(value.trim())) return 'वैध ईमेल टाका';
  return null;
}
