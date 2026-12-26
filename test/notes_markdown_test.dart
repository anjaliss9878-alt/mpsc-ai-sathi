import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as md;
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';

void main() {
  test('single-column data tables remain tables', () {
    const table = '| MPSC COMBINE |\n| --- |\n| Next row |\n';
    expect(prepareNotesMarkdown(table), table);
  });

  testWidgets('single-cell note headers wrap without hiding the title', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const heading =
        'MPSC COMBINE GROUP C - INDIAN POLITY CHAPTER ONE NOTES';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: NotesMarkdown(
              data: '| $heading |\n| --- |\n',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(heading), findsOneWidget);
    expect(tester.getSize(find.text(heading)).height, greaterThan(30));
    expect(find.byType(Table), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long DOCX survives import, Firestore and complete rendering', (
    tester,
  ) async {
    final markers = <String>[];
    final xml = StringBuffer('<w:document xmlns:w="urn:w"><w:body>');
    for (var i = 0; i < 30; i++) {
      final heading = 'Heading$iमथळा';
      final body = 'Paragraph$iमाहिती';
      final cell = 'Table$iमाहिती';
      markers.addAll([heading, body, cell]);
      final longText = ' विस्तृत माहिती LongText$i ' * 20;
      xml.write('''
<w:sdt><w:sdtContent>
<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>$heading</w:t></w:r></w:p>
<w:p><w:hyperlink><w:r><w:t>$body</w:t><w:br/><w:t>Break$i$longText</w:t></w:r></w:hyperlink></w:p>
<w:tbl><w:tr><w:tc><w:p><w:r><w:t>$cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
</w:sdtContent></w:sdt>''');
    }
    xml.write('''
<w:p><w:r><w:pict><w:txbxContent><w:p><w:r><w:t>Textboxमराठी</w:t></w:r></w:p></w:txbxContent></w:pict></w:r></w:p>
<w:tbl><w:tr><w:tc><w:p><w:r><w:t>OuterCell</w:t></w:r></w:p>
<w:tbl><w:tr><w:tc><w:p><w:r><w:t>NestedCellमराठी</w:t></w:r></w:p></w:tc></w:tr></w:tbl></w:tc></w:tr></w:tbl>
<w:p><w:r><w:t>प्र. 1. PracticeQuestion</w:t></w:r></w:p>
<w:p><w:r><w:t>EndOfDocumentमराठी</w:t></w:r></w:p>
</w:body></w:document>''');
    markers.addAll([
      'Textboxमराठी',
      'OuterCell',
      'NestedCellमराठी',
      'PracticeQuestion',
      'EndOfDocumentमराठी',
    ]);
    final bytes = utf8.encode(xml.toString());
    final archive = Archive()
      ..addFile(ArchiveFile('word/document.xml', bytes.length, bytes));
    final result = parseGroupCNotesDocx(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    for (final marker in markers) {
      expect(result.markdown, contains(marker), reason: 'import: $marker');
    }

    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final subject = groupCCrashCourseSubjects.first;
    await GroupCWordImporter(firestore: firestore).importNotes(
      result,
      subject: subject,
      chapterTitle: 'Long note',
      isFreePreview: true,
    );
    final saved = (await repository.notes(subject.id).first).single.markdown;
    expect(saved, result.markdown);
    final prepared = prepareNotesMarkdown(
      '$saved\n\n'
      '<table><tr><td>HTMLBefore<table><tr><td>HTMLNested</td></tr></table>HTMLAfter</td></tr></table>\n\n'
      '# FinalHeading<br>FinalEnd',
    );
    final rendered =
        html
            .parseFragment(
              md.markdownToHtml(
                prepared,
                extensionSet: md.ExtensionSet.gitHubFlavored,
              ),
            )
            .text ??
        '';
    for (final marker in [
      ...markers,
      'HTMLBefore',
      'HTMLNested',
      'HTMLAfter',
      'FinalHeading',
      'FinalEnd',
    ]) {
      expect(rendered, contains(marker), reason: 'normalization: $marker');
    }
    for (var i = 0; i < 30; i++) {
      expect(RegExp('LongText$i(?:\\s|\$)').allMatches(rendered).length, 20);
    }

    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: NotesMarkdown(data: prepared),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final text = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((w) => w.textSpan?.toPlainText() ?? w.data ?? '')
        .join('\n');
    for (final marker in markers) {
      expect(text, contains(marker), reason: 'display: $marker');
    }
    expect(text, contains('FinalEnd'));
    expect(controller.position.maxScrollExtent, greaterThan(0));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final end = find.byWidgetPredicate(
      (widget) =>
          widget is SelectableText &&
          (widget.textSpan?.toPlainText() ?? widget.data ?? '').contains(
            'FinalEnd',
          ),
    );
    expect(end, findsOneWidget);
    expect(tester.getRect(end).bottom, lessThanOrEqualTo(600));
  });

  test('Markdown import retains long sections, breaks and tables', () async {
    final source = [
      for (var i = 0; i < 30; i++)
        '# Section $i मराठी\n\n${'English मराठी $i<br>' * 30}\n\n'
            '| Header | माहिती |\n| --- | --- |\n| Row $i | तपशील |\n',
    ].join('\n');
    final imported = parseGroupCNotesMarkdown(
      Uint8List.fromList(utf8.encode(source)),
    );
    expect(imported.markdown, source);
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final subject = groupCCrashCourseSubjects.first;
    await GroupCWordImporter(firestore: firestore).importNotes(
      imported,
      subject: subject,
      chapterTitle: 'Markdown note',
      isFreePreview: true,
    );
    expect(
      (await repository.notes(subject.id).first).single.markdown,
      source.trim(),
    );
    final rendered =
        html
            .parseFragment(
              md.markdownToHtml(
                prepareNotesMarkdown(imported.markdown),
                extensionSet: md.ExtensionSet.gitHubFlavored,
              ),
            )
            .text ??
        '';
    for (var i = 0; i < 30; i++) {
      expect(rendered, contains('Section $i मराठी'));
      expect(rendered, contains('Row $i'));
      expect(
        RegExp('English मराठी $i(?:\\s|\$)').allMatches(rendered).length,
        30,
      );
    }
  });

  testWidgets('HTML list blocks do not hide the rest of a note', (
    tester,
  ) async {
    const source =
        '<div><h2>HTMLHeading</h2><ul><li>HTMLItem<br>HTMLBreak'
        '<span>SpanContent</span></li>'
        '</ul></div>\n\n<table><tr><td>HTMLTable</td></tr></table>\n\n'
        'AfterHTML';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: NotesMarkdown(data: source)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((w) => w.textSpan?.toPlainText() ?? w.data ?? '')
        .join('\n');
    for (final marker in [
      'HTMLHeading',
      'HTMLItem',
      'HTMLBreak',
      'SpanContent',
      'HTMLTable',
      'AfterHTML',
    ]) {
      expect(text, contains(marker));
    }
  });

  test('DOCX embedded content is rejected rather than silently omitted', () {
    final xml = utf8.encode(
      '<w:document xmlns:w="urn:w"><w:body><w:altChunk/></w:body></w:document>',
    );
    final archive = Archive()
      ..addFile(ArchiveFile('word/document.xml', xml.length, xml));
    expect(
      () => parseGroupCNotesDocx(
        Uint8List.fromList(ZipEncoder().encode(archive)),
      ),
      throwsA(isA<GroupCWordFormatException>()),
    );
  });

  testWidgets('breaks and tables render in a narrow printable page', (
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
      expect(table.defaultColumnWidth, isA<IntrinsicColumnWidth>());
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('section bars and wide tables work in $brightness', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 260,
                child: NotesMarkdown(
                  data:
                      '## Section heading\n\n'
                      '| First column | Second column | Third column |\n'
                      '| --- | --- | --- |\n'
                      '| A long value here | Another long value | Final value |',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Section heading'), findsOneWidget);
      expect(find.byType(Table), findsOneWidget);
      final horizontal = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.right,
      );
      final state = tester.state<ScrollableState>(horizontal);
      expect(state.position.maxScrollExtent, greaterThan(0));
      final finalValue = find.byWidgetPredicate(
        (widget) =>
            widget is SelectableText &&
            (widget.textSpan?.toPlainText() ?? widget.data ?? '').contains(
              'Final value',
            ),
      );
      expect(tester.getRect(finalValue).right, greaterThan(260));
      await tester.drag(horizontal, Offset(-state.position.maxScrollExtent, 0));
      await tester.pumpAndSettle();
      expect(state.position.pixels, state.position.maxScrollExtent);
      expect(tester.getRect(finalValue).right, lessThanOrEqualTo(260));
      expect(tester.takeException(), isNull);
    });
  }
}
