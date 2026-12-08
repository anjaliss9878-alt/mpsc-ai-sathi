import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as md;

String prepareNotesMarkdown(String source) {
  final tables = RegExp(r'<table\b[^>]*>[\s\S]*?</table\s*>', caseSensitive: false);
  final withTables = source.replaceAllMapped(tables, (match) {
    final table = html.parseFragment(match[0]).querySelector('table');
    final rows = table?.querySelectorAll('tr') ?? <dom.Element>[];
    final cells = [
      for (final row in rows)
        [
          for (final cell in row.children)
            if (cell.localName == 'th' || cell.localName == 'td')
              _cellText(cell).trim().replaceAll('|', r'\|'),
        ],
    ].where((row) => row.isNotEmpty).toList();
    if (cells.isEmpty) return match[0]!;
    final count = cells.map((row) => row.length).reduce(math.max);
    String line(List<String> row) =>
        '| ${List.generate(count, (i) => i < row.length ? row[i] : '').join(' | ')} |';
    return '\n\n${line(cells.first)}\n'
        '| ${List.filled(count, '---').join(' | ')} |\n'
        '${cells.skip(1).map(line).join('\n')}\n\n';
  });
  final withHeadings = withTables.replaceAllMapped(
    RegExp(r'<\s*(/?)\s*h([1-6])\b[^>]*>', caseSensitive: false),
    (match) => match[1]!.isNotEmpty
        ? '\n\n'
        : '\n\n${'#' * int.parse(match[2]!)} ',
  );
  final withoutBlockTags = withHeadings.replaceAll(
    RegExp(r'<\s*/?\s*(?:div|p|blockquote|section|article|header)\b[^>]*>',
        caseSensitive: false),
    '\n\n',
  );
  return withoutBlockTags.replaceAll(
    RegExp(r'<\s*/?\s*br\b[^>]*>', caseSensitive: false),
    '&#10;',
  );
}

String _cellText(dom.Node node) {
  if (node is dom.Text) return node.text.replaceAll(RegExp(r'\s+'), ' ');
  if (node is dom.Element && node.localName == 'br') return '&#10;';
  return node.nodes.map(_cellText).join();
}

class NotesMarkdown extends StatelessWidget {
  const NotesMarkdown({
    super.key,
    required this.data,
    this.textStyle,
    this.imageBuilder,
  });

  final String data;
  final TextStyle? textStyle;
  final MarkdownImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = (textStyle ?? theme.textTheme.bodyLarge)?.copyWith(height: 1.65);
    return MarkdownBody(
      data: prepareNotesMarkdown(data),
      selectable: true,
      softLineBreak: true,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      imageBuilder: imageBuilder,
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: body,
        tableBody: body,
        tableHead: body?.copyWith(fontWeight: FontWeight.w700),
        tableBorder: TableBorder.all(color: theme.dividerColor),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        tableColumnWidth: const FlexColumnWidth(),
      ),
    );
  }
}
