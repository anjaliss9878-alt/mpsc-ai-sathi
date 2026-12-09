import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pdf_content_block.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_b_structure.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_b_chapters.dart';
import 'package:mpsc_combine_ai/data/subject_notes_data.dart';
import 'package:mpsc_combine_ai/data/student_curriculum.dart';
import 'package:mpsc_combine_ai/utils/firestore_payload.dart';
import 'package:mpsc_combine_ai/utils/json_list.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/stream_combine.dart';

class GroupCPrelimsStructureResult {
  const GroupCPrelimsStructureResult({
    required this.exam,
    required this.created,
    required this.existing,
  });

  final ExamItem exam;
  final int created;
  final int existing;
}

/// Reads/writes the Subjects → Chapters → Notes hierarchy in Firestore:
/// `subjects/{id}`, `chapters/{id}` (with `subjectId`), `notes/{id}` (with
/// `subjectId` + `chapterId`).
///
/// Shared by both the student-facing Notes screens (read-only streams) and
/// the Admin Panel (full CRUD) — content updated from the Admin Panel is
/// picked up instantly by any open student screen via `.snapshots()`.
class NotesRepository {
  NotesRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _groupCCourse = CrashCourseRepository(
        firestore: firestore ?? FirebaseFirestore.instance,
      );

  final FirebaseFirestore _firestore;
  final CrashCourseRepository _groupCCourse;

  FirebaseFirestore get firestore => _firestore;

  static const String subjectsCollection = 'subjects';
  static const String chaptersCollection = 'chapters';
  static const String notesCollection = 'notes';
  static const String examsCollection = 'exams';

  CollectionReference<Map<String, dynamic>> get _subjectsRef =>
      _firestore.collection(subjectsCollection);
  CollectionReference<Map<String, dynamic>> get _chaptersRef =>
      _firestore.collection(chaptersCollection);
  CollectionReference<Map<String, dynamic>> get _notesRef =>
      _firestore.collection(notesCollection);
  CollectionReference<Map<String, dynamic>> get _examsRef =>
      _firestore.collection(examsCollection);

  // ── Exams ─────────────────────────────────────────────────────────────

