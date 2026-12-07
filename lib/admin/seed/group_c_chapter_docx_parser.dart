import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:mpsc_combine_ai/admin/bulk_upload/spreadsheet_parser.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:xml/xml.dart';

class GroupCRevisionTestContent {
  const GroupCRevisionTestContent({
    required this.subjectTests,
    required this.fullLengthTests,
  });

  final List<GroupCRevisionTestBundle> subjectTests;
  final List<TestItem> fullLengthTests;
}

class GroupCRevisionTestBundle {
  const GroupCRevisionTestBundle({
    required this.subjectKey,
    required this.testNumber,
    required this.test,
  });

  final String subjectKey;
  final int testNumber;
  final TestItem test;
}

class GroupCPreparedMcq {
  const GroupCPreparedMcq({
    required this.subjectKey,
    required this.chapterTitle,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.difficulty = 'Medium',
    this.tags = const [],
  });

  final String subjectKey;
  final String chapterTitle;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String difficulty;
  final List<String> tags;

  McqItem toMcqItem() => McqItem(
    id: '',
    setTitle: '',
    subject: '',
    difficulty: difficulty,
    question: question,
    options: options,
    correctIndex: correctIndex,
    explanation: explanation,
    order: 0,
    tags: tags,
  );
}

class GroupCChapterDocxParser {
  const GroupCChapterDocxParser();

  GroupCChapterBundle parse({
    required List<int> bytes,
    required String subjectKey,
    required String chapterTitle,
    String fileName = '',
  }) {
    final subject = _findSubject(subjectKey);
    if (!subject.topics.contains(chapterTitle)) {
      throw ArgumentError(
        '"$chapterTitle" is not a chapter under $subjectKey.',
      );
    }

    final archive = ZipDecoder().decodeBytes(bytes);
    final document = archive.findFile('word/document.xml');
    if (document == null) {
      throw const FormatException('DOCX has no word/document.xml file.');
    }
    final xml = XmlDocument.parse(utf8.decode(document.content as List<int>));
    final body = _firstElement(xml, 'body');
    if (body == null) {
      throw const FormatException('DOCX document has no Word document body.');
    }

    final sections = <int, List<_DocxBlock>>{};
    var currentSection = 0;
    for (final element in body.children.whereType<XmlElement>()) {
      final block = _readBlock(element);
      if (block == null || block.text.trim().isEmpty) continue;
      final sectionNumber = _sectionNumber(block.text, currentSection);
      if (sectionNumber != null) {
        currentSection = sectionNumber;
        sections.putIfAbsent(currentSection, () => []);
        continue;
      }
      if (currentSection > 0) {
        sections.putIfAbsent(currentSection, () => []).add(block);
      }
    }
    for (var section = 1; section <= 6; section++) {
      if (!sections.containsKey(section)) {
        throw FormatException('Could not find Section $section in $fileName.');
      }
    }

    final noteMarkdown = _notesMarkdown(chapterTitle, sections);
    final pyqs = _parseQuestionSection(
      sections[5]!,
      isPyq: true,
    ).cast<PyqItem>();
    final mcqs = _parseQuestionSection(sections[6]!, isPyq: false);
    if (pyqs.isEmpty) {
      throw FormatException('Section 5 has no PYQs in $fileName.');
    }
    final missingYears = {
      for (var year = 2018; year <= 2025; year++) year,
    }.difference(pyqs.map((pyq) => pyq.year).whereType<int>().toSet());
    if (missingYears.isNotEmpty) {
      throw FormatException(
        'Section 5 is missing PYQs for years: ${missingYears.join(', ')}.',
      );
    }
    if (mcqs.length != 25) {
      throw FormatException(
        'Section 6 must contain 25 practice MCQs; found ${mcqs.length} in '
        '$fileName.',
      );
    }

    return GroupCChapterBundle(
      subjectKey: subjectKey,
      chapterTitle: chapterTitle,
      note: NoteItem(
        id: '',
        subjectId: subject.id,
        chapterId: '',
        title: '$chapterTitle — Revision Notes',
        importantPoints: const [],
        revisionSummary: const [],
        contentMarkdown: noteMarkdown,
        language: 'Marathi + English',
        tags: [subject.subject.titleEn, 'Group C', 'Prelims'],
      ),
      pyqs: pyqs,
      mcqs: mcqs.cast<McqItem>(),
    );
  }

