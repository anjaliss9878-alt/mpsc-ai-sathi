import 'dart:typed_data';

import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/student_media.dart';

class YearPyqQuestion {
  const YearPyqQuestion({
    required this.number,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.videoUrl = '',
    this.subjectName = '',
    this.isCancelled = false,
    this.marks = 1,
  });

  final int number;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String videoUrl;

  /// Subject taken from the paper's own section header, when it has one.
  final String subjectName;

  /// MPSC-cancelled question: stored for study, never scored.
  final bool isCancelled;
  final double marks;
}

class YearPyqPaper {
  const YearPyqPaper({
    required this.questions,
    required this.detectedYear,
    this.warnings = const [],
    this.isWordTable = false,
  });

  final List<YearPyqQuestion> questions;
  final int? detectedYear;
  final List<String> warnings;

  /// True when the questions came from Word tables rather than plain text.
  final bool isWordTable;
}

final _year = RegExp(r'(?<![0-9])(?:19|20)[0-9]{2}(?![0-9])');
final _question = RegExp(
  r'^(?:(?:प्र(?:श्न)?|Q(?:uestion)?)\s*\.?\s*)?([0-9०-९]{1,3})\s*[.):](?![0-9०-९])\s*(.+)$',
  caseSensitive: false,
);
final _videoUrl = RegExp(
  r'^(?:youtube\s+)?video(?:\s+url)?\s*[:：\-]\s*(https?://\S+)$',
  caseSensitive: false,
);
final _option = RegExp(
  r'(?:^|\s)(?:\(([1-4१-४A-Da-dअबकड])\)|([A-Da-dअबकड])[.)])\s*',
);
final _answer = RegExp(
  r'^(?:योग्य\s*)?(?:उत्तर|(?:correct\s+)?answer)\s*[:：\-]\s*(.*)$',
  caseSensitive: false,
);
final _explanation = RegExp(
  r'^(?:स्पष्टीकरण|Explanation)\s*[:：\-]\s*(.*)$',
  caseSensitive: false,
);
final _keyHeading = RegExp(
  r'^(?:answer\s*key|उत्तरसूची|उत्तरतालिका)\s*[:：\-]?\s*(.*)$',
  caseSensitive: false,
);

int? _optionIndex(String label) {
  for (final labels in ['1234', '१२३४', 'abcd', 'अबकड']) {
    final index = labels.indexOf(label.toLowerCase());
    if (index >= 0) return index;
  }
  return null;
}

final _answerLabel = RegExp(
  r'^\s*(?:(?:option|पर्याय)\s*)?\(?\s*([1-4१-४A-Da-dअबकड])\s*\)?(?:[.)]|\s|$)',
  caseSensitive: false,
);

bool _differentLanguages(String first, String second) {
  final devanagari = RegExp(r'[\u0900-\u097f]');
  final latin = RegExp(r'[A-Za-z]');
  return (devanagari.hasMatch(first) &&
          latin.hasMatch(second) &&
          !devanagari.hasMatch(second)) ||
      (latin.hasMatch(first) &&
          !devanagari.hasMatch(first) &&
          devanagari.hasMatch(second));
}

String _append(String old, String next) {
  final text = next.trim();
  if (text.isEmpty) return old;
  return old.isEmpty ? text : '$old\n$text';
}

class _QuestionBuilder {
  _QuestionBuilder(this.number, this.stem);

  final int number;
  String stem;
  final options = List<String>.filled(4, '');
  final seenInPass = <int>{};
  int? lastOption;
  int? answer;
  String explanation = '';
  String videoUrl = '';
  bool explaining = false;
}

// ---------------------------------------------------------------------------
// Bilingual helpers
// ---------------------------------------------------------------------------

enum _Script { marathi, english, neutral }

_Script _scriptOfLine(String line) {
  if (RegExp(r'[\u0900-\u097f]').hasMatch(line)) return _Script.marathi;
  if (RegExp(r'[A-Za-z]').hasMatch(line)) return _Script.english;
  return _Script.neutral;
}

