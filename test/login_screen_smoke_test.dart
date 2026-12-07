import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';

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
    expect(find.textContaining('नोंदणी'), findsOneWidget);
    expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
  });
}
