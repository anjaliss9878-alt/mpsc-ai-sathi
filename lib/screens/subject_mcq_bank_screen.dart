import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/mcq_set_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';

class SubjectMcqSet {
  const SubjectMcqSet({required this.number, required this.questions});

  final int number;
  final List<McqItem> questions;

  String get title => 'MCQ Set $number';
}

List<McqItem> subjectMcqBankQuestions({
  required Iterable<McqItem> items,
  required String subjectId,
  required String subjectTitle,
  String subjectNameEn = '',
  String examId = '',
}) {
  final ids = <String>{subjectId};
  for (final courseSubject in groupCCrashCourseSubjects) {
    if (courseSubject.id == subjectId ||
        courseSubject.pyqSubjectIds.contains(subjectId)) {
      ids
        ..add(courseSubject.id)
        ..addAll(courseSubject.pyqSubjectIds);
    }
  }
  final names = {
    subjectTitle.trim().toLowerCase(),
    subjectNameEn.trim().toLowerCase(),
    for (final courseSubject in groupCCrashCourseSubjects)
      if (ids.contains(courseSubject.id))
        courseSubject.title.trim().toLowerCase(),
  }..remove('');
  final questions =
      items
          .where(
            (item) =>
                item.isStudentVisible &&
                item.options.length >= 2 &&
                item.correctIndex >= 0 &&
                item.correctIndex < item.options.length &&
                (examId.isEmpty || item.examId == examId) &&
                (ids.contains(item.subjectId) ||
                    names.contains(item.subject.trim().toLowerCase())),
          )
          .toList()
        ..sort((a, b) {
          final order = a.order.compareTo(b.order);
          if (order != 0) return order;
          final set = a.setTitle.toLowerCase().compareTo(
            b.setTitle.toLowerCase(),
          );
          return set != 0 ? set : a.id.compareTo(b.id);
        });
  return List.unmodifiable(questions);
}

List<SubjectMcqSet> buildSubjectMcqSets(List<McqItem> questions) {
  return List.unmodifiable([
    for (var start = 0; start < questions.length; start += 25)
      SubjectMcqSet(
        number: start ~/ 25 + 1,
        questions: List.unmodifiable(questions.skip(start).take(25)),
      ),
  ]);
}

List<McqItem> quickRandomSubjectMcqs(List<McqItem> bank, {Random? random}) {
  final shuffled = List<McqItem>.of(bank)..shuffle(random);
  return List.unmodifiable(shuffled.take(25));
}

class SubjectMcqBankCard extends StatelessWidget {
  const SubjectMcqBankCard({
    super.key,
    required this.subject,
    this.examId = '',
    this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final SubjectItem subject;
  final String examId;
  final McqRepository? repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) {
    final mcqs =
        repository ??
        McqRepository(
          includeGroupCCourseContent: examId == kGroupCPrelimsExamId,
        );
    return StreamBuilder<List<McqItem>>(
      stream: mcqs.watchPublished(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline, color: Colors.red),
              title: const Text('MCQ सराव बँक'),
              subtitle: Text('Could not load questions: ${snapshot.error}'),
            ),
          );
        }
        final questions = subjectMcqBankQuestions(
          items: snapshot.data ?? const [],
          subjectId: subject.id,
          subjectTitle: subject.title,
          subjectNameEn: subject.nameEn,
          examId: examId,
        );
        return Card(
          color: AppColors.navy,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: const CircleAvatar(
              backgroundColor: AppColors.gold,
              child: Icon(Icons.quiz_rounded, color: AppColors.navy),
            ),
            title: const CourseText(
              'MCQ सराव बँक (Subject MCQ Bank)',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            subtitle: Text(
              snapshot.hasData
                  ? '${questions.length} MCQs · 25-question practice sets'
                  : 'Loading subject MCQs…',
              style: const TextStyle(color: Colors.white70),
            ),
            trailing: const Icon(Icons.chevron_right, color: AppColors.gold),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SubjectMcqBankScreen(
                  subject: subject,
                  examId: examId,
                  repository: mcqs,
                  uid: uid,
                  canAccessPaidContent: canAccessPaidContent,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SubjectMcqBankScreen extends StatefulWidget {
  const SubjectMcqBankScreen({
    super.key,
    required this.subject,
    this.examId = '',
    this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final SubjectItem subject;
  final String examId;
  final McqRepository? repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<SubjectMcqBankScreen> createState() => _SubjectMcqBankScreenState();
}

class _SubjectMcqBankScreenState extends State<SubjectMcqBankScreen> {
  late final bool _isGroupC =
      widget.examId == kGroupCPrelimsExamId ||
      widget.subject.examId == kGroupCPrelimsExamId ||
      isGroupCPrelimsSubjectId(widget.subject.id);
  late final Future<bool> _paidAccess = _loadPaidAccess();

  Future<bool> _loadPaidAccess() {
    if (!_isGroupC) return Future.value(true);
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid == null || uid.isEmpty) return Future.value(false);
    return (widget.canAccessPaidContent ??
        groupCContentAccess.canAccessPaidContent)(uid);
  }

  @override
  Widget build(BuildContext context) {
    final source =
        widget.repository ??
        McqRepository(includeGroupCCourseContent: _isGroupC);
    return CourseLanguageBuilder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(
            '${courseText(widget.subject.title, english: widget.subject.nameEn)} · '
            '${courseText('MCQ सराव बँक')}',
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(48),
            child: CourseLanguageToggle(),
          ),
        ),
        body: FutureBuilder<bool>(
          future: _paidAccess,
          builder: (context, access) {
            if (access.hasError) {
              return ErrorState(
                message: 'Could not verify course access: ${access.error}',
              );
            }
            if (!access.hasData) return const LoadingState();
            return StreamBuilder<List<McqItem>>(
              stream: source.watchPublished(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ErrorState(
                    message:
                        '${courseText('MCQ बँक लोड करता आली नाही.')}\n${snapshot.error}',
                  );
                }
                if (!snapshot.hasData) return const LoadingState();
                final questions = subjectMcqBankQuestions(
                  items: snapshot.data!.where(
                    (item) => !_isGroupC || access.data! || item.isFreePreview,
                  ),
                  subjectId: widget.subject.id,
                  subjectTitle: widget.subject.title,
                  subjectNameEn: widget.subject.nameEn,
                  examId: widget.examId,
                );
                if (questions.isEmpty) {
                  return EmptyState(
                    icon: Icons.quiz_outlined,
                    message: courseText(
                      'या विषयासाठी MCQ सराव संच लवकरच उपलब्ध होतील.',
                    ),
                  );
                }
                final sets = buildSubjectMcqSets(questions);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      color: AppColors.navy,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${questions.length} MCQs · ${sets.length} practice sets',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              key: const ValueKey('quick-random-25'),
                              onPressed: () => _openSet(
                                context,
                                'Quick Random 25 MCQs',
                                quickRandomSubjectMcqs(questions),
                              ),
                              icon: const Icon(Icons.shuffle_rounded),
                              label: const Text('Quick Random 25 MCQs'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.gold,
                                side: const BorderSide(color: AppColors.gold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final set in sets)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Text('${set.number}')),
                          title: Text(set.title),
                          subtitle: Text(
                            '${set.questions.length} questions · Questions '
                            '${(set.number - 1) * 25 + 1}–'
                            '${(set.number - 1) * 25 + set.questions.length}',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () =>
                              _openSet(context, set.title, set.questions),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _openSet(BuildContext context, String title, List<McqItem> questions) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => McqSetScreen(setTitle: title, questions: questions),
      ),
    );
  }
}
