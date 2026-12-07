import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_parsers.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/storage_service.dart';

/// Idempotent Firestore writers for the Group C Word importer. Every document
/// id is derived from the content identity (subject / year / number / file
/// name), so re-uploading the same file overwrites instead of duplicating.
class GroupCWordImporter {
  GroupCWordImporter({
    FirebaseFirestore? firestore,
    CrashCourseRepository? repo,
    StorageService? storage,
  })
    : _firestore = firestore ?? FirebaseFirestore.instance,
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

  static String noteDocId(String subjectId, String chapterKey) =>
      'grpc_note_${subjectId}_${stableDigest(chapterKey.trim().toLowerCase())}';

  static String mcqTestDocId(String subjectId, String bankName, int part) =>
      'grpc_mcq_${subjectId}_'
      '${stableDigest(bankName.trim().toLowerCase(), length: 12)}_p$part';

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
      final item = PyqItem(
        id: pyqDocId(row, pyqSubjectId),
        title: '${row.year} • ${row.subjectName} • Q${row.number}',
        subtitle: row.examLabel,
        fileUrl: '',
        order: row.year * 1000 + row.number,
        year: row.year,
        examName: row.examLabel,
        question: row.question,
        answer: row.isCancelled ? 'Cancelled' : row.options[row.correctIndex],
        explanation: row.explanation,
        subjectId: pyqSubjectId,
        subject: subject.title,
        options: row.options,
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
        throw GroupCWordFormatException('Invalid extracted image: ${image.fileName}.');
      }
    }
    final urls = <int, String>{};
    for (var index = 0; index < result.images.length; index++) {
      if (!referenced.contains(index)) continue;
      final image = result.images[index];
      final digest = sha256.convert(image.bytes);
      final url = await _storage.uploadBytesAtPath(
        path: 'group_c_notes/${subject.id}/$id/${index}_$digest.${image.extension}',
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