_Script? _singleScript(List<String> lines) {
  final scripts = {for (final line in lines) _scriptOfLine(line)}
    ..remove(_Script.neutral);
  return scripts.length == 1 ? scripts.single : null;
}

/// Combines the Marathi and English renderings of the same text (Marathi
/// first). Returns [first] or [second] unchanged when one already contains
/// the other, and null when they are different texts in the same language or
/// the existing text is already bilingual and does not contain [second].
String? mergeBilingualText(String first, String second) {
  final a = first.trim();
  final b = second.trim();
  if (a == b || b.isEmpty) return a;
  if (a.isEmpty) return b;
  List<String> lines(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  final linesA = lines(a);
  final linesB = lines(b);
  if (linesA.toSet().containsAll(linesB)) return a;
  if (linesB.toSet().containsAll(linesA)) return b;
  final scriptA = _singleScript(linesA);
  final scriptB = _singleScript(linesB);
  if (scriptA == null || scriptB == null || scriptA == scriptB) return null;
  return scriptA == _Script.marathi ? '$a\n$b' : '$b\n$a';
}

// ---------------------------------------------------------------------------
// Word-table papers (one table per question, or one row per question)
// ---------------------------------------------------------------------------

const _questionWords = r'(?:question|ques|qn|q|प्रश्न|प्र)';
const _optionWords = r'(?:option|पर्याय|opt)';
const _answerWords =
    r'(?:correct\s*(?:answer|option|ans)?|answer|ans|उत्तर|योग्य\s*उत्तर|बरोबर\s*उत्तर|अचूक\s*उत्तर)';

final _subjectDivider = RegExp(
  r'^\s*(?:Subject|विषय)\s*[:：\-]\s*(.+?)\s*(?:[|｜]\s*(.*))?$',
  caseSensitive: false,
);
final _verticalQuestionLabel = RegExp(
  '^\\(?\\s*$_questionWords\\s*\\.?\\s*[\\(\\[]?\\s*([0-9]{1,4})\\s*[\\)\\]]?\\s*[.:)]?\\s*\$',
  caseSensitive: false,
);
final _numberCell = RegExp(
  '^\\(?\\s*(?:$_questionWords\\s*\\.?\\s*)?[\\(\\[]?\\s*([0-9]{1,4})\\s*[\\)\\]]?\\s*[.:)]?\\s*\$',
  caseSensitive: false,
);
final _verticalOptionLabel = RegExp(
  '^$_optionWords\\s*\\.?\\s*\\(?\\s*([1-4a-dअबकड])\\s*\\)?\\s*[.:]?\$',
  caseSensitive: false,
);
final _answerLabelCell = RegExp(
  '^$_answerWords\\s*[:.]?\$',
  caseSensitive: false,
);
final _marksLabel = RegExp(r'^(?:marks?|गुण)\s*[:.]?$', caseSensitive: false);
final _explanationLabel = RegExp(
  r'^(?:explanation|स्पष्टीकरण|solution)\s*[:.]?$',
  caseSensitive: false,
);
final _videoLabel = RegExp(
  r'^(?:video(?:\s*url)?|youtube(?:\s*(?:url|link))?)\s*[:.]?$',
  caseSensitive: false,
);
final _subjectLabel = RegExp(
  r'^(?:subject|विषय)\s*[:.]?$',
  caseSensitive: false,
);
final _numberHeader = RegExp(
  r'^(?:no|q\.?\s*no|sr(?:\.?\s*no)?|s\.?\s*no|#|क्र|प्र\.?\s*क्र|प्रश्न\s*क्र(?:मांक)?|serial)\.?$',
  caseSensitive: false,
);
final _questionHeader = RegExp(
  r'^(?:question|प्रश्न)s?(?:\s*text)?$',
  caseSensitive: false,
);
final _optionHeader = RegExp(
  '^(?:$_optionWords\\s*\\.?\\s*\\(?\\s*([1-4a-dअबकड])\\s*\\)?|\\(?([a-d1-4])\\)?)\$',
  caseSensitive: false,
);
final _cancelled = RegExp(r'cancel|रद्द', caseSensitive: false);

class _TableDraft {
  _TableDraft(this.number, this.subjectName);

  int number;
  final String subjectName;
  String stem = '';
  final options = List<String>.filled(4, '');
  String answer = '';
  double marks = 1;
  String explanation = '';
  String video = '';
}

enum _Column {
  number,
  question,
  option1,
  option2,
  option3,
  option4,
  answer,
  marks,
  explanation,
  video,
}

String _compact(String cell) => normalizeDigits(cell.trim());

int? _optionLabelIndex(String label) {
  final value = normalizeDigits(label).toLowerCase();
  for (final labels in ['1234', 'abcd', 'अबकड']) {
    final index = labels.indexOf(value);
    if (index >= 0) return index;
  }
  return null;
}

/// Column map when [row] is a header row (question + four options), else null.
Map<_Column, int>? _headerColumns(List<String> row) {
  final columns = <_Column, int>{};
  for (var index = 0; index < row.length; index++) {
    final text = _compact(
      row[index],
    ).toLowerCase().replaceAll(RegExp(r'\s*:$'), '');
    if (text.isEmpty) continue;
    final option = _optionHeader.firstMatch(text);
    if (_numberHeader.hasMatch(text)) {
      columns.putIfAbsent(_Column.number, () => index);
    } else if (_questionHeader.hasMatch(text)) {
      columns.putIfAbsent(_Column.question, () => index);
    } else if (option != null) {
      final slot = _optionLabelIndex(option.group(1) ?? option.group(2)!);
      if (slot != null) {
        columns.putIfAbsent(_Column.values[2 + slot], () => index);
      }
    } else if (_answerLabelCell.hasMatch(text)) {
      columns.putIfAbsent(_Column.answer, () => index);
    } else if (_marksLabel.hasMatch(text)) {
      columns.putIfAbsent(_Column.marks, () => index);
    } else if (_explanationLabel.hasMatch(text)) {
      columns.putIfAbsent(_Column.explanation, () => index);
    } else if (_videoLabel.hasMatch(text)) {
      columns.putIfAbsent(_Column.video, () => index);
    }
  }
  final complete =
      columns.containsKey(_Column.question) &&
      [
        _Column.option1,
        _Column.option2,
        _Column.option3,
        _Column.option4,
      ].every(columns.containsKey);
  return complete ? columns : null;
}

int? _questionNumberOf(String cell) {
  final match = _numberCell.firstMatch(_compact(cell));
  final number = match == null ? null : int.tryParse(match.group(1)!);
  return number != null && number > 0 ? number : null;
}

/// Reads question records from Word tables, skipping header and divider rows.
/// [headerTexts] receives every paragraph/divider text (used to detect the
/// year); the subject in force at each record is kept on the record.
List<_TableDraft> _readQuestionTables(
  List<DocxBlock> blocks,
  List<String> headerTexts,
) {
  final drafts = <_TableDraft>[];
  var subject = '';
  Map<_Column, int>? lastColumns;

  bool noteSubject(String text) {
    final divider = _subjectDivider.firstMatch(text);
    if (divider != null) {
      subject = divider.group(1)!.trim();
      return true;
    }
    if (text.length <= 100 && matchGroupCSubject(text) != null) {
      subject = text.trim();
      return true;
    }
    return false;
  }

  void add(_TableDraft draft) {
    final previous = drafts.isEmpty ? null : drafts.last;
    if (previous != null && previous.number == draft.number) {
      // The same question repeated in the other language of a bilingual file.
      final stem = mergeBilingualText(previous.stem, draft.stem);
      final options = [
        for (var i = 0; i < 4; i++)
          mergeBilingualText(previous.options[i], draft.options[i]),
      ];
      if (stem != null && options.every((option) => option != null)) {
        previous.stem = stem;
        for (var i = 0; i < 4; i++) {
          previous.options[i] = options[i]!;
        }
        previous.explanation =
            mergeBilingualText(previous.explanation, draft.explanation) ??
            previous.explanation;
        if (previous.answer.isEmpty) previous.answer = draft.answer;
        if (previous.video.isEmpty) previous.video = draft.video;
        return;
      }
    }
    drafts.add(draft);
  }

  void readVertical(List<List<String>> rows) {
    _TableDraft? current;
    void finish() {
      if (current != null) add(current!);
      current = null;
    }

    for (final row in rows) {
      final label = _compact(row.first);
      final value = row
          .skip(1)
          .map((cell) => cell.trim())
          .where((cell) => cell.isNotEmpty)
          .join('\n');
      final question = _verticalQuestionLabel.firstMatch(label);
      final option = _verticalOptionLabel.firstMatch(label.toLowerCase());
      if (question != null) {
        finish();
        current = _TableDraft(int.parse(question.group(1)!), subject)
          ..stem = value;
      } else if (option != null && current != null) {
        final slot = _optionLabelIndex(option.group(1)!);
        if (slot != null) current!.options[slot] = value;
      } else if (_answerLabelCell.hasMatch(label) && current != null) {
        current!.answer = value;
      } else if (_marksLabel.hasMatch(label) && current != null) {
        current!.marks =
            double.tryParse(
              normalizeDigits(value).replaceAll(RegExp(r'[^0-9.]'), ''),
            ) ??
            1;
      } else if (_explanationLabel.hasMatch(label) && current != null) {
        current!.explanation = value;
      } else if (_videoLabel.hasMatch(label) && current != null) {
        current!.video = value;
      } else if (_subjectLabel.hasMatch(label)) {
        finish();
        subject = value;
      } else {
        final text = row.where((c) => c.trim().isNotEmpty).join(' ');
        headerTexts.add(text);
        noteSubject(text);
      }
    }
    finish();
  }

  void readHorizontal(List<List<String>> rows, Map<_Column, int>? columns) {
    for (final row in rows) {
      final header = _headerColumns(row);
      if (header != null) {
        columns = header;
        lastColumns = header;
        continue;
      }
      final filled = row.where((cell) => cell.trim().isNotEmpty).toList();
      if (filled.length <= 1) {
        headerTexts.add(filled.join(' '));
        noteSubject(filled.join(' '));
        continue;
      }
      final active = columns;
      if (active == null) continue;
      String at(_Column column) {
        final index = active[column];
        return index == null || index >= row.length ? '' : row[index].trim();
      }

      var stem = at(_Column.question);
      var number = _questionNumberOf(at(_Column.number));
      if (number == null) {
        final prefixed = RegExp(
          '^\\(?\\s*(?:$_questionWords\\s*\\.?\\s*)?([0-9]{1,4})\\s*[.):]\\s*',
          caseSensitive: false,
        ).firstMatch(_compact(stem));
        if (prefixed != null) {
          number = int.tryParse(prefixed.group(1)!);
          stem = stem.substring(prefixed.end.clamp(0, stem.length)).trim();
        }
      }
      if (stem.isEmpty) continue;
      number ??= (drafts.isEmpty ? 0 : drafts.last.number) + 1;
      final draft = _TableDraft(number, subject)
        ..stem = stem
        ..answer = at(_Column.answer)
        ..explanation = at(_Column.explanation)
        ..video = at(_Column.video)
        ..marks =
            double.tryParse(
              normalizeDigits(
                at(_Column.marks),
              ).replaceAll(RegExp(r'[^0-9.]'), ''),
            ) ??
            1;
      for (var i = 0; i < 4; i++) {
        draft.options[i] = at(_Column.values[2 + i]);
      }
      add(draft);
    }
  }

  for (final block in blocks) {
    if (block is DocxParagraph) {
      for (final line in block.text.split('\n')) {
        final text = line.trim();
        if (text.isEmpty) continue;
        headerTexts.add(text);
        noteSubject(text);
      }
    } else if (block is DocxTable) {
      final rows = [
        for (final row in block.rows)
          if (row.any((cell) => cell.trim().isNotEmpty)) row,
      ];
      if (rows.isEmpty) continue;
      final hasHeader = rows.any((row) => _headerColumns(row) != null);
      final hasVertical = rows.any(
        (row) => _verticalQuestionLabel.hasMatch(_compact(row.first)),
      );
      if (hasHeader || (!hasVertical && lastColumns != null)) {
        readHorizontal(rows, hasHeader ? null : lastColumns);
      } else if (hasVertical) {
        readVertical(rows);
      }
    }
  }
  return drafts;
}

YearPyqPaper _paperFromTables(
  List<_TableDraft> drafts,
  List<String> headerTexts, {
  required String fileName,
  required bool hasMath,
}) {
  final issues = <String>[];
  final numbers = <int>{};
  final questions = <YearPyqQuestion>[];
  for (final draft in drafts) {
    if (!numbers.add(draft.number)) {
      issues.add('Question number ${draft.number} occurs more than once.');
      continue;
    }
    final rawAnswer = draft.answer.trim();
    final isCancelled = _cancelled.hasMatch(rawAnswer);
    final label = _answerLabel.firstMatch(rawAnswer);
    final answer = isCancelled
        ? 0
        : label == null
        ? null
        : _optionIndex(label.group(1)!);
    if (draft.stem.trim().isEmpty ||
        draft.options.any((option) => option.trim().isEmpty) ||
        answer == null) {
      issues.add(
        'Question ${draft.number} needs a stem, four options and an answer.',
      );
      continue;
    }
    final video = draft.video.trim();
    if (video.isNotEmpty && youtubeVideoId(video) == null) {
      issues.add('Question ${draft.number} has an invalid YouTube video URL.');
      continue;
    }
    questions.add(
      YearPyqQuestion(
        number: draft.number,
        question: draft.stem.trim(),
        options: List.unmodifiable([
          for (final option in draft.options) option.trim(),
        ]),
        correctIndex: answer,
        explanation: draft.explanation.trim(),
        videoUrl: video,
        subjectName: draft.subjectName,
        isCancelled: isCancelled,
        marks: draft.marks,
      ),
    );
  }
  if (issues.isNotEmpty) throw GroupCWordFormatException(issues.join('\n'));
  // The paper year is in the file name and the "Prelims <year>" label; the
  // "(Exam: <date>)" part can fall in the following year, so it is ignored.
  Set<int> yearsIn(String text) => _year
      .allMatches(normalizeDigits(text))
      .map((m) => int.parse(m.group(0)!))
      .toSet();
  final fileYears = yearsIn(fileName);
  final labelYears = yearsIn(
    headerTexts
        .join(' ')
        .replaceAll(
          RegExp(r'\(\s*(?:exam|परीक्षा)[^)]*\)', caseSensitive: false),
          ' ',
        ),
  );
  final years = fileYears.isEmpty ? labelYears : fileYears;
  final conflicting =
      fileYears.isNotEmpty &&
      labelYears.isNotEmpty &&
      !labelYears.containsAll(fileYears);
  return YearPyqPaper(
    questions: questions,
    detectedYear: years.length == 1 && !conflicting ? years.single : null,
    isWordTable: true,
    warnings: hasMath
        ? const [
            'Review equations carefully: some Word equation formatting may be lost.',
          ]
        : const [],
  );
}

/// Parses numbered question blocks; malformed or ambiguous papers fail closed.
YearPyqPaper parseYearPyqDocx(Uint8List bytes, {required String fileName}) =>
    parseYearPyqBlocks(readDocxBlocks(bytes), fileName: fileName);

YearPyqPaper parseYearPyqBlocks(
  List<DocxBlock> blocks, {
  required String fileName,
}) {
  var hasMath = false;
  for (final block in blocks) {
    final (hasDrawing, blockHasMath) = switch (block) {
      final DocxParagraph paragraph => (
        paragraph.hasDrawing,
        paragraph.hasMath,
      ),
      final DocxTable table => (table.hasDrawing, table.hasMath),
    };
    if (hasDrawing) {
      throw const GroupCWordFormatException(
        'This paper contains images, which this importer cannot preserve.',
      );
    }
    hasMath = hasMath || blockHasMath;
  }
  final tableHeaders = <String>[];
  final tableDrafts = _readQuestionTables(blocks, tableHeaders);
  if (tableDrafts.isNotEmpty) {
    return _paperFromTables(
      tableDrafts,
      tableHeaders,
      fileName: fileName,
      hasMath: hasMath,
    );
  }
  final lines = <String>[];
  for (final block in blocks) {
    if (block is DocxParagraph) {
      lines.addAll(block.text.split('\n'));
    } else if (block is DocxTable) {
      for (final row in block.rows) {
        if (row.length == 2 &&
            RegExp(r'^[0-9०-९]{1,3}$').hasMatch(row[0].trim()) &&
            RegExp(r'^\(?[1-4१-४A-Da-dअबकड]\)?$').hasMatch(row[1].trim())) {
          lines.add('${row[0].trim()} ${row[1].trim()}');
          continue;
        }
        for (final cell in row) {
          lines.addAll(cell.split('\n'));
        }
      }
    }
  }
  final header = <String>[fileName];
  for (final raw in lines) {
    final line = raw.trim();
    if (_question.hasMatch(line)) break;
    header.add(line);
  }
  final years = _year
      .allMatches(normalizeDigits(header.join(' ')))
      .map((m) => int.parse(m.group(0)!))
      .toSet();
  final builders = <_QuestionBuilder>[];
  final numbers = <int>{};
  final key = <int, int>{};
  _QuestionBuilder? current;
  var inKey = false;
  final issues = <String>[];

  void addOptions(
    _QuestionBuilder item,
    String line,
    List<RegExpMatch> matches,
  ) {
    for (var i = 0; i < matches.length; i++) {
      final match = matches[i];
      final index = _optionIndex(match.group(1) ?? match.group(2)!)!;
      final text = line
          .substring(
            match.end,
            i + 1 < matches.length ? matches[i + 1].start : line.length,
          )
          .trim();
      if (item.seenInPass.contains(index)) {
        if (index == 0 &&
            item.seenInPass.length == 4 &&
            _differentLanguages(item.options[index], text)) {
          item.seenInPass.clear();
        } else if (item.lastOption != index ||
            !_differentLanguages(item.options[index], text)) {
          issues.add('Question ${item.number} has a repeated option.');
        }
      }
      if (text.isEmpty) {
        issues.add('Question ${item.number} has an empty option.');
      }
      item.seenInPass.add(index);
      item.options[index] = _append(item.options[index], text);
      item.lastOption = index;
    }
  }

  void addKey(String text) {
    if (text.trim().isEmpty) return;
    final pair = RegExp(
      r'([0-9०-९]{1,3})\s*[.):\-]?\s*\(?([1-4१-४A-Da-dअबकड])\)?(?=\s|[,;]|$)',
    );
    final matches = pair.allMatches(text).toList();
    final remainder = text
        .replaceAll(pair, '')
        .replaceAll(RegExp(r'[\s,;|]+'), '');
    if (matches.isEmpty || remainder.isNotEmpty) {
      issues.add('Unreadable answer key: $text');
      return;
    }
    for (final match in matches) {
      final number = int.parse(normalizeDigits(match.group(1)!));
      final answer = _optionIndex(match.group(2)!)!;
      if (key.containsKey(number) && key[number] != answer) {
        issues.add('Conflicting answer key for question $number.');
      }
      key[number] = answer;
    }
  }

  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final keyHeading = _keyHeading.firstMatch(line);
    if (keyHeading != null) {
      inKey = true;
      addKey(keyHeading.group(1)!);
      continue;
    }
    if (inKey) {
      addKey(line);
      continue;
    }
    final start = _question.firstMatch(line);
    if (start != null && int.parse(normalizeDigits(start.group(1)!)) > 0) {
      final number = int.parse(normalizeDigits(start.group(1)!));
      if (current != null &&
          number == current.number &&
          current.answer == null &&
          !current.explaining &&
          _differentLanguages(current.stem, start.group(2)!)) {
        current.stem = _append(current.stem, start.group(2)!);
        current.seenInPass.clear();
        current.lastOption = null;
      } else {
        if (!numbers.add(number)) {
          issues.add('Question number $number occurs more than once.');
        }
        current = _QuestionBuilder(number, start.group(2)!.trim());
        builders.add(current);
      }
      final item = current;
      final matches = _option.allMatches(item.stem).toList();
      if (matches.length >= 2 && matches.first.start > 0) {
        final all = item.stem;
        final optionText = all.substring(matches.first.start).trim();
        item.stem = all.substring(0, matches.first.start).trim();
        addOptions(item, optionText, _option.allMatches(optionText).toList());
      }
      continue;
    }
    final item = current;
    if (item == null) continue;
    final videoUrl = _videoUrl.firstMatch(line);
    if (videoUrl != null) {
      final url = videoUrl.group(1)!;
      if (youtubeVideoId(url) == null) {
        issues.add('Question ${item.number} has an invalid YouTube video URL.');
      } else {
        item.videoUrl = url;
      }
      continue;
    }
    final answer = _answer.firstMatch(line);
    if (answer != null) {
      final rawAnswer = answer.group(1)!;
      final label = _answerLabel.firstMatch(rawAnswer);
      final value = label == null ? null : _optionIndex(label.group(1)!);
      if (value == null || (item.answer != null && item.answer != value)) {
        issues.add(
          'Question ${item.number} has an unreadable or conflicting answer.',
        );
      } else {
        item.answer = value;
        var remainder = rawAnswer.substring(label!.end).trim();
        final explanation = _explanation.firstMatch(remainder);
        if (explanation != null) remainder = explanation.group(1)!.trim();
        if (remainder.isNotEmpty) {
          item.explanation = _append(item.explanation, remainder);
          item.explaining = true;
        }
      }
      item.lastOption = null;
      continue;
    }
    final explanation = _explanation.firstMatch(line);
    if (explanation != null) {
      item.explaining = true;
      item.explanation = _append(item.explanation, explanation.group(1)!);
      continue;
    }
    if (item.explaining || item.answer != null) {
      item.explanation = _append(item.explanation, line);
      continue;
    }
    final matches = _option.allMatches(line).toList();
    if (matches.isNotEmpty && matches.first.start == 0) {
      addOptions(item, line, matches);
    } else if (item.lastOption != null) {
      final index = item.lastOption!;
      item.options[index] = _append(item.options[index], line);
    } else {
      item.stem = _append(item.stem, line);
    }
  }
  final questions = <YearPyqQuestion>[];
  for (final item in builders) {
    final keyAnswer = key[item.number];
    if (item.answer != null && keyAnswer != null && item.answer != keyAnswer) {
      issues.add('Question ${item.number} conflicts with the answer key.');
    }
    final answer = item.answer ?? keyAnswer;
    if (item.stem.trim().isEmpty ||
        item.options.any((option) => option.trim().isEmpty) ||
        answer == null) {
      issues.add(
        'Question ${item.number} needs a stem, four options and an answer.',
      );
      continue;
    }
    questions.add(
      YearPyqQuestion(
        number: item.number,
        question: item.stem,
        options: List.unmodifiable(item.options),
        correctIndex: answer,
        explanation: item.explanation,
        videoUrl: item.videoUrl,
      ),
    );
  }
  for (final number in key.keys.where((number) => !numbers.contains(number))) {
    issues.add('Answer key references missing question $number.');
  }
  if (builders.isEmpty) issues.add('No numbered questions found.');
  if (issues.isNotEmpty) throw GroupCWordFormatException(issues.join('\n'));
  return YearPyqPaper(
    questions: questions,
    detectedYear: years.length == 1 ? years.single : null,
    warnings: hasMath
        ? const [
            'Review equations carefully: some Word equation formatting may be lost.',
          ]
        : const [],
  );
}

