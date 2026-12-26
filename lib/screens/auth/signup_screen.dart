import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/widgets/auth_widgets.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const PhoneOtpScreen(purpose: PhoneOtpPurpose.signup);
}

class EmailSignupScreen extends StatefulWidget {
  const EmailSignupScreen({super.key, this.auth});

  final AuthService? auth;

  @override
  State<EmailSignupScreen> createState() => _EmailSignupScreenState();
}

class _EmailSignupScreenState extends State<EmailSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await (widget.auth ?? authService).signUp(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is AuthException
              ? error.message
              : 'नोंदणी करता आली नाही. पुन्हा प्रयत्न करा. (Could not sign up.)';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'ईमेल नोंदणी / Email sign up',
    subtitle: 'ईमेल आणि पासवर्ड वापरून खाते तयार करा.',
    icon: Icons.person_add_alt_1,
    showBackButton: true,
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            AuthErrorBanner(message: _error!),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _email,
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (value) =>
                RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(value?.trim() ?? '')
                ? null
                : 'वैध ईमेल टाका / Enter a valid email',
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            enabled: !_loading,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
            validator: (value) => (value?.length ?? 0) < 6
                ? 'पासवर्ड किमान ६ अक्षरांचा असावा / Use at least 6 characters'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirm,
            enabled: !_loading,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm password'),
            validator: (value) => value != _password.text
                ? 'पासवर्ड जुळत नाहीत / Passwords do not match'
                : null,
          ),
          const SizedBox(height: 20),
          AuthSubmitButton(
            label: 'खाते तयार करा / Create account',
            isLoading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    ),
  );
}
