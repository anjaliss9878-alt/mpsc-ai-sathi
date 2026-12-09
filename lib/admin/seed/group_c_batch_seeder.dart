import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_chapter_docx_parser.dart';

class GroupCSeedResult {
  const GroupCSeedResult({required this.created, required this.existing});

  final int created;
  final int existing;
}

class GroupCChapterBundleSeedResult {
  const GroupCChapterBundleSeedResult({
    required this.structureCreated,
    required this.structureExisting,
    required this.notesCreated,
    required this.notesExisting,
    required this.pyqsCreated,
    required this.pyqsExisting,
    required this.mcqsCreated,
    required this.mcqsExisting,
  });

  final int structureCreated;
  final int structureExisting;
  final int notesCreated;
  final int notesExisting;
  final int pyqsCreated;
  final int pyqsExisting;
  final int mcqsCreated;
  final int mcqsExisting;

  int get created =>
      structureCreated + notesCreated + pyqsCreated + mcqsCreated;
  int get existing =>
      structureExisting + notesExisting + pyqsExisting + mcqsExisting;
}

class GroupCMcqImportResult {
  const GroupCMcqImportResult({required this.created, required this.existing});

  final int created;
  final int existing;
}

class GroupCRevisionTestSeedResult {
  const GroupCRevisionTestSeedResult({
    required this.subjectTestsCreated,
    required this.subjectTestsExisting,
    required this.fullLengthTestsCreated,
    required this.fullLengthTestsExisting,
  });

  final int subjectTestsCreated;
  final int subjectTestsExisting;
  final int fullLengthTestsCreated;
  final int fullLengthTestsExisting;
}

class _SeedQuestion {
  const _SeedQuestion(this.id, this.data);

  final String id;
  final Map<String, dynamic> data;
}

