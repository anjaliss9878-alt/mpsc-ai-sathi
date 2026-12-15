import 'dart:typed_data';

import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';

class PyqExplanation {
  const PyqExplanation({
    required this.questionNumber,
    required this.explanation,
    this.correctIndex,
    this.isCancelled = false,
  });

  final int questionNumber;
  final String explanation;
  final int? correctIndex;

  /// MPSC withdrew the question (final answer key says "रद्द प्रश्न").
  final bool isCancelled;
}

class PyqExplanationPaper {
  const PyqExplanationPaper({
    required this.items,
    this.detectedYear,
    this.warnings = const [],
  });

  final List<PyqExplanation> items;
  final int? detectedYear;
  final List<String> warnings;
}

const _labelChars = r'[1-4१-४a-dA-Dअबकड]';
const _answerWords =
    r'(?:(?:अंतिम|अचूक|योग्य|बरोबर|official|final)\s+)*(?:correct\s+(?:answer|option|ans)|answer|ans|उत्तर)';

final _markedQuestion = RegExp(
  r'^\s*(?:प्रश्न\s*क्र(?:मांक)?|प्रश्न|प्र|question|ques|qn|q)\s*\.?\s*[\(\[]?\s*([0-9०-९]{1,3})(?![0-9०-९])\s*[\)\]]?\s*[.:\-–]?\s*(.*)$',
  caseSensitive: false,
);
final _bareQuestion = RegExp(
  r'^\s*[\(\[]?\s*([0-9०-९]{1,3})(?![0-9०-९])\s*[\)\].:](?![0-9०-९])\s*(.*)$',
);
final _numberOnly = RegExp(r'^\s*[\(\[]?\s*([0-9०-९]{1,3})\s*[\)\].:]?\s*$');
final _numberRange = RegExp(r'^(?:ते|to)\s*[0-9०-९]', caseSensitive: false);
final _sectionHeading = RegExp(
  r'^\s*(?:विभाग|section)\s*[0-9०-९]+',
  caseSensitive: false,
);
final _tableHeader = RegExp(
  r'^(?:q\.?\s*no\.?|s\.?\s*no\.?|no\.?|क्र\.?|प्र\.?\s*क्र\.?|प्रश्न\s*क्र(?:मांक)?\.?|question(?:\s*no\.?)?|प्रश्न)$',
  caseSensitive: false,
);

final _answerLine = RegExp(
  '^\\s*$_answerWords\\s*[:：\\-–.]?\\s*'
  '(?<kw>(?:पर्याय|option)\\s*)?(?<open>[\\(\\[]\\s*)?(?<label>$_labelChars)\\s*[\\)\\]]?'
  '(?=\\s|[.:,;\\-–]|\$)\\s*[.:,;\\-–]?\\s*(?<rest>.*)\$',
  caseSensitive: false,
);
final _cancelledLine = RegExp(
  '^\\s*(?:'
  '$_answerWords\\s*[:：\\-–.]?\\s*(?:पर्याय\\s*|option\\s*)?'
  '(?:रद्द|cancel(?:led|ed)?|withdrawn|#)'
  '|(?:पर्याय\\s*|option\\s*|question\\s+|प्रश्न\\s*)?'
  '(?:रद्द|cancel(?:led|ed)|withdrawn)'
  ')(?=\\s|[.:,;(#\\-–—]|\$)',
  caseSensitive: false,
);
final _answerWordOnly = RegExp(
  '^\\s*$_answerWords\\s*[:：.]?\\s*\$',
  caseSensitive: false,
);
final _bareLabel = RegExp('^[\\(\\[]?$_labelChars[\\)\\]]?\$');

/// "स्पष्टीकरण:", "अचूक उत्तराचे स्पष्टीकरण:", "इतर पर्यायांचे सखोल विश्लेषण (…):",
/// "Explanation:" … The heading must start the line (not a bullet).
final _explanationLine = RegExp(
  r'^\s*(?<head>(?:[^\s•\-*·–—\d\(\[:：][^\n:：•]{0,48}\s+)?(?:स्पष्टीकरण|विश्लेषण|explanation|analysis|solution|spashtikaran)(?:\s+(?:of|for)\s+(?:the\s+)?(?:correct|official|final)\s+(?:answer|option))?(?:\s*[\(\[][^\)\]\n]{0,40}[\)\]])?)\s*(?:[:：\-–]\s*|$)(?<rest>.*)$',
  caseSensitive: false,
);

