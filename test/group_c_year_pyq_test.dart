import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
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

void main() {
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
      expect(data['question'], contains('Who drafted'));
      expect(data['options'][1], 'दुसरा पर्याय\nSecond option');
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
}
