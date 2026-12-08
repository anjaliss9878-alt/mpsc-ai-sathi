import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';
import 'package:xml/xml.dart';

/// Pure-Dart parsers for the three Group C Word (.docx) formats:
/// A) year-wise PYQ tables, B) master chapter notes, C) 500-MCQ master bank.

// ---------------------------------------------------------------------------
// DOCX reading
// ---------------------------------------------------------------------------

sealed class DocxBlock {
  const DocxBlock();
}

class DocxParagraph extends DocxBlock {
  const DocxParagraph({
    required this.text,
    required this.markdown,
    this.headingLevel = 0,
    this.isListItem = false,
    this.hasDrawing = false,
    this.hasMath = false,
  });

  final String text;
  final String markdown;
  final int headingLevel;
  final bool isListItem;
  final bool hasDrawing;
  final bool hasMath;
}

class DocxTable extends DocxBlock {
  const DocxTable(this.rows, {this.hasDrawing = false, this.hasMath = false});

  final List<List<String>> rows;
  final bool hasDrawing;
  final bool hasMath;
}

class GroupCWordFormatException implements Exception {
  const GroupCWordFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GroupCDocxImage {
  const GroupCDocxImage({
    required this.bytes,
    required this.fileName,
    required this.contentType,
    required this.extension,
  });

  final Uint8List bytes;
  final String fileName;
  final String contentType;
  final String extension;
}

class _DocxImages {
  _DocxImages(this.archive) {
    final rels = archive.findFile('word/_rels/document.xml.rels');
    if (rels == null) return;
    final document = XmlDocument.parse(utf8.decode(rels.content as List<int>));
    for (final element in document.descendants.whereType<XmlElement>()) {
      if (element.name.local != 'Relationship') continue;
      final id = element.getAttribute('Id');
      final target = element.getAttribute('Target');
      final type = element.getAttribute('Type');
      if (id != null &&
          target != null &&
          type != null &&
          type.endsWith('/image') &&
          element.getAttribute('TargetMode')?.toLowerCase() != 'external') {
        _targets[id] = target;
      }
    }
  }

  final Archive archive;
  final Map<String, String> _targets = {};
  final Map<String, int> _indices = {};
  final List<GroupCDocxImage> images = [];

  String? tokenFor(String id) {
    final target = _targets[id];
    if (target == null) {
      throw GroupCWordFormatException(
        'Missing embedded image relationship: $id.',
      );
    }
    final uri = Uri.parse('word/document.xml').resolve(target);
    final path = uri.path.startsWith('/') ? uri.path.substring(1) : uri.path;
    if (uri.hasScheme ||
        uri.hasAuthority ||
        uri.hasQuery ||
        uri.hasFragment ||
        !path.startsWith('word/media/') ||
        path.contains(r'\') ||
        path.split('/').any((part) => part == '..' || part == '.')) {
      throw GroupCWordFormatException('Invalid embedded image path: $target.');
    }
    final fileName = path.split('/').last;
    final extension = fileName.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => null,
    };
    if (contentType == null) return null;
    final file = archive.findFile(path);
    if (file == null || !file.isFile) {
      throw GroupCWordFormatException('Embedded image is missing: $path.');
    }
    final index = _indices.putIfAbsent(path, () {
      final bytes = Uint8List.fromList(file.content as List<int>);
      if (bytes.isEmpty) {
        throw GroupCWordFormatException('Embedded image is empty: $path.');
      }
      images.add(
        GroupCDocxImage(
          bytes: bytes,
          fileName: fileName,
          contentType: contentType,
          extension: extension,
        ),
      );
      return images.length - 1;
    });
    return '![चित्र](__DOCX_IMG_${index}__)';
  }
}

List<DocxBlock> readDocxBlocks(Uint8List bytes) => _readDocx(bytes).$1;

(List<DocxBlock>, List<GroupCDocxImage>) _readDocx(
  Uint8List bytes, {
  bool extractImages = false,
}) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const GroupCWordFormatException('This is not a valid .docx file.');
  }
  final file = archive.findFile('word/document.xml');
  if (file == null) {
    throw const GroupCWordFormatException(
      'word/document.xml is missing; is this a .docx file?',
    );
  }
  final document = XmlDocument.parse(utf8.decode(file.content as List<int>));
  final images = extractImages ? _DocxImages(archive) : null;
  final body = document.descendants.whereType<XmlElement>().firstWhere(
    (e) => e.name.local == 'body',
    orElse: () => throw const GroupCWordFormatException('Empty document.'),
  );
  final blocks = <DocxBlock>[];
  Iterable<XmlElement> tableChildren(XmlElement parent, String name) sync* {
    for (final element in parent.childElements) {
      if (element.name.local == name) {
        yield element;
      } else if (const {'sdt', 'sdtContent', 'customXml', 'ins'}
          .contains(element.name.local)) {
        yield* tableChildren(element, name);
      }
    }
  }

  void readBlock(XmlElement child, List<DocxBlock> output) {
    switch (child.name.local) {
      case 'p':
        final paragraph = _readParagraph(child, images);
        if (paragraph.text.trim().isNotEmpty) output.add(paragraph);
      case 'tbl':
        final rows = <List<String>>[];
        var hasDrawing = false;
        var hasMath = false;
        for (final row in tableChildren(child, 'tr')) {
          final cells = <String>[];
          for (final cell in tableChildren(row, 'tc')) {
            final nested = <DocxBlock>[];
            for (final element in cell.childElements) {
              readBlock(element, nested);
            }
            final parts = <String>[];
            for (final block in nested) {
              switch (block) {
                case DocxParagraph():
                  hasDrawing |= block.hasDrawing;
                  hasMath |= block.hasMath;
                  parts.add(block.text.trim());
                case DocxTable():
                  hasDrawing |= block.hasDrawing;
                  hasMath |= block.hasMath;
                  parts.add(block.rows.map((r) => r.join(' | ')).join('\n'));
              }
            }
            cells.add(parts.where((text) => text.isNotEmpty).join('\n'));
          }
          rows.add(cells);
        }
        if (rows.isNotEmpty) {
          output.add(DocxTable(rows, hasDrawing: hasDrawing, hasMath: hasMath));
        }
      case 'sdt' || 'sdtContent' || 'customXml' || 'ins' || 'smartTag':
        for (final element in child.childElements) {
          readBlock(element, output);
        }
      case 'altChunk':
        throw const GroupCWordFormatException(
          'This document contains embedded content that cannot be imported. '
          'Open it in Word, convert the embedded content to document text, '
          'and save it as DOCX before importing.',
        );
    }
  }

  for (final child in body.childElements) {
    readBlock(child, blocks);
  }
  return (blocks, images?.images ?? const []);
}