/// Imports prepared chapter bundles into the canonical Group C chapter tree.
///
/// Existing notes and equivalent PYQs/MCQs are preserved. IDs are stable
/// across imports; only one importer should run at a time.
Future<GroupCChapterBundleSeedResult> seedGroupCChapterBundles({
  required FirebaseFirestore firestore,
  required Iterable<GroupCChapterBundle> bundles,
  Duration timeout = const Duration(seconds: 30),
}) async {
  if (timeout <= Duration.zero) {
    throw ArgumentError.value(timeout, 'timeout', 'Must be positive.');
  }
  final preparedBundles = bundles.toList(growable: false);
  _validateChapterBundles(preparedBundles);

  final notesRepository = NotesRepository(firestore: firestore);
  final structure = await _withSeedTimeout(
    notesRepository.ensureMpscGroupCPrelimsStructure(),
    timeout,
    'ensuring Group C curriculum structure',
  );
  final mcqRepository = McqRepository(firestore: firestore);
  final pyqRepository = PyqRepository(firestore: firestore);
  var notesCreated = 0;
  var notesExisting = 0;
  var pyqsCreated = 0;
  var pyqsExisting = 0;
  var mcqsCreated = 0;
  var mcqsExisting = 0;

  for (final bundle in preparedBundles) {
    final subject = _groupCSubject(bundle.subjectKey);
    final chapterOrder = subject.topics.indexOf(bundle.chapterTitle);
    final chapterId = groupCPrelimsChapterId(
      subject: subject,
      topicTitle: bundle.chapterTitle,
      order: chapterOrder,
    );

    final noteId = 'group_c_bundle_${chapterId}_notes';
    final noteMap = bundle.note.toMap()
      ..addAll({
        'examId': kGroupCPrelimsExamId,
        'subjectId': subject.id,
        'chapterId': chapterId,
        'topicId': chapterId,
      });
    final note = NoteItem.fromMap(noteMap, noteId);
    final noteCreated = await _withSeedTimeout(
      notesRepository.createIfAbsent(note),
      timeout,
      'importing notes/$noteId',
    );
    if (noteCreated) {
      notesCreated++;
    } else {
      notesExisting++;
    }

    for (var index = 0; index < bundle.pyqs.length; index++) {
      final source = bundle.pyqs[index];
      final id = _chapterPyqId(chapterId, source);
      final data = source.toMap()
        ..addAll({
          'title': source.title.trim().isEmpty
              ? '${bundle.chapterTitle} ${source.year} PYQ'
              : source.title,
          'order': index,
          'examId': kGroupCPrelimsExamId,
          'targetGroup': 'groupC',
          'groupId': 'groupC',
          'subjectId': subject.id,
          'subject': subject.subject.title,
          'chapterId': chapterId,
          'topicId': chapterId,
        });
      final pyq = PyqItem.fromMap(data, id);
      final pyqCreated = await _withSeedTimeout(
        pyqRepository.createIfAbsent(pyq),
        timeout,
        'importing pyqs/$id',
      );
      if (pyqCreated) {
        pyqsCreated++;
      } else {
        pyqsExisting++;
      }
    }

    for (var index = 0; index < bundle.mcqs.length; index++) {
      final source = bundle.mcqs[index];
      final id = _chapterMcqId(chapterId, source);
      final tags = {...source.tags, 'Group C', 'Prelims', 'Practice'}.toList();
      final data = source.toMap()
        ..addAll({
          'setTitle':
              'Group C ${subject.subject.titleEn} — ${bundle.chapterTitle}',
          'subject': subject.subject.title,
          'order': index,
          'tags': tags,
          'examId': kGroupCPrelimsExamId,
          'targetGroup': 'groupC',
          'groupId': 'groupC',
          'subjectId': subject.id,
          'chapterId': chapterId,
          'topicId': chapterId,
        });
      final mcq = McqItem.fromMap(data, id);
      final mcqCreated = await _withSeedTimeout(
        mcqRepository.createIfAbsent(mcq),
        timeout,
        'importing mcqs/$id',
      );
      if (mcqCreated) {
        mcqsCreated++;
      } else {
        mcqsExisting++;
      }
    }
  }

  return GroupCChapterBundleSeedResult(
    structureCreated: structure.created,
    structureExisting: structure.existing,
    notesCreated: notesCreated,
    notesExisting: notesExisting,
    pyqsCreated: pyqsCreated,
    pyqsExisting: pyqsExisting,
    mcqsCreated: mcqsCreated,
    mcqsExisting: mcqsExisting,
  );
}

/// Imports a bulk bilingual subject MCQ file into deterministic chapter IDs.
Future<GroupCMcqImportResult> importGroupCSubjectMcqs({
  required FirebaseFirestore firestore,
  required Iterable<GroupCPreparedMcq> questions,
  Duration timeout = const Duration(minutes: 5),
}) async {
  if (timeout <= Duration.zero) {
    throw ArgumentError.value(timeout, 'timeout', 'Must be positive.');
  }
  final orderByChapter = <String, int>{};
  final items = <McqItem>[];
  for (final record in questions) {
    final subject = _groupCSubject(record.subjectKey);
    final chapterOrder = subject.topics.indexOf(record.chapterTitle);
    if (chapterOrder < 0) {
      throw ArgumentError(
        '"${record.chapterTitle}" is not a chapter under ${record.subjectKey}.',
      );
    }
    if (record.question.trim().isEmpty ||
        record.options.length < 2 ||
        record.correctIndex < 0 ||
        record.correctIndex >= record.options.length ||
        record.explanation.trim().isEmpty) {
      throw ArgumentError(
        'Each bulk MCQ needs a question, options, valid answer, and '
        'explanation (${record.chapterTitle}).',
      );
    }
    final chapterId = groupCPrelimsChapterId(
      subject: subject,
      topicTitle: record.chapterTitle,
      order: chapterOrder,
    );
    final order = orderByChapter.update(
      chapterId,
      (value) => value + 1,
      ifAbsent: () => 0,
    );
    final id = _chapterMcqId(chapterId, record.toMcqItem());
    items.add(
      McqItem(
        id: id,
        setTitle: 'Group C ${subject.subject.titleEn} — ${record.chapterTitle}',
        subject: subject.subject.title,
        difficulty: record.difficulty,
        question: record.question,
        options: record.options,
        correctIndex: record.correctIndex,
        explanation: record.explanation,
        order: order,
        tags: {...record.tags, 'Group C', 'Prelims', 'Practice'}.toList(),
        subjectId: subject.id,
        chapterId: chapterId,
        topicId: chapterId,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
      ),
    );
  }
  final created = await _withSeedTimeout(
    McqRepository(firestore: firestore).createManyIfAbsent(items),
    timeout,
    'importing ${items.length} Group C MCQs',
  );
  return GroupCMcqImportResult(
    created: created,
    existing: items.length - created,
  );
}