/// Plain label words; anything more descriptive is kept as a sub-heading.
final _plainHeading = RegExp(
  r'^(?:(?:अचूक\s+उत्तराचे|सविस्तर|सखोल|detailed)\s+)*(?:स्पष्टीकरण|विश्लेषण|explanation|analysis|solution|spashtikaran)(?:\s+(?:of|for)\s+(?:the\s+)?(?:correct|official|final)\s+(?:answer|option))?$',
  caseSensitive: false,
);

final _optionMarker = RegExp(
  '(?:[\\(（]\\s*($_labelChars)\\s*[\\)）])|(?:(?:^|\\s)([a-dA-Dअबकड1-4१-४])\\))',
);

/// True when [text] contains the (१)…(४) / A) B) C) options of a question.
bool _looksLikeStem(String text) {
  final labels = {
    for (final m in _optionMarker.allMatches(text))
      normalizeDigits(m.group(1) ?? m.group(2)!).toLowerCase(),
  };
  return labels.length >= 3;
}

int _labelIndex(String label) {
  final value = normalizeDigits(label).toLowerCase();
  for (final group in ['1234', 'abcd', 'अबकड']) {
    final index = group.indexOf(value);
    if (index >= 0) return index;
  }
  return -1;
}

class _Start {
  const _Start(this.number, this.rest, {required this.marked});

  final int number;
  final String rest;
  final bool marked;
}

PyqExplanationPaper parsePyqExplanationDocx(
  Uint8List bytes, {
  required String fileName,
}) => parsePyqExplanationBlocks(readDocxBlocks(bytes), fileName: fileName);