DocxParagraph _readParagraph(XmlElement p, _DocxImages? images) {
  var level = 0;
  var list = false;
  final pPr = p.childElements.where((e) => e.name.local == 'pPr');
  if (pPr.isNotEmpty) {
    for (final e in pPr.first.childElements) {
      if (e.name.local == 'pStyle') {
        final style = e.attributes
            .firstWhere(
              (a) => a.name.local == 'val',
              orElse: () => XmlAttribute(XmlName('val'), ''),
            )
            .value;
        final match = RegExp(
          r'^(?:Heading|शीर्षक)\s*(\d)',
          caseSensitive: false,
        ).firstMatch(style);
        if (match != null) level = int.parse(match.group(1)!);
        if (style.toLowerCase() == 'title') level = 1;
      } else if (e.name.local == 'numPr') {
        list = true;
      }
    }
  }
  final text = StringBuffer();
  final markdown = StringBuffer();
  var hasDrawing = false;
  void visit(XmlElement run) {
    if (run.name.local == 'oMath') {
      final value = _officeMathText(run);
      text.write(value);
      markdown.write(value);
      return;
    }
    if (run.name.local != 'r') {
      if (run.name.local == 'pPr' || run.name.local == 'rPr') return;
      if (run.name.local == 't') {
        text.write(run.innerText);
        markdown.write(run.innerText);
        return;
      }
      if (run.name.local == 'br' || run.name.local == 'cr') {
        text.write('\n');
        markdown.write('\n');
        return;
      }
      if (run.name.local == 'tab') {
        text.write(' ');
        markdown.write(' ');
        return;
      }
      for (final child in run.childElements) {
        visit(child);
      }
      return;
    }
    final properties = run.childElements.where((e) => e.name.local == 'rPr');
    final bold = run.childElements
        .where((e) => e.name.local == 'rPr')
        .any(
          (rPr) => rPr.childElements.any(
            (e) =>
                e.name.local == 'b' &&
                (e.getAttribute('w:val') ?? 'true') != 'false' &&
                (e.getAttribute('w:val') ?? 'true') != '0',
          ),
        );
    final alignment = properties.isEmpty
        ? null
        : properties.first.childElements
              .where((property) => property.name.local == 'vertAlign')
              .expand((property) => property.attributes)
              .where((attribute) => attribute.name.local == 'val')
              .map((attribute) => attribute.value)
              .firstOrNull;
    final runText = StringBuffer();
    void flushText() {
      var value = runText.toString();
      runText.clear();
      if (alignment == 'subscript' || alignment == 'superscript') {
        value = _scriptText(value, alignment!);
      }
      text.write(value);
      if (bold && value.trim().isNotEmpty && level == 0) {
        final lead = value.substring(0, value.length - value.trimLeft().length);
        final trail = value.substring(value.trimRight().length);
        markdown.write('$lead**${value.trim()}**$trail');
      } else {
        markdown.write(value);
      }
    }

    for (final node in run.childElements) {
      switch (node.name.local) {
        case 't':
          runText.write(node.innerText);
        case 'br' || 'cr':
          runText.write('\n');
        case 'tab':
          runText.write(' ');
        case 'drawing' || 'pict' || 'object':
          flushText();
          final elements = [node, ...node.descendants.whereType<XmlElement>()];
          var extracted = false;
          var unsupported = false;
          final textBoxes = elements.where(
            (e) => e.name.local == 'txbxContent',
          );
          for (final box in textBoxes) {
            for (final paragraph
                in box.descendants.whereType<XmlElement>().where(
                  (e) =>
                      e.name.local == 'p' &&
                      !e.ancestors
                          .whereType<XmlElement>()
                          .takeWhile((a) => a != box)
                          .any((a) => a.name.local == 'p'),
                )) {
              final content = _readParagraph(paragraph, images);
              if (content.text.trim().isNotEmpty) {
                text.write('\n${content.text}\n');
                markdown.write('\n${content.markdown}\n');
                extracted = true;
              }
              hasDrawing |= content.hasDrawing;
            }
          }
          for (final element in elements) {
            if (element.ancestors.whereType<XmlElement>().any(
              (ancestor) => ancestor.name.local == 'txbxContent',
            )) {
              continue;
            }
            if (element.name.local != 'blip' &&
                element.name.local != 'imagedata') {
              continue;
            }
            final attribute = element.attributes
                .where(
                  (attribute) =>
                      attribute.name.local ==
                          (element.name.local == 'blip' ? 'embed' : 'id') &&
                      attribute.name.prefix != null,
                )
                .firstOrNull;
            if (attribute == null || images == null) {
              unsupported = true;
              continue;
            }
            final token = images.tokenFor(attribute.value);
            if (token == null) {
              unsupported = true;
            } else {
              text.write(token);
              markdown.write(token);
              extracted = true;
            }
          }
          if (!extracted || unsupported) {
            hasDrawing = true;
            final descriptions = [
              for (final element in elements)
                for (final attribute in element.attributes)
                  if (const [
                        'descr',
                        'alt',
                        'title',
                      ].contains(attribute.name.local) &&
                      attribute.value.trim().isNotEmpty)
                    attribute.value.trim(),
            ];
            final description = descriptions.isEmpty
                ? ' [Image or drawing not imported] '
                : ' [Image or drawing not imported: ${descriptions.first}] ';
            text.write(description);
            markdown.write(description);
          }
        default:
          if (node.name.local != 'rPr') {
            flushText();
            visit(node);
          }
      }
    }
    flushText();
  }

  visit(p);
  return DocxParagraph(
    text: text.toString(),
    markdown: markdown.toString().replaceAll('****', ''),
    headingLevel: level,
    isListItem: list,
    hasDrawing: hasDrawing,
    hasMath: p.descendants.whereType<XmlElement>().any(
      (element) => element.name.local == 'oMath',
    ),
  );
}