  String _notesMarkdown(
    String chapterTitle,
    Map<int, List<_DocxBlock>> sections,
  ) {
    final output = StringBuffer('# $chapterTitle\n');
    for (var section = 1; section <= 4; section++) {
      for (final block in sections[section]!) {
        if (block.rows.isNotEmpty) {
          output
            ..writeln()
            ..writeln(_tableMarkdown(block.rows));
        } else {
          output.writeln('\n${block.text}');
        }
      }
    }
    return output.toString().trim();
  }

  String _tableMarkdown(List<List<String>> rows) {
    final width = rows.fold<int>(
      0,
      (max, row) => row.length > max ? row.length : max,
    );
    if (width == 0) return '';
    final normalized = [
      for (final row in rows)
        [
          for (var index = 0; index < width; index++)
            index < row.length ? row[index] : '',
        ],
    ];
    final header = normalized.first;
    return [
      '| ${header.join(' | ')} |',
      '| ${List.filled(width, '---').join(' | ')} |',
      for (final row in normalized.skip(1)) '| ${row.join(' | ')} |',
    ].join('\n');
  }

  List<Object> _parseQuestionSection(
    List<_DocxBlock> blocks, {
    required bool isPyq,
  }) {
    final output = <Object>[];
    final lines = <String>[
      for (final block in blocks)
        if (block.rows.isNotEmpty)
          for (final row in block.rows) row.join(' | ')
        else
          block.text,
    ];
    _QuestionDraft? draft;
    var inheritedYear = 0;

    void finish() {
      if (draft == null) return;
      final question = draft!.question.trim();
      if (question.isEmpty) {
        draft = null;
        return;
      }
      final answer = draft!.answer.trim();
      final explanation = draft!.explanation.trim();
      if (draft!.options.length < 2) {
        throw FormatException(
          'Question "$question" needs at least two options.',
        );
      }
      final correctIndex = _correctIndex(answer, draft!.options);
      if (correctIndex == null) {
        throw FormatException('Question "$question" has no valid answer key.');
      }
      if (explanation.isEmpty) {
        throw FormatException('Question "$question" has no explanation.');
      }
      if (isPyq) {
        final year = draft!.year ?? inheritedYear;
        if (year < 2018 || year > 2025) {
          throw FormatException(
            'PYQ "$question" must include a year between 2018 and 2025.',
          );
        }
        output.add(
          PyqItem(
            id: '',
            title: 'MPSC Combine Group C $year PYQ',
            subtitle: '',
            fileUrl: '',
            order: output.length,
            year: year,
            examName: 'MPSC Combine Group C',
            question: question,
            answer: draft!.options[correctIndex],
            explanation: explanation,
            options: draft!.options,
            correctIndex: correctIndex,
            difficulty: draft!.difficulty,
          ),
        );
      } else {
        output.add(
          McqItem(
            id: '',
            setTitle: '',
            subject: '',
            difficulty: draft!.difficulty,
            question: question,
            options: draft!.options,
            correctIndex: correctIndex,
            explanation: explanation,
            order: output.length,
          ),
        );
      }
      draft = null;
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final yearMatch = RegExp(r'\b(201[89]|202[0-5])\b').firstMatch(line);
      if (isPyq && yearMatch != null) {
        inheritedYear = int.parse(yearMatch.group(1)!);
      }
      final questionMatch = RegExp(
        r'^(?:q(?:uestion)?\s*)?(\d{1,3})\s*[.):\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (questionMatch != null) {
        finish();
        draft = _QuestionDraft(question: questionMatch.group(2)!);
        draft!.year = yearMatch == null
            ? inheritedYear == 0
                  ? null
                  : inheritedYear
            : int.parse(yearMatch.group(1)!);
        continue;
      }
      if (draft == null) {
        final yearOnly = RegExp(
          r'^(?:year|वर्ष)\s*[:\-]?\s*(20\d{2})$',
          caseSensitive: false,
        ).firstMatch(line);
        if (isPyq && yearOnly != null) {
          inheritedYear = int.parse(yearOnly.group(1)!);
        }
        continue;
      }
      final option = RegExp(
        r'^([A-D])\s*[\).:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (option != null) {
        draft!.options.add(option.group(2)!.trim());
        continue;
      }
      final answerMatch = RegExp(
        r'^(?:correct\s+)?(?:answer|उत्तर|योग्य\s*उत्तर)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (answerMatch != null) {
        draft!.answer = answerMatch.group(1)!.trim();
        continue;
      }
      final explanationMatch = RegExp(
        r'^(?:explanation|स्पष्टीकरण)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (explanationMatch != null) {
        draft!.explanation = explanationMatch.group(1)!.trim();
        continue;
      }
      if (draft!.options.isEmpty) {
        draft!.question = '${draft!.question}\n$line'.trim();
      } else if (draft!.answer.isEmpty) {
        draft!.answer = line;
      } else if (draft!.explanation.isEmpty) {
        draft!.explanation = line;
      } else {
        draft!.explanation = '${draft!.explanation}\n$line';
      }
    }
    finish();
    return output;
  }

