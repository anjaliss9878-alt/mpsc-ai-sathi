import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as md;

String prepareNotesMarkdown(String source) {
  final tableTags = RegExp(r'<\s*(/?)\s*table\b[^>]*>', caseSensitive: false);
  final output = StringBuffer();
  var depth = 0;
  var start = 0;
  var lastEnd = 0;
  for (final match in tableTags.allMatches(source)) {
    if (match[1]!.isEmpty) {
      if (depth++ == 0) start = match.start;
    } else if (depth > 0 && --depth == 0) {
      output.write(source.substring(lastEnd, start));
      final original = source.substring(start, match.end);
      final fragment = html.parseFragment(original);
      final table = fragment.querySelector('table');
      final rows =
          table?.querySelectorAll('tr').where((row) {
            var ancestor = row.parent;
            while (ancestor != null && ancestor.localName != 'table') {
              ancestor = ancestor.parent;
            }
            return ancestor == table;
          }) ??
          <dom.Element>[];
      final cells = [
        for (final row in rows)
          [
            for (final cell in row.children)
              if (cell.localName == 'th' || cell.localName == 'td')
                _cellText(cell).trim().replaceAll('|', r'\|'),
          ],
      ].where((row) => row.isNotEmpty).toList();
      final outside = fragment.nodes.where((node) => node != table)
          .map(_cellText).join().trim();
      final captions = table?.children.where((e) => e.localName == 'caption')
          .map(_cellText).join('\n').trim() ?? '';
      if (outside.isNotEmpty) output.write('\n\n$outside\n\n');
      if (captions.isNotEmpty) output.write('\n\n$captions\n\n');
      if (cells.isEmpty) {
        output.write('\n\n${table == null ? original : _cellText(table)}\n\n');
        lastEnd = match.end;
        continue;
      }
      final count = cells.map((row) => row.length).reduce(math.max);
      String line(List<String> row) =>
          '| ${List.generate(count, (i) => i < row.length ? row[i] : '').join(' | ')} |';
      output.write(
        '\n\n${line(cells.first)}\n'
        '| ${List.filled(count, '---').join(' | ')} |\n'
        '${cells.skip(1).map(line).join('\n')}\n\n',
      );
      lastEnd = match.end;
    }
  }
  output.write(source.substring(lastEnd));
  final withTables = output.toString();
  final withHeadings = withTables.replaceAllMapped(
    RegExp(r'<\s*(/?)\s*h([1-6])\b[^>]*>', caseSensitive: false),
    (match) =>
        match[1]!.isNotEmpty ? '\n\n' : '\n\n${'#' * int.parse(match[2]!)} ',
  );
  final withLists = withHeadings
      .replaceAll(
        RegExp(r'<\s*li\b[^>]*>', caseSensitive: false),
        '\n- ',
      )
      .replaceAll(
        RegExp(r'<\s*/\s*li\s*>', caseSensitive: false),
        '\n',
      );
  final withoutBlockTags = withLists.replaceAll(
    RegExp(
      r'<\s*/?\s*(?:div|p|blockquote|section|article|header|footer|main|aside|figure|figcaption|ul|ol)\b[^>]*>',
      caseSensitive: false,
    ),
    '\n\n',
  );
  final withBreaks = withoutBlockTags.replaceAll(
    RegExp(r'<\s*/?\s*br\b[^>]*>', caseSensitive: false),
    '&#10;',
  );
  return withBreaks.replaceAllMapped(
    RegExp(
      r'^[ \t]*\|[ \t]*([^|\n]+?)[ \t]*\|[ \t]*\r?\n'
      r'[ \t]*\|[ \t]*:?-{3,}:?[ \t]*\|[ \t]*(?:\r?\n(?![ \t]*\|)|(?![\s\S]))',
      multiLine: true,
    ),
    (match) => RegExp(r'\bMPSC\s+COMBINE\b', caseSensitive: false)
            .hasMatch(match[1]!)
        ? '## ${match[1]!.trim()}\n\n'
        : match[0]!,
  );
}

String _cellText(dom.Node node) {
  if (node is dom.Text) return node.text.replaceAll(RegExp(r'\s+'), ' ');
  if (node is dom.Element && node.localName == 'br') return '&#10;';
  if (node is dom.Element && node.localName == 'img') {
    final src = node.attributes['src'];
    if (src != null && src.isNotEmpty) {
      return '![${node.attributes['alt'] ?? ''}](<$src>)';
    }
    return node.attributes['alt'] ?? '';
  }
  if (node is dom.Element &&
      const {'p', 'div', 'tr'}.contains(node.localName)) {
    return '${node.nodes.map(_cellText).join()}&#10;';
  }
  if (node is dom.Element &&
      const {'td', 'th'}.contains(node.localName) &&
      node.parent?.localName == 'tr' &&
      node.parent?.parent?.localName != 'table') {
    return '${node.nodes.map(_cellText).join()} ';
  }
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
    final isDark = theme.brightness == Brightness.dark;
    final body = (textStyle ?? theme.textTheme.bodyLarge)?.copyWith(
      height: 1.65,
    );
    final headingColor = isDark
        ? const Color(0xFFE5F0FC)
        : const Color(0xFF173B60);
    return MarkdownBody(
      data: prepareNotesMarkdown(data),
      selectable: true,
      softLineBreak: true,
      fitContent: false,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      imageBuilder: imageBuilder,
      builders: {'h2': _SectionHeadingBuilder(isDark: isDark)},
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: body,
        h2: theme.textTheme.titleLarge?.copyWith(
          color: headingColor,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
        blockSpacing: 12,
        tableBody: body,
        tableHead: body?.copyWith(
          fontWeight: FontWeight.w700,
          color: headingColor,
        ),
        tableHeadCellsDecoration: BoxDecoration(
          color: isDark ? const Color(0xFF283F58) : const Color(0xFFDBE9F7),
        ),
        tableCellsDecoration: BoxDecoration(
          color: isDark ? const Color(0xFF202D3B) : const Color(0xFFF5F9FD),
        ),
        tableBorder: TableBorder(
          top: BorderSide(color: theme.dividerColor),
          bottom: BorderSide(color: theme.dividerColor),
          left: BorderSide(color: theme.dividerColor),
          right: BorderSide(color: theme.dividerColor),
          horizontalInside: BorderSide(color: theme.dividerColor),
          verticalInside: BorderSide(color: theme.dividerColor),
        ),
        blockquoteDecoration: const BoxDecoration(),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        tableColumnWidth: const IntrinsicColumnWidth(),
        tablePadding: const EdgeInsets.only(bottom: 8),
        tableScrollbarThumbVisibility: true,
      ),
    );
  }
}

class _SectionHeadingBuilder extends MarkdownElementBuilder {
  _SectionHeadingBuilder({required this.isDark});

  final bool isDark;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF263B51) : const Color(0xFFEAF2FB),
        border: const Border(left: BorderSide(color: Color(0xFF3977B5), width: 4)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: SelectableText(element.textContent, style: preferredStyle),
    );
  }
}