/// Seeds the 14 revision slots and three 100-question final mock slots.
Future<GroupCRevisionTestSeedResult> seedGroupCRevisionTests({
  required FirebaseFirestore firestore,
  required Iterable<GroupCRevisionTestBundle> subjectTests,
  required Iterable<TestItem> fullLengthTests,
}) async {
  final preparedSubjectTests = subjectTests.toList(growable: false);
  final preparedFullLengthTests = fullLengthTests.toList(growable: false);
  if (preparedSubjectTests.length != 14) {
    throw ArgumentError('Exactly 14 subject-wise tests are required.');
  }
  if (preparedFullLengthTests.length != 3) {
    throw ArgumentError('Exactly 3 full-length mock tests are required.');
  }
  final tests = <TestItem>[];
  final seenSlots = <String>{};

  for (final bundle in preparedSubjectTests) {
    final subject = _groupCSubject(bundle.subjectKey);
    final revisionSubject = kGroupCRevisionSubjects.firstWhere(
      (item) => item.subjectKey == bundle.subjectKey,
      orElse: () => throw ArgumentError(
        '${bundle.subjectKey} is not a Mission 24 Jan revision subject.',
      ),
    );
    if (bundle.testNumber < 1 || bundle.testNumber > 2) {
      throw ArgumentError('Subject-wise test numbers must be 1 or 2.');
    }
    final slot = groupCRevisionCourseSlotId(revisionSubject, bundle.testNumber);
    if (!seenSlots.add(slot)) {
      throw ArgumentError('Duplicate subject test slot: $slot.');
    }
    if (bundle.test.questions.isEmpty) {
      throw ArgumentError(
        'Subject test ${bundle.test.title} has no questions.',
      );
    }
    final includedSubjectKeys = bundle.subjectKey == 'ankganit'
        ? const {'ankganit', 'buddhibatta'}
        : {bundle.subjectKey};
    final questions = <TestQuestion>[];
    for (final question in bundle.test.questions) {
      final questionSubject = question.subjectId.isEmpty
          ? subject
          : _groupCSubjectById(question.subjectId);
      if (!includedSubjectKeys.contains(questionSubject.subjectKey)) {
        throw ArgumentError(
          'Question "${question.question}" is not tagged to '
          '${bundle.subjectKey}.',
        );
      }
      final chapterId = question.chapterId.isNotEmpty
          ? question.chapterId
          : bundle.test.chapterId;
      if (chapterId.isEmpty || !_isGroupCChapter(questionSubject, chapterId)) {
        throw ArgumentError(
          'Question "${question.question}" needs a valid Group C chapterId.',
        );
      }
      questions.add(
        TestQuestion(
          question: question.question,
          options: question.options,
          correctIndex: question.correctIndex,
          explanation: question.explanation,
          subjectId: questionSubject.id,
          subjectTitle: question.subjectTitle.isNotEmpty
              ? question.subjectTitle
              : questionSubject.subject.titleEn,
          chapterId: chapterId,
        ),
      );
    }
    tests.add(
      bundle.test.copyWith(
        id: '${kGroupCRevisionCourseId}_${bundle.subjectKey}_test_${bundle.testNumber}',
        title: bundle.test.title.trim().isEmpty
            ? '${subject.subject.titleEn} — Subject Test ${bundle.testNumber}'
            : bundle.test.title,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        subjectId: subject.id,
        courseSlotId: slot,
        courseTestType: 'subject',
        questions: questions,
      ),
    );
  }
  if (seenSlots.length != 14) {
    throw ArgumentError('Every revision subject needs two subject tests.');
  }

  for (var index = 0; index < preparedFullLengthTests.length; index++) {
    final source = preparedFullLengthTests[index];
    if (source.questions.length != 100 || source.durationSeconds != 3600) {
      throw ArgumentError(
        'Full-length mock ${index + 1} must contain 100 questions and last '
        '60 minutes.',
      );
    }
    final normalizedQuestions = <TestQuestion>[];
    for (final question in source.questions) {
      if (question.subjectId.isEmpty || question.chapterId.isEmpty) {
        throw ArgumentError(
          'Every full-length question needs subjectId and chapterId metadata '
          'for breakdown and weakness tracking.',
        );
      }
      final subject = _groupCSubjectById(question.subjectId);
      if (!_isGroupCChapter(subject, question.chapterId)) {
        throw ArgumentError(
          'Question "${question.question}" has a chapterId that does not '
          'belong to ${question.subjectId}.',
        );
      }
      normalizedQuestions.add(
        TestQuestion(
          question: question.question,
          options: question.options,
          correctIndex: question.correctIndex,
          explanation: question.explanation,
          subjectId: subject.id,
          subjectTitle: question.subjectTitle.isNotEmpty
              ? question.subjectTitle
              : subject.subject.titleEn,
          chapterId: question.chapterId,
        ),
      );
    }
    tests.add(
      source.copyWith(
        id: 'group_c_full_length_mock_${index + 1}',
        title: source.title.trim().isEmpty
            ? 'MPSC Group C Full-Length Mock ${index + 1}'
            : source.title,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        courseSlotId: 'mpsc_group_c_full_length_mock_${index + 1}',
        courseTestType: 'full_length',
        questions: normalizedQuestions,
      ),
    );
  }

  var subjectCreated = 0;
  var fullLengthCreated = 0;
  final repository = TestRepository(firestore: firestore);
  for (var index = 0; index < tests.length; index++) {
    final created = await repository.createIfAbsent(tests[index]);
    if (created) {
      if (index < 14) {
        subjectCreated++;
      } else {
        fullLengthCreated++;
      }
    }
  }
  return GroupCRevisionTestSeedResult(
    subjectTestsCreated: subjectCreated,
    subjectTestsExisting: 14 - subjectCreated,
    fullLengthTestsCreated: fullLengthCreated,
    fullLengthTestsExisting: 3 - fullLengthCreated,
  );
}

