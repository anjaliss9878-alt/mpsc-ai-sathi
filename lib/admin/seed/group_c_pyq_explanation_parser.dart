import 'dart:typed_data';

import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';

class PyqExplanation {
  const PyqExplanation({
    required this.questionNumber,
    required this.explanation,
    this.correctIndex,
  });

  final int questionNumber;
  final String explanation;
  final int? correctIndex;
}

class PyqExplanationPaper {
  const PyqExplanationPaper({required this.items, this.detectedYear});

  final List<PyqExplanation> items;
  final int? detectedYear;
}

final _number = RegExp(
  r'^\s*(?:(?:q(?:uestion)?|प्र(?:श्न)?)\s*\.?\s*)?[\(\[]?\s*([0-9०-९]{1,3})(?![0-9०-९])(?:\s*[\)\].:\-]\s*|\s+|$)(.*)$',
  caseSensitive: false,
);
final _answer = RegExp(
  r'^\s*(?:ans(?:wer)?|उत्तर|correct\s*(?:answer|option))\s*[:.\-]?\s*[\(\[]?\s*([a-dA-D1-4१-४अबकड])[\)\]]?(?:\s|[.:,\-]|$)',
  caseSensitive: false,
);
final _explanation = RegExp(
  r'^\s*(?:explanation|spashtikaran|स्पष्टीकरण|solution)\s*[:.\-]?\s*',
  caseSensitive: false,
);

PyqExplanationPaper parsePyqExplanationDocx(
  Uint8List bytes, {
  required String fileName,
}) => parsePyqExplanationBlocks(readDocxBlocks(bytes), fileName: fileName);

PyqExplanationPaper parsePyqExplanationBlocks(
  List<DocxBlock> blocks, {
  required String fileName,
}) {
  final yearMatches = RegExp(r'(?<!\d)(?:19|20)\d{2}(?!\d)')
      .allMatches(normalizeDigits(fileName))
      .map((m) => int.parse(m.group(0)!))
      .toSet();
  final items = <PyqExplanation>[];
  int? number;
  int? answer;
  final lines = <String>[];
  final seen = <int>{};

  void finish() {
    if (number == null) return;
    if (!seen.add(number!)) {
      throw GroupCWordFormatException('Question $number appears more than once.');
    }
    final text = lines.join('\n').trim();
    if (text.isEmpty && answer == null) {
      throw GroupCWordFormatException('Question $number has no answer or explanation.');
    }
    items.add(PyqExplanation(
      questionNumber: number!,
      explanation: text,
      correctIndex: answer,
    ));
    lines.clear();
    answer = null;
  }

  void content(String value) {
    var text = value.trim();
    if (text.isEmpty) return;
    final match = _answer.firstMatch(text);
    if (match != null) {
      final label = normalizeDigits(match.group(1)!).toLowerCase();
      final index = ['1234', 'abcd', 'अबकड']
          .map((group) => group.indexOf(label))
          .firstWhere((i) => i >= 0, orElse: () => -1);
      if (answer != null && answer != index) {
        throw GroupCWordFormatException('Conflicting answers for question $number.');
      }
      answer = index;
      text = text.substring(match.end).trim();
    }
    text = text.replaceFirst(_explanation, '').trim();
    if (text.isNotEmpty) lines.add(text);
  }

  void start(int value, String text) {
    if (value < 1 || value > 100) {
      throw GroupCWordFormatException('Question number $value is outside 1–100.');
    }
    finish();
    number = value;
    content(text);
  }

  void paragraph(String text) {
    final match = _number.firstMatch(text);
    if (match != null) {
      final value = int.parse(normalizeDigits(match.group(1)!));
      start(value, match.group(2)!);
    } else if (number != null) {
      content(text);
    }
  }

  for (final block in blocks) {
    switch (block) {
      case DocxParagraph():
        if (block.hasDrawing || block.hasMath) {
          throw const GroupCWordFormatException('Images and equations are not supported in explanations.');
        }
        paragraph(block.text);
      case DocxTable():
        if (block.hasDrawing || block.hasMath) {
          throw const GroupCWordFormatException('Images and equations are not supported in explanations.');
        }
        for (final row in block.rows) {
          final cells = row.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
          if (cells.isEmpty) continue;
          final first = _number.firstMatch(cells.first);
          if (first != null) {
            start(int.parse(normalizeDigits(first.group(1)!)), first.group(2)!);
            for (var i = 1; i < cells.length; i++) {
              final cell = cells[i];
              if (i == 1 &&
                  RegExp(r'^[\(\[]?[a-dA-D1-4१-४अबकड][\)\]]?$').hasMatch(cell)) {
                content('Ans: $cell');
              } else {
                content(cell);
              }
            }
          } else if (number != null) {
            if (cells.length >= 2 &&
                RegExp(r'^(?:ans(?:wer)?|उत्तर|correct\s*(?:answer|option))\s*[:.]?$', caseSensitive: false).hasMatch(cells.first)) {
              content('Ans: ${cells.skip(1).join(' ')}');
            } else if (cells.length >= 2 && _explanation.hasMatch(cells.first)) {
              content(cells.skip(1).join('\n'));
            } else {
              for (final cell in cells) {
                content(cell);
              }
            }
          }
        }
    }
  }
  finish();
  if (items.isEmpty) {
    throw const GroupCWordFormatException('No numbered answers or explanations found.');
  }
  return PyqExplanationPaper(
    items: items,
    detectedYear: yearMatches.length == 1 ? yearMatches.single : null,
  );
}
