import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/group_c_content_upload_tab.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_pyq_explanation_parser.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_year_pyq_parser.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

Uint8List docx(List<String> lines) {
  final body = lines.map((s) => '<w:p><w:r><w:t>$s</w:t></w:r></w:p>').join();
  final xml = utf8.encode(
    '<w:document xmlns:w="urn:test"><w:body>$body</w:body></w:document>',
  );
  return Uint8List.fromList(
    ZipEncoder().encode(
      Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml)),
    ),
  );
}

String _para(String text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>';

String _cell(List<String> paragraphs) => '<w:tc>${paragraphs.map(_para).join()}</w:tc>';

String _table(List<List<List<String>>> rows) =>
    '<w:tbl>${rows.map((r) => '<w:tr>${r.map(_cell).join()}</w:tr>').join()}</w:tbl>';

Uint8List _docxBody(String body) {
  final xml = utf8.encode(
    '<w:document xmlns:w="urn:test"><w:body>$body</w:body></w:document>',
  );
  return Uint8List.fromList(
    ZipEncoder().encode(
      Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml)),
    ),
  );
}

const _devanagariDigits = '०१२३४५६७८९';

String _digits(int n, {required bool devanagari}) => devanagari
    ? '$n'.split('').map((d) => _devanagariDigits[int.parse(d)]).join()
    : '$n';

bool _isCancelledQuestion(int n) => n % 17 == 0;

class _ExplanationPicker extends FilePicker {
  _ExplanationPicker(this.files);

  final List<PlatformFile> files;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult(files);
}

/// Mirrors the real "Explanation Part N" files: one 3-row table per question,
/// section-divider tables between questions, Marathi labels, bulleted analysis.
Uint8List explanationTablesDocx(int from, int to) {
  final body = StringBuffer(
    _table([
      [
        [
          'एमपीएससी संयुक्त गट क पूर्व परीक्षा — वर्ष २०१८ प्रश्नपत्रिका',
          '(भाग: प्रश्न ${_digits(from, devanagari: true)} ते ${_digits(to, devanagari: true)})',
        ],
      ],
    ]),
  );
  for (var n = from; n <= to; n++) {
    if ((n - 1) % 15 == 0) {
      body.write(
        _table([
          [
            ['विभाग ${_digits((n - 1) ~/ 15 + 1, devanagari: true)}: इतिहास — प्रश्न १ ते १५'],
          ],
        ]),
      );
    }
    final correct = (n - 1) % 4;
    final marathiNumber = n.isEven;
    body.write(
      _table([
        [
          [
            'प्र. ${_digits(n, devanagari: marathiNumber)}. [विषय] प्रश्न मजकूर $n',
            '(१) पहिला    (२) दुसरा(३) तिसरा    (४) चौथा',
          ],
        ],
        [
          [
            _isCancelledQuestion(n)
                ? 'अंतिम अचूक उत्तर: रद्द प्रश्न (Cancelled # — MPSC अंतिम उत्तरतालिका)'
                : 'अंतिम अचूक उत्तर: पर्याय (${_digits(correct + 1, devanagari: true)}) पर्याय मजकूर',
            'अचूक उत्तराचे स्पष्टीकरण: कारण $n',
            '26 जुलै 1876 रोजी घटना घडली.',
          ],
        ],
        [
          [
            'इतर पर्यायांचे सखोल विश्लेषण (३६०° तयारी):',
            '• पर्याय (२) दुसरा: चुकीचा $n',
            '• पर्याय (३) तिसरा: चुकीचा $n',
          ],
        ],
      ]),
    );
    body.write('<w:p/>');
  }
  return _docxBody(body.toString());
}