  Stream<List<ExamItem>> watchExams() {
    return Stream.multi((controller) {
      final sub = _examsRef.snapshots().listen(
        (snap) {
          final exams =
              snap.docs.map((d) => ExamItem.fromMap(d.data(), d.id)).toList()
                ..sort((a, b) => a.order.compareTo(b.order));
          controller.add(exams.isEmpty ? [ExamItem.groupBCombined()] : exams);
        },
        onError: (Object error, StackTrace stack) {
          if (error is FirebaseException && error.code == 'permission-denied') {
            controller.add([ExamItem.groupBCombined()]);
          } else {
            controller.addError(error, stack);
          }
        },
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  /// Reads `exams`. If the collection list is denied (stale deployed rules
  /// without `match /exams/{examId}`), falls back to the Group B Combined
  /// exam so Notes / Content Index still load.
  Future<List<ExamItem>> getExamsOnce() async {
    try {
      final snap = await _examsRef.get();
      final exams =
          snap.docs.map((d) => ExamItem.fromMap(d.data(), d.id)).toList()
            ..sort((a, b) => a.order.compareTo(b.order));
      if (exams.isNotEmpty) return exams;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    return [await ensureDefaultExam()];
  }

  Future<ExamItem> ensureDefaultExam() async {
    final exam = ExamItem.mpscCombine();
    var result = exam;
    try {
      final snap = await _examsRef.doc(kDefaultExamId).get();
      if (snap.exists && snap.data() != null) {
        result = ExamItem.fromMap(snap.data()!, snap.id);
      } else {
        await _examsRef.doc(exam.id).set(exam.toMap(), SetOptions(merge: true));
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    await ensureMpscGroupBCombinedStructure();
    return result;
  }

  /// Exam + subject + grouping-chapter level (no topics). Idempotent by id.
  Future<ExamItem> ensureMpscGroupBCombinedStructure() async {
    final exam = ExamItem.groupBCombined();
    try {
      await _examsRef.doc(exam.id).set(exam.toMap(), SetOptions(merge: true));
      for (final subject in mpscGroupBCombinedSubjects()) {
        await upsertSubjectById(subject);
      }
      for (final chapter in mpscGroupBCombinedChapters()) {
        await upsertChapterById(chapter);
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    final snap = await _examsRef.doc(exam.id).get();
    if (snap.exists && snap.data() != null) {
      return ExamItem.fromMap(snap.data()!, snap.id);
    }
    return exam;
  }

  /// Seeds the isolated Group C Prelims exam and its subject/topic structure.
  /// Existing starter documents are reused by ID; only their exam metadata is
  /// migrated so authored titles and content remain untouched.
  Future<GroupCPrelimsStructureResult>
  ensureMpscGroupCPrelimsStructure() async {
    final exam = ExamItem.groupCPrelims();
    final examRef = _examsRef.doc(exam.id);
    final examSnap = await examRef.get();
    var created = 0;
    var existing = 0;
    if (!examSnap.exists) {
      await examRef.set(exam.toMap(), SetOptions(merge: true));
      created++;
    } else {
      existing++;
    }

    for (var i = 0; i < mpscGroupCPrelimsSubjects.length; i++) {
      final seed = mpscGroupCPrelimsSubjects[i];
      final catalog = seed.subject;
      final subject = SubjectItem(
        id: seed.id,
        title: catalog.title,
        subtitle: 'MPSC Combine Group C Prelims',
        iconName: seed.iconName,
        order: i,
        slug: seed.slug,
        nameEn: catalog.titleEn,
        examId: kGroupCPrelimsExamId,
        stageId: kExamStagePrelims,
        paperId: kGroupCPrelimsPaper,
        published: true,
      );
      final subjectRef = _subjectsRef.doc(subject.id);
      final subjectSnap = await subjectRef.get();
      if (subjectSnap.exists) {
        existing++;
        await subjectRef.set({
          'examId': kGroupCPrelimsExamId,
          'stageId': kExamStagePrelims,
          'paperId': kGroupCPrelimsPaper,
        }, SetOptions(merge: true));
      } else {
        created++;
        await subjectRef.set(subject.toMap(), SetOptions(merge: true));
      }

      for (var j = 0; j < seed.topics.length; j++) {
        final title = seed.topics[j];
        final chapterId = groupCPrelimsChapterId(
          subject: seed,
          topicTitle: title,
          order: j,
        );
        final chapterRef = _chaptersRef.doc(chapterId);
        final chapterSnap = await chapterRef.get();
        if (chapterSnap.exists) {
          existing++;
          await chapterRef.set({
            'examId': kGroupCPrelimsExamId,
          }, SetOptions(merge: true));
        } else {
          created++;
          await chapterRef.set(
            ChapterItem(
              id: chapterId,
              subjectId: subject.id,
              title: title,
              order: j,
              slug: topicSlug(seed.slug, title, j),
              examId: kGroupCPrelimsExamId,
              tags: [catalog.titleEn, 'Group C'],
            ).toMap(),
            SetOptions(merge: true),
          );
        }
      }
    }

    final savedExam = await examRef.get();
    if (savedExam.exists && savedExam.data() != null) {
      return GroupCPrelimsStructureResult(
        exam: ExamItem.fromMap(savedExam.data()!, savedExam.id),
        created: created,
        existing: existing,
      );
    }
    return GroupCPrelimsStructureResult(
      exam: exam,
      created: created,
      existing: existing,
    );
  }

  Future<String> upsertSubjectById(SubjectItem subject) async {
    if (subject.id.isEmpty) return addSubject(subject);
    final snap = await _subjectsRef.doc(subject.id).get();
    if (!snap.exists || snap.data() == null) {
      final data = subject.toMap();
      data['published'] = subject.published;
      data['order'] = subject.order;
      await _subjectsRef.doc(subject.id).set(data, SetOptions(merge: true));
      return subject.id;
    }
    final existing = SubjectItem.fromMap(snap.data()!, snap.id);
    await updateSubject(
      SubjectItem(
        id: existing.id,
        title: subject.title,
        subtitle: subject.subtitle,
        iconName: subject.iconName,
        order: subject.order,
        imageUrl: subject.imageUrl.isNotEmpty
            ? subject.imageUrl
            : existing.imageUrl,
        slug: subject.slug,
        nameEn: subject.nameEn,
        examId: subject.examId,
        stageId: subject.stageId,
        paperId: subject.paperId,
        published: subject.published,
      ),
    );
    return existing.id;
  }

  Future<String> upsertChapterById(ChapterItem chapter) async {
    if (chapter.id.isEmpty) return upsertChapterBySlug(chapter);
    final snap = await _chaptersRef.doc(chapter.id).get();
    if (!snap.exists || snap.data() == null) {
      await _chaptersRef
          .doc(chapter.id)
          .set(chapter.toMap(), SetOptions(merge: true));
      return chapter.id;
    }
    final existing = ChapterItem.fromMap(snap.data()!, snap.id);
    await updateChapter(
      ChapterItem(
        id: existing.id,
        subjectId: chapter.subjectId,
        title: chapter.title,
        order: chapter.order,
        estimatedStudyMinutes: chapter.estimatedStudyMinutes > 0
            ? chapter.estimatedStudyMinutes
            : existing.estimatedStudyMinutes,
        description: chapter.description.isNotEmpty
            ? chapter.description
            : existing.description,
        slug: chapter.slug,
        titleEn: chapter.titleEn.isNotEmpty
            ? chapter.titleEn
            : existing.titleEn,
        examId: chapter.examId.isNotEmpty ? chapter.examId : existing.examId,
        parentChapterId: existing.parentChapterId.isNotEmpty
            ? existing.parentChapterId
            : chapter.parentChapterId,
        nodeType: chapter.nodeType.isNotEmpty
            ? chapter.nodeType
            : existing.nodeType,
        published: chapter.published,
        tags: chapter.tags.isNotEmpty ? chapter.tags : existing.tags,
        thumbnailUrl: existing.thumbnailUrl.isNotEmpty
            ? existing.thumbnailUrl
            : chapter.thumbnailUrl,
        pdfUrl: existing.pdfUrl.isNotEmpty ? existing.pdfUrl : chapter.pdfUrl,
        aiSummary: existing.aiSummary.isNotEmpty
            ? existing.aiSummary
            : chapter.aiSummary,
        revisionNotes: existing.revisionNotes.isNotEmpty
            ? existing.revisionNotes
            : chapter.revisionNotes,
        classroomLessonId: existing.classroomLessonId.isNotEmpty
            ? existing.classroomLessonId
            : chapter.classroomLessonId,
      ),
    );
    return existing.id;
  }

  Future<String> addExam(ExamItem exam) async {
    final data = exam.toMap();
    if (exam.id.isNotEmpty) {
      await _examsRef.doc(exam.id).set(data, SetOptions(merge: true));
      return exam.id;
    }
    final doc = await _examsRef.add(data);
    return doc.id;
  }

  Future<void> updateExam(ExamItem exam) async {
    await _examsRef.doc(exam.id).set(exam.toMap(), SetOptions(merge: true));
  }

  // ── Subjects ──────────────────────────────────────────────────────────

  /// Admin: all subjects from `subjects` (same collection students read).
  ///
  /// Uses a plain collection snapshot + client-side sort (same pattern as
  /// [watchChapters]). Firestore `orderBy('order')` **excludes** documents
  /// that are missing the `order` field, which made Admin/student lists look
  /// empty after console imports or older writes.
  Stream<List<SubjectItem>> watchSubjects() {
    return _subjectsRef.snapshots().map(_mapSubjectsSnapshot);
  }

  /// Student: published subjects only from the same `subjects` collection.
  /// When [examId] is non-empty, only published subjects belonging to that exam
  /// are returned. When omitted or empty, all published subjects are returned.
  ///
  /// Strategy (works with both current and legacy deployed rules):
  /// 1. Prefer a full-collection listen + client `published` filter — this
  ///    also surfaces docs that omit `published` (treated as published).
  /// 2. If that listen is denied (legacy rules gating list queries on
  ///    `published == true`), fall back to an equality query that satisfies
  ///    those rules. Admin writes always set `published` as a bool.
  Stream<List<SubjectItem>> watchPublishedSubjects({String? examId}) {
    if (examId == kGroupCPrelimsExamId) return _watchGroupCSubjects();
    return Stream.multi((controller) {
      StreamSubscription<List<SubjectItem>>? sub;
      var usingFallback = false;

      bool filterSubject(SubjectItem s) {
        if (!s.published) return false;
        if (examId == null || examId.isEmpty) return true;
        return subjectBelongsToExam(s, examId);
      }

      void listenFallback() {
        usingFallback = true;
        sub = _subjectsRef
            .where('published', isEqualTo: true)
            .snapshots()
            .map(_mapSubjectsSnapshot)
            .listen(
              (all) => controller.add(all.where(filterSubject).toList()),
              onError: controller.addError,
              onDone: controller.close,
            );
      }

      sub = watchSubjects().listen(
        (all) => controller.add(all.where(filterSubject).toList()),
        onError: (Object error, StackTrace stackTrace) {
          if (usingFallback) {
            controller.addError(error, stackTrace);
            return;
          }
          sub?.cancel();
          listenFallback();
        },
        onDone: () {
          if (!usingFallback) controller.close();
        },
      );

      controller.onCancel = () async {
        await sub?.cancel();
      };
    });
  }

  Stream<List<SubjectItem>> _watchGroupCSubjects() => combineLatest2(
    _subjectsRef.snapshots(),
    _groupCCourse.subjects(),
    (rootSnapshot, courseSubjects) {
      final subjects = <String, SubjectItem>{};
      for (final document in rootSnapshot.docs) {
        final data = document.data();
        if (data['published'] == false ||
            !_isGroupCSubjectData(document.id, data)) {
          continue;
        }
        final parsed = SubjectItem.fromMap(data, document.id);
        final titleMr = (data['nameMr'] as String?)?.trim().isNotEmpty == true
            ? (data['nameMr'] as String).trim()
            : (data['titleMr'] as String?)?.trim().isNotEmpty == true
            ? (data['titleMr'] as String).trim()
            : parsed.title;
        final titleEn = (data['nameEn'] as String?)?.trim().isNotEmpty == true
            ? (data['nameEn'] as String).trim()
            : (data['titleEn'] as String?)?.trim().isNotEmpty == true
            ? (data['titleEn'] as String).trim()
            : parsed.nameEn;
        final courseSubject = _groupCCourseSubjectFor(
          document.id,
          [
            data['title'],
            data['nameMr'],
            data['titleMr'],
            data['nameEn'],
            data['titleEn'],
          ].whereType<String>().join(' '),
        );
        final id = courseSubject?.pyqSubjectIds.first ?? document.id;
        subjects[id] = _groupCSubject(
          id: id,
          title: titleMr,
          subtitle: parsed.subtitle,
          iconName: parsed.iconName,
          order: parsed.order,
          imageUrl: parsed.imageUrl,
          slug: parsed.slug,
          nameEn: titleEn,
          isFreeDemo: parsed.isFreeDemo,
          stageId: parsed.stageId,
          paperId: parsed.paperId,
        );
      }
      for (final uploaded in courseSubjects) {
        if (!uploaded.isStudentVisible) continue;
        final source = _groupCCourseSubjectFor(
          uploaded.id,
          '${uploaded.title} ${uploaded.nameMr} ${uploaded.nameEn}',
        );
        if (source == null) continue;
        final id = source.pyqSubjectIds.first;
        final curriculumData = _groupCCurriculumDataFor(source);
        final curriculum = curriculumData?.subject;
        final isAptitude = source.id == 'aptitude';
        subjects.putIfAbsent(
          id,
          () => _groupCSubject(
            id: id,
            title: uploaded.nameMr.isNotEmpty
                ? uploaded.nameMr
                : isAptitude
                ? 'अंकगणित / बुद्धिमत्ता'
                : curriculum?.title ?? uploaded.title,
            subtitle: uploaded.subtitle.isNotEmpty
                ? uploaded.subtitle
                : curriculum?.subtitle ?? '',
            iconName: uploaded.iconName == 'menu_book' && curriculumData != null
                ? curriculumData.iconName
                : uploaded.iconName,
            order: uploaded.order,
            imageUrl: uploaded.imageUrl,
            slug: uploaded.slug,
            nameEn: uploaded.nameEn.isNotEmpty
                ? uploaded.nameEn
                : isAptitude
                ? 'Maths / Reasoning'
                : curriculum?.titleEn ?? uploaded.title,
          ),
        );
      }
      final result = subjects.values.toList()
        ..sort((a, b) {
          final byOrder = a.order.compareTo(b.order);
          return byOrder != 0 ? byOrder : a.title.compareTo(b.title);
        });
      return result;
    },
  );

  List<SubjectItem> _mapSubjectsSnapshot(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    final subjects =
        snap.docs.map((d) => SubjectItem.fromMap(d.data(), d.id)).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return subjects;
  }

  Future<List<SubjectItem>> getSubjectsOnce({String? examId}) async {
    final snap = await _subjectsRef.get();
    final subjects =
        snap.docs.map((d) => SubjectItem.fromMap(d.data(), d.id)).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    if (examId == null || examId.isEmpty) return subjects;
    return subjects.where((s) => subjectBelongsToExam(s, examId)).toList();
  }

  Future<SubjectItem?> findSubjectBySlug(String slug) async {
    if (slug.isEmpty) return null;
    final snap = await _subjectsRef
        .where('slug', isEqualTo: slug)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) {
      // Fallback: older seeds may lack slug — match by title/nameMr once.
      final all = await getSubjectsOnce();
      for (final s in all) {
        if (s.slug == slug) return s;
      }
      return null;
    }
    final d = snap.docs.first;
    return SubjectItem.fromMap(d.data(), d.id);
  }

  Future<String> addSubject(SubjectItem subject) async {
    // Always persist explicit bool/int fields so student queries and
    // legacy published-gated rules never miss Admin-created subjects.
    final data = subject.toMap();
    data['published'] = subject.published;
    data['order'] = subject.order;
    final doc = await _subjectsRef.add(data);
    return doc.id;
  }

  Future<void> updateSubject(SubjectItem subject) async {
    final data = subject.toMap();
    data['published'] = subject.published;
    data['order'] = subject.order;
    await _subjectsRef.doc(subject.id).set(data, SetOptions(merge: true));
  }

  /// Creates or updates a subject identified by [SubjectItem.slug].
  /// Returns the Firestore document id.
  Future<String> upsertSubjectBySlug(SubjectItem subject) async {
    final existing = await findSubjectBySlug(subject.slug);
    if (existing == null) {
      return addSubject(subject);
    }
    await updateSubject(
      SubjectItem(
        id: existing.id,
        title: subject.title,
        subtitle: subject.subtitle,
        iconName: subject.iconName,
        order: subject.order,
        imageUrl: subject.imageUrl.isNotEmpty
            ? subject.imageUrl
            : existing.imageUrl,
        slug: subject.slug,
        nameEn: subject.nameEn,
        examId: subject.examId.isNotEmpty ? subject.examId : existing.examId,
        stageId: subject.stageId.isNotEmpty
            ? subject.stageId
            : existing.stageId,
        paperId: subject.paperId.isNotEmpty
            ? subject.paperId
            : existing.paperId,
        published: subject.published,
      ),
    );
    return existing.id;
  }

  /// Deletes a subject along with its chapters and notes.
  Future<void> deleteSubject(String subjectId) async {
    final chapters = await _chaptersRef
        .where('subjectId', isEqualTo: subjectId)
        .get();
    final notes = await _notesRef
        .where('subjectId', isEqualTo: subjectId)
        .get();
    final batch = _firestore.batch();
    for (final d in chapters.docs) {
      batch.delete(d.reference);
    }
    for (final d in notes.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_subjectsRef.doc(subjectId));
    await batch.commit();
  }

  // ── Chapters ──────────────────────────────────────────────────────────

  /// Admin: all chapters for a subject.
  Stream<List<ChapterItem>> watchChapters(String subjectId) {
    // Equality-only query (no composite index). Order is applied client-side
    // so Admin/student chapter lists work immediately without a Firestore
    // composite index on (subjectId, order).
    return _chaptersRef
        .where('subjectId', isEqualTo: subjectId)
        .snapshots()
        .map((snap) {
          final chapters =
              snap.docs.map((d) => ChapterItem.fromMap(d.data(), d.id)).toList()
                ..sort((a, b) => a.order.compareTo(b.order));
          return chapters;
        });
  }

  /// Student curriculum rows for a subject (`subjectId` equality query).
  ///
  /// Published topics stay first when they exist. If the subject only has
  /// grouping `nodeType=chapter` documents (Group B Phase 2), those are shown.
  Stream<List<ChapterItem>> watchPublishedChapters(String subjectId) {
    if (_groupCCourseSubjectFor(subjectId, '') != null) {
      return _watchGroupCChapters(subjectId);
    }
    return watchChapters(subjectId).map(selectStudentCurriculumChapters);
  }

  Stream<List<ChapterItem>> _watchGroupCChapters(String subjectId) {
    final courseSubject = _groupCCourseSubjectFor(subjectId, '');
    final sourceIds = <String>{
      subjectId,
      if (courseSubject != null) courseSubject.id,
      if (courseSubject != null && courseSubject.id != 'aptitude')
        ...courseSubject.pyqSubjectIds,
    };
    final root = _chaptersRef.snapshots().map((snapshot) {
      final chapters = <ChapterItem>[];
      for (final document in snapshot.docs) {
        final data = document.data();
        if (!sourceIds.contains(data['subjectId']) ||
            data['published'] == false ||
            data['isPublished'] == false) {
          continue;
        }
        final chapter = ChapterItem.fromMap(data, document.id);
        chapters.add(
          chapter.copyWith(
            subjectId: subjectId,
            examId: kGroupCPrelimsExamId,
            published: true,
          ),
        );
      }
      return chapters;
    });
    final course = courseSubject == null
        ? Stream.value(const <CrashCourseItem>[])
        : _groupCCourse.chapters(courseSubject.id);
    return combineLatest2(root, course, (rootChapters, courseChapters) {
      final chapters = [...rootChapters];
      for (final chapter in courseChapters) {
        if (!chapter.isStudentVisible ||
            !_courseChapterBelongsToCurriculumSubject(
              courseSubject!.id,
              subjectId,
              chapter,
            )) {
          continue;
        }
        final converted = ChapterItem(
          id: chapter.id,
          subjectId: subjectId,
          title: chapter.title,
          titleEn: chapter.title,
          order: chapter.order,
          examId: kGroupCPrelimsExamId,
          nodeType: 'topic',
          published: true,
          isFreeDemo: chapter.isFreeDemo,
          tags: [
            if (chapter.section?.trim().isNotEmpty == true)
              chapter.section!.trim(),
          ],
        );
        if (chapters.any(
          (existing) =>
              existing.id == converted.id ||
              (existing.title.trim().toLowerCase() ==
                      converted.title.trim().toLowerCase() &&
                  existing.order == converted.order),
        )) {
          continue;
        }
        chapters.add(converted);
      }
      chapters.sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.title.compareTo(b.title);
      });
      return selectStudentCurriculumChapters(chapters);
    });
  }

  /// Admin: root chapters for a subject (`parentChapterId` empty).
  Stream<List<ChapterItem>> watchRootChapters(String subjectId) {
    return watchChapters(
      subjectId,
    ).map((all) => all.where((c) => c.parentChapterId.isEmpty).toList());
  }

  /// Admin: topics (and sub-topics) under a chapter.
  Stream<List<ChapterItem>> watchChildChapters(String parentChapterId) {
    if (parentChapterId.isEmpty) return Stream.value(const []);
    return _chaptersRef
        .where('parentChapterId', isEqualTo: parentChapterId)
        .snapshots()
        .map((snap) {
          final chapters =
              snap.docs.map((d) => ChapterItem.fromMap(d.data(), d.id)).toList()
                ..sort((a, b) => a.order.compareTo(b.order));
          return chapters;
        });
  }

  Future<List<ChapterItem>> getChildChaptersOnce(String parentChapterId) async {
    if (parentChapterId.isEmpty) return const [];
    final snap = await _chaptersRef
        .where('parentChapterId', isEqualTo: parentChapterId)
        .get();
    final chapters =
        snap.docs.map((d) => ChapterItem.fromMap(d.data(), d.id)).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return chapters;
  }

  Future<List<ChapterItem>> getChaptersOnce(String subjectId) async {
    final snap = await _chaptersRef
        .where('subjectId', isEqualTo: subjectId)
        .get();
    final chapters =
        snap.docs.map((d) => ChapterItem.fromMap(d.data(), d.id)).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return chapters;
  }

  /// All `chapters` documents (roots + topics). Used by bulk import to
  /// resolve names onto Part 1 ids without a second tree.
  Future<List<ChapterItem>> getAllChaptersOnce() async {
    final snap = await _chaptersRef.get();
    final chapters =
        snap.docs.map((d) => ChapterItem.fromMap(d.data(), d.id)).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return chapters;
  }

  Future<ChapterItem?> findChapterBySlug({
    required String subjectId,
    required String slug,
  }) async {
    if (slug.isEmpty) return null;
    final chapters = await getChaptersOnce(subjectId);
    for (final c in chapters) {
      if (c.slug == slug) return c;
    }
    return null;
  }

  Future<String> addChapter(ChapterItem chapter) async {
    final data = chapter.toMap();
    final doc = await _chaptersRef.add(data);
    return doc.id;
  }

  Future<void> updateChapter(ChapterItem chapter) async {
    await _chaptersRef
        .doc(chapter.id)
        .set(chapter.toMap(), SetOptions(merge: true));
  }

  /// Creates or updates a chapter identified by [ChapterItem.slug] within
  /// [ChapterItem.subjectId]. Returns the Firestore document id.
  Future<String> upsertChapterBySlug(ChapterItem chapter) async {
    final existing = await findChapterBySlug(
      subjectId: chapter.subjectId,
      slug: chapter.slug,
    );
    if (existing == null) {
      return addChapter(chapter);
    }
    await updateChapter(
      ChapterItem(
        id: existing.id,
        subjectId: chapter.subjectId,
        title: chapter.title,
        order: chapter.order,
        estimatedStudyMinutes: chapter.estimatedStudyMinutes > 0
            ? chapter.estimatedStudyMinutes
            : existing.estimatedStudyMinutes,
        description: chapter.description.isNotEmpty
            ? chapter.description
            : existing.description,
        slug: chapter.slug,
        titleEn: chapter.titleEn.isNotEmpty
            ? chapter.titleEn
            : existing.titleEn,
        examId: chapter.examId.isNotEmpty ? chapter.examId : existing.examId,
        parentChapterId: chapter.parentChapterId.isNotEmpty
            ? chapter.parentChapterId
            : existing.parentChapterId,
        nodeType: chapter.nodeType.isNotEmpty
            ? chapter.nodeType
            : existing.nodeType,
        published: chapter.published,
        tags: chapter.tags.isNotEmpty ? chapter.tags : existing.tags,
        thumbnailUrl: chapter.thumbnailUrl.isNotEmpty
            ? chapter.thumbnailUrl
            : existing.thumbnailUrl,
        pdfUrl: chapter.pdfUrl.isNotEmpty ? chapter.pdfUrl : existing.pdfUrl,
        aiSummary: chapter.aiSummary.isNotEmpty
            ? chapter.aiSummary
            : existing.aiSummary,
        revisionNotes: chapter.revisionNotes.isNotEmpty
            ? chapter.revisionNotes
            : existing.revisionNotes,
        classroomLessonId: chapter.classroomLessonId.isNotEmpty
            ? chapter.classroomLessonId
            : existing.classroomLessonId,
      ),
    );
    return existing.id;
  }

  Future<void> deleteChapter(String chapterId) async {
    final children = await _chaptersRef
        .where('parentChapterId', isEqualTo: chapterId)
        .get();
    final noteRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    Future<void> collectNotes(String id) async {
      final byChapter = await _notesRef.where('chapterId', isEqualTo: id).get();
      final byTopic = await _notesRef.where('topicId', isEqualTo: id).get();
      for (final d in [...byChapter.docs, ...byTopic.docs]) {
        noteRefs[d.id] = d.reference;
      }
    }

    await collectNotes(chapterId);
    for (final child in children.docs) {
      await collectNotes(child.id);
    }

    final batch = _firestore.batch();
    for (final ref in noteRefs.values) {
      batch.delete(ref);
    }
    for (final child in children.docs) {
      batch.delete(child.reference);
    }
    batch.delete(_chaptersRef.doc(chapterId));
    await batch.commit();
  }

  // ── Notes ─────────────────────────────────────────────────────────────

  /// All note documents (used by global search). Prefer chapter-scoped
  /// [watchNoteForChapter] for detail screens.
  Stream<List<NoteItem>> watchAllNotes() {
    return _notesRef.snapshots().map(
      (snap) => snap.docs.map((d) => NoteItem.fromMap(d.data(), d.id)).toList(),
    );
  }

  Stream<List<NoteItem>> watchPublishedNotes() {
    final root = withInitialValue(
      _watchStudentVisibleNotes((all) => all),
      const <NoteItem>[],
    );
    final course = withInitialValue(
      _groupCCourse.watchAllPublishedNotes().map(
        (notes) => notes.map(_asNoteItem).toList(),
      ),
      const <NoteItem>[],
    );
    return combineLatest2(root, course, (rootNotes, courseNotes) {
      final byId = <String, NoteItem>{};
      for (final note in [...rootNotes, ...courseNotes]) {
        byId.putIfAbsent(note.id, () => note);
      }
      return byId.values.toList()..sort((a, b) => a.title.compareTo(b.title));
    });
  }

  NoteItem _asNoteItem(GroupCCrashCourseNote note) {
    final courseSubject = _groupCCourseSubjectFor(note.subjectId, '');
    final subjectId = courseSubject?.pyqSubjectIds.first ?? note.subjectId;
    final chapterId = note.chapterId.trim().isNotEmpty
        ? note.chapterId
        : note.id;
    return NoteItem(
      id: note.id,
      examId: kGroupCPrelimsExamId,
      subjectId: subjectId,
      chapterId: chapterId,
      topicId: note.chapterId,
      title: note.title,
      description: note.chapterTitle,
      source: 'crashCourses/$groupCCrashCourseId',
      importantPoints: const [],
      revisionSummary: const [],
      contentMarkdown: note.markdown,
      pdfUrl: note.pdfUrl,
      pdfFileName: note.pdfFileName,
      mcqs: [
        for (final question in note.practiceQuestions)
          NoteMcq(
            question: question.question,
            options: question.options,
            correctIndex: question.correctIndex,
            explanation: question.explanation,
          ),
      ],
      published: note.isStudentVisible,
      status: note.isStudentVisible
          ? NoteWorkflowStatus.published
          : NoteWorkflowStatus.unpublished,
      isFreePreview: note.isFreePreview,
      isFreeDemo: note.isFreeDemo,
      tags: [if (note.section?.trim().isNotEmpty == true) note.section!.trim()],
    );
  }

  Stream<List<NoteItem>> _watchStudentVisibleNotes(
    List<NoteItem> Function(List<NoteItem> visible) then,
  ) {
    return Stream.multi((controller) {
      StreamSubscription<List<NoteItem>>? sub;
      var usingFallback = false;

      List<NoteItem> visible(List<NoteItem> all) =>
          then(all.where((n) => n.isStudentVisible).toList());

      void listenPublished({required bool requirePublishedStatus}) {
        Query<Map<String, dynamic>> query = _notesRef.where(
          'published',
          isEqualTo: true,
        );
        if (requirePublishedStatus) {
          query = query.where('status', isEqualTo: 'published');
        }
        sub = query
            .snapshots()
            .map(
              (snap) => visible(
                snap.docs.map((d) => NoteItem.fromMap(d.data(), d.id)).toList(),
              ),
            )
            .listen(
              controller.add,
              onError: (Object error, StackTrace stackTrace) {
                if (!usingFallback &&
                    !requirePublishedStatus &&
                    _isPermissionDenied(error)) {
                  usingFallback = true;
                  sub?.cancel();
                  listenPublished(requirePublishedStatus: true);
                  return;
                }
                controller.addError(error, stackTrace);
              },
              onDone: controller.close,
            );
      }

      sub = _notesRef
          .snapshots()
          .map(
            (snap) => visible(
              snap.docs.map((d) => NoteItem.fromMap(d.data(), d.id)).toList(),
            ),
          )
          .listen(
            controller.add,
            onError: (Object error, StackTrace stackTrace) {
              if (!usingFallback && _isPermissionDenied(error)) {
                usingFallback = true;
                sub?.cancel();
                listenPublished(requirePublishedStatus: false);
                return;
              }
              controller.addError(error, stackTrace);
            },
            onDone: controller.close,
          );
      controller.onCancel = () async {
        await sub?.cancel();
      };
    });
  }

  Future<SubjectItem?> getSubject(String subjectId) async {
    final snap = await _subjectsRef.doc(subjectId).get();
    if (!snap.exists || snap.data() == null) return null;
    return SubjectItem.fromMap(snap.data()!, snap.id);
  }

  Future<ChapterItem?> getChapter(String chapterId) async {
    final snap = await _chaptersRef.doc(chapterId).get();
    if (!snap.exists || snap.data() == null) return null;
    return ChapterItem.fromMap(snap.data()!, snap.id);
  }

  Stream<NoteItem?> watchNoteForChapter(String chapterId) {
    return watchAllNotes().map((all) => _pickNoteForNode(all, chapterId));
  }

  /// Student-facing note stream — hides unpublished / draft notes.
  Stream<NoteItem?> watchPublishedNoteForChapter(
    String chapterId, {
    String? chapterTitle,
    String? subjectId,
  }) {
    final root = _watchStudentVisibleNotes((all) => all).map((visible) {
      final linked = _pickNoteForNode(visible, chapterId);
      if (linked != null || chapterTitle == null || chapterTitle.isEmpty) {
        return linked;
      }
      final title = chapterTitle.trim().toLowerCase();
      return visible.where((note) {
        final sameSubject =
            subjectId == null ||
            subjectId.isEmpty ||
            note.subjectId == subjectId;
        return sameSubject &&
            (note.title.trim().toLowerCase() == title ||
                note.description.trim().toLowerCase() == title);
      }).firstOrNull;
    });
    final courseSubject = _groupCCourseSubjectFor(subjectId ?? '', '');
    final course = courseSubject == null
        ? Stream<NoteItem?>.value(null)
        : _groupCCourse.notes(courseSubject.id).map((items) {
            final title = chapterTitle?.trim().toLowerCase() ?? '';
            final note = items.where((item) {
              return item.isStudentVisible &&
                  (item.chapterId == chapterId ||
                      item.id == chapterId ||
                      (title.isNotEmpty &&
                          (item.chapterTitle.trim().toLowerCase() == title ||
                              item.title.trim().toLowerCase() == title)));
            }).firstOrNull;
            return note == null ? null : _asNoteItem(note);
          });
    return combineLatest2(
      withInitialValue(root, null),
      withInitialValue(course, null),
      (rootNote, courseNote) => rootNote ?? courseNote,
    );
  }

  Future<NoteItem?> getNoteForChapter(String chapterId) async {
    try {
      final all = await _notesRef.get();
      final notes = all.docs
          .map((d) => NoteItem.fromMap(d.data(), d.id))
          .toList();
      return _pickNoteForNode(notes, chapterId);
    } catch (error) {
      if (!_isPermissionDenied(error)) rethrow;
      return _pickNoteForNode(await _studentPublishedNotesOnce(), chapterId);
    }
  }

  Future<NoteItem?> getNote(String noteId) async {
    if (noteId.isEmpty) return null;
    final snap = await _notesRef.doc(noteId).get();
    if (!snap.exists || snap.data() == null) return null;
    return NoteItem.fromMap(snap.data()!, snap.id);
  }

  Future<List<NoteItem>> getNotesForTopicOnce(String topicId) async {
    if (topicId.isEmpty) return const [];
    try {
      final all = await _notesRef.get();
      return [
        for (final d in all.docs)
          if (_noteMatchesNode(NoteItem.fromMap(d.data(), d.id), topicId))
            NoteItem.fromMap(d.data(), d.id),
      ];
    } catch (error) {
      if (!_isPermissionDenied(error)) rethrow;
      return [
        for (final n in await _studentPublishedNotesOnce())
          if (_noteMatchesNode(n, topicId)) n,
      ];
    }
  }

  Future<List<NoteItem>> _studentPublishedNotesOnce() async {
    try {
      final snap = await _notesRef.where('published', isEqualTo: true).get();
      return snap.docs
          .map((d) => NoteItem.fromMap(d.data(), d.id))
          .where((n) => n.isStudentVisible)
          .toList();
    } catch (error) {
      if (!_isPermissionDenied(error)) rethrow;
      final snap = await _notesRef
          .where('published', isEqualTo: true)
          .where('status', isEqualTo: 'published')
          .get();
      return snap.docs
          .map((d) => NoteItem.fromMap(d.data(), d.id))
          .where((n) => n.isStudentVisible)
          .toList();
    }
  }

  NoteItem? _pickNoteForNode(List<NoteItem> all, String nodeId) {
    if (nodeId.isEmpty) return null;
    NoteItem? byTopic;
    NoteItem? byChapterLeaf;
    NoteItem? byChapter;
    for (final n in all) {
      if (n.topicId == nodeId) {
        byTopic ??= n;
      } else if (n.chapterId == nodeId && n.topicId.isEmpty) {
        byChapterLeaf ??= n;
      } else if (n.chapterId == nodeId) {
        byChapter ??= n;
      }
    }
    return byTopic ?? byChapterLeaf ?? byChapter;
  }

  bool _noteMatchesNode(NoteItem note, String nodeId) {
    return note.topicId == nodeId ||
        note.chapterId == nodeId ||
        note.subTopicId == nodeId;
  }

  bool _isPermissionDenied(Object error) {
    if (error is FirebaseException) {
      return error.code == 'permission-denied';
    }
    return error.toString().contains('permission-denied');
  }

  /// Creates or updates the note document for [chapterId].
  ///
  /// Returns the note document id.
  ///
  /// **Partial updates**: any field left `null` is omitted from the write so
  /// one Admin screen cannot wipe fields owned by another (e.g. chapter form
  /// must not clear `importantPoints` authored on the dedicated notes form).
  /// On create, omitted fields default to empty values and `published: true`
  /// so students see the note immediately under current/legacy rules.
  Future<String> saveNote({
    String? noteId,
    required String subjectId,
    required String chapterId,
    String? examId,
    String? topicId,
    String? subTopicId,
    String? title,
    String? description,
    String? language,
    String? difficulty,
    String? source,
    List<String>? importantPoints,
    List<String>? revisionSummary,
    String? contentMarkdown,
    List<NoteAttachment>? attachments,
    List<PdfContentBlock>? pdfStructuredBlocks,
    String? pdfStoragePath,
    String? pdfFileName,
    int? pdfFileSize,
    int? pdfPageCount,
    String? videoUrl,
    List<String>? keywords,
    List<NoteMcq>? mcqs,
    bool? published,
    NoteWorkflowStatus? status,
    bool? isFreePreview,
    bool? isFreeDemo,
    NoteRagStatus? ragStatus,
    String? ragSourceId,
    String? ragError,
    String? aiSummary,
    List<String>? tags,
  }) async {
    final isCreate = noteId == null || noteId.isEmpty;
    final data = <String, dynamic>{
      'subjectId': subjectId,
      'chapterId': chapterId,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    if (examId != null) {
      data['examId'] = resolvedContentExamId(
        examId: examId,
        subjectId: subjectId,
      );
    } else if (isCreate) {
      data['examId'] = resolvedContentExamId(examId: '', subjectId: subjectId);
    }
    if (topicId != null) {
      data['topicId'] = topicId;
    } else if (isCreate) {
      data['topicId'] = '';
    }
    if (subTopicId != null) {
      data['subTopicId'] = subTopicId;
    } else if (isCreate) {
      data['subTopicId'] = '';
    }

    void putList(
      String key,
      List<String>? value, {
      required List<String> createDefault,
    }) {
      if (value != null) {
        data[key] = value;
      } else if (isCreate) {
        data[key] = createDefault;
      }
    }

    void putString(String key, String? value, {required String createDefault}) {
      if (value != null) {
        data[key] = value;
      } else if (isCreate) {
        data[key] = createDefault;
      }
    }

    putString('title', title, createDefault: '');
    putString('description', description, createDefault: '');
    putString('language', language, createDefault: '');
    putString('difficulty', difficulty, createDefault: '');
    putString('source', source, createDefault: '');
    putList('importantPoints', importantPoints, createDefault: const []);
    putList('revisionSummary', revisionSummary, createDefault: const []);
    putString('contentMarkdown', contentMarkdown, createDefault: '');
    putString('videoUrl', videoUrl, createDefault: '');
    if (isFreePreview != null) data['isFreePreview'] = isFreePreview;
    if (isFreeDemo != null) data['isFreeDemo'] = isFreeDemo;
    putList('keywords', keywords, createDefault: const []);
    putString('aiSummary', aiSummary, createDefault: '');
    putList('tags', tags, createDefault: const []);

    if (attachments != null) {
      data['attachments'] = attachments.map((a) => a.toMap()).toList();
      data['pdfUrl'] = _firstAttachmentUrl(attachments, 'pdf');
      data['docxUrl'] = _firstAttachmentUrl(attachments, 'docx');
      data['imageUrls'] = [
        for (final a in attachments)
          if (a.type == 'image' && a.url.trim().isNotEmpty) a.url.trim(),
      ];
    } else if (isCreate) {
      data['attachments'] = <Map<String, dynamic>>[];
      data['pdfUrl'] = '';
      data['docxUrl'] = '';
      data['imageUrls'] = <String>[];
    }
    putString('pdfStoragePath', pdfStoragePath, createDefault: '');
    putString('pdfFileName', pdfFileName, createDefault: '');
    if (pdfFileSize != null) {
      data['pdfFileSize'] = pdfFileSize;
    } else if (isCreate) {
      data['pdfFileSize'] = 0;
    }
    if (pdfPageCount != null) {
      data['pdfPageCount'] = pdfPageCount;
    } else if (isCreate) {
      data['pdfPageCount'] = 0;
    }

    if (pdfStructuredBlocks != null) {
      data['pdfStructuredBlocks'] = pdfStructuredBlocks
          .map((b) => b.toMap())
          .toList();
    } else if (isCreate) {
      data['pdfStructuredBlocks'] = <Map<String, dynamic>>[];
    }

    if (mcqs != null) {
      data['mcqs'] = [
        for (final m in mcqs)
          <String, dynamic>{
            'question': m.question,
            'options': asStringList(m.options),
            'correctIndex': m.correctIndex,
            'explanation': m.explanation,
          },
      ];
    } else if (isCreate) {
      data['mcqs'] = <Map<String, dynamic>>[];
    }

    if (status != null) {
      data['status'] = noteWorkflowStatusToString(status);
      data['published'] = noteWorkflowPublishedFlag(status);
    } else if (published != null) {
      data['published'] = published;
      data['status'] = noteWorkflowStatusToString(
        published ? NoteWorkflowStatus.published : NoteWorkflowStatus.draft,
      );
    } else if (isCreate) {
      // Explicit so student reads work even if deployed rules still gate on
      // `published == true` (legacy harden-rules commit).
      data['published'] = true;
      data['status'] = noteWorkflowStatusToString(NoteWorkflowStatus.published);
    }

    if (ragStatus != null) {
      data['ragStatus'] = noteRagStatusToString(ragStatus);
    } else if (isCreate) {
      data['ragStatus'] = noteRagStatusToString(NoteRagStatus.notIndexed);
    }
    putString('ragSourceId', ragSourceId, createDefault: '');
    putString('ragError', ragError, createDefault: '');

    final payload = prepareFirestoreNotePayload(data);

    if (isCreate) {
      final doc = await _notesRef.add(payload);
      return doc.id;
    }

    await _notesRef.doc(noteId).set(payload, SetOptions(merge: true));
    return noteId;
  }

  /// Creates a chapter note only when neither its deterministic ID nor another
  /// note linked to the chapter already exists.
  Future<bool> createIfAbsent(NoteItem note) async {
    if (note.id.trim().isEmpty || note.chapterId.trim().isEmpty) {
      throw ArgumentError('A note id and chapterId are required.');
    }
    final ref = _notesRef.doc(note.id);
    if ((await ref.get()).exists) return false;

    final byChapter = await _notesRef
        .where('chapterId', isEqualTo: note.chapterId)
        .get();
    if (byChapter.docs.isNotEmpty) return false;
    final byTopic = await _notesRef
        .where('topicId', isEqualTo: note.chapterId)
        .get();
    if (byTopic.docs.isNotEmpty) return false;

    return _firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(ref);
      if (snapshot.exists) return false;
      transaction.set(ref, prepareFirestoreNotePayload(note.toMap()));
      return true;
    });
  }

  /// Deletes a single note document by id.
  Future<void> deleteNote(String noteId) async {
    if (noteId.isEmpty) {
      throw ArgumentError('noteId is required to delete a note');
    }
    await _notesRef.doc(noteId).delete();
  }

  Future<void> patchNote(String noteId, Map<String, dynamic> fields) async {
    if (noteId.isEmpty) {
      throw ArgumentError('noteId is required');
    }
    await _notesRef.doc(noteId).set({
      ...fields,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }
}

SubjectItem _groupCSubject({
  required String id,
  required String title,
  String subtitle = '',
  String iconName = 'menu_book',
  int order = 0,
  String imageUrl = '',
  String slug = '',
  String nameEn = '',
  bool isFreeDemo = false,
  String stageId = '',
  String paperId = '',
}) => SubjectItem(
  id: id,
  title: title,
  subtitle: subtitle,
  iconName: iconName,
  order: order,
  imageUrl: imageUrl,
  slug: slug,
  nameEn: nameEn,
  examId: kGroupCPrelimsExamId,
  stageId: stageId.isEmpty ? kExamStagePrelims : stageId,
  paperId: paperId.isEmpty ? kGroupCPrelimsPaper : paperId,
  isFreeDemo: isFreeDemo,
);

GroupCPrelimsSubjectData? _groupCCurriculumDataFor(
  GroupCCrashCourseSubject courseSubject,
) {
  for (final subject in mpscGroupCPrelimsSubjects) {
    if (courseSubject.pyqSubjectIds.contains(subject.id)) return subject;
  }
  return null;
}

bool _isGroupCSubjectData(String id, Map<String, dynamic> data) {
  final examId = (data['examId'] as String? ?? '').trim().toLowerCase();
  const groupCExamIds = {
    kGroupCPrelimsExamId,
    'group_c_prelims',
    'group_c',
    'mpsc_group_c',
    'mpsc_group_c_combined',
  };
  if (groupCExamIds.contains(examId) ||
      isGroupCPrelimsSubjectId(id) ||
      id == 'group_c_prelims') {
    return true;
  }
  final target =
      (data['targetGroup'] as String? ?? data['groupId'] as String? ?? '')
          .toLowerCase()
          .replaceAll(RegExp(r'[\s_-]'), '');
  if (target == 'groupc' || target == 'both' || target == 'groupbandc') {
    return true;
  }
  final title = [
    data['title'],
    data['nameMr'],
    data['titleMr'],
    data['nameEn'],
    data['titleEn'],
    data['name'],
  ].whereType<String>().join(' ');
  return _groupCCourseSubjectFor(id, title) != null;
}

bool _courseChapterBelongsToCurriculumSubject(
  String courseSubjectId,
  String curriculumSubjectId,
  CrashCourseItem chapter,
) {
  if (courseSubjectId != 'aptitude') return true;
  final text = '${chapter.section ?? ''} ${chapter.id} ${chapter.title}'
      .toLowerCase();
  final isReasoning =
      text.contains('reasoning') ||
      text.contains('buddhi') ||
      text.contains('बुद्धिमत्ता') ||
      text.contains('तर्क');
  final isMaths =
      text.contains('math') ||
      text.contains('arithmetic') ||
      text.contains('ankganit') ||
      text.contains('अंकगणित') ||
      text.contains('गणित');
  if (isReasoning) return curriculumSubjectId == 'group_c_prelims_buddhibatta';
  if (isMaths) return curriculumSubjectId == 'group_c_prelims_ankganit';
  return curriculumSubjectId == 'group_c_prelims_ankganit';
}

GroupCCrashCourseSubject? _groupCCourseSubjectFor(String id, String title) {
  final value = '$id $title'.toLowerCase();
  const aliases = <String, List<String>>{
    'polity': ['polity', 'rajyashastra', 'राज्यशास्त्र'],
    'economy': ['economy', 'economics', 'arthavyavastha', 'अर्थव्यवस्था'],
    'history': ['history', 'itihas', 'इतिहास'],
    'geography': ['geography', 'bhugol', 'भूगोल'],
    'science': ['general science', 'science', 'samanya_vigyan', 'विज्ञान'],
    'aptitude': [
      'aptitude',
      'math',
      'ankganit',
      'अंकगणित',
      'reasoning',
      'buddhimatta',
      'बुद्धिमत्ता',
    ],
    'current_affairs': [
      'current affairs',
      'current_affairs',
      'chalu_ghadamodi',
      'चालू घडामोडी',
    ],
  };
  for (final subject in groupCCrashCourseSubjects) {
    if (subject.id == id || subject.pyqSubjectIds.contains(id)) {
      return subject;
    }
    final terms = aliases[subject.id] ?? const <String>[];
    if (terms.any((term) => value.contains(term))) return subject;
  }
  return null;
}

String _firstAttachmentUrl(List<NoteAttachment> attachments, String type) {
  for (final a in attachments) {
    if (a.type == type && a.url.trim().isNotEmpty) return a.url.trim();
  }
  return '';
}

/// Shared instance used by both student Notes screens and the Admin Panel.
final NotesRepository notesRepository = NotesRepository();
