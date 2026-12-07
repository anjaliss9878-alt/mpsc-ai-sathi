import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const PhoneOtpScreen(purpose: PhoneOtpPurpose.signup);
}
