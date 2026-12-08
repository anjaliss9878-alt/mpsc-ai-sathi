import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/storage_service.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';

DocxParagraph p(String t, {int h = 0}) =>
    DocxParagraph(text: t, markdown: t, headingLevel: h);

Uint8List _imageDocx({bool missingImage = false}) {
  const document = '''
<w:document xmlns:w="urn:w" xmlns:a="urn:a" xmlns:v="urn:v" xmlns:r="urn:r">
 <w:body>
  <w:p><w:r><w:t>Before </w:t><w:drawing><a:blip r:embed="rId1"/></w:drawing><w:t> after </w:t><w:pict><v:imagedata r:id="rId2"/></w:pict></w:r></w:p>
  <w:tbl><w:tr><w:tc><w:p><w:r><w:t>Map </w:t><w:drawing><a:blip r:embed="rId1"/></w:drawing></w:r></w:p></w:tc></w:tr></w:tbl>
  <w:p><w:r><w:t>प्र. 1. प्रश्न?</w:t><w:drawing><a:blip r:embed="rId2"/></w:drawing></w:r></w:p>
  <w:p><w:r><w:t>(1) अ</w:t></w:r></w:p>
  <w:p><w:r><w:t>(2) ब</w:t></w:r></w:p>
  <w:p><w:r><w:t>(3) क</w:t></w:r></w:p>
  <w:p><w:r><w:t>(4) ड</w:t></w:r></w:p>
  <w:p><w:r><w:t>उत्तर: (1)</w:t></w:r></w:p>
 </w:body>
</w:document>''';
  const rels = '''
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
 <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/map.png"/>
 <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/chart.JPEG"/>
</Relationships>''';
  final archive = Archive();
  void add(String path, List<int> bytes) =>
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
  add('word/document.xml', utf8.encode(document));
  add('word/_rels/document.xml.rels', utf8.encode(rels));
  if (!missingImage) add('word/media/map.png', [1, 2, 3]);
  add('word/media/chart.JPEG', [4, 5]);
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _RecordingStorage extends StorageService {
  final paths = <String>[];
  final types = <String?>[];
  final objects = <String, Uint8List>{};
  int? failAt;

  @override
  Future<String> uploadBytesAtPath({
    required String path,
    required Uint8List bytes,
    String? contentType,
    void Function(UploadProgress progress)? onProgress,
    String debugLabel = 'bytes',
  }) async {
    paths.add(path);
    types.add(contentType);
    if (paths.length == failAt) throw StateError('Upload failed');
    objects[path] = Uint8List.fromList(bytes);
    return 'https://storage.example.test/$path';
  }
}

void main() {
  test(
    'shuffling retains the answer and distributes legacy and imported banks',
    () {
      const options = ['correct', 'wrong 1', 'wrong 2', 'wrong 3'];
      final counts = List<int>.filled(4, 0);
      final legacyCounts = List<int>.filled(4, 0);
      for (var i = 0; i < 1000; i++) {
        final question = 'Question $i';
        final legacyOrder = shuffledMcqOptionIndices(
          options,
          seed: 'student-view-v1:$question',
        );
        final legacyCorrectIndex = legacyOrder.indexOf(0);
        expect(options[legacyOrder[legacyCorrectIndex]], options.first);
        legacyCounts[legacyCorrectIndex]++;
        final imported = shuffleOptionsDeterministic(
          options,
          0,
          seed: question,
        );
        final order = shuffledMcqOptionIndices(
          imported.options,
          seed: 'student-view-v1:$question',
        );
        final displayed = [for (final index in order) imported.options[index]];
        final newCorrectIndex = order.indexOf(imported.correctIndex);
        expect(displayed[newCorrectIndex], options.first);
        counts[newCorrectIndex]++;
        expect(
          order,
          shuffledMcqOptionIndices(
            imported.options,
            seed: 'student-view-v1:$question',
          ),
        );
      }
      for (final count in [...counts, ...legacyCounts]) {
        expect(count, inInclusiveRange(190, 310));
      }
      final pinned = shuffledMcqOptionIndices([
        'before',
        'वरील सर्व',
        'after one',
        'after two',
      ], seed: 'pinned');
      expect(pinned[1], 1);
      expect(pinned[0], 0);
      expect(pinned.sublist(2).toSet(), {2, 3});
    },
  );

  test('reimport keeps the historic bank option order', () {
    final result = shuffleOptionsDeterministic(
      ['correct', 'all of the above', 'wrong two', 'wrong three'],
      0,
      seed: 'legacy',
    );
    expect(result.options, [
      'wrong two',
      'all of the above',
      'wrong three',
      'correct',
    ]);
    expect(result.correctIndex, 3);
  });

  test(
    'DOCX extracts inline and table images in order, reusing relationships',
    () {
      final result = parseGroupCNotesDocx(_imageDocx());
      expect(
        result.markdown,
        contains(
          'Before ![चित्र](__DOCX_IMG_0__) after ![चित्र](__DOCX_IMG_1__)',
        ),
      );
      expect(result.markdown, contains('| Map ![चित्र](__DOCX_IMG_0__) |'));
      expect(result.images.map((image) => image.fileName), [
        'map.png',
        'chart.JPEG',
      ]);
      expect(result.images.map((image) => image.contentType), [
        'image/png',
        'image/jpeg',
      ]);
      expect(result.images.first.bytes, [1, 2, 3]);
      expect(result.practice.single.question, contains('__DOCX_IMG_1__'));
      expect(result.warnings.where((w) => w.contains('not imported')), isEmpty);
      expect(
        () => parseGroupCNotesDocx(_imageDocx(missingImage: true)),
        throwsA(isA<GroupCWordFormatException>()),
      );
    },
  );

  test('DOCX supports JPG, WebP and GIF media', () {
    for (final (extension, type) in [
      ('jpg', 'image/jpeg'),
      ('webp', 'image/webp'),
      ('gif', 'image/gif'),
    ]) {
      final xml = utf8.encode('''
<w:document xmlns:w="urn:w" xmlns:a="urn:a" xmlns:r="urn:r">
  <w:body><w:p><w:r><w:drawing><a:blip r:embed="rId1"/></w:drawing></w:r></w:p></w:body>
</w:document>''');
      final rels = utf8.encode(
        '''
<Relationships><Relationship Id="rId1" Type="urn:relationships/image" Target="media/photo.$extension"/></Relationships>''',
      );
      final archive = Archive()
        ..addFile(ArchiveFile('word/document.xml', xml.length, xml))
        ..addFile(
          ArchiveFile('word/_rels/document.xml.rels', rels.length, rels),
        )
        ..addFile(ArchiveFile('word/media/photo.$extension', 2, [1, 2]));
      final result = parseGroupCNotesDocx(
        Uint8List.fromList(ZipEncoder().encode(archive)),
      );
      expect(result.markdown, '![चित्र](__DOCX_IMG_0__)');
      expect(result.images.single.contentType, type);
    }
  });

  test('notes upload images before saving with stable paths and URLs', () async {
    final firestore = FakeFirebaseFirestore();
    final repo = CrashCourseRepository(firestore: firestore);
    final storage = _RecordingStorage();
    final importer = GroupCWordImporter(
      firestore: firestore,
      repo: repo,
      storage: storage,
    );
    final result = parseGroupCNotesDocx(_imageDocx());
    final subject = groupCCrashCourseSubjects.first;
    final id = GroupCWordImporter.noteDocId(subject.id, 'Chapter');
    for (var run = 0; run < 2; run++) {
      await importer.importNotes(
        result,
        subject: subject,
        chapterTitle: 'Chapter',
        isFreePreview: true,
      );
    }
    final paths = [
      for (var i = 0; i < result.images.length; i++)
        'group_c_notes/${subject.id}/$id/${i}_${sha256.convert(result.images[i].bytes)}.${result.images[i].extension}',
    ];
    expect(storage.paths, [...paths, ...paths]);
    expect(storage.types, [
      'image/png',
      'image/jpeg',
      'image/png',
      'image/jpeg',
    ]);
    final note = (await repo.notes(subject.id).first).single;
    expect(
      note.markdown,
      contains('https://storage.example.test/${paths.first}'),
    );
    expect(note.markdown, isNot(contains('__DOCX_IMG_')));
    expect(
      note.practiceQuestions.single.question,
      contains('https://storage.example.test/${paths.last}'),
    );

    final original = result.images.first;
    final changed = GroupCNotesResult(
      markdown: result.markdown,
      practice: result.practice,
      headingCount: result.headingCount,
      tableCount: result.tableCount,
      warnings: result.warnings,
      images: [
        GroupCDocxImage(
          bytes: Uint8List.fromList([9]),
          fileName: original.fileName,
          contentType: original.contentType,
          extension: original.extension,
        ),
        ...result.images.skip(1),
      ],
    );
    storage.failAt = storage.paths.length + 2;
    await expectLater(
      importer.importNotes(
        changed,
        subject: subject,
        chapterTitle: 'Chapter',
        isFreePreview: false,
      ),
      throwsStateError,
    );
    expect((await repo.notes(subject.id).first).single.isFreePreview, isTrue);
    expect(storage.objects[paths.first], [1, 2, 3]);
    expect((await repo.notes(subject.id).first).single.markdown, note.markdown);
  });

  test('Format A columnar table with cancelled question', () {
    final result = parseGroupCPyqBlocks([
      p('Subject: Polity | Combine Group B & C 2023'),
      const DocxTable([
        [
          'Question (N)',
          'Option 1',
          'Option 2',
          'Option 3',
          'Option 4',
          'Correct Answer',
          'Marks',
          'Explanation',
        ],
        ['1. प्रश्न एक', 'अ', 'ब', 'क', 'ड', 'Option 3', '1', 'कारण'],
        ['2. प्रश्न दोन', 'अ', 'ब', 'क', 'ड', 'Cancelled (#)', '1', ''],
      ]),
    ]);
    expect(result.rows, hasLength(2));
    expect(result.rows.first.year, 2023);
    expect(result.rows.first.question, 'प्रश्न एक');
    expect(result.rows.first.correctIndex, 2);
    expect(result.rows[1].isCancelled, isTrue);
    expect(matchGroupCSubject(result.rows.first.subjectName)?.id, 'polity');
  });

  test(
    'Format C parses, shuffles deterministically and pins "all of above"',
    () {
      final lines = [
        'प्र. 1. पहिला प्रश्न?',
        '(1) बरोबर',
        '(2) चूक अ',
        '(3) चूक ब',
        '(4) वरील सर्व',
        'उत्तर: (1)',
        'स्पष्टीकरण: कारण',
        'प्र. 2. दुसरा प्रश्न?',
        '(1) सही (2) एक (3) दोन (4) तीन',
        'उत्तर: (1)',
        'स्पष्टीकरण: कारण २',
      ];
      final parsed = parseMcqLines(lines);
      expect(parsed.questions, hasLength(2));
      expect(parsed.questions[1].options, ['सही', 'एक', 'दोन', 'तीन']);

      final a = shuffleOptionsDeterministic(
        parsed.questions[1].options,
        0,
        seed: 'दुसरा प्रश्न?',
      );
      final b = shuffleOptionsDeterministic(
        parsed.questions[1].options,
        0,
        seed: 'दुसरा प्रश्न?',
      );
      expect(a.options, b.options);
      expect(a.options[a.correctIndex], 'सही');

      final pinned = shuffleOptionsDeterministic(
        parsed.questions[0].options,
        0,
        seed: 'x',
      );
      expect(pinned.options.last, 'वरील सर्व');
      expect(pinned.options[pinned.correctIndex], 'बरोबर');
    },
  );

  test('Format B retains notes and extracts practice questions', () {
    final result = parseGroupCNotesBlocks([
      p('प्रकरण १', h: 1),
      p('माहिती'),
      const DocxTable([
        ['A', 'B'],
        ['1', '2'],
      ]),
      p('२५ संभाव्य सराव प्रश्न', h: 2),
      p('प्र. १. प्रश्न?'),
      p('(1) अ'),
      p('(2) ब'),
      p('(3) क'),
      p('(4) ड'),
      p('उत्तर: (2)'),
      p('स्पष्टीकरण: कारण'),
    ]);
    expect(result.practice, hasLength(1));
    expect(result.practice.first.correctIndex, 1);
    expect(result.markdown, contains('| A | B |'));
    expect(result.markdown, contains('प्रश्न?'));
  });

  test('file names map to chapter and set numbers', () {
    expect(detectNotesChapterNumber('H 1.docx'), 1);
    expect(detectNotesChapterNumber('H12.docx'), 12);
    expect(detectNotesChapterNumber('HM3.docx'), isNull);
    expect(detectMcqSetNumber('HM5.docx'), 5);
    expect(detectMcqSetNumber('H 5.docx'), isNull);
    for (final name in ['P 1.docx', 'P1.docx', 'Polity 1.docx']) {
      expect(detectNotesChapterNumber(name, subjectId: 'polity'), 1);
    }
    expect(detectNotesChapterNumber('P 10.docx', subjectId: 'polity'), 10);
    expect(detectNotesChapterNumber('PM1.docx', subjectId: 'polity'), isNull);
    expect(detectNotesChapterNumber('H 1.docx', subjectId: 'polity'), isNull);
    expect(detectNotesChapterNumber('P1.docx'), isNull);
    expect(detectMcqSetNumber('PM5.docx', subjectId: 'polity'), 5);
    expect(detectMcqSetNumber('PM120.docx', subjectId: 'polity'), 120);
    expect(detectMcqSetNumber('PM0.docx', subjectId: 'polity'), isNull);
    expect(detectMcqSetNumber('HM1.docx', subjectId: 'polity'), isNull);
    for (final name in [
      'G 1.docx',
      'G1.docx',
      'Geo 1.docx',
      'Geography 1.docx',
    ]) {
      expect(detectNotesChapterNumber(name, subjectId: 'geography'), 1);
    }
    expect(detectNotesChapterNumber('G 10.docx', subjectId: 'geography'), 10);
    expect(
      detectNotesChapterNumber('GM1.docx', subjectId: 'geography'),
      isNull,
    );
    expect(detectNotesChapterNumber('P1.docx', subjectId: 'geography'), isNull);
    for (var number = 1; number <= 10; number++) {
      expect(
        detectNotesChapterNumber('G $number.docx', subjectId: 'geography'),
        number,
      );
    }
    for (var number = 1; number <= 5; number++) {
      expect(
        detectMcqSetNumber('GM$number.docx', subjectId: 'geography'),
        number,
      );
    }
    expect(detectMcqSetNumber('GM120.docx', subjectId: 'geography'), 120);
    expect(detectMcqSetNumber('GM0.docx', subjectId: 'geography'), isNull);
    expect(detectMcqSetNumber('HM1.docx', subjectId: 'geography'), isNull);
    for (final name in [
      'E 1.docx',
      'E1.docx',
      'Eco 1.docx',
      'Economics 1.docx',
    ]) {
      expect(detectNotesChapterNumber(name, subjectId: 'economy'), 1);
    }
    for (var number = 1; number <= 10; number++) {
      expect(
        detectNotesChapterNumber('E $number.docx', subjectId: 'economy'),
        number,
      );
    }
    for (var number = 1; number <= 5; number++) {
      expect(
        detectMcqSetNumber('EM$number.docx', subjectId: 'economy'),
        number,
      );
    }
    expect(detectNotesChapterNumber('EM1.docx', subjectId: 'economy'), isNull);
    expect(detectNotesChapterNumber('G1.docx', subjectId: 'economy'), isNull);
    expect(detectMcqSetNumber('EM120.docx', subjectId: 'economy'), 120);
    expect(detectMcqSetNumber('EM0.docx', subjectId: 'economy'), isNull);
    expect(detectMcqSetNumber('GM1.docx', subjectId: 'economy'), isNull);
    for (final name in [
      'S 1.docx',
      'S1.docx',
      'Sci 1.docx',
      'Science 1.docx',
    ]) {
      expect(detectNotesChapterNumber(name, subjectId: 'science'), 1);
    }
    for (var number = 1; number <= 12; number++) {
      expect(
        detectNotesChapterNumber('S $number.docx', subjectId: 'science'),
        number,
      );
    }
    for (var number = 1; number <= 5; number++) {
      expect(
        detectMcqSetNumber('SM$number.docx', subjectId: 'science'),
        number,
      );
    }
    expect(detectNotesChapterNumber('SM1.docx', subjectId: 'science'), isNull);
    expect(detectNotesChapterNumber('G1.docx', subjectId: 'science'), isNull);
    expect(detectMcqSetNumber('SM120.docx', subjectId: 'science'), 120);
    expect(detectMcqSetNumber('SM0.docx', subjectId: 'science'), isNull);
    expect(detectMcqSetNumber('EM1.docx', subjectId: 'science'), isNull);
    for (final name in [
      'CA 1.docx',
      'CA1.docx',
      'C 1.docx',
      'Current 1.docx',
      'Module 1.docx',
    ]) {
      expect(detectNotesChapterNumber(name, subjectId: 'current_affairs'), 1);
    }
    for (var number = 1; number <= 8; number++) {
      expect(
        detectNotesChapterNumber(
          'CA $number.docx',
          subjectId: 'current_affairs',
        ),
        number,
      );
    }
    for (var number = 1; number <= 5; number++) {
      expect(
        detectMcqSetNumber('CAM$number.docx', subjectId: 'current_affairs'),
        number,
      );
      expect(
        detectMcqSetNumber('CM$number.docx', subjectId: 'current_affairs'),
        number,
      );
    }
    expect(
      detectMcqSetNumber('CAM120.docx', subjectId: 'current_affairs'),
      120,
    );
    expect(
      detectMcqSetNumber('CM0.docx', subjectId: 'current_affairs'),
      isNull,
    );
    expect(
      detectNotesChapterNumber('CAM1.docx', subjectId: 'current_affairs'),
      isNull,
    );
    expect(
      detectNotesChapterNumber('CM1.docx', subjectId: 'current_affairs'),
      isNull,
    );
    expect(
      detectNotesChapterNumber('S1.docx', subjectId: 'current_affairs'),
      isNull,
    );
    expect(
      detectMcqSetNumber('SM1.docx', subjectId: 'current_affairs'),
      isNull,
    );
    for (final name in [
      'M 1.docx',
      'M1.docx',
      'Math 1.docx',
      'Maths 1.docx',
      'MR 1.docx',
      'CSAT 1.docx',
    ]) {
      expect(detectNotesChapterNumber(name, subjectId: 'aptitude'), 1);
    }
    for (var number = 1; number <= 8; number++) {
      expect(
        detectNotesChapterNumber('M $number.docx', subjectId: 'aptitude'),
        number,
      );
    }
    for (var number = 1; number <= 5; number++) {
      expect(
        detectMcqSetNumber('MM$number.docx', subjectId: 'aptitude'),
        number,
      );
      expect(
        detectMcqSetNumber('MRM$number.docx', subjectId: 'aptitude'),
        number,
      );
    }
    expect(detectMcqSetNumber('MRM120.docx', subjectId: 'aptitude'), 120);
    expect(detectMcqSetNumber('MM0.docx', subjectId: 'aptitude'), isNull);
    expect(detectNotesChapterNumber('MM1.docx', subjectId: 'aptitude'), isNull);
    expect(
      detectNotesChapterNumber('MRM1.docx', subjectId: 'aptitude'),
      isNull,
    );
    expect(detectNotesChapterNumber('CA1.docx', subjectId: 'aptitude'), isNull);
  });

  test(
    'DOCX drawings and charts preserve descriptions and warn about visuals',
    () {
      const xml = '''
<w:document xmlns:w="urn:w" xmlns:wp="urn:wp" xmlns:a="urn:a" xmlns:c="urn:c" xmlns:r="urn:r">
  <w:body>
    <w:p><w:r><w:t>Map </w:t><w:drawing><wp:docPr descr="नदी नकाशा"/></w:drawing></w:r></w:p>
    <w:p><w:r><w:drawing><a:graphic/></w:drawing></w:r></w:p>
    <w:tbl><w:tr><w:tc><w:p><w:r><w:drawing><wp:docPr title="लोकसंख्या आलेख"/><a:graphic><c:chart r:id="rId2"/></a:graphic></w:drawing></w:r></w:p></w:tc></w:tr></w:tbl>
  </w:body>
</w:document>''';
      final content = utf8.encode(xml);
      final archive = Archive()
        ..addFile(ArchiveFile('word/document.xml', content.length, content));
      final result = parseGroupCNotesDocx(
        Uint8List.fromList(ZipEncoder().encode(archive)),
      );
      expect(result.markdown, contains('नदी नकाशा'));
      expect(result.markdown, contains('लोकसंख्या आलेख'));
      expect(result.markdown, contains('Image or drawing not imported'));
      expect(result.warnings.first, contains('not imported'));
    },
  );

  test('DOCX science notes retain symbols and subscript/superscript runs', () {
    const xml = '''
<w:document xmlns:w="urn:w" xmlns:m="urn:m"><w:body>
  <w:p><w:r><w:t>H</w:t></w:r><w:r><w:rPr><w:vertAlign w:val="subscript"/></w:rPr><w:t>2</w:t></w:r><w:r><w:t>O; pH &lt; 7; m</w:t></w:r><w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:t>2</w:t></w:r><w:r><w:t> = 25°C ± 1</w:t></w:r></w:p>
  <w:tbl><w:tr><w:tc><w:p><w:r><w:t>CO</w:t></w:r><w:r><w:rPr><w:vertAlign w:val="subscript"/></w:rPr><w:t>2</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
  <w:p><w:r><w:t>x</w:t></w:r><w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:t>xyz</w:t></w:r></w:p>
  <w:p><m:oMath><m:f><m:num><m:r><m:t>1</m:t></m:r></m:num><m:den><m:r><m:t>2</m:t></m:r></m:den></m:f></m:oMath></w:p>
</w:body></w:document>''';
    final content = utf8.encode(xml);
    final archive = Archive()
      ..addFile(ArchiveFile('word/document.xml', content.length, content));
    final result = parseGroupCNotesDocx(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    expect(result.markdown, contains('H₂O; pH < 7; m² = 25°C ± 1'));
    expect(result.markdown, contains('CO₂'));
    expect(result.markdown, contains('x^(xyz)'));
    expect(result.markdown, contains('(1)/(2)'));
    expect(result.warnings, contains(contains('Office Math')));
  });

  test('DOCX maths notes preserve symbols, fractions and DI table content', () {
    const xml = '''
<w:document xmlns:w="urn:w" xmlns:m="urn:m" xmlns:wp="urn:wp"><w:body>
  <w:p><w:r><w:t>2 × 3 ÷ 4; √π; 90°; x² + y³; ½ ⅔ 3/4 = </w:t></w:r><m:oMath><m:f><m:num><m:r><m:t>1</m:t></m:r></m:num><m:den><m:r><m:t>2</m:t></m:r></m:den></m:f></m:oMath><w:r><w:t> end</w:t></w:r></w:p>
  <w:p><m:oMath><m:rad><m:deg/><m:e><m:r><m:t>π</m:t></m:r></m:e></m:rad><m:r><m:t> + </m:t></m:r><m:sSup><m:e><m:r><m:t>x</m:t></m:r></m:e><m:sup><m:r><m:t>2</m:t></m:r></m:sup></m:sSup></m:oMath></w:p>
  <w:tbl><w:tr><w:tc><w:p><w:r><w:t>वर्ष</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>संख्या</w:t></w:r></w:p></w:tc></w:tr><w:tr><w:tc><w:p><w:r><w:t>2024</w:t></w:r></w:p></w:tc><w:tc><w:p><m:oMath><m:f><m:num><m:r><m:t>3</m:t></m:r></m:num><m:den><m:r><m:t>5</m:t></m:r></m:den></m:f></m:oMath></w:p></w:tc></w:tr></w:tbl>
  <w:p><w:r><w:drawing><wp:docPr descr="Venn diagram"/></w:drawing></w:r></w:p>
</w:body></w:document>''';
    final content = utf8.encode(xml);
    final archive = Archive()
      ..addFile(ArchiveFile('word/document.xml', content.length, content));
    final result = parseGroupCNotesDocx(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    expect(
      result.markdown,
      contains('2 × 3 ÷ 4; √π; 90°; x² + y³; ½ ⅔ 3/4 = (1)/(2) end'),
    );
    expect(result.markdown, contains('√(π) + x²'));
    expect(result.markdown, contains('| 2024 | (3)/(5) |'));
    expect(result.markdown, contains('Venn diagram'));
    expect(result.warnings, contains(contains('Office Math')));
    expect(result.warnings, contains(contains('not imported')));
  });

  test('Format B extracts all 100 mega-test questions', () {
    final blocks = <DocxBlock>[
      p('प्रकरण १२', h: 1),
      p('माहिती'),
      p('१०० प्रश्नांची इतिहास मेगा टेस्ट', h: 2),
      for (var i = 1; i <= 100; i++) ...[
        p('प्र. $i. प्रश्न $i?'),
        p('(1) अ'),
        p('(2) ब'),
        p('(3) क'),
        p('(4) ड'),
        p('उत्तर: (1)'),
        p('स्पष्टीकरण: कारण $i'),
      ],
    ];
    final result = parseGroupCNotesBlocks(blocks);
    expect(result.practice, hasLength(100));
    expect(result.markdown, contains('मेगा टेस्ट'));
  });

  test('tests are split into fixed-size parts', () {
    final qs = [
      for (var i = 0; i < 100; i++)
        GroupCMcq(
          number: i,
          question: 'q$i',
          options: const ['a', 'b', 'c', 'd'],
          correctIndex: 0,
          explanation: '',
        ),
    ];
    expect(splitMcqIntoTests(qs, 50), hasLength(2));
    expect(splitMcqIntoTests(qs, 25), hasLength(4));
  });

  test('banks shuffle repeatably and re-import split tests', () async {
    final blocks = <DocxBlock>[
      for (var i = 1; i <= 51; i++) ...[
        p('प्र. $i. प्रश्न $i?'),
        p('(1) योग्य'),
        p('(2) ब'),
        p('(3) क'),
        p('(4) ड'),
        p('उत्तर: (1)'),
        p('स्पष्टीकरण: कारण'),
      ],
    ];
    final first = parseGroupCMcqBankBlocks(blocks).questions;
    final second = parseGroupCMcqBankBlocks(blocks).questions;
    expect(first, hasLength(51));
    for (var i = 0; i < first.length; i++) {
      expect(first[i].options, second[i].options);
      expect(first[i].options[first[i].correctIndex], 'योग्य');
    }
    for (final (subjectId, bankName) in [
      ('polity', 'PM1'),
      ('economy', 'EM1'),
      ('science', 'SM1'),
      ('current_affairs', 'CAM1'),
      ('aptitude', 'MRM1'),
    ]) {
      for (final size in [25, 50]) {
        final firestore = FakeFirebaseFirestore();
        final repo = CrashCourseRepository(firestore: firestore);
        final importer = GroupCWordImporter(firestore: firestore, repo: repo);
        final subject = groupCCrashCourseSubjects.firstWhere(
          (subject) => subject.id == subjectId,
        );
        for (var run = 0; run < 2; run++) {
          expect(
            await importer.importMcqBank(
              first,
              subject: subject,
              bankName: bankName,
              testSize: size,
              isFreePreview: false,
              setNumber: 1,
            ),
            size == 50 ? 2 : 3,
          );
        }
        final tests = await repo.watchMcqTests(subjectId).first;
        expect(tests.map((test) => test.test.questions.length), [
          if (size == 25) 25,
          size,
          1,
        ]);
      }
    }
  });
}