void _validateChapterBundles(List<GroupCChapterBundle> bundles) {
  final chapterKeys = <String>{};
  for (final bundle in bundles) {
    final subject = _groupCSubject(bundle.subjectKey);
    if (!subject.topics.contains(bundle.chapterTitle)) {
      throw ArgumentError(
        '"${bundle.chapterTitle}" is not a chapter under ${bundle.subjectKey}.',
      );
    }
    final chapterKey = '${bundle.subjectKey}\u0000${bundle.chapterTitle}';
    if (!chapterKeys.add(chapterKey)) {
      throw ArgumentError(
        'Duplicate Group C chapter bundle: ${bundle.subjectKey} / '
        '${bundle.chapterTitle}.',
      );
    }
    final note = bundle.note;
    if (note.contentMarkdown.trim().isEmpty &&
        note.description.trim().isEmpty &&
        note.importantPoints.isEmpty &&
        note.revisionSummary.isEmpty &&
        note.attachments.isEmpty &&
        note.pdfStructuredBlocks.isEmpty &&
        note.pdfUrl.trim().isEmpty) {
      throw ArgumentError(
        'The ${bundle.chapterTitle} chapter bundle must contain notes.',
      );
    }
    for (final pyq in bundle.pyqs) {
      if (pyq.year == null ||
          pyq.question.trim().isEmpty ||
          pyq.explanation.trim().isEmpty) {
        throw ArgumentError(
          'Each PYQ in ${bundle.chapterTitle} needs a year, question, '
          'and explanation.',
        );
      }
    }
    for (final mcq in bundle.mcqs) {
      if (mcq.question.trim().isEmpty ||
          mcq.options.length < 2 ||
          mcq.correctIndex < 0 ||
          mcq.correctIndex >= mcq.options.length) {
        throw ArgumentError(
          'Each MCQ in ${bundle.chapterTitle} needs a question, options, '
          'and valid correct answer.',
        );
      }
    }
  }
}