String _officeMathText(XmlElement element) {
  if (element.name.local == 't') return element.innerText;
  if (element.name.local.endsWith('Pr')) return '';
  String? childText(String name) {
    final child = element.childElements
        .where((child) => child.name.local == name)
        .firstOrNull;
    return child == null ? null : _officeMathText(child);
  }

  if (element.name.local == 'f') {
    final numerator = childText('num');
    final denominator = childText('den');
    if (numerator != null && denominator != null) {
      return '($numerator)/($denominator)';
    }
  }
  if (element.name.local == 'rad') {
    final base = childText('e');
    final degree = childText('deg');
    if (base != null) {
      return degree == null || degree.isEmpty
          ? '√($base)'
          : 'root($degree, $base)';
    }
  }
  if (const ['sSup', 'sSub', 'sSubSup'].contains(element.name.local)) {
    final base = childText('e');
    if (base != null) {
      final subscript = childText('sub');
      final superscript = childText('sup');
      return '$base'
          '${subscript == null ? '' : _scriptText(subscript, 'subscript')}'
          '${superscript == null ? '' : _scriptText(superscript, 'superscript')}';
    }
  }
  return element.childElements.map(_officeMathText).join();
}

String _scriptText(String value, String alignment) {
  const normal = '0123456789+-=()';
  final scripts = alignment == 'subscript'
      ? '₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎'
      : '⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾';
  final trimmed = value.trim();
  if (trimmed.isEmpty) return value;
  final prefix = value.substring(0, value.length - value.trimLeft().length);
  final suffix = value.substring(value.trimRight().length);
  if (trimmed.runes.every(
    (rune) => normal.contains(String.fromCharCode(rune)),
  )) {
    final converted = trimmed.runes
        .map((rune) => scripts[normal.indexOf(String.fromCharCode(rune))])
        .join();
    return '$prefix$converted$suffix';
  }
  return '$prefix${alignment == 'subscript' ? '_' : '^'}($trimmed)$suffix';
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

String normalizeDigits(String value) {
  const devanagari = '०१२३४५६७८९';
  final out = StringBuffer();
  for (final rune in value.runes) {
    final ch = String.fromCharCode(rune);
    final i = devanagari.indexOf(ch);
    out.write(i >= 0 ? '$i' : ch);
  }
  return out.toString();
}

String stableDigest(String seed, {int length = 16}) =>
    sha1.convert(utf8.encode(seed)).toString().substring(0, length);

class GroupCMcq {
  const GroupCMcq({
    required this.number,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  final int number;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
}

/// Deterministic shuffle: identical input always yields identical output, so
/// re-importing a file never changes which option is correct.
({List<String> options, int correctIndex}) shuffleOptionsDeterministic(
  List<String> options,
  int correctIndex, {
  required String seed,
}) {
  if (correctIndex < 0 || correctIndex >= options.length) {
    throw RangeError.index(correctIndex, options, 'correctIndex');
  }
  final order = shuffledMcqOptionIndices(
    options,
    seed: seed,
    legacyImportOrder: true,
  );
  return (
    options: [for (final i in order) options[i]],
    correctIndex: order.indexOf(correctIndex),
  );
}

final _questionStart = RegExp(
  r'^(?:प्र(?:श्न)?|Q)\s*\.?\s*([0-9०-९]+)\s*[.)]\s*(.*)$',
  dotAll: true,
);
final _optionStart = RegExp(
  r'^\(\s*([1-4१-४A-Da-dअबकड])\s*\)\s*(.*)$',
  dotAll: true,
);
final _answerStart = RegExp(r'^(?:योग्य\s*)?(?:उत्तर|Answer)\s*[:：\-]\s*(.*)$');
final _explanationStart = RegExp(
  r'^(?:स्पष्टीकरण|Explanation)\s*[:：\-]\s*(.*)$',
  dotAll: true,
);
final _setHeading = RegExp(r'^(?:सेट|Set)\s*[0-9०-९]+', caseSensitive: false);

int? _labelIndex(String label) {
  for (final group in const ['1234', '१२३४', 'ABCD', 'abcd', 'अबकड']) {
    final i = group.indexOf(label);
    if (i >= 0) return i;
  }
  return null;
}

class McqParseResult {
  const McqParseResult(this.questions, this.warnings);

  final List<GroupCMcq> questions;
  final List<String> warnings;
}

/// Parses `प्र. N. ... (1) ... उत्तर: (n) स्पष्टीकरण: ...` blocks. The
/// options are returned exactly as authored (no shuffling).
McqParseResult parseMcqLines(Iterable<String> rawLines) {
  final questions = <GroupCMcq>[];
  final warnings = <String>[];

  int? number;
  var stem = StringBuffer();
  var options = <String>[];
  int? answer;
  var explanation = StringBuffer();
  var state = 0; // 0 none, 1 question/options, 2 answer, 3 explanation

  void flush() {
    if (state == 0) return;
    final q = stem.toString().trim();
    if (q.isEmpty || options.length != 4 || answer == null) {
      warnings.add(
        'Skipped question ${number ?? '?'}: needs a stem, 4 options and an '
        'answer.',
      );
    } else {
      questions.add(
        GroupCMcq(
          number: number ?? questions.length + 1,
          question: q,
          options: options.map((o) => o.trim()).toList(),
          correctIndex: answer!,
          explanation: explanation.toString().trim(),
        ),
      );
    }
    number = null;
    stem = StringBuffer();
    options = <String>[];
    answer = null;
    explanation = StringBuffer();
    state = 0;
  }

  void addOption(String line) {
    final match = _optionStart.firstMatch(line)!;
    final index = _labelIndex(match.group(1)!)!;
    if (index == 0 && options.isNotEmpty) {
      // Numbered statements in the stem reuse "(1)"; fold them back in.
      for (var i = 0; i < options.length; i++) {
        stem.write('\n(${i + 1}) ${options[i]}');
      }
      options = <String>[];
    }
    options.add(match.group(2)!.trim());
  }

  for (final raw in rawLines.expand((l) => l.split('\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (_setHeading.hasMatch(line)) {
      flush();
      continue;
    }
    final start = _questionStart.firstMatch(line);
    if (start != null) {
      flush();
      number = int.tryParse(normalizeDigits(start.group(1)!));
      stem.write(start.group(2)!.trim());
      state = 1;
      continue;
    }
    if (state == 0) continue;
    final ans = _answerStart.firstMatch(line);
    if (ans != null && state < 3) {
      var value = ans.group(1)!;
      final expl = RegExp(
        r'(?:स्पष्टीकरण|Explanation)\s*[:：\-]',
      ).firstMatch(value);
      if (expl != null) {
        explanation.write(value.substring(expl.end).trim());
        value = value.substring(0, expl.start);
        state = 3;
      } else {
        state = 2;
      }
      final label = RegExp(r'[1-4१-४A-Da-dअबकड]').firstMatch(value);
      answer = label == null ? null : _labelIndex(label.group(0)!);
      continue;
    }
    final expl = _explanationStart.firstMatch(line);
    if (expl != null && state < 3) {
      explanation.write(expl.group(1)!.trim());
      state = 3;
      continue;
    }
    if (state == 3) {
      explanation.write('\n$line');
    } else if (state == 1) {
      if (_optionStart.hasMatch(line)) {
        final parts = line.split(RegExp(r'\s+(?=\([1-4१-४]\)\s)'));
        for (final part in parts) {
          if (_optionStart.hasMatch(part)) addOption(part);
        }
      } else if (options.isEmpty) {
        stem.write('\n$line');
      } else {
        options[options.length - 1] = '${options.last} $line';
      }
    }
  }
  flush();
  return McqParseResult(questions, warnings);
}

// ---------------------------------------------------------------------------
// Format C — 500 MCQ master bank
// ---------------------------------------------------------------------------

class GroupCMcqBankResult {
  const GroupCMcqBankResult(this.questions, this.warnings);

  final List<GroupCMcq> questions;
  final List<String> warnings;
}

GroupCMcqBankResult parseGroupCMcqBankDocx(Uint8List bytes) =>
    parseGroupCMcqBankBlocks(readDocxBlocks(bytes));

GroupCMcqBankResult parseGroupCMcqBankBlocks(List<DocxBlock> blocks) {
  final lines = <String>[
    for (final block in blocks)
      if (block is DocxParagraph) block.text,
  ];
  final parsed = parseMcqLines(lines);
  final shuffled = <GroupCMcq>[
    for (final q in parsed.questions)
      () {
        final result = shuffleOptionsDeterministic(
          q.options,
          q.correctIndex,
          seed: q.question,
        );
        return GroupCMcq(
          number: q.number,
          question: q.question,
          options: result.options,
          correctIndex: result.correctIndex,
          explanation: q.explanation,
        );
      }(),
  ];
  if (shuffled.isEmpty) {
    throw const GroupCWordFormatException(
      'No MCQs found. Expected "प्र. N." questions with (1)-(4) options.',
    );
  }
  return GroupCMcqBankResult(shuffled, parsed.warnings);
}

List<List<GroupCMcq>> splitMcqIntoTests(List<GroupCMcq> all, int size) => [
  for (var i = 0; i < all.length; i += size)
    all.sublist(i, i + size > all.length ? all.length : i + size),
];

// ---------------------------------------------------------------------------
// Format B — master chapter notes
// ---------------------------------------------------------------------------

class GroupCNotesResult {
  const GroupCNotesResult({
    required this.markdown,
    required this.practice,
    required this.headingCount,
    required this.tableCount,
    required this.warnings,
    this.title = '',
    this.images = const [],
  });

  final String title;
  final String markdown;
  final List<GroupCMcq> practice;
  final int headingCount;
  final int tableCount;
  final List<String> warnings;
  final List<GroupCDocxImage> images;
}

bool _isPracticeHeading(String text) =>
    text.contains('संभाव्य सराव प्रश्न') || text.contains('सराव प्रश्न');

GroupCNotesResult parseGroupCNotesDocx(Uint8List bytes) {
  final (blocks, images) = _readDocx(bytes, extractImages: true);
  return parseGroupCNotesBlocks(blocks, images: images);
}

GroupCNotesResult parseGroupCNotesMarkdown(Uint8List bytes) {
  final markdown = utf8.decode(bytes).replaceFirst('\uFEFF', '');
  if (markdown.trim().isEmpty) {
    throw const GroupCWordFormatException('The notes file has no content.');
  }
  final headings = RegExp(r'^#{1,6}\s+.+$', multiLine: true)
      .allMatches(markdown)
      .length;
  final tables = RegExp(
    r'^\s*\|?[\s:|-]*---[\s:|-]*\|[\s:|-]*$|<table\b',
    multiLine: true,
    caseSensitive: false,
  ).allMatches(markdown).length;
  return GroupCNotesResult(
    markdown: markdown,
    practice: const [],
    headingCount: headings,
    tableCount: tables,
    warnings: const [],
  );
}

GroupCNotesResult parseGroupCNotesBlocks(
  List<DocxBlock> blocks, {
  List<GroupCDocxImage> images = const [],
}) {
  // The practice section starts at the first "प्र. N." paragraph (25 MCQs in
  // chapters 1–11, 100 in the chapter 12 mega test); a directly preceding
  // "सराव प्रश्न" / "मेगा टेस्ट" heading belongs to it as well.
  var split = blocks.length;
  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i];
    if (b is DocxParagraph && _questionStart.hasMatch(b.text.trim())) {
      split = i;
      break;
    }
  }
  while (split > 0) {
    final prev = blocks[split - 1];
    if (prev is DocxParagraph &&
        prev.text.trim().length < 120 &&
        (_isPracticeHeading(prev.text) ||
            prev.text.contains('मेगा टेस्ट') ||
            _setHeading.hasMatch(prev.text.trim()))) {
      split--;
    } else {
      break;
    }
  }

  final md = StringBuffer();
  var headings = 0;
  var tables = 0;
  var title = '';
  for (final block in blocks) {
    switch (block) {
      case DocxParagraph():
        final text = block.markdown.trim();
        if (block.headingLevel > 0) {
          headings++;
          if (title.isEmpty) {
            title = block.text
                .replaceAll(RegExp(r'!\[चित्र\]\(__DOCX_IMG_\d+__\)'), '')
                .trim();
          }
          md.writeln(
            '\n${'#' * block.headingLevel.clamp(1, 6)} ${block.text.trim()}\n',
          );
        } else if (block.isListItem) {
          md.writeln('- $text');
        } else {
          md.writeln('$text\n');
        }
      case DocxTable():
        tables++;
        md.writeln(_tableToMarkdown(block.rows));
    }
  }

  final practiceLines = [
    for (final block in blocks.skip(split))
      if (block is DocxParagraph &&
          (block.headingLevel == 0 ||
              _questionStart.hasMatch(block.text.trim())))
        block.text,
  ];
  final practice = parseMcqLines(practiceLines);
  final warnings = [...practice.warnings];
  if (blocks.any(
    (block) => switch (block) {
      DocxParagraph() => block.hasDrawing,
      DocxTable() => block.hasDrawing,
    },
  )) {
    warnings.insert(
      0,
      'Some unsupported drawings or charts were not imported. Review the '
      'document and use a PDF for those visuals.',
    );
  }
  if (blocks.any(
    (block) => switch (block) {
      DocxParagraph() => block.hasMath,
      DocxTable() => block.hasMath,
    },
  )) {
    warnings.insert(
      0,
      'Office Math equation structure may not be preserved; review formulas '
      'and use a PDF for the original equations.',
    );
  }
  if (practice.questions.isEmpty) {
    warnings.add('No practice questions (प्र. N.) found for this chapter.');
  }
  final markdown = md.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (markdown.isEmpty) {
    throw const GroupCWordFormatException('The notes file has no content.');
  }
  return GroupCNotesResult(
    title: title,
    markdown: markdown,
    practice: practice.questions,
    headingCount: headings,
    tableCount: tables,
    warnings: warnings,
    images: images,
  );
}

String _tableToMarkdown(List<List<String>> rows) {
  final width = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  if (width == 0) return '';
  String cell(String v) => v.replaceAll('|', '\\|').replaceAll('\n', '<br>');
  final lines = <String>[];
  for (var r = 0; r < rows.length; r++) {
    final cells = [
      for (var c = 0; c < width; c++)
        c < rows[r].length ? cell(rows[r][c]) : '',
    ];
    lines.add('| ${cells.join(' | ')} |');
    if (r == 0) lines.add('| ${List.filled(width, '---').join(' | ')} |');
  }
  return '\n${lines.join('\n')}\n';
}

// ---------------------------------------------------------------------------
// Format A — year-wise PYQ word table
// ---------------------------------------------------------------------------

class GroupCPyqRow {
  const GroupCPyqRow({
    required this.subjectName,
    required this.examLabel,
    required this.year,
    required this.number,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.isCancelled,
    required this.marks,
    required this.explanation,
  });

  final String subjectName;
  final String examLabel;
  final int year;
  final int number;
  final String question;
  final List<String> options;
  final int correctIndex;
  final bool isCancelled;
  final double marks;
  final String explanation;
}

class GroupCPyqResult {
  const GroupCPyqResult(this.rows, this.warnings);

  final List<GroupCPyqRow> rows;
  final List<String> warnings;
}

final _subjectHeader = RegExp(
  r'^\s*(?:Subject|विषय)\s*[:：]\s*(.+?)\s*[|｜]\s*(.+)$',
  caseSensitive: false,
);

GroupCPyqResult parseGroupCPyqTableDocx(Uint8List bytes) =>
    parseGroupCPyqBlocks(readDocxBlocks(bytes));

GroupCPyqResult parseGroupCPyqBlocks(List<DocxBlock> blocks) {
  final rows = <GroupCPyqRow>[];
  final warnings = <String>[];
  var subject = '';
  var exam = '';
  var year = 0;

  void setContext(RegExpMatch m) {
    subject = m.group(1)!.trim();
    exam = m.group(2)!.trim();
    final y = RegExp(r'(?:19|20)\d{2}').firstMatch(exam);
    year = y == null ? 0 : int.parse(y.group(0)!);
  }

  void addRecord(Map<String, String> r, int fallbackNumber) {
    final question = (r['question'] ?? '').trim();
    final options = [for (var i = 1; i <= 4; i++) (r['option$i'] ?? '').trim()];
    final answer = (r['answer'] ?? '').trim();
    final cancelled = answer.toLowerCase().contains('cancel');
    int? correct;
    final m =
        RegExp(r'option\s*([1-4])', caseSensitive: false).firstMatch(answer) ??
        RegExp(r'^\(?\s*([1-4])\s*\)?$').firstMatch(answer);
    if (m != null) correct = int.parse(m.group(1)!) - 1;
    final label = r['number']?.isNotEmpty == true
        ? r['number']!
        : '$fallbackNumber';
    if (question.isEmpty || options.any((o) => o.isEmpty)) {
      warnings.add('Skipped $subject $year Q$label: missing question/options.');
      return;
    }
    if (!cancelled && correct == null) {
      warnings.add('Skipped $subject $year Q$label: unreadable answer.');
      return;
    }
    if (year == 0 || subject.isEmpty) {
      warnings.add('Skipped Q$label: no "Subject: ... | ... <year>" header.');
      return;
    }
    rows.add(
      GroupCPyqRow(
        subjectName: subject,
        examLabel: exam,
        year: year,
        number: int.tryParse(normalizeDigits(label)) ?? fallbackNumber,
        question: question,
        options: options,
        correctIndex: cancelled ? 0 : correct!,
        isCancelled: cancelled,
        marks:
            double.tryParse(
              normalizeDigits(
                r['marks'] ?? '',
              ).replaceAll(RegExp(r'[^0-9.]'), ''),
            ) ??
            1,
        explanation: (r['explanation'] ?? '').trim(),
      ),
    );
  }

  for (final block in blocks) {
    if (block is DocxParagraph) {
      final m = _subjectHeader.firstMatch(block.text.trim());
      if (m != null) setContext(m);
      continue;
    }
    final table = block as DocxTable;
    Map<String, int>? columns;
    Map<String, String>? record;
    var counter = 0;
    void finishRecord() {
      if (record != null) addRecord(record!, ++counter);
      record = null;
    }

    for (final row in table.rows) {
      if (row.length == 1) {
        final m = _subjectHeader.firstMatch(row.first.trim());
        if (m != null) {
          finishRecord();
          setContext(m);
        }
        continue;
      }
      final lowered = row.map((c) => c.trim().toLowerCase()).toList();
      final qCol = lowered.indexWhere((c) => c.startsWith('question'));
      final o1Col = lowered.indexWhere(
        (c) => RegExp(r'^option\s*1').hasMatch(c),
      );
      if (qCol >= 0 && o1Col >= 0) {
        columns = {'question': qCol};
        for (var i = 1; i <= 4; i++) {
          final c = lowered.indexWhere(
            (v) => RegExp('^option\\s*$i').hasMatch(v),
          );
          if (c >= 0) columns['option$i'] = c;
        }
        for (var c = 0; c < lowered.length; c++) {
          final v = lowered[c];
          if (v.startsWith('correct')) columns['answer'] = c;
          if (v.startsWith('marks')) columns['marks'] = c;
          if (v.startsWith('explanation')) columns['explanation'] = c;
          if (RegExp(r'^(no\.?|q\.?\s*no\.?|#|sr\.?.*)$').hasMatch(v)) {
            columns['number'] = c;
          }
        }
        continue;
      }
      if (columns != null) {
        String at(String key) {
          final c = columns![key];
          return c == null || c >= row.length ? '' : row[c].trim();
        }

        var question = at('question');
        var number = at('number');
        final prefix = RegExp(
          r'^\(?\s*(\d{1,4})\s*[.)]\s*',
        ).firstMatch(normalizeDigits(question));
        if (prefix != null && number.isEmpty) {
          number = prefix.group(1)!;
          question = question.substring(prefix.end);
        }
        addRecord({
          'question': question,
          'number': number,
          for (var i = 1; i <= 4; i++) 'option$i': at('option$i'),
          'answer': at('answer'),
          'marks': at('marks'),
          'explanation': at('explanation'),
        }, ++counter);
        continue;
      }
      // Vertical key/value layout.
      final label = row.first.trim();
      final value = row.sublist(1).join('\n').trim();
      final q = RegExp(
        r'^Question\s*\(?\s*([0-9०-९]*)\s*\)?',
        caseSensitive: false,
      ).firstMatch(label);
      if (q != null) {
        finishRecord();
        record = {'question': value, 'number': q.group(1) ?? ''};
        continue;
      }
      final current = record;
      if (current == null) continue;
      final lower = label.toLowerCase();
      final opt = RegExp(r'^option\s*([1-4])').firstMatch(lower);
      if (opt != null) {
        current['option${opt.group(1)}'] = value;
      } else if (lower.startsWith('correct')) {
        current['answer'] = value;
      } else if (lower.startsWith('marks')) {
        current['marks'] = value;
      } else if (lower.startsWith('explanation')) {
        current['explanation'] = value;
      }
    }
    finishRecord();
  }

  if (rows.isEmpty) {
    throw const GroupCWordFormatException(
      'No PYQ rows found. Expected "Subject: <Name> | <Exam & Year>" headers '
      'followed by Question/Option/Correct Answer tables.',
    );
  }
  return GroupCPyqResult(rows, warnings);
}

/// Maps a Marathi/English subject name to a Group C course subject, or null.
GroupCCrashCourseSubject? matchGroupCSubject(String name) {
  final n = name.toLowerCase();
  String? id;
  bool has(List<String> keys) => keys.any(n.contains);
  if (has(['polity', 'राज्यशास्त्र', 'राज्यघटना', 'नागरिकशास्त्र'])) {
    id = 'polity';
  } else if (has(['econom', 'अर्थ'])) {
    id = 'economy';
  } else if (has(['histor', 'इतिहास'])) {
    id = 'history';
  } else if (has(['geograph', 'भूगोल'])) {
    id = 'geography';
  } else if (has(['science', 'विज्ञान'])) {
    id = 'science';
  } else if (has([
    'math',
    'reason',
    'aptitude',
    'गणित',
    'बुद्धिमत्ता',
    'बुद्धिमापन',
  ])) {
    id = 'aptitude';
  } else if (has(['current', 'चालू', 'घडामोडी'])) {
    id = 'current_affairs';
  }
  if (id == null) return null;
  return groupCCrashCourseSubjects.firstWhere((s) => s.id == id);
}

/// Firestore `pyqs.subjectId` for a course subject (aptitude splits into
/// Maths and Reasoning).
String pyqSubjectIdFor(GroupCCrashCourseSubject subject, String subjectName) {
  if (subject.pyqSubjectIds.length > 1) {
    final n = subjectName.toLowerCase();
    final reasoning =
        n.contains('reason') || n.contains('बुद्धि') || n.contains('तर्क');
    return subject.pyqSubjectIds[reasoning ? 1 : 0];
  }
  return subject.pyqSubjectIds.first;
}

// ---------------------------------------------------------------------------
// File-name detection for bulk uploads
// ---------------------------------------------------------------------------

/// Detects syllabus note numbers without matching MCQ bank names.
int? detectNotesChapterNumber(String fileName, {String subjectId = 'history'}) {
  final prefix = switch (subjectId) {
    'polity' => r'(?:polity|p)',
    'geography' => r'(?:geography|geo|g)',
    'economy' => r'(?:economics|economy|eco|e)',
    'science' => r'(?:science|sci|s)',
    'current_affairs' => r'(?:current|module|ca|c)',
    'aptitude' => r'(?:maths|math|csat|mr|m)',
    _ => 'h',
  };
  final match = RegExp(
    '^$prefix'
    r'[\s_\-]*([0-9]+)(?![0-9A-Za-z])',
    caseSensitive: false,
  ).firstMatch(fileName.trim());
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Detects numbered syllabus MCQ bank sets.
int? detectMcqSetNumber(String fileName, {String subjectId = 'history'}) {
  final prefix = switch (subjectId) {
    'polity' => 'pm',
    'geography' => 'gm',
    'economy' => 'em',
    'science' => 'sm',
    'current_affairs' => r'(?:cam|cm)',
    'aptitude' => r'(?:mrm|mm)',
    _ => 'hm',
  };
  final match = RegExp(
    '^$prefix'
    r'[\s_\-]*([0-9]+)(?![0-9A-Za-z])',
    caseSensitive: false,
  ).firstMatch(fileName.trim());
  final number = match == null ? null : int.tryParse(match.group(1)!);
  return number != null && number > 0 ? number : null;
}