  int? _correctIndex(String answer, List<String> options) {
    final value = answer
        .replaceAll(
          RegExp(r'^(?:answer|उत्तर)\s*[:\-]\s*', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'^[\(\[]|[\)\]]$'), '')
        .trim();
    final letter = RegExp(
      r'^([A-D])(?:\b|$)',
      caseSensitive: false,
    ).firstMatch(value);
    if (letter != null) {
      return letter.group(1)!.toUpperCase().codeUnitAt(0) - 65;
    }
    final number = int.tryParse(value);
    if (number != null) {
      if (number >= 1 && number <= options.length) return number - 1;
      if (number == 0) return 0;
    }
    final normalized = _normalize(value);
    final index = options.indexWhere(
      (option) => _normalize(option) == normalized,
    );
    return index < 0 ? null : index;
  }
}

List<GroupCPreparedMcq> parseGroupCSubjectMcqCsv(List<int> bytes) {
  final source = utf8.decode(bytes).replaceFirst('\uFEFF', '');
  final rows = const CsvToListConverter(
    eol: '\n',
    shouldParseNumbers: false,
  ).convert(source.replaceAll('\r\n', '\n'));
  if (rows.isEmpty) return const [];
  final headers = rows.first.map((value) => _header(value.toString())).toList();
  return _parseGroupCMcqRows([
    for (final row in rows.skip(1))
      if (row.any((value) => value.toString().trim().isNotEmpty))
        {
          for (var index = 0; index < headers.length; index++)
            headers[index]: index < row.length
                ? row[index].toString().trim()
                : '',
        },
  ]);
}

List<GroupCPreparedMcq> parseGroupCSubjectMcqFile(
  String fileName,
  List<int> bytes,
) {
  if (!fileName.toLowerCase().endsWith('.xlsx')) {
    return parseGroupCSubjectMcqCsv(bytes);
  }
  return _parseGroupCMcqRows(
    parseSpreadsheetBytes(fileName, Uint8List.fromList(bytes)),
  );
}

