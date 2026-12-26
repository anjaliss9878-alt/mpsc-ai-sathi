import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';

class _User extends Fake implements User {}

class _SignupAuth extends Fake implements AuthService {
  String? email;
  String? password;
  @override
  Future<User> signUp({required String email, required String password}) async {
    this.email = email;
    this.password = password;
    return _User();
  }
}

void main() {
  testWidgets('Student LoginScreen renders email/password form', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    expect(find.text('MPSC AI SAARTHI'), findsOneWidget);
    expect(find.textContaining('लॉगिन'), findsWidgets);
    expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
  });

  testWidgets('the common login supports both admin and student accounts', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    expect(find.text('MPSC AI SAARTHI'), findsOneWidget);
    expect(find.textContaining('लॉगिन'), findsWidgets);
    expect(find.textContaining('नोंदणी'), findsAtLeastNWidgets(1));
    expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
  });

  testWidgets('email signup validates and returns to the auth gate', (tester) async {
    final auth = _SignupAuth();
    await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
    await tester.tap(find.text('ईमेलने नोंदणी करा / Sign up with email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'student@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret1');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), 'different');
    await tester.ensureVisible(find.text('खाते तयार करा / Create account'));
    await tester.tap(find.text('खाते तयार करा / Create account'));
    await tester.pump();
    expect(find.textContaining('Passwords do not match'), findsOneWidget);
    expect(auth.email, isNull);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), 'secret1');
    await tester.tap(find.text('खाते तयार करा / Create account'));
    await tester.pumpAndSettle();
    expect(auth.email, 'student@example.com');
    expect(auth.password, 'secret1');
    expect(find.text('Log In'), findsOneWidget);
  });
}
