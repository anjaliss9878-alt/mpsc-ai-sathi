import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';

class MistakeBookItem {
  const MistakeBookItem({
    required this.questionId,
    required this.questionText,
    required this.options,
    required this.correctIndex,
    required this.lastSelectedIndex,
    required this.explanation,
    this.questionEn = '',
    this.optionsEn = const [],
    this.explanationEn = '',
    required this.subjectId,
    required this.subjectName,
    required this.examYear,
    required this.status,
    required this.mistakeCount,
    required this.isMastered,
  });

  final String questionId;
  final String questionText;
  final List<String> options;
  final int correctIndex;
  final int? lastSelectedIndex;
  final String explanation;
  final String questionEn;
  final List<String> optionsEn;
  final String explanationEn;
  final String subjectId;
  final String subjectName;
  final int? examYear;
  final String status;
  final int mistakeCount;
  final bool isMastered;

  factory MistakeBookItem.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return MistakeBookItem(
      questionId: doc.id,
      questionText: data['questionText'] as String,
      options: List<String>.from(data['options'] as List),
      correctIndex: (data['correctIndex'] as num).toInt(),
      lastSelectedIndex: (data['lastSelectedIndex'] as num?)?.toInt(),
      explanation: data['explanation'] as String? ?? '',
      questionEn: data['questionEn'] as String? ?? '',
      optionsEn: (data['optionsEn'] is List)
          ? List<String>.from(data['optionsEn'] as List)
          : const <String>[],
      explanationEn: data['explanationEn'] as String? ?? '',
      subjectId: data['subjectId'] as String? ?? '',
      subjectName: data['subjectName'] as String? ?? '',
      examYear: (data['examYear'] as num?)?.toInt(),
      status: data['status'] as String,
      mistakeCount: (data['mistakeCount'] as num).toInt(),
      isMastered: data['isMastered'] == true,
    );
  }
}

String mistakeQuestionId(QuestionResult question) {
  String normalize(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');
  final options = question.options.map(normalize).toList()..sort();
  return sha256.convert(utf8.encode(jsonEncode([
    normalize(question.question),
    options,
  ]))).toString();
}

String canonicalMistakeSubject(String subjectId, String subjectName) {
  final text = '$subjectId $subjectName'.toLowerCase();
  final names = <String, List<String>>{
    'History': ['history', 'itihas', 'इतिहास'],
    'Geography': ['geography', 'bhugol', 'भूगोल'],
    'Polity': ['polity', 'rajyashastra', 'राज्यशास्त्र'],
    'Economy': ['econom', 'arthavyavastha', 'अर्थव्यवस्था', 'अर्थशास्त्र'],
    'Science': ['science', 'vigyan', 'विज्ञान'],
    'Math & Reasoning': ['math', 'reasoning', 'aptitude', 'ankganit', 'buddhibatta', 'गणित', 'बुद्धिमत्ता'],
    'Current Affairs': ['current', 'chalu', 'चालू घडामोडी'],
  };
  for (final entry in names.entries) {
    if (entry.value.any(text.contains)) return entry.key;
  }
  return '';
}

class MistakeBookRepository {
  MistakeBookRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _items(String uid) =>
      _db.collection('students').doc(uid).collection('mistakeBook');

  Stream<List<MistakeBookItem>> watch(String uid) =>
      _items(uid).snapshots().map((snapshot) =>
          snapshot.docs.map(MistakeBookItem.fromDocument).toList());

  /// Each chunk has a transactional marker so retries do not count twice.
  Future<void> recordAttempt(
    String uid,
    String attemptId,
    List<QuestionResult> results, {
    required Map<String, dynamic> attemptData,
    String subjectId = '',
  }) async {
    final missed = <String, QuestionResult>{};
    for (final question in results) {
      if (question.isCorrect) continue;
      if (question.question.trim().isEmpty ||
          question.options.isEmpty ||
          question.correctIndex < 0 ||
          question.correctIndex >= question.options.length ||
          (question.selectedIndex != null &&
              (question.selectedIndex! < 0 || question.selectedIndex! >= question.options.length))) {
        throw FormatException('Cannot save a mistake with invalid question or answer data.');
      }
      missed[mistakeQuestionId(question)] = question;
    }
    final entries = missed.entries.toList();
    final attempt = _db.collection('students').doc(uid)
        .collection('testAttempts').doc(attemptId);
    if (entries.isEmpty) {
      await attempt.set(attemptData);
      return;
    }
    const chunkSize = 200;
    for (var start = 0; start < entries.length; start += chunkSize) {
      final chunk = entries.skip(start).take(chunkSize).toList();
      final marker = attempt.collection('mistakeBookChunks').doc('${start ~/ chunkSize}');
      await _db.runTransaction((transaction) async {
        if ((await transaction.get(marker)).exists) return;
        final previous = await Future.wait([
          for (final entry in chunk)
            transaction.get(_items(uid).doc(entry.key)),
        ]);
        if (start == 0) transaction.set(attempt, attemptData);
        for (var index = 0; index < chunk.length; index++) {
          final entry = chunk[index];
          final q = entry.value;
          final old = previous[index].data();
          final resolvedSubjectId = q.subjectId.isNotEmpty
              ? q.subjectId
              : (subjectId.isNotEmpty ? subjectId : (old?['subjectId'] as String? ?? ''));
          final resolvedSubjectName = q.subjectTitle.isNotEmpty
              ? q.subjectTitle
              : (old?['subjectName'] as String? ?? canonicalMistakeSubject(resolvedSubjectId, ''));
          transaction.set(_items(uid).doc(entry.key), {
            'questionId': entry.key,
            'questionText': q.question,
            'options': q.options,
            'correctIndex': q.correctIndex,
            'lastSelectedIndex': q.selectedIndex,
            'explanation': q.explanation?.isNotEmpty == true ? q.explanation : (old?['explanation'] ?? ''),
            'questionEn': q.questionEn,
            'optionsEn': q.optionsEn,
            'explanationEn': q.explanationEn,
            'subjectId': resolvedSubjectId,
            'subjectName': resolvedSubjectName,
            'examYear': q.examYear ?? old?['examYear'],
            'status': q.isAttempted ? 'wrong' : 'skipped',
            'mistakeCount': ((old?['mistakeCount'] as num?)?.toInt() ?? 0) + 1,
            'isMastered': false,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
        transaction.set(marker, {'recordedAt': FieldValue.serverTimestamp()});
      });
    }
  }

  Future<void> revise(String uid, MistakeBookItem item, int? selectedIndex) async {
    if (selectedIndex != null &&
        (selectedIndex < 0 || selectedIndex >= item.options.length)) {
      throw RangeError.index(selectedIndex, item.options);
    }
    final reference = _items(uid).doc(item.questionId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      final data = snapshot.data();
      if (data == null) throw StateError('This mistake no longer exists.');
      if (data['mistakeCount'] != item.mistakeCount) {
        throw StateError('This question changed. Reopen it and try again.');
      }
      final correct = selectedIndex == item.correctIndex;
      transaction.update(reference, {
        'lastSelectedIndex': selectedIndex,
        if (!correct) 'status': selectedIndex == null ? 'skipped' : 'wrong',
        if (!correct) 'mistakeCount': item.mistakeCount + 1,
        'isMastered': correct,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