GroupCPrelimsSubjectData _groupCSubject(String subjectKey) {
  for (final subject in mpscGroupCPrelimsSubjects) {
    if (subject.subjectKey == subjectKey) return subject;
  }
  throw ArgumentError.value(
    subjectKey,
    'subjectKey',
    'Unknown Group C subject',
  );
}

GroupCPrelimsSubjectData _groupCSubjectById(String subjectId) {
  for (final subject in mpscGroupCPrelimsSubjects) {
    if (subject.id == subjectId) return subject;
  }
  throw ArgumentError.value(subjectId, 'subjectId', 'Unknown Group C subject.');
}

bool _isGroupCChapter(GroupCPrelimsSubjectData subject, String chapterId) {
  for (var index = 0; index < subject.topics.length; index++) {
    if (groupCPrelimsChapterId(
          subject: subject,
          topicTitle: subject.topics[index],
          order: index,
        ) ==
        chapterId) {
      return true;
    }
  }
  return false;
}

String _chapterPyqId(String chapterId, PyqItem item) {
  final identity = jsonEncode([
    item.year,
    item.examName.trim().toLowerCase(),
    _normalizeBundleText(item.question),
  ]);
  return 'group_c_bundle_${chapterId}_pyq_${_stableDigest(identity)}';
}

String _chapterMcqId(String chapterId, McqItem item) {
  final identity = jsonEncode([
    _normalizeBundleText(item.question),
    item.options.map(_normalizeBundleText).toList(),
  ]);
  return 'group_c_bundle_${chapterId}_mcq_${_stableDigest(identity)}';
}

