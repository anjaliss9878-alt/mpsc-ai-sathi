import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';

void main() {
  testWidgets('breaks and tables wrap in a narrow printable page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const text = '''
# मराठी<BR />English

> माहिती<br>Information

First<br/>Second

<div>बॅनर<br />Banner</div>

| Heading | मथळा |
| --- | --- |
| Long bilingual text मराठी English words<br />Next | अधिक माहिती wraps here |

<table><tr><th>Title</th><th>शीर्षक</th></tr>
<tr><td>First<br>Second</td><td>काही माहिती English</td></tr></table>
''';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: NotesMarkdown(data: text),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final richText = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((widget) => widget.textSpan?.toPlainText() ?? widget.data ?? '')
        .join('\n');
    expect(richText, contains('मराठी\nEnglish'));
    expect(richText, contains('माहिती\nInformation'));
    expect(richText, contains('First\nSecond'));
    expect(richText, contains('बॅनर\nBanner'));
    expect(richText, contains('words\nNext'));
    expect(richText.toLowerCase(), isNot(contains('<br')));
    expect(find.byType(Table), findsNWidgets(2));
    for (final table in tester.widgetList<Table>(find.byType(Table))) {
      expect(table.defaultColumnWidth, isA<FlexColumnWidth>());
    }
  });
}
