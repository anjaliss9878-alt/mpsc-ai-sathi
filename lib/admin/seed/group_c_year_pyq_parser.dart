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
  });

  final int number;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String videoUrl;
}

class YearPyqPaper {
  const YearPyqPaper({
    required this.questions,
    required this.detectedYear,
    this.warnings = const [],
  });

  final List<YearPyqQuestion> questions;
  final int? detectedYear;
  final List<String> warnings;
}

final _year = RegExp(r'(?<![0-9])(?:19|20)[0-9]{2}(?![0-9])');
final _question = RegExp(
  r'^(?:(?:प्र(?:श्न)?|Q(?:uestion)?)\s*\.?\s*)?([0-9०-९]{1,3})\s*[.):]\s*(.+)$',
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

/// Parses numbered question blocks; malformed or ambiguous papers fail closed.
YearPyqPaper parseYearPyqDocx(Uint8List bytes, {required String fileName}) =>
    parseYearPyqBlocks(readDocxBlocks(bytes), fileName: fileName);

YearPyqPaper parseYearPyqBlocks(
  List<DocxBlock> blocks, {
  required String fileName,
}) {
  final lines = <String>[];
  var hasMath = false;
  for (final block in blocks) {
    if (block is DocxParagraph) {
      hasMath = hasMath || block.hasMath;
      if (block.hasDrawing) {
        throw const GroupCWordFormatException(
          'This paper contains images, which this importer cannot preserve.',
        );
      }
      lines.addAll(block.text.split('\n'));
    } else if (block is DocxTable) {
      hasMath = hasMath || block.hasMath;
      if (block.hasDrawing) {
        throw const GroupCWordFormatException(
          'This paper contains images, which this importer cannot preserve.',
        );
      }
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
    if (start != null) {
      final number = int.parse(normalizeDigits(start.group(1)!));
      if (number == 0) issues.add('Question numbers must be positive.');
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
