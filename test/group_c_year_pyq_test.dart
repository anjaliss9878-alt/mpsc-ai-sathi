import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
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
      expect(first['question'], 'मराठी प्रश्न\nEnglish question');
      expect(first['options'], ['अ\nA', 'ब\nB', 'क\nC', 'ड\nD']);
      expect(first['explanation'], 'मराठी कारण\nEnglish reason');
      expect(first['answer'], 'ब\nB');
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
        'ब\nB',
      );
    });
  });
}