void main() {
  test('parses English answer labels, explanations and cancellations', () {
    final paper = parsePyqExplanationDocx(
      docx([
        'Q.1. Stem (1) A (2) B (3) C (4) D',
        'Final Correct Answer: Option (1) First',
        'Detailed Explanation: First reason.',
        'Cancel 100 on both sides.',
        'Q.2. Stem (1) A (2) B (3) C (4) D',
        'Official Final Answer: Option (A) First',
        'Explanation of the Correct Answer: Second reason.',
        'Q.3. Stem (1) A (2) B (3) C (4) D',
        'Answer: B',
        'Explanation: Third reason.',
        'Q.4. Stem (1) A (2) B (3) C (4) D',
        'Official Final Answer: Cancelled (# — MPSC Final Answer Key)',
        'Detailed Explanation: Fourth reason.',
        'Q.5. Stem (1) A (2) B (3) C (4) D',
        'Question Cancelled',
        'Explanation: Fifth reason.',
        'Q.6. Stem (1) A (2) B (3) C (4) D',
        'Answer: #',
        'Explanation: Sixth reason.',
        'Q.7. Stem (1) A (2) B (3) C (4) D',
        'Answer: cancel',
        'Explanation: Seventh reason.',
      ]),
      fileName: '2023_English.docx',
    );
    expect(paper.warnings, isEmpty);
    expect(paper.items.map((item) => item.correctIndex), [0, 0, 1, null, null, null, null]);
    expect(paper.items.map((item) => item.isCancelled), [false, false, false, true, true, true, true]);
    expect(paper.items.map((item) => item.explanation), [
      'First reason.\nCancel 100 on both sides.', 'Second reason.', 'Third reason.',
      'Fourth reason.', 'Fifth reason.', 'Sixth reason.', 'Seventh reason.',
    ]);
  });

  testWidgets('English filename defaults upload to English despite Marathi text',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    await firestore.collection('pyqs').doc('one').set({
      'year': 2023,
      'questionNumber': 1,
      'explanation': 'मूळ स्पष्टीकरण',
      'correctIndex': 0,
    });
    final bytes = docx([
      'Q.1. Stem (1) A (2) B (3) C (4) D',
      'Official Final Answer: Option (2) Second',
      'Detailed Explanation: The Marathi term राज्य is quoted here.',
    ]);
    const name = 'MPSC_2023_Explanation_Part1_English.docx';
    FilePicker.platform = _ExplanationPicker([
      PlatformFile(name: name, size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: GroupCContentUploadTab(
        repository: repository,
        importer: GroupCWordImporter(firestore: firestore, repo: repository),
        initialType: GroupCUploadType.pyqExplanation,
      )),
    ));
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    final language = find.byKey(const ValueKey('explanation-language-$name'));
    expect(tester.widget<DropdownButtonFormField<bool>>(language).initialValue, isTrue);
    expect(find.text('English'), findsOneWidget);
    expect(find.textContaining('No answer found'), findsNothing);
    final confirm = find.widgetWithText(FilledButton, 'Upload to Firestore');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    final saved = (await firestore.collection('pyqs').doc('one').get()).data()!;
    expect(saved['explanation'], 'मूळ स्पष्टीकरण');
    expect(saved['explanationEn'], 'The Marathi term राज्य is quoted here.');
    expect(saved['correctIndex'], 1);
    expect(isEnglishExplanationFileName('explanation_ENGLISH.docx'), isTrue);
    expect(isEnglishExplanationFileName('explanation_Devanagari.docx'), isFalse);
  });

  test('parses real-format Devanagari explanation tables Q1–Q50 and Q51–Q100', () {
    for (final (from, to, name) in [
      (1, 50, 'MPSC_Combine_GroupC_2018_PYQ_360_Explanation_Part1_Q1_to_Q50_Devanagari.docx'),
      (51, 100, 'MPSC_Combine_GroupC_2018_PYQ_360_Explanation_Part2_Q51_to_Q100_Devanagari.docx'),
    ]) {
      final paper = parsePyqExplanationDocx(
        explanationTablesDocx(from, to),
        fileName: name,
      );
      expect(paper.detectedYear, 2018);
      expect(paper.warnings, isEmpty);
      expect(paper.items.map((e) => e.questionNumber), [for (var n = from; n <= to; n++) n]);
      for (final item in paper.items) {
        final n = item.questionNumber;
        expect(item.isCancelled, _isCancelledQuestion(n), reason: 'Q$n');
        expect(item.correctIndex, _isCancelledQuestion(n) ? isNull : (n - 1) % 4, reason: 'Q$n');
        expect(item.explanation, startsWith('कारण $n\n26 जुलै 1876 रोजी घटना घडली.'));
        expect(item.explanation, contains('इतर पर्यायांचे सखोल विश्लेषण (३६०° तयारी):\n• पर्याय (२) दुसरा: चुकीचा $n'));
        expect(item.explanation, isNot(contains('प्रश्न मजकूर')));
        expect(item.explanation, isNot(contains('अंतिम अचूक उत्तर')));
        expect(item.explanation, isNot(contains('विभाग')));
      }
    }
  });

  test('year comes from the document title when the file name has none', () {
    final paper = parsePyqExplanationDocx(
      explanationTablesDocx(1, 3),
      fileName: 'explanation.docx',
    );
    expect(paper.detectedYear, 2018);
  });

  test('parses Marathi/Devanagari paragraph variants of number, answer and label', () {
    final paper = parsePyqExplanationDocx(
      docx([
        'प्रश्न क्र. १ अचूक उत्तर: (ब)',
        'सविस्तर स्पष्टीकरण:',
        '• पहिला मुद्दा',
        '26 जुलै 1876 रोजी घटना.',
        '• दुसरा मुद्दा',
        'प्रश्न २ Correct Option: C',
        'Explanation: Two',
        'Q.३ उत्तर: ४ विश्लेषण: तीन',
        '४) Ans: D',
        'स्पष्टीकरण: चार',
        'प्र. ५. उत्तर: अ',
        'विश्लेषण: पाच',
      ]),
      fileName: '2018.docx',
    );
    expect(paper.items.map((e) => e.questionNumber), [1, 2, 3, 4, 5]);
    expect(paper.items.map((e) => e.correctIndex), [1, 2, 3, 3, 0]);
    expect(paper.items.first.explanation, '• पहिला मुद्दा\n26 जुलै 1876 रोजी घटना.\n• दुसरा मुद्दा');
    expect(paper.items.map((e) => e.explanation).skip(1), ['Two', 'तीन', 'चार', 'पाच']);
  });

  test('Part 1 and Part 2 explanation files merge onto existing PYQs by year and number', () async {
    final firestore = FakeFirebaseFirestore();
    for (var n = 1; n <= 100; n++) {
      await firestore.collection('pyqs').doc('grpc_year_pyq_2018_$n').set({
        'year': 2018,
        'order': 2018000 + n,
        'question': 'Stem $n',
        'options': ['a$n', 'b$n', 'c$n', 'd$n'],
        'correctIndex': 3,
        'explanation': 'old $n',
      });
    }
    await firestore.collection('pyqs').doc('other-year').set({
      'year': 2019, 'order': 2019001, 'question': 'Other', 'explanation': 'unchanged',
    });
    final importer = GroupCWordImporter(firestore: firestore);
    // Upload order must not matter.
    for (final (from, to) in [(51, 100), (1, 50)]) {
      final paper = parsePyqExplanationDocx(
        explanationTablesDocx(from, to),
        fileName: 'Explanation_Part_${from}_to_$to.docx',
      );
      final result = await importer.importPyqExplanations(
        paper,
        year: 2018,
        english: false,
      );
      expect(result.updatedDocuments, 50);
      expect(result.unmatchedNumbers, isEmpty);
    }
    for (var n = 1; n <= 100; n++) {
      final data = (await firestore.collection('pyqs').doc('grpc_year_pyq_2018_$n').get()).data()!;
      expect(data['question'], 'Stem $n');
      expect(data['options'], ['a$n', 'b$n', 'c$n', 'd$n']);
      expect(data['explanation'], startsWith('कारण $n\n'));
      if (_isCancelledQuestion(n)) {
        expect(data['isCancelled'], isTrue);
        expect(data['correctIndex'], 3);
      } else {
        expect(data['correctIndex'], (n - 1) % 4);
        expect(data.containsKey('isCancelled'), isFalse);
      }
    }
    final other = (await firestore.collection('pyqs').doc('other-year').get()).data()!;
    expect(other['explanation'], 'unchanged');
  });

  final localExplanationDir = '${Platform.environment['USERPROFILE'] ?? ''}\\Downloads';
  final localParts = [
    File('$localExplanationDir\\MPSC_Combine_GroupC_2018_PYQ_360_Explanation_Part1_Q1_to_Q50_Devanagari.docx'),
    File('$localExplanationDir\\MPSC_Combine_GroupC_2018_PYQ_360_Explanation_Part2_Q51_to_Q100_Devanagari.docx'),
  ];
  test(
    'parses the real local 2018 Devanagari explanation files when present',
    () {
      final numbers = <int>[];
      for (final file in localParts) {
        final paper = parsePyqExplanationDocx(
          file.readAsBytesSync(),
          fileName: file.uri.pathSegments.last,
        );
        expect(paper.detectedYear, 2018);
        expect(paper.warnings, isEmpty);
        for (final item in paper.items) {
          expect(item.explanation.trim(), isNotEmpty, reason: 'Q${item.questionNumber}');
          expect(
            item.explanation,
            isNot(matches(RegExp(r'^\s*प्र\.\s*[0-9०-९]+\.', multiLine: true))),
            reason: 'stem leaked into Q${item.questionNumber}',
          );
          expect(item.explanation, isNot(contains('अंतिम अचूक उत्तर')));
          expect(item.explanation, contains('इतर पर्यायांचे सखोल विश्लेषण'));
          expect(item.correctIndex != null || item.isCancelled, isTrue);
        }
        numbers.addAll(paper.items.map((e) => e.questionNumber));
      }
      expect(numbers, [for (var n = 1; n <= 100; n++) n]);
    },
    skip: localParts.every((f) => f.existsSync()) ? false : 'local files not present',
  );

  final downloads = Directory('${Platform.environment['USERPROFILE'] ?? ''}\\Downloads');
  final localEnglishParts = downloads.existsSync()
      ? downloads.listSync().whereType<File>().where((file) => RegExp(
          r'Explanation.*English\.docx$', caseSensitive: false,
        ).hasMatch(file.uri.pathSegments.last)).toList()
      : <File>[];
  test(
    'parses every available local English explanation file',
    () {
      for (final file in localEnglishParts) {
        final bytes = file.readAsBytesSync();
        final name = file.uri.pathSegments.last;
        final answerLines = <String>[];
        for (final block in readDocxBlocks(bytes)) {
          final text = switch (block) {
            DocxParagraph() => block.text,
            DocxTable() => block.rows.expand((row) => row).join('\n'),
          };
          answerLines.addAll(text.split('\n').where(
            (line) => line.trim().startsWith('Official Final Answer:'),
          ).map((line) => line.trim()));
        }
        final paper = parsePyqExplanationDocx(bytes, fileName: name);
        expect(answerLines, hasLength(50), reason: name);
        expect(paper.items, hasLength(50), reason: name);
        expect(paper.warnings, isEmpty, reason: name);
        for (var index = 0; index < 50; index++) {
          final match = RegExp(
            r'^Official Final Answer:\s*(?:Option\s*\(([1-4])\)|Cancelled\b)',
            caseSensitive: false,
          ).firstMatch(answerLines[index]);
          expect(match, isNotNull, reason: '$name: ${answerLines[index]}');
          final expectedLabel = match!.group(1);
          final item = paper.items[index];
          expect(item.questionNumber, (name.contains('Part2') ? 51 : 1) + index, reason: name);
          expect(item.isCancelled, expectedLabel == null, reason: '$name Q${item.questionNumber}');
          expect(item.correctIndex, expectedLabel == null ? null : int.parse(expectedLabel) - 1,
              reason: '$name Q${item.questionNumber}');
          expect(item.explanation, isNot(contains('Official Final Answer:')), reason: name);
          expect(item.explanation, isNotEmpty, reason: name);
        }
      }
    },
    skip: localEnglishParts.isEmpty ? 'local English files not present' : false,
  );

  test('parses separate numbered explanations and Word tables', () {
    final paper = parsePyqExplanationDocx(
      docx([
        'Q.१ Ans: B Explanation: पहिले कारण.',
        'अधिक माहिती.',
        '२) Spashtikaran: दुसरे कारण.',
        'Ans: ४',
      ]),
      fileName: 'answers-2023.docx',
    );
    expect(paper.detectedYear, 2023);
    expect(paper.items.map((e) => e.questionNumber), [1, 2]);
    expect(paper.items.first.correctIndex, 1);
    expect(paper.items.first.explanation, 'पहिले कारण.\nअधिक माहिती.');
    expect(paper.items.last.correctIndex, 3);
    final table = parsePyqExplanationBlocks([
      const DocxTable([
        ['Q No', 'Answer', 'Explanation'],
        ['१', 'B', 'पहिले कारण'],
        ['२', '४', 'दुसरे कारण'],
      ]),
    ], fileName: '2023.docx');
    expect(table.items.map((e) => e.correctIndex), [1, 3]);
    expect(table.items.last.explanation, 'दुसरे कारण');
  });

  test('merges explanations by year and number without replacing stems', () async {
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('pyqs').doc('one').set({
      'year': 2023, 'questionNumber': '१', 'question': 'Original',
      'options': ['a', 'b', 'c', 'd'], 'correctIndex': 0,
    });
    await firestore.collection('pyqs').doc('duplicate').set({
      'year': 2023, 'order': 2023001, 'question': 'Another',
    });
    await firestore.collection('pyqs').doc('other-year').set({
      'year': 2022, 'questionNumber': 1, 'explanation': 'unchanged',
    });
    final paper = parsePyqExplanationDocx(
      docx(['१) Ans: C Explanation: Translated reason', '२) Explanation: Missing']),
      fileName: '2023.docx',
    );
    final result = await GroupCWordImporter(firestore: firestore)
        .importPyqExplanations(paper, year: 2023, english: true);
    expect(result.updatedDocuments, 2);
    expect(result.unmatchedNumbers, [2]);
    final data = (await firestore.collection('pyqs').doc('one').get()).data()!;
    expect(data['question'], 'Original');
    expect(data['options'], ['a', 'b', 'c', 'd']);
    expect(data['correctIndex'], 2);
    expect(data['explanationEn'], 'Translated reason');
    expect((await firestore.collection('pyqs').doc('other-year').get()).data()!['explanation'], 'unchanged');
  });

  final bytes = docx([
    'Group C 2024',
    'प्र. १. भारतीय राज्यघटना कोणी तयार केली?',
    'Who drafted the Indian constitution?',
    '(A) पहिला पर्याय',
    'First option',
    '(B) दुसरा पर्याय',
    'Second option',
    '(C) तिसरा पर्याय',
    'Third option',
    '(D) चौथा पर्याय',
    'Fourth option',
    'उत्तर: (B)',
    'स्पष्टीकरण: मराठी कारण.',
    'Explanation: English explanation.',
    'Video URL: https://youtu.be/abc123XYZ00',
    '2. कोणती नदी महाराष्ट्रात आहे?',
    'Which river is in Maharashtra?',
    'A) गोदावरी / Godavari',
    'B) गंगा / Ganga',
    'C) यमुना / Yamuna',
    'D) कावेरी / Kaveri',
    'Answer Key',
    '1 B 2 A',
  ]);

  test('parses bilingual DOCX and end-of-paper answer key without loss', () {
    final paper = parseYearPyqDocx(bytes, fileName: 'paper-2024.docx');
    expect(paper.detectedYear, 2024);
    expect(paper.questions, hasLength(2));
    final q = paper.questions.first;
    expect(
      q.question,
      'भारतीय राज्यघटना कोणी तयार केली?\nWho drafted the Indian constitution?',
    );
    expect(q.options[1], 'दुसरा पर्याय\nSecond option');
    expect(q.correctIndex, 1);
    expect(q.explanation, 'मराठी कारण.\nEnglish explanation.');
    expect(q.videoUrl, 'https://youtu.be/abc123XYZ00');
    expect(paper.questions.last.correctIndex, 0);
    expect(classifyYearPyq(q)?.id, 'polity');
    expect(classifyYearPyq(paper.questions.last)?.id, 'geography');
  });

  test(
    'merges consecutive numbered translations and corresponding options',
    () {
      final paper = parseYearPyqDocx(
        docx([
          '1. राज्यघटनेचा प्रश्न',
          '(A) एक',
          '(B) दोन',
          '(C) तीन',
          '(D) चार',
          '1. Constitution question',
          '(A) one',
          '(B) two',
          '(C) three',
          '(D) four',
          'Answer: C',
        ]),
        fileName: '2021.docx',
      );
      expect(paper.questions, hasLength(1));
      expect(
        paper.questions.single.question,
        'राज्यघटनेचा प्रश्न\nConstitution question',
      );
      expect(paper.questions.single.options, [
        'एक\none',
        'दोन\ntwo',
        'तीन\nthree',
        'चार\nfour',
      ]);
      expect(paper.questions.single.correctIndex, 2);
    },
  );

  test(
    'preserves repeated translated option labels and inline explanation',
    () {
      final paper = parseYearPyqDocx(
        docx([
          '1. विज्ञानाचा प्रश्न / Science question',
          '(A) एक',
          '(A) one',
          '(B) दोन',
          '(B) two',
          '(C) तीन',
          '(C) three',
          '(D) चार',
          '(D) four',
          'Answer: B Explanation: English reason.',
          'स्पष्टीकरण: मराठी कारण.',
        ]),
        fileName: '2022.docx',
      );
      final q = paper.questions.single;
      expect(q.options, ['एक\none', 'दोन\ntwo', 'तीन\nthree', 'चार\nfour']);
      expect(q.explanation, 'English reason.\nमराठी कारण.');
      expect(classifyYearPyq(q)?.id, 'science');
    },
  );

  test('parses options on the same line as the question', () {
    final paper = parseYearPyqDocx(
      docx(['1. संविधान कोणते? (A) एक (B) दोन (C) तीन (D) चार', 'उत्तर: (१)']),
      fileName: '2023.docx',
    );
    expect(paper.questions.single.question, 'संविधान कोणते?');
    expect(paper.questions.single.options, ['एक', 'दोन', 'तीन', 'चार']);
  });

  test('requires review for ambiguous subjects and conflicting years', () {
    final q = YearPyqQuestion(
      number: 1,
      question: 'राज्यघटना constitution नदी river',
      options: const ['a', 'b', 'c', 'd'],
      correctIndex: 0,
      explanation: '',
    );
    expect(classifyYearPyq(q), isNull);
    expect(
      classifyYearPyq(
        const YearPyqQuestion(
          number: 2,
          question: 'Unclassified question',
          options: ['a', 'b', 'c', 'd'],
          correctIndex: 0,
          explanation: '',
        ),
      ),
      isNull,
    );
    final paper = parseYearPyqDocx(bytes, fileName: '2023.docx');
    expect(paper.detectedYear, isNull);
  });

  test('classifies representative syllabus topics in all seven subjects', () {
    final samples = {
      'history': 'Who was the Peshwa? पेशवा',
      'geography': 'Which river? नदी',
      'polity': 'Which fundamental rights? मूलभूत हक्क',
      'economy': 'What is inflation? महागाई',
      'science': 'Explain photosynthesis. प्रकाशसंश्लेषण',
      'aptitude': 'Find the average. सरासरी',
      'current_affairs': 'What happened recently? अलीकडे',
    };
    for (final entry in samples.entries) {
      final question = YearPyqQuestion(
        number: 1,
        question: entry.value,
        options: const ['one', 'two', 'three', 'four'],
        correctIndex: 0,
        explanation: '',
      );
      expect(classifyYearPyq(question)?.id, entry.key);
    }
  });

  test('reads a two-column answer key table and rejects drawings', () {
    DocxParagraph p(String text) => DocxParagraph(text: text, markdown: text);
    final blocks = <DocxBlock>[
      p('1. Question'),
      p('(A) one'),
      p('(B) two'),
      p('(C) three'),
      p('(D) four'),
      p('Answer Key'),
      const DocxTable([
        ['1', 'B'],
      ]),
    ];
    expect(
      parseYearPyqBlocks(
        blocks,
        fileName: '2021.docx',
      ).questions.single.correctIndex,
      1,
    );
    expect(
      () => parseYearPyqBlocks([
        ...blocks,
        const DocxParagraph(text: 'image', markdown: '', hasDrawing: true),
      ], fileName: '2021.docx'),
      throwsA(isA<GroupCWordFormatException>()),
    );
  });

  test(
    'rejects incomplete or conflicting answers rather than dropping questions',
    () {
      final incomplete = docx([
        '1. Question',
        '(A) one',
        '(B) two',
        'Answer: A',
      ]);
      expect(
        () => parseYearPyqDocx(incomplete, fileName: '2024.docx'),
        throwsA(isA<GroupCWordFormatException>()),
      );
      final conflict = docx([
        '1. Question',
        '(A) one',
        '(B) two',
        '(C) three',
        '(D) four',
        'Answer: A',
        'Answer Key',
        '1 B',
      ]);
      expect(
        () => parseYearPyqDocx(conflict, fileName: '2024.docx'),
        throwsA(isA<GroupCWordFormatException>()),
      );
      final duplicates = docx([
        '1. First question',
        '(A) one',
        '(B) two',
        '(C) three',
        '(D) four',
        '1. Different question',
        '(A) one',
        '(B) two',
        '(C) three',
        '(D) four',
        'Answer: A',
      ]);
      expect(
        () => parseYearPyqDocx(duplicates, fileName: '2024.docx'),
        throwsA(isA<GroupCWordFormatException>()),
      );
    },
  );

  test(
    'reimport and subject override update the same year-question documents',
    () async {
      final db = FakeFirebaseFirestore();
      final importer = GroupCWordImporter(
        firestore: db,
        repo: CrashCourseRepository(firestore: db),
      );
      final paper = parseYearPyqDocx(bytes, fileName: '2024.docx');
      final polity = groupCCrashCourseSubjects.firstWhere(
        (s) => s.id == 'polity',
      );
      final history = groupCCrashCourseSubjects.firstWhere(
        (s) => s.id == 'history',
      );
      final geography = groupCCrashCourseSubjects.firstWhere(
        (s) => s.id == 'geography',
      );
      await importer.importYearPyq(
        paper,
        year: 2024,
        subjects: {1: polity, 2: geography},
        isFreePreview: false,
      );
      await db.doc('pyqs/grpc_year_pyq_2024_1').update({
        'published': false,
        'status': 'draft',
      });
      await importer.importYearPyq(
        paper,
        year: 2024,
        subjects: {1: history, 2: geography},
        isFreePreview: false,
      );
      final docs = await db.collection('pyqs').get();
      expect(docs.docs, hasLength(2));
      final data = (await db.doc('pyqs/grpc_year_pyq_2024_1').get()).data()!;
      expect(data['examYear'], 2024);
      expect(data['year'], 2024);
      expect(data['isPyq'], isTrue);
      expect(data['subjectId'], history.pyqSubjectIds.first);
      expect(data['questionEn'], contains('Who drafted'));
      expect(data['options'][1], 'दुसरा पर्याय');
      expect(data['optionsEn'][1], 'Second option');
      expect(data['correctIndex'], 1);
      expect(data['published'], isFalse);
      expect(data['status'], 'draft');
      final otherPaper = YearPyqPaper(
        detectedYear: 2024,
        questions: [
          YearPyqQuestion(
            number: 1,
            question: 'A different paper',
            options: const ['one', 'two', 'three', 'four'],
            correctIndex: 0,
            explanation: '',
          ),
        ],
      );
      await expectLater(
        importer.importYearPyq(
          otherPaper,
          year: 2024,
          subjects: {1: polity},
          isFreePreview: false,
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        (await db.doc('pyqs/grpc_year_pyq_2024_1').get()).data()!['question'],
        data['question'],
      );
    },
  );

  group('WordTable papers', () {
    const devanagari = '०१२३४५६७८९';
    String dev(int n) => [
      for (final digit in '$n'.split('')) devanagari[int.parse(digit)],
    ].join();
    String esc(String s) =>
        s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

    // A paragraph (String) or a table (List<List<String>>); newlines in a
    // cell become separate paragraphs like Word does.
    Uint8List wordDocx(List<Object> blocks) {
      final body = StringBuffer();
      for (final block in blocks) {
        if (block is String) {
          body.write('<w:p><w:r><w:t>${esc(block)}</w:t></w:r></w:p>');
          continue;
        }
        body.write('<w:tbl>');
        for (final row in block as List<List<String>>) {
          body.write('<w:tr>');
          for (final cell in row) {
            body.write('<w:tc>');
            for (final line in cell.split('\n')) {
              body.write('<w:p><w:r><w:t>${esc(line)}</w:t></w:r></w:p>');
            }
            body.write('</w:tc>');
          }
          body.write('</w:tr>');
        }
        body.write('</w:tbl>');
      }
      final xml = utf8.encode(
        '<w:document xmlns:w="urn:test"><w:body>$body</w:body></w:document>',
      );
      return Uint8List.fromList(
        ZipEncoder().encode(
          Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml)),
        ),
      );
    }

    List<List<String>> verticalQuestion(
      String label,
      String stem,
      List<String> options,
      String answer, {
      String explanation = '',
    }) => [
      [label, stem],
      for (var i = 0; i < 4; i++) ['Option ${i + 1}', options[i]],
      ['Correct Answer', answer],
      ['Marks', '1'],
      ['Explanation', explanation],
    ];

    const marathiHeader =
        'Subject: राज्यशास्त्र (Polity) | MPSC Combine Group C Prelims 2023 (Exam: 30 April 2024)';
    const geographyHeader =
        'Subject: भूगोल (Geography) | MPSC Combine Group C Prelims 2023 (Exam: 30 April 2024)';

    test('reads Marathi digits, prefixes, headers and section dividers', () {
      const options = ['अ', 'ब', 'क', 'ड'];
      final paper = parseYearPyqDocx(
        wordDocx([
          marathiHeader,
          verticalQuestion('Question (${dev(1)})', 'पहिला प्रश्न', options,
              'Option 2',
              explanation: 'पहिले कारण'),
          verticalQuestion('प्र. ${dev(2)}', 'दुसरा प्रश्न', options,
              'Option ${dev(3)}'),
          verticalQuestion('Q.3', 'तिसरा प्रश्न', options, 'Cancelled (3)'),
          geographyHeader,
          [
            ['भूगोल विभाग (प्र. २६–५०)'],
          ],
          [
            [
              'क्र.',
              'प्रश्न',
              'Option 1',
              'Option 2',
              'Option 3',
              'Option 4',
              'Correct Answer',
              'Marks',
              'Explanation',
            ],
            ['भूगोल'],
            [dev(4), 'चौथा प्रश्न', 'अ', 'ब', 'क', 'ड', 'Option 4', '1', 'कारण ४'],
            [
              'क्र.',
              'प्रश्न',
              'Option 1',
              'Option 2',
              'Option 3',
              'Option 4',
              'Correct Answer',
              'Marks',
              'Explanation',
            ],
            ['5)', 'पाचवा प्रश्न', 'अ', 'ब', 'क', 'ड', '(अ)', '1', ''],
            ['Q.${dev(6)}', 'सहावा प्रश्न', 'अ', 'ब', 'क', 'ड', 'C', '2', ''],
          ],
        ]),
        fileName: 'MPSC_Combine_GroupC_2023_Marathi_WordTable.docx',
      );

      expect(paper.isWordTable, isTrue);
      expect(paper.questions.map((q) => q.number), [1, 2, 3, 4, 5, 6]);
      expect(paper.questions.map((q) => q.correctIndex), [1, 2, 0, 3, 0, 2]);
      expect(paper.questions.map((q) => q.isCancelled), [
        false,
        false,
        true,
        false,
        false,
        false,
      ]);
      expect(paper.questions.first.explanation, 'पहिले कारण');
      expect(paper.questions.last.marks, 2);
      expect(paper.questions.map((q) => q.subjectName), [
        'राज्यशास्त्र (Polity)',
        'राज्यशास्त्र (Polity)',
        'राज्यशास्त्र (Polity)',
        'भूगोल',
        'भूगोल',
        'भूगोल',
      ]);
      // The exam date (2024) must not override the paper year in the name.
      expect(paper.detectedYear, 2023);
    });

    test('a 100-question paper with divider rows at Q25, Q50 and Q75 parses', () {
      const options = ['one', 'two', 'three', 'four'];
      const sections = {
        1: 'History',
        26: 'Geography',
        51: 'Economics',
        76: 'Polity',
      };
      final blocks = <Object>[];
      for (var n = 1; n <= 100; n++) {
        final section = sections[n];
        if (section != null) {
          blocks.add(
            'Subject: $section | MPSC Combine Group C Prelims 2018',
          );
        }
        blocks.add(
          verticalQuestion('Question (${dev(n)})', 'Question text $n', options,
              'Option ${n % 4 + 1}'),
        );
      }
      final paper = parseYearPyqDocx(
        wordDocx(blocks),
        fileName: 'MPSC_Combine_GroupC_2018_English_WordTable.docx',
      );

      expect(paper.questions, hasLength(100));
      expect(paper.questions.map((q) => q.number), [
        for (var n = 1; n <= 100; n++) n,
      ]);
      expect(paper.questions[24].subjectName, 'History');
      expect(paper.questions[25].subjectName, 'Geography');
      expect(paper.questions[49].subjectName, 'Geography');
      expect(paper.questions[50].subjectName, 'Economics');
      expect(paper.questions[75].subjectName, 'Polity');
      expect(paper.questions[3].correctIndex, 0);
      expect(paper.detectedYear, 2018);
    });

    test('supports bilingual cells and still rejects incomplete questions', () {
      final paper = parseYearPyqDocx(
        wordDocx([
          marathiHeader,
          verticalQuestion(
            'Question (1)',
            'मराठी प्रश्न\nEnglish question',
            ['अ\nA', 'ब\nB', 'क\nC', 'ड\nD'],
            'Option 1',
            explanation: 'कारण\nReason',
          ),
        ]),
        fileName: 'paper-2023.docx',
      );
      expect(paper.questions.single.question, 'मराठी प्रश्न\nEnglish question');
      expect(paper.questions.single.options[3], 'ड\nD');

      expect(
        () => parseYearPyqDocx(
          wordDocx([
            marathiHeader,
            [
              ['Question (1)', 'No options here'],
              ['Correct Answer', 'Option 1'],
            ],
          ]),
          fileName: '2023.docx',
        ),
        throwsA(isA<GroupCWordFormatException>()),
      );
    });

    test('decimals inside a stem are not mistaken for question numbers', () {
      final paper = parseYearPyqDocx(
        docx([
          '1. उत्पादन',
          '2.5 क्विंटल प्रति हेक्टर आहे का?',
          '(A) एक',
          '(B) दोन',
          '(C) तीन',
          '(D) चार',
          'Answer: B',
        ]),
        fileName: '2022.docx',
      );
      expect(paper.questions, hasLength(1));
      expect(
        paper.questions.single.question,
        'उत्पादन\n2.5 क्विंटल प्रति हेक्टर आहे का?',
      );
    });

    test('Marathi and English files of one year merge into one published bilingual PYQ', () async {
      final db = FakeFirebaseFirestore();
      final importer = GroupCWordImporter(
        firestore: db,
        repo: CrashCourseRepository(firestore: db),
      );
      Uint8List paperBytes({required bool marathi}) => wordDocx([
        marathi
            ? 'Subject: राज्यशास्त्र (Polity) | MPSC Combine Group C Prelims 2023'
            : 'Subject: Polity | MPSC Combine Group C Prelims 2023',
        verticalQuestion(
          'Question (1)',
          marathi ? 'मराठी प्रश्न' : 'English question',
          marathi ? ['अ', 'ब', 'क', 'ड'] : ['A', 'B', 'C', 'D'],
          'Option 2',
          explanation: marathi ? 'मराठी कारण' : 'English reason',
        ),
        verticalQuestion(
          'Question (2)',
          marathi ? 'रद्द प्रश्न' : 'Cancelled question',
          marathi ? ['अ', 'ब', 'क', 'ड'] : ['A', 'B', 'C', 'D'],
          'Cancelled (2)',
        ),
      ]);
      Future<int> import(Uint8List bytes, String name) async {
        final paper = parseYearPyqDocx(bytes, fileName: name);
        return importer.importYearPyq(
          paper,
          year: paper.detectedYear!,
          subjects: {
            for (final q in paper.questions)
              q.number: matchGroupCSubject(q.subjectName)!,
          },
          isFreePreview: false,
        );
      }

      expect(
        await import(
          paperBytes(marathi: true),
          'MPSC_Combine_GroupC_2023_Marathi_WordTable.docx',
        ),
        2,
      );
      expect(
        await import(
          paperBytes(marathi: false),
          'MPSC_Combine_GroupC_2023_English_WordTable.docx',
        ),
        2,
      );
      // Re-importing either language changes nothing.
      await import(
        paperBytes(marathi: true),
        'MPSC_Combine_GroupC_2023_Marathi_WordTable.docx',
      );

      final docs = await db.collection('pyqs').get();
      expect(docs.docs, hasLength(2));
      final first = (await db.doc('pyqs/grpc_year_pyq_2023_1').get()).data()!;
      expect(first['question'], 'मराठी प्रश्न');
      expect(first['questionEn'], 'English question');
      expect(first['options'], ['अ', 'ब', 'क', 'ड']);
      expect(first['optionsEn'], ['A', 'B', 'C', 'D']);
      expect(first['explanation'], 'मराठी कारण');
      expect(first['explanationEn'], 'English reason');
      expect(first['answer'], 'ब');
      expect(first['year'], 2023);
      expect(first['subject'], 'Polity');
      expect(first['published'], isTrue);
      expect(first['isCancelled'], isFalse);
      final second = (await db.doc('pyqs/grpc_year_pyq_2023_2').get()).data()!;
      expect(second['isCancelled'], isTrue);
      expect(second['published'], isTrue);

      // A language version whose correct answer disagrees must not be merged.
      await expectLater(
        import(
          wordDocx([
            'Subject: Polity | MPSC Combine Group C Prelims 2023',
            verticalQuestion(
              'Question (1)',
              'English question',
              ['A', 'B', 'C', 'D'],
              'Option 3',
            ),
          ]),
          'MPSC_Combine_GroupC_2023_English_WordTable.docx',
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        (await db.doc('pyqs/grpc_year_pyq_2023_1').get()).data()!['answer'],
        'ब',
      );
    });
  });
}