/// Returns null for unknown or tied classifications so an admin must review.
GroupCCrashCourseSubject? classifyYearPyq(YearPyqQuestion question) {
  const keywords = <String, List<String>>{
    'history': [
      'history',
      'historical',
      'mughal',
      'shivaji',
      'british',
      'peshwa',
      'freedom movement',
      'phule',
      'इतिहास',
      'शिवाजी',
      'स्वातंत्र्य चळवळ',
      'पेशवा',
      'मराठा',
      'समाजसुधारक',
      'फुले',
      'स्वातंत्र्यलढा',
    ],
    'geography': [
      'geography',
      'river',
      'rainfall',
      'climate',
      'mountain',
      'soil',
      'latitude',
      'monsoon',
      'plateau',
      'census',
      'भूगोल',
      'नदी',
      'पर्जन्य',
      'हवामान',
      'मृदा',
      'पर्वत',
      'मान्सून',
      'पठार',
      'जनगणना',
      'सह्याद्री',
    ],
    'polity': [
      'constitution',
      'parliament',
      'fundamental rights',
      'legislature',
      'governor',
      'lok sabha',
      'rajya sabha',
      'supreme court',
      'panchayat',
      'राज्यघटना',
      'संविधान',
      'संसद',
      'मूलभूत अधिकार',
      'मूलभूत हक्क',
      'विधानसभा',
      'राज्यपाल',
      'राष्ट्रपती',
      'लोकसभा',
      'राज्यसभा',
      'न्यायालय',
      'पंचायत',
    ],
    'economy': [
      'economy',
      'economic',
      'inflation',
      'gdp',
      'budget',
      'banking',
      'taxation',
      'reserve bank',
      'unemployment',
      'अर्थव्यवस्था',
      'अर्थशास्त्र',
      'महागाई',
      'अर्थसंकल्प',
      'राष्ट्रीय उत्पन्न',
      'बेरोजगारी',
      'चलनविषयक',
      'बँकिंग',
    ],
    'science': [
      'science',
      'physics',
      'chemistry',
      'biology',
      'photosynthesis',
      'vitamin',
      'cell',
      'chemical',
      'vaccine',
      'gravity',
      'विज्ञान',
      'भौतिकशास्त्र',
      'रसायनशास्त्र',
      'जीवशास्त्र',
      'प्रकाशसंश्लेषण',
      'जीवनसत्व',
      'पेशी',
      'रासायनिक',
      'लसीकरण',
      'गुरुत्वाकर्षण',
    ],
    'aptitude': [
      'mathematics',
      'reasoning',
      'percentage',
      'ratio',
      'average',
      'profit and loss',
      'number series',
      'गणित',
      'बुद्धिमत्ता',
      'टक्केवारी',
      'गुणोत्तर',
      'प्रमाण',
      'सरासरी',
      'नफा',
      'संख्यामालिका',
    ],
    'current_affairs': [
      'current affairs',
      'recently',
      'latest',
      'चालू घडामोडी',
      'अलीकडे',
      'नुकतेच',
      'नुकतीच',
    ],
  };
  final text = [question.question, ...question.options].join(' ').toLowerCase();
  var best = 0;
  String? winner;
  for (final entry in keywords.entries) {
    var score = 0;
    for (final word in entry.value) {
      final pattern = RegExp(
        word.codeUnitAt(0) < 128
            ? '\\b${RegExp.escape(word)}\\b'
            : RegExp.escape(word),
        caseSensitive: false,
      );
      if (pattern.hasMatch(text)) score++;
    }
    if (score > best) {
      best = score;
      winner = entry.key;
    } else if (score > 0 && score == best) {
      winner = null;
    }
  }
  if (winner == null) return null;
  return groupCCrashCourseSubjects.firstWhere((s) => s.id == winner);
}
