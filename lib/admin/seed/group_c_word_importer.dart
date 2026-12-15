import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_pyq_explanation_parser.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_year_pyq_parser.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/storage_service.dart';
import 'package:mpsc_combine_ai/utils/bilingual_text.dart';

bool isEnglishExplanationFileName(String fileName) =>
    fileName.toLowerCase().contains('english');

class _MergedYearQuestion {
  const _MergedYearQuestion({
    required this.question,
    required this.options,
    required this.explanation,
    required this.questionEn,
    required this.optionsEn,
    required this.explanationEn,
    required this.videoUrl,
  });

  final String question;
  final List<String> options;
  final String explanation;
  final String questionEn;
  final List<String> optionsEn;
  final String explanationEn;
  final String videoUrl;
}

class PyqExplanationImportResult {
  const PyqExplanationImportResult({
    required this.updatedDocuments,
    required this.unmatchedNumbers,
  });

  final int updatedDocuments;
  final List<int> unmatchedNumbers;
}

/// Idempotent Firestore writers for the Group C Word importer. Every document
/// id is derived from the content identity (subject / year / number / file
/// name), so re-uploading the same file overwrites instead of duplicating.
class GroupCWordImporter {
  GroupCWordImporter({
    FirebaseFirestore? firestore,
    CrashCourseRepository? repo,
    StorageService? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? storageService,
       _repo =
           repo ??
           CrashCourseRepository(
             firestore: firestore ?? FirebaseFirestore.instance,
           );

  final FirebaseFirestore _firestore;
  final CrashCourseRepository _repo;
  final StorageService _storage;

  static String pyqDocId(GroupCPyqRow row, String pyqSubjectId) =>
      'grpc_pyq_${row.year}_${pyqSubjectId}_'
      '${stableDigest(row.examLabel, length: 8)}_${row.number}';

  static String yearPyqDocId(int year, int number) =>
      'grpc_year_pyq_${year}_$number';

  static String noteDocId(String subjectId, String chapterKey) =>
      'grpc_note_${subjectId}_${stableDigest(chapterKey.trim().toLowerCase())}';

  static String mcqTestDocId(String subjectId, String bankName, int part) =>
      'grpc_mcq_${subjectId}_'
      '${stableDigest(bankName.trim().toLowerCase(), length: 12)}_p$part';

  Future<PyqExplanationImportResult> importPyqExplanations(
    PyqExplanationPaper paper, {
    required int year,
    required bool english,
  }) async {
    if (year < 1900 || year > DateTime.now().year + 1 || paper.items.isEmpty) {
      throw ArgumentError('Select a valid year and a non-empty explanation file.');
    }
    final incoming = {for (final item in paper.items) item.questionNumber: item};
    if (incoming.length != paper.items.length ||
        incoming.keys.any((number) => number < 1 || number > 100) ||
        paper.items.any((item) => item.correctIndex != null &&
            (item.correctIndex! < 0 || item.correctIndex! > 3))) {
      throw ArgumentError('Question numbers must be unique and between 1 and 100.');
    }
    final snapshot = await _firestore.collection('pyqs').where('year', isEqualTo: year).get();
    final matches = <int>{};
    var updated = 0;
    var pending = 0;
    var batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final explicit = data['questionNumber'];
      final int? number;
      if (explicit != null) {
        number = explicit is num
            ? explicit.toInt()
            : int.tryParse(normalizeDigits('$explicit').trim());
      } else {
        final order = data['order'];
        final orderNumber = order is num ? order.toInt() : null;
        number = orderNumber != null && orderNumber >= year * 1000 + 1 &&
                orderNumber <= year * 1000 + 100
            ? orderNumber - year * 1000
            : orderNumber;
      }
      final item = incoming[number];
      if (item == null) continue;
      final changes = <String, dynamic>{
        if (item.explanation.trim().isNotEmpty)
          english ? 'explanationEn' : 'explanation': item.explanation,
        if (item.correctIndex != null) 'correctIndex': item.correctIndex,
        if (item.isCancelled) 'isCancelled': true,
      };
      if (changes.isEmpty) continue;
      batch.update(doc.reference, changes);
      matches.add(number!);
      updated++;
      pending++;
      if (pending == 400) {
        await batch.commit();
        batch = _firestore.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();
    return PyqExplanationImportResult(
      updatedDocuments: updated,
      unmatchedNumbers: incoming.keys.where((n) => !matches.contains(n)).toList()..sort(),
    );
  }

  Future<int> importYearPyq(
    YearPyqPaper paper, {
    required int year,
    required Map<int, GroupCCrashCourseSubject> subjects,
    required bool isFreePreview,
  }) async {
    if (year < 1900 ||
        year > DateTime.now().year + 1 ||
        paper.questions.isEmpty ||
        paper.questions.length > 400 ||
        paper.questions.map((q) => q.number).toSet().length !=
            paper.questions.length ||
        paper.questions.any(
          (q) =>
              q.number <= 0 ||
              q.question.trim().isEmpty ||
              q.options.length != 4 ||
              q.options.any((option) => option.trim().isEmpty) ||
              q.correctIndex < 0 ||
              q.correctIndex >= q.options.length ||
              !subjects.containsKey(q.number),
        )) {
      throw ArgumentError(
        'Select a valid year and subject for every question; a paper may '
        'contain at most 400 valid questions.',
      );
    }
    final seen = <String>{};
    for (final q in paper.questions) {
      final subject = subjects[q.number]!;
      if (!groupCCrashCourseSubjects.any((s) => s.id == subject.id)) {
        throw ArgumentError('Unknown Group C subject: ${subject.id}');
      }
      if (seen.add(subject.id)) {
        await _repo.ensureSubject(
          subjectId: subject.id,
          title: subject.title,
          order: subject.order,
        );
      }
    }
    await _firestore.runTransaction((transaction) async {
      final existing = <int, DocumentSnapshot<Map<String, dynamic>>>{};
      final merged = <int, _MergedYearQuestion>{};
      for (final q in paper.questions) {
        final ref = _firestore
            .collection('pyqs')
            .doc(yearPyqDocId(year, q.number));
        final snapshot = await transaction.get(ref);
        existing[q.number] = snapshot;
        merged[q.number] = _mergeYearQuestion(
          year: year,
          incoming: q,
          existing: snapshot.data(),
        );
      }
      for (final q in paper.questions) {
        final subject = subjects[q.number]!;
        final id = yearPyqDocId(year, q.number);
        final text = merged[q.number]!;
        final item = PyqItem(
          id: id,
          title: '$year • ${subject.title} • Q${q.number}',
          subtitle: 'Group C $year',
          fileUrl: '',
          order: year * 1000 + q.number,
          year: year,
          examName: 'Group C $year',
          question: text.question,
          questionEn: text.questionEn,
          answer: text.options[q.correctIndex],
          explanation: text.explanation,
          explanationEn: text.explanationEn,
          videoUrl: text.videoUrl,
          subjectId: pyqSubjectIdFor(subject, q.question),
          subject: subject.title,
          options: text.options,
          optionsEn: text.optionsEn,
          correctIndex: q.correctIndex,
          examId: kGroupCPrelimsExamId,
          targetGroup: 'groupC',
          source: 'Group C $year',
          isFreePreview: isFreePreview,
          isCancelled: q.isCancelled,
          marks: q.marks,
        );
        final data = item.toMap();
        if (existing[q.number]!.exists) {
          data.remove('published');
          data.remove('status');
          transaction.update(existing[q.number]!.reference, data);
        } else {
          transaction.set(existing[q.number]!.reference, data);
        }
      }
    });
    return paper.questions.length;
  }

  _MergedYearQuestion _mergeYearQuestion({
    required int year,
    required YearPyqQuestion incoming,
    required Map<String, dynamic>? existing,
  }) {
    final old = existing ?? {};
    BilingualText merge(String original, String english, String next) {
      final oldParts = splitBilingualText(original);
      final nextParts = splitBilingualText(next);
      return BilingualText(
        marathi: nextParts.marathi.isNotEmpty
            ? nextParts.marathi
            : oldParts.marathi,
        english: nextParts.english.isNotEmpty
            ? nextParts.english
            : english.trim().isNotEmpty
                ? english
                : oldParts.english,
      );
    }

    final oldQuestion = splitBilingualText(old['question'] as String? ?? '');
    final newQuestion = splitBilingualText(incoming.question);
    final oldEnglish = (old['questionEn'] as String? ?? '').trim().isNotEmpty
        ? old['questionEn'] as String
        : oldQuestion.english;
    if ((oldQuestion.marathi.isNotEmpty &&
            newQuestion.marathi.isNotEmpty &&
            oldQuestion.marathi != newQuestion.marathi) ||
        (oldEnglish.isNotEmpty &&
            newQuestion.english.isNotEmpty &&
            oldEnglish != newQuestion.english)) {
      throw StateError(
        'Year $year question ${incoming.number} already belongs to a different '
        'paper or has been edited. Review the existing PYQ before importing.',
      );
    }
    final oldOptions = [
      for (final option in (old['options'] as List? ?? const []))
        '$option',
    ];
    final oldOptionsEn = [
      for (final option in (old['optionsEn'] as List? ?? const [])) '$option',
    ];
    if (existing != null &&
        (existing['correctIndex'] as num?)?.toInt() != incoming.correctIndex) {
      throw StateError(
        'Year $year question ${incoming.number} has a different correct '
        'answer in the other language version. Review both files.',
      );
    }
    final question = merge(old['question'] as String? ?? '', oldEnglish, incoming.question);
    final options = [
      for (var i = 0; i < incoming.options.length; i++)
        merge(
          i < oldOptions.length ? oldOptions[i] : '',
          i < oldOptionsEn.length ? oldOptionsEn[i] : '',
          incoming.options[i],
        ),
    ];
    final explanation = merge(
      old['explanation'] as String? ?? '',
      old['explanationEn'] as String? ?? '',
      incoming.explanation,
    );
    return _MergedYearQuestion(
      // English-only imports remain playable until a Marathi paper is added.
      question: question.marathi.isNotEmpty ? question.marathi : question.english,
      questionEn: question.english,
      options: [for (final part in options) part.marathi.isNotEmpty ? part.marathi : part.english],
      optionsEn: [for (final part in options) part.english],
      explanation: explanation.marathi.isNotEmpty ? explanation.marathi : explanation.english,
      explanationEn: explanation.english,
      videoUrl: incoming.videoUrl.isNotEmpty
          ? incoming.videoUrl
          : old['videoUrl'] as String? ?? '',
    );
  }

  /// Returns the number of questions written.
  Future<int> importPyq(
    GroupCPyqResult result, {
    required GroupCCrashCourseSubject fallbackSubject,
    required bool isFreePreview,
  }) async {
    final subjectsSeen = <String>{};
    WriteBatch batch = _firestore.batch();
    var pending = 0;
    for (final row in result.rows) {
      final subject = matchGroupCSubject(row.subjectName) ?? fallbackSubject;
      if (subjectsSeen.add(subject.id)) {
        await _repo.ensureSubject(
          subjectId: subject.id,
          title: subject.title,
          order: subject.order,
        );
      }
      final pyqSubjectId = pyqSubjectIdFor(subject, row.subjectName);
      final question = splitBilingualText(row.question);
      final options = [for (final option in row.options) splitBilingualText(option)];
      final explanation = splitBilingualText(row.explanation);
      String primary(BilingualText text) =>
          text.marathi.isNotEmpty ? text.marathi : text.english;
      final item = PyqItem(
        id: pyqDocId(row, pyqSubjectId),
        title: '${row.year} • ${row.subjectName} • Q${row.number}',
        subtitle: row.examLabel,
        fileUrl: '',
        order: row.year * 1000 + row.number,
        year: row.year,
        examName: row.examLabel,
        question: primary(question),
        questionEn: question.english,
        answer: row.isCancelled ? 'Cancelled' : primary(options[row.correctIndex]),
        explanation: primary(explanation),
        explanationEn: explanation.english,
        subjectId: pyqSubjectId,
        subject: subject.title,
        options: [for (final option in options) primary(option)],
        optionsEn: [for (final option in options) option.english],
        correctIndex: row.correctIndex,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        source: row.examLabel,
        isFreePreview: isFreePreview,
        isCancelled: row.isCancelled,
        marks: row.marks,
      );
      batch.set(
        _firestore.collection('pyqs').doc(item.id),
        item.toMap(),
        SetOptions(merge: true),
      );
      if (++pending >= 400) {
        await batch.commit();
        batch = _firestore.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();
    return result.rows.length;
  }

  Future<String> importNotes(
    GroupCNotesResult result, {
    required GroupCCrashCourseSubject subject,
    required String chapterTitle,
    required bool isFreePreview,
    int? chapterOrder,
  }) async {
    final id = noteDocId(subject.id, chapterTitle);
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(subject.id)) {
      throw ArgumentError.value(subject.id, 'subject.id', 'Invalid subject ID');
    }
    final placeholders = RegExp(r'__DOCX_IMG_(\d+)__');
    final referenced = <int>{};
    final texts = [
      result.markdown,
      for (final q in result.practice) ...[
        q.question,
        ...q.options,
        q.explanation,
      ],
    ];
    for (final text in texts) {
      for (final match in placeholders.allMatches(text)) {
        final index = int.parse(match.group(1)!);
        if (index >= result.images.length) {
          throw GroupCWordFormatException('Missing extracted image $index.');
        }
        referenced.add(index);
      }
    }
    for (final index in referenced) {
      final image = result.images[index];
      final expectedType = switch (image.extension) {
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => null,
      };
      if (expectedType == null ||
          expectedType != image.contentType ||
          image.bytes.isEmpty) {
        throw GroupCWordFormatException(
          'Invalid extracted image: ${image.fileName}.',
        );
      }
    }
    final urls = <int, String>{};
    for (var index = 0; index < result.images.length; index++) {
      if (!referenced.contains(index)) continue;
      final image = result.images[index];
      final digest = sha256.convert(image.bytes);
      final url = await _storage.uploadBytesAtPath(
        path:
            'group_c_notes/${subject.id}/$id/${index}_$digest.${image.extension}',
        bytes: image.bytes,
        contentType: image.contentType,
        debugLabel: image.fileName,
      );
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        throw StateError('Storage returned an invalid image download URL.');
      }
      urls[index] = url;
    }
    String replaceImages(String text) => text.replaceAllMapped(
      placeholders,
      (match) => urls[int.parse(match.group(1)!)]!,
    );
    final practice = [
      for (final q in result.practice)
        TestQuestion(
          question: replaceImages(q.question),
          options: q.options.map(replaceImages).toList(),
          correctIndex: q.correctIndex,
          explanation: replaceImages(q.explanation),
          subjectId: subject.id,
          subjectTitle: subject.title,
        ),
    ];
    return _repo.saveNote(
      id: id,
      subjectId: subject.id,
      subjectTitle: subject.title,
      subjectOrder: subject.order,
      title: chapterTitle,
      markdown: replaceImages(result.markdown),
      pdfUrl: '',
      pdfFileName: '',
      isFreePreview: isFreePreview,
      chapterTitle: chapterTitle,
      order: chapterOrder,
      practiceQuestions: practice,
    );
  }

  /// Returns the number of practice tests written.
  Future<int> importMcqBank(
    List<GroupCMcq> questions, {
    required GroupCCrashCourseSubject subject,
    required String bankName,
    required int testSize,
    required bool isFreePreview,
    int setNumber = 0,
  }) async {
    final parts = splitMcqIntoTests(questions, testSize);
    for (var i = 0; i < parts.length; i++) {
      final id = mcqTestDocId(subject.id, bankName, i + 1);
      final part = parts[i];
      await _repo.saveMcqTest(
        id: id,
        subjectId: subject.id,
        subjectTitle: subject.title,
        subjectOrder: subject.order,
        isFreePreview: isFreePreview,
        test: TestItem(
          id: id,
          title: '${subject.title} MCQ Practice – $bankName (Part ${i + 1})',
          subtitle: '${part.length} प्रश्न',
          durationSeconds: part.length * 60,
          correctMarks: 1,
          negativeMarks: 0.25,
          order: setNumber * 100 + i + 1,
          examId: kGroupCPrelimsExamId,
          targetGroup: 'groupC',
          subjectId: subject.id,
          courseTestType: 'mcq_bank',
          published: true,
          questions: [
            for (final q in part)
              TestQuestion(
                question: q.question,
                options: q.options,
                correctIndex: q.correctIndex,
                explanation: q.explanation,
                subjectId: subject.id,
                subjectTitle: subject.title,
              ),
          ],
        ),
      );
    }
    return parts.length;
  }
}