PyqExplanationPaper parsePyqExplanationBlocks(
  List<DocxBlock> blocks, {
  required String fileName,
}) {
  final items = <PyqExplanation>[];
  final seen = <int>{};
  final preface = <String>[];
  final lines = <String>[];
  int? number;
  int? last;
  int? answer;
  var cancelled = false;
  var labelled = false;

  void finish() {
    final current = number;
    if (current == null) return;
    if (!seen.add(current)) {
      throw GroupCWordFormatException(
        'Question $current appears more than once.',
      );
    }
    // Text before any answer/explanation label is the question stem when it
    // carries the options; otherwise it is an unlabelled explanation.
    final text = [
      if (preface.isNotEmpty && !_looksLikeStem(preface.join('\n'))) ...preface,
      ...lines,
    ].join('\n').trim();
    if (text.isEmpty && answer == null && !cancelled) {
      throw GroupCWordFormatException(
        'Question $current has no answer or explanation.',
      );
    }
    items.add(
      PyqExplanation(
        questionNumber: current,
        explanation: text,
        correctIndex: answer,
        isCancelled: cancelled,
      ),
    );
    last = current;
    number = null;
    answer = null;
    cancelled = false;
    labelled = false;
    preface.clear();
    lines.clear();
  }

  _Start? detect(String text) {
    final marked = _markedQuestion.firstMatch(text);
    if (marked != null) {
      final rest = marked.group(2)!;
      if (_numberRange.hasMatch(rest)) return null;
      return _Start(
        int.parse(normalizeDigits(marked.group(1)!)),
        rest,
        marked: true,
      );
    }
    final bare = _bareQuestion.firstMatch(text) ?? _numberOnly.firstMatch(text);
    if (bare == null) return null;
    final value = int.parse(normalizeDigits(bare.group(1)!));
    // Unmarked numbers only count when they continue the sequence, so numbered
    // lists inside an explanation are not mistaken for new questions.
    if (value != (number ?? last ?? 0) + 1 || value > 100) return null;
    return _Start(
      value,
      bare.groupCount >= 2 ? bare.group(2) ?? '' : '',
      marked: false,
    );
  }

  void content(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    if (_cancelledLine.hasMatch(text)) {
      cancelled = true;
      labelled = true;
      return;
    }
    final ans = _answerLine.firstMatch(text);
    if (ans != null) {
      final index = _labelIndex(ans.namedGroup('label')!);
      if (answer != null && answer != index) {
        throw GroupCWordFormatException(
          'Conflicting answers for question $number.',
        );
      }
      answer = index;
      labelled = true;
      final rest = ans.namedGroup('rest')!.trim();
      if (rest.isEmpty) return;
      // "पर्याय (१) <option text>" repeats the option; "Ans: B reason" does not.
      final repeatsOption =
          ans.namedGroup('kw') != null || ans.namedGroup('open') != null;
      if (_explanationLine.hasMatch(rest) || !repeatsOption) content(rest);
      return;
    }
    final label = _explanationLine.firstMatch(text);
    if (label != null) {
      labelled = true;
      final head = label.namedGroup('head')!.trim();
      final rest = label.namedGroup('rest')!.trim();
      if (!_plainHeading.hasMatch(head)) {
        if (lines.isNotEmpty) lines.add('');
        lines.add('$head:');
      }
      if (rest.isNotEmpty) lines.add(rest);
      return;
    }
    (labelled ? lines : preface).add(text);
  }

  void feed(String text) {
    for (final line in text.split('\n')) {
      content(line);
    }
  }

  void begin(_Start start) {
    if (start.number < 1 || start.number > 100) {
      throw GroupCWordFormatException(
        'Question number ${start.number} is outside 1–100.',
      );
    }
    finish();
    number = start.number;
    content(start.rest);
  }

  void paragraph(String text) {
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      if (_sectionHeading.hasMatch(line)) {
        finish();
        continue;
      }
      final start = detect(line);
      if (start != null) {
        begin(start);
      } else if (number != null) {
        content(line);
      }
    }
  }

  void row(List<String> rawCells) {
    final cells = [
      for (final cell in rawCells)
        if (cell.trim().isNotEmpty) cell.trim(),
    ];
    if (cells.isEmpty) return;
    if (cells.length == 1 && _sectionHeading.hasMatch(cells.first)) {
      finish();
      return;
    }
    if (_tableHeader.hasMatch(cells.first)) return;
    final firstLines = cells.first.split('\n');
    final start = detect(firstLines.first);
    if (start != null) {
      begin(start);
      for (final line in firstLines.skip(1)) {
        content(line);
      }
      for (var i = 1; i < cells.length; i++) {
        feed(
          i == 1 && _bareLabel.hasMatch(cells[i])
              ? 'Ans: ${cells[i]}'
              : cells[i],
        );
      }
      return;
    }
    if (number == null) return;
    final firstIsLabel =
        _answerWordOnly.hasMatch(cells.first) ||
        (_explanationLine.firstMatch(cells.first)?.namedGroup('rest')?.isEmpty ??
            false);
    if (cells.length >= 2 && firstIsLabel) {
      final label = cells.first.replaceFirst(RegExp(r'\s*[:：.]\s*$'), '');
      feed('$label: ${cells.skip(1).join('\n')}');
    } else {
      cells.forEach(feed);
    }
  }

  const unsupported = GroupCWordFormatException(
    'Images and equations are not supported in explanations.',
  );
  final header = StringBuffer();
  for (final block in blocks) {
    switch (block) {
      case DocxParagraph():
        if (block.hasDrawing || block.hasMath) throw unsupported;
        if (number == null && last == null) header.writeln(block.text);
        paragraph(block.text);
      case DocxTable():
        if (block.hasDrawing || block.hasMath) throw unsupported;
        if (number == null && last == null) {
          for (final r in block.rows) {
            header.writeln(r.join(' '));
          }
        }
        block.rows.forEach(row);
    }
  }
  finish();
  if (items.isEmpty) {
    throw const GroupCWordFormatException(
      'No numbered answers or explanations found.',
    );
  }

  final numbers = items.map((e) => e.questionNumber).toList()..sort();
  final missing = [
    for (var n = numbers.first; n <= numbers.last; n++)
      if (!seen.contains(n)) n,
  ];
  final unanswered = [
    for (final item in items)
      if (item.correctIndex == null && !item.isCancelled) item.questionNumber,
  ]..sort();
  return PyqExplanationPaper(
    items: items,
    detectedYear: _singleYear(fileName) ?? _singleYear(header.toString()),
    warnings: [
      if (missing.isNotEmpty)
        'Missing question numbers: ${_compactList(missing)}',
      if (unanswered.isNotEmpty)
        'No answer found for: ${_compactList(unanswered)}',
    ],
  );
}

int? _singleYear(String text) {
  final years = RegExp(
    r'(?<![0-9])(?:19|20)[0-9]{2}(?![0-9])',
  ).allMatches(normalizeDigits(text)).map((m) => int.parse(m.group(0)!)).toSet();
  return years.length == 1 ? years.single : null;
}

String _compactList(List<int> numbers) => numbers.length <= 12
    ? numbers.join(', ')
    : '${numbers.take(12).join(', ')} … (+${numbers.length - 12})';