List<GroupCPreparedMcq> _parseGroupCMcqRows(List<Map<String, String>> rawRows) {
  final records = <GroupCPreparedMcq>[];
  for (var index = 0; index < rawRows.length; index++) {
    final rowIndex = index + 2;
    final values = {
      for (final entry in rawRows[index].entries)
        _header(entry.key): entry.value.trim(),
    };
    final subjectKey = _requiredValue(values, ['subjectkey', 'subject_key']);
    final chapterTitle = _requiredValue(values, [
      'chaptertitle',
      'chapter_title',
      'chapter',
    ]);
    final question = _bilingualValue(values, 'question');
    final options = [
      for (var optionIndex = 0; optionIndex < 4; optionIndex++)
        _bilingualOption(values, optionIndex),
    ];
    if (options.any((option) => option.isEmpty)) {
      throw FormatException('MCQ row $rowIndex needs options A–D.');
    }
    final answer = _requiredValue(values, [
      'answer',
      'correctanswer',
      'correct_answer',
    ]);
    final correctIndex = _resolveCsvAnswer(answer, options);
    if (correctIndex == null) {
      throw FormatException('MCQ row $rowIndex has an invalid answer.');
    }
    records.add(
      GroupCPreparedMcq(
        subjectKey: subjectKey,
        chapterTitle: chapterTitle,
        question: question,
        options: options,
        correctIndex: correctIndex,
        explanation: _bilingualValue(values, 'explanation'),
        difficulty: (values['difficulty'] ?? '').isEmpty
            ? 'Medium'
            : values['difficulty']!,
        tags: (values['tags'] ?? '').isEmpty
            ? const []
            : values['tags']!
                  .split(RegExp(r'[,;|]'))
                  .map((tag) => tag.trim())
                  .where((tag) => tag.isNotEmpty)
                  .toList(),
      ),
    );
  }
  return records;
}

GroupCRevisionTestContent parseGroupCRevisionTestJson(List<int> bytes) {
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Test JSON must be an object.');
  }
  final subjectRows = decoded['subjectTests'];
  final fullLengthRows = decoded['fullLengthTests'];
  if (subjectRows is! Iterable || fullLengthRows is! Iterable) {
    throw const FormatException(
      'Test JSON needs subjectTests and fullLengthTests arrays.',
    );
  }
  final subjectTests = <GroupCRevisionTestBundle>[];
  for (final value in subjectRows) {
    if (value is! Map) {
      throw const FormatException('Every subject test must be an object.');
    }
    final row = Map<String, dynamic>.from(value);
    final rawTest = row['test'];
    if (rawTest is! Map) {
      throw const FormatException('Subject test is missing its test object.');
    }
    subjectTests.add(
      GroupCRevisionTestBundle(
        subjectKey: row['subjectKey'] as String? ?? '',
        testNumber: (row['testNumber'] as num?)?.toInt() ?? 0,
        test: TestItem.fromMap(Map<String, dynamic>.from(rawTest), ''),
      ),
    );
  }
  final fullLengthTests = <TestItem>[];
  for (final value in fullLengthRows) {
    if (value is! Map) {
      throw const FormatException('Every full-length test must be an object.');
    }
    fullLengthTests.add(TestItem.fromMap(Map<String, dynamic>.from(value), ''));
  }
  return GroupCRevisionTestContent(
    subjectTests: subjectTests,
    fullLengthTests: fullLengthTests,
  );
}

String _bilingualValue(Map<String, String> values, String field) {
  final marathi =
      values['${field}mr'] ??
      values['${field}marathi'] ??
      values['${field}_mr'] ??
      values['${field}_marathi'] ??
      '';
  final english =
      values['${field}en'] ??
      values['${field}english'] ??
      values['${field}_en'] ??
      values['${field}_english'] ??
      '';
  if (marathi.isNotEmpty && english.isNotEmpty) return '$marathi\n$english';
  return marathi.isNotEmpty
      ? marathi
      : english.isNotEmpty
      ? english
      : values[field] ?? '';
}

String _bilingualOption(Map<String, String> values, int index) {
  final letter = String.fromCharCode(65 + index);
  final lowerLetter = letter.toLowerCase();
  final keys = ['option$lowerLetter', 'option_$lowerLetter', lowerLetter];
  final marathi =
      values['option${lowerLetter}mr'] ??
      values['option${lowerLetter}marathi'] ??
      values['option_${lowerLetter}_mr'] ??
      values['option_${lowerLetter}_marathi'] ??
      values['marathioption$lowerLetter'] ??
      '';
  final english =
      values['option${lowerLetter}en'] ??
      values['option${lowerLetter}english'] ??
      values['option_${lowerLetter}_en'] ??
      values['option_${lowerLetter}_english'] ??
      values['englishoption$lowerLetter'] ??
      '';
  if (marathi.isNotEmpty && english.isNotEmpty) return '$marathi\n$english';
  if (marathi.isNotEmpty) return marathi;
  if (english.isNotEmpty) return english;
  for (final key in keys) {
    if (values[key]?.isNotEmpty == true) return values[key]!;
  }
  return '';
}

