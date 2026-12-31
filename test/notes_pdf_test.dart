import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/notes_pdf.dart';
import 'package:mpsc_combine_ai/widgets/notes_print_button.dart';

void main() {
  testWidgets('builds a multi-page A4 PDF from Marathi markdown', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final loader = FontLoader(kNotesPdfFont);
      for (final weight in ['Regular', 'Bold']) {
        loader.addFont(
          File('assets/fonts/NotoSansDevanagari-$weight.ttf')
              .readAsBytes()
              .then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await loader.load();

      final section = [
        '## राज्यघटना आणि संस्था',
        'क्षत्रिय **नियुक्ती** प्राधिकारी, *हिंदी* व ज्ञानेश्वरी.<br>दुसरी ओळ',
        '- पहिला मुद्दा\n    - उपमुद्दा\n- दुसरा मुद्दा',
        '1. क्रम एक\n2. क्रम दोन',
        '> महत्त्वाची टीप',
        '| वर्ष | घटना |\n|---|---|\n| १८५७ | उठाव |',
        '![नकाशा](https://example.com/map.png)',
        '---',
      ].join('\n\n');
      final bytes = await buildNotesPdf(
        title: 'इतिहास — उजळणी नोट्स',
        markdown: List.filled(8, section).join('\n\n'),
        watermarkLines: ['अंजली', 'student@example.com'],
        loadImage: (_) async => null,
      );
      final pdf = latin1.decode(bytes);

      expect(pdf.startsWith('%PDF-'), isTrue);
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(pdf).length,
        greaterThan(1),
      );
      expect(pdf, contains(RegExp(r'/MediaBox\s*\[0 0 595\.\d+ 841\.\d+\]')));
    });
  });

  test('watermark shows the mobile number instead of a synthetic email', () {
    expect(
      notesWatermarkLines(
        name: ' अंजली ',
        email: '9876543210@mpscaisaarthi.app',
      ),
      ['अंजली', '+919876543210'],
    );
    expect(
      notesWatermarkLines(email: 'a@example.com', phoneNumber: '+911111111111'),
      ['a@example.com'],
    );
  });

  Widget app(bool paid, List<String> printed) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(
        actions: [
          NotesPrintButton(
            title: 'शीर्षक',
            markdown: 'मजकूर',
            uid: 'student',
            canAccessPaidContent: (_) async => paid,
            printNotes: (title, markdown) async => printed.add(title),
          ),
        ],
      ),
    ),
  );

  testWidgets('paid student can print', (tester) async {
    final printed = <String>[];
    await tester.pumpWidget(app(true, printed));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    await tester.tap(find.byTooltip('Print / Save as PDF'));
    await tester.pumpAndSettle();
    expect(printed, ['शीर्षक']);
  });

  testWidgets('free student sees a lock that prompts an upgrade', (
    tester,
  ) async {
    final printed = <String>[];
    await tester.pumpWidget(app(false, printed));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Print / Save as PDF'), findsNothing);
    await tester.tap(find.byIcon(Icons.lock_outline_rounded));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(printed, isEmpty);
    // Let the offer's store lookup time out.
    await tester.pump(const Duration(seconds: 11));
  });
}