String _normalizeBundleText(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

String _stableDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString().substring(0, 20);

/// Seeds the Group C Prelims curriculum and linked practice set.
///
/// Existing starter IDs are reused and migrated to the Group C exam. Existing
/// authored fields are preserved. Run only one importer at a time: reads and
/// writes are not transactional, and a timeout does not cancel a write.
Future<GroupCSeedResult> seedGroupCStarterContent({
  required FirebaseFirestore firestore,
  Duration timeout = const Duration(seconds: 30),
}) async {
  if (timeout <= Duration.zero) {
    throw ArgumentError.value(timeout, 'timeout', 'Must be positive.');
  }

  final structure = await NotesRepository(
    firestore: firestore,
  ).ensureMpscGroupCPrelimsStructure();
  final questions = _practiceQuestions();
  final missing = <_SeedQuestion>[];
  final metadataUpdates = <_SeedQuestion>[];
  for (final question in questions) {
    final ref = firestore.collection('mcqs').doc(question.id);
    final snapshot = await _withSeedTimeout(
      ref.get(const GetOptions(source: Source.server)),
      timeout,
      'checking mcqs/${question.id}',
    );
    if (!snapshot.exists) {
      missing.add(question);
    } else if (snapshot.data()?['examId'] != kGroupCPrelimsExamId) {
      metadataUpdates.add(
        _SeedQuestion(question.id, {'examId': kGroupCPrelimsExamId}),
      );
    }
  }

  final writes = [...missing, ...metadataUpdates];
  const batchSize = 10;
  var committed = 0;
  for (var start = 0; start < writes.length; start += batchSize) {
    final batch = firestore.batch();
    final end = (start + batchSize).clamp(0, writes.length);
    for (final question in writes.sublist(start, end)) {
      batch.set(
        firestore.collection('mcqs').doc(question.id),
        question.data,
        SetOptions(merge: true),
      );
    }
    try {
      await _withSeedTimeout(
        batch.commit(),
        timeout,
        'committing batch ${start ~/ batchSize + 1}; '
        '$committed earlier documents were committed',
      );
    } on FirebaseException catch (error) {
      throw FirebaseException(
        plugin: error.plugin,
        code: error.code,
        message:
            'Batch ${start ~/ batchSize + 1} failed after $committed '
            'earlier documents were committed: ${error.message}',
      );
    }
    committed += end - start;
  }

  return GroupCSeedResult(
    created: structure.created + missing.length,
    existing: structure.existing + questions.length - missing.length,
  );
}

Future<T> _withSeedTimeout<T>(
  Future<T> operation,
  Duration timeout,
  String description,
) {
  return operation.timeout(
    timeout,
    onTimeout: () => throw TimeoutException(
      'Timed out $description. A write may still complete; check Firestore '
      'before retrying, and do not run concurrent imports.',
      timeout,
    ),
  );
}

List<_SeedQuestion> _practiceQuestions() {
  final questionOrders = <String, int>{};
  return [
    for (final question in mpscGroupCPrelimsQuestions)
      _buildQuestion(question, questionOrders),
  ];
}

/// Removes only unchanged, identifiable starter questions. Structure IDs are
/// deliberately excluded because imported and authored content can use them.
Future<int> clearUnchangedGroupCStarterQuestions({
  required FirebaseFirestore firestore,
}) async {
  var deleted = 0;
  for (final seed in _practiceQuestions()) {
    final ref = firestore.collection('mcqs').doc(seed.id);
    final removed = await firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null) return false;
      final actual = Map<String, dynamic>.from(data)..remove('updatedAt');
      final expected = Map<String, dynamic>.from(seed.data)
        ..remove('updatedAt');
      if (actual.length != expected.length ||
          expected.keys.any(
            (key) =>
                !actual.containsKey(key) ||
                jsonEncode(actual[key]) != jsonEncode(expected[key]),
          )) {
        return false;
      }
      transaction.delete(ref);
      return true;
    });
    if (removed) deleted++;
  }
  return deleted;
}

_SeedQuestion _buildQuestion(
  GroupCPrelimsQuestionData question,
  Map<String, int> questionOrders,
) {
  final seed = mpscGroupCPrelimsSubjects.firstWhere(
    (subject) => subject.subjectKey == question.subjectKey,
  );
  final topicIndex = seed.topics.indexOf(question.topicTitle);
  if (topicIndex < 0) {
    throw StateError(
      'Group C question topic "${question.topicTitle}" is missing from '
      '${seed.subjectKey}.',
    );
  }
  final chapterId = groupCPrelimsChapterId(
    subject: seed,
    topicTitle: question.topicTitle,
    order: topicIndex,
  );
  final order = questionOrders.update(
    question.subjectKey,
    (current) => current + 1,
    ifAbsent: () => 0,
  );
  final id = '${chapterId}_mcq_${order + 1}';
  return _SeedQuestion(
    id,
    McqItem(
      id: id,
      setTitle: 'Group C ${seed.subject.titleEn} — सराव',
      subject: seed.subject.title,
      difficulty: 'Easy',
      question: question.question,
      options: question.options,
      correctIndex: question.correctIndex,
      explanation: question.explanation,
      order: order,
      subjectId: seed.id,
      chapterId: chapterId,
      topicId: chapterId,
      examId: kGroupCPrelimsExamId,
      targetGroup: 'groupC',
      tags: const ['Group C', 'Prelims', 'Practice'],
    ).toMap(),
  );
}
