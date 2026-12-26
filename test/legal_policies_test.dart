import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/legal/legal_policies_screen.dart';

void main() {
  testWidgets('contact button identifies the phone call action', (tester) async {
    final contact = legalPolicyDocuments.firstWhere(
      (document) => document.title == 'Contact Us',
    );
    await tester.pumpWidget(
      MaterialApp(home: LegalPolicyDetailScreen(document: contact)),
    );
    expect(find.text('Call: +91 9185004694'), findsOneWidget);
    expect(find.text('Call / WhatsApp: +91 9185004694'), findsNothing);
  });
}