String _requiredValue(Map<String, String> values, List<String> keys) {
  for (final key in keys) {
    final value = values[key]?.trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  throw FormatException('Missing required CSV column: ${keys.join(' / ')}.');
}

int? _resolveCsvAnswer(String answer, List<String> options) {
  final normalized = answer.trim().replaceAll(RegExp(r'^[\(\[]|[\)\]]$'), '');
  if (normalized.length == 1) {
    final code = normalized.toUpperCase().codeUnitAt(0) - 65;
    if (code >= 0 && code < options.length) return code;
  }
  final numeric = int.tryParse(normalized);
  if (numeric != null && numeric >= 1 && numeric <= options.length) {
    return numeric - 1;
  }
  final index = options.indexWhere(
    (option) => _normalize(option) == _normalize(normalized),
  );
  return index < 0 ? null : index;
}

String _header(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '');

String _normalize(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

GroupCPrelimsSubjectData _findSubject(String key) {
  for (final subject in mpscGroupCPrelimsSubjects) {
    if (subject.subjectKey == key.trim()) return subject;
  }
  throw ArgumentError.value(key, 'subjectKey', 'Unknown Group C subject.');
}

int? _sectionNumber(String text, int currentSection) {
  final normalized = text.trim();
  final explicit = RegExp(
    r'^(?:section|part|भाग)\s*([1-6])(?:\b|[\s:.)\-–]|$)',
    caseSensitive: false,
  ).firstMatch(normalized);
  if (explicit != null) return int.tryParse(explicit.group(1)!);
  final numberedHeading = RegExp(
    r'^([1-6])\s*[.):\-–]\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(normalized);
  if (numberedHeading == null) return null;
  if (int.parse(numberedHeading.group(1)!) != currentSection + 1) {
    return null;
  }
  final heading = numberedHeading.group(2)!.toLowerCase();
  if (RegExp(
    r'notes?|revision|pyq|mcq|answer|अभ्यास|नोंदी|प्रश्न|उत्तरे',
  ).hasMatch(heading)) {
    return int.tryParse(numberedHeading.group(1)!);
  }
  return null;
}

XmlElement? _firstElement(XmlNode root, String localName) {
  for (final node in _descendants(root)) {
    if (node is XmlElement && node.name.local == localName) return node;
  }
  return null;
}

Iterable<XmlNode> _descendants(XmlNode root) sync* {
  for (final child in root.children) {
    yield child;
    yield* _descendants(child);
  }
}

_DocxBlock? _readBlock(XmlElement element) {
  if (element.name.local == 'p') {
    final text = _elementText(element).trim();
    return text.isEmpty ? null : _DocxBlock(text: text);
  }
  if (element.name.local != 'tbl') return null;
  final rows = <List<String>>[];
  for (final row in _descendants(element).whereType<XmlElement>()) {
    if (row.name.local != 'tr') continue;
    final cells = <String>[];
    for (final cell in row.children.whereType<XmlElement>()) {
      if (cell.name.local == 'tc') cells.add(_elementText(cell).trim());
    }
    if (cells.any((cell) => cell.isNotEmpty)) rows.add(cells);
  }
  if (rows.isEmpty) return null;
  return _DocxBlock(
    text: rows.map((row) => row.join(' | ')).join('\n'),
    rows: rows,
  );
}

String _elementText(XmlElement element) {
  final output = StringBuffer();
  for (final node in _descendants(element)) {
    if (node is! XmlElement) continue;
    if (node.name.local == 't') output.write(node.innerText);
    if (node.name.local == 'tab') output.write('\t');
    if (node.name.local == 'br') output.write('\n');
  }
  return output.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

class _DocxBlock {
  const _DocxBlock({required this.text, this.rows = const []});

  final String text;
  final List<List<String>> rows;
}

class _QuestionDraft {
  _QuestionDraft({required this.question});

  String question;
  int? year;
  String answer = '';
  String explanation = '';
  String difficulty = 'Medium';
  final List<String> options = [];
}
