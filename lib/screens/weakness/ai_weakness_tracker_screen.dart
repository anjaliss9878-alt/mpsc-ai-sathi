import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/ai_teacher_classroom_screen.dart';
import 'package:mpsc_combine_ai/screens/mcq_practice_screen.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/study_planner_screen.dart';
import 'package:mpsc_combine_ai/screens/syllabus/syllabus_subject_screen.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';

/// Student weakness overview from real tests + classroom quizzes + syllabus.
class AiWeaknessTrackerScreen extends StatefulWidget {
  const AiWeaknessTrackerScreen({
    super.key,
    this.uid,
    this.canAccessPaidContent,
    this.tracker,
  });

  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final AiWeaknessTracker? tracker;

  @override
  State<AiWeaknessTrackerScreen> createState() =>
      _AiWeaknessTrackerScreenState();
}

class _AiWeaknessTrackerScreenState extends State<AiWeaknessTrackerScreen> {
  late final String? _uid;
  Stream<WeaknessSnapshot>? _stream;
  Future<bool>? _paidAccess;
  late final AiWeaknessTracker _tracker = widget.tracker ?? aiWeaknessTracker;
  int _retry = 0;

  @override
  void initState() {
    super.initState();
    final uid = widget.uid ?? authService.currentUser?.uid;
    _uid = uid;
    _stream = uid == null ? null : _tracker.watch(uid);
    _paidAccess = uid == null
        ? null
        : (widget.canAccessPaidContent ??
              groupCContentAccess.canAccessPaidContent)(uid);
  }

  void _reload() {
    final uid = _uid;
    setState(() {
      _retry++;
      if (uid != null) {
        _stream = _tracker.watch(uid);
      }
    });
  }

  String _errorMessage(Object error) {
    final text = '$error'.toLowerCase();
    if (text.contains('permission-denied') ||
        text.contains('permission_denied')) {
      return 'Firebase permission was denied. Please sign in again.';
    }
    if (text.contains('unavailable') ||
        text.contains('network') ||
        text.contains('socket') ||
        text.contains('offline')) {
      return 'Network unavailable. Check your connection and try again.';
    }
    return 'Could not load weakness analysis.\n$error';
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Weakness Tracker'),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(48), child: CourseLanguageToggle()),
      ),
      body: uid == null
          ? const ErrorState(message: 'Sign in to view your weakness analysis.')
          : FutureBuilder<bool>(
              future: _paidAccess,
              builder: (context, accessSnapshot) {
                if (accessSnapshot.hasError) {
                  return ErrorState(
                    message:
                        'Could not verify Mission 24 Jan access.\n'
                        '${accessSnapshot.error}',
                  );
                }
                if (!accessSnapshot.hasData) return const LoadingState();
                if (!accessSnapshot.data!) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.lock_outline_rounded, size: 40),
                              const SizedBox(height: 12),
                              const CourseText(
                                'AI वीकनेस ट्रॅकरचे सखोल विषयनिहाय विश्लेषण मिशन २४ जाने '
                                'बॅचमध्ये समाविष्ट आहे. आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा.',
                                english: 'AI Weakness Tracker deep topic insights are '
                                    'included in Mission 24 Jan. Join today and start from Day 1.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _openRevisionCourse,
                                child: const ViewMissionLabel(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }
                return StreamBuilder<WeaknessSnapshot>(
              key: ValueKey(_retry),
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ErrorState(
                    message: _errorMessage(snapshot.error!),
                    onRetry: _reload,
                  );
                }
                if (!snapshot.hasData) return const LoadingState();
                final data = snapshot.data!;
                final analysis = data.analysis;
                if (analysis == null || !analysis.hasPerformance) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const EmptyState(
                        icon: Icons.insights_outlined,
                        message:
                            'Not enough performance data yet.\n'
                            'Complete a test, classroom quiz, or MCQ practice set '
                            'and weak topics will appear here from your real results.',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MockTestsScreen(
                              examId: kGroupCPrelimsExamId,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.quiz_outlined),
                        label: const Text('Start your first Group C test'),
                      ),
                    ],
                  );
                }
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _OverviewCard(snapshot: data, analysis: analysis),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _openRevisionCourse,
                      icon: const Icon(Icons.flag_rounded),
                      label: const Text(kGroupCRevisionCourseTitle),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const StudyPlannerScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.edit_calendar_rounded),
                      label: const Text('Add to today’s plan'),
                    ),
                    const SizedBox(height: 20),
                    const _SectionTitle('प्राधान्याने सुधारायचे विषय', english: 'Priority weak areas'),
                    if (analysis.priorityWeakAreas.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'No weak or critical topics found.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    else
                      for (final topic in analysis.priorityWeakAreas.take(8))
                        _WeakAreaCard(
                          topic: topic,
                          onAction: (action) =>
                              _openAction(context, action, topic),
                        ),
                    const SizedBox(height: 12),
                    const _SectionTitle('विषयनिहाय कामगिरी', english: 'Subject performance'),
                    _SubjectGroups(analysis: analysis),
                    const SizedBox(height: 12),
                    const _SectionTitle('घटकनिहाय कामगिरी', english: 'Topic performance'),
                    if (analysis.topics.isEmpty)
                      const Text(
                        'Not enough data',
                        style: TextStyle(color: AppColors.textSecondary),
                      )
                    else
                      for (final topic in analysis.topics)
                        _TopicTile(
                          topic: topic,
                          onAction: (action) =>
                              _openAction(context, action, topic),
                        ),
                    const SizedBox(height: 12),
                    const _SectionTitle('अभ्यासक्रमाचा आढावा', english: 'Syllabus mix'),
                    _SyllabusMix(analysis: analysis),
                    const SizedBox(height: 12),
                    const _SectionTitle('सुचवलेल्या कृती', english: 'Recommended actions'),
                    _ActionsList(
                      analysis: analysis,
                      onAction: (action, topic) =>
                          _openAction(context, action, topic),
                    ),
                  ],
                );
              },
                );
              },
            ),
    );
  }

  Future<void> _openRevisionCourse() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const GroupCRevisionCourseScreen(),
      ),
    );
  }

  Future<void> _openAction(
    BuildContext context,
    WeaknessAction action,
    TopicWeaknessReport topic,
  ) async {
    final courseNote = groupCCrashCourseSubjects.any(
      (s) => s.id == topic.subjectId,
    );
    if (courseNote &&
        topic.chapterId.isNotEmpty &&
        (action.kind == WeaknessActionKind.revise ||
            action.kind == WeaknessActionKind.mcq)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupCCrashCourseNoteScreen(
            subjectId: topic.subjectId,
            noteId: topic.chapterId,
          ),
        ),
      );
      return;
    }
    switch (action.kind) {
      case WeaknessActionKind.revise:
        if (topic.chapterId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No chapter linked to this result.')),
          );
          return;
        }
        try {
          final chapter = await notesRepository.getChapter(topic.chapterId);
          if (!context.mounted) return;
          if (chapter == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Chapter notes are not available.')),
            );
            return;
          }
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NotesDetailScreen(
                subjectTitle: topic.subjectTitle,
                chapter: chapter,
                topicNumber: chapter.order,
              ),
            ),
          );
        } catch (error) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not load chapter notes: $error')),
          );
        }
      case WeaknessActionKind.mcq:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => McqPracticeScreen(
              subjectId: topic.subjectId,
              chapterId: topic.chapterId,
            ),
          ),
        );
      case WeaknessActionKind.pyq:
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const PyqScreen()));
      case WeaknessActionKind.test:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MockTestsScreen()),
        );
      case WeaknessActionKind.aiTeacher:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AiTeacherClassroomScreen(
              initialTopic: topic.label,
              subjectTitle: topic.subjectTitle,
            ),
          ),
        );
      case WeaknessActionKind.syllabus:
        if (topic.subjectId.isEmpty) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const StudyPlannerScreen()),
          );
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SyllabusSubjectScreen(subjectId: topic.subjectId),
          ),
        );
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.english});
  final String text;
  final String english;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CourseText(
        text,
        english: english,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.snapshot, required this.analysis});

  final WeaknessSnapshot snapshot;
  final WeaknessAnalysisResult analysis;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CourseText(
              'तुमचे कमकुवत घटक',
              english: 'Your weak areas',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'Overall accuracy: ${analysis.overallAccuracy.round()}%  ·  '
              'Questions: ${analysis.overallAttempted}  ·  '
              'Correct ${analysis.overallCorrect}  ·  Wrong ${analysis.overallWrong}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 6),
            Text(
              'Trend: ${analysis.overallTrend.label}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (analysis.timeSpentSeconds > 0)
              CourseText(
                'वेळ: ${(analysis.timeSpentSeconds / 60).round()} मि',
                english: 'Time: ${(analysis.timeSpentSeconds / 60).round()} min',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            if (analysis.diagnosticComparisons.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Diagnostic → latest',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final line in analysis.diagnosticComparisons)
                CourseDynamicText(
                  line,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'Strong ≥ ${snapshot.thresholds.strongMin.round()}% · '
              'Average ${snapshot.thresholds.improvingMin.round()}–${(snapshot.thresholds.strongMin - 1).round()}% · '
              'Weak < ${snapshot.thresholds.improvingMin.round()}%',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeakAreaCard extends StatelessWidget {
  const _WeakAreaCard({required this.topic, required this.onAction});

  final TopicWeaknessReport topic;
  final void Function(WeaknessAction action) onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _BandChip(band: topic.band),
                const SizedBox(width: 8),
                Expanded(
                  child: CourseDynamicText(
                    topic.subjectTitle.isEmpty
                        ? topic.label
                        : '${topic.subjectTitle} → ${topic.label}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Accuracy: ${topic.accuracyPercent.round()}%  ·  '
              'Latest: ${topic.latestPercent.round()}%  ·  '
              'Best: ${topic.bestPercent.round()}%  ·  '
              'Attempts: ${topic.attempted}  ·  '
              'Correct ${topic.correct} / Wrong ${topic.wrong}  ·  '
              'Trend: ${topic.trend.label}  ·  '
              'Priority: ${topic.band.priorityLabel}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (topic.repeatedMistakes)
              const CourseText(
                'वारंवार होणाऱ्या चुका',
                english: 'Repeated mistakes',
                style: TextStyle(
                  color: AppColors.orange,
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final action
                    in topic.actions
                        .where(
                          (action) =>
                              enableAiVideoFeature ||
                              action.kind != WeaknessActionKind.aiTeacher,
                        )
                        .take(3))
                  ActionChip(
                    label: _ActionLabel(
                      action: action,
                      topic: topic,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => onAction(action),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SubjectGroups extends StatelessWidget {
  const _SubjectGroups({required this.analysis});

  final WeaknessAnalysisResult analysis;

  @override
  Widget build(BuildContext context) {
    Widget group(String title, WeaknessBand band) {
      final rows = analysis.subjects.where((s) => s.band == band).toList();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              if (rows.isEmpty)
                const Text(
                  'Not enough data',
                  style: TextStyle(color: AppColors.textSecondary),
                )
              else
                for (final s in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: CourseDynamicText(
                      s.diagnosticPercent == null
                          ? '${s.subjectTitle}: ${s.accuracyPercent.round()}% '
                                '(${s.correct}/${s.attempted}) · ${s.trend.label}'
                          : '${s.subjectTitle}: ${s.diagnosticPercent!.round()}% → '
                                '${s.latestPercent.round()}% '
                                '(${s.correct}/${s.attempted}) · ${s.band.label}',
                    ),
                  ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        group('Weak subjects', WeaknessBand.weak),
        group('Average subjects', WeaknessBand.improving),
        group('Strong subjects', WeaknessBand.strong),
      ],
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({required this.topic, required this.onAction});

  final TopicWeaknessReport topic;
  final void Function(WeaknessAction action) onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          ListTile(
            title: CourseDynamicText(
              topic.label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: CourseDynamicText(
              topic.hasPerformance
                  ? '${topic.subjectTitle.isEmpty ? '' : '${topic.subjectTitle} · '}'
                        'Overall ${topic.accuracyPercent.round()}% · '
                        'Latest ${topic.latestPercent.round()}% · '
                        'Best ${topic.bestPercent.round()}% · '
                        '${topic.attempted} questions · '
                        'Correct ${topic.correct} / Wrong ${topic.wrong} · '
                        '${topic.band.label} · ${topic.trend.label}'
                        '${topic.syllabusStatus == null ? '' : ' · ${_statusMr(topic.syllabusStatus!)}'}'
                  : 'Not enough data',
            ),
            trailing: _BandChip(band: topic.band),
          ),
          if (topic.band != WeaknessBand.strong)
            Wrap(
              children: [
                TextButton(
                  onPressed: () => onAction(
                    const WeaknessAction(
                      kind: WeaknessActionKind.revise,
                      label: 'Revise Notes',
                    ),
                  ),
                  child: const Text('Revise Notes'),
                ),
                TextButton(
                  onPressed: () => onAction(
                    const WeaknessAction(
                      kind: WeaknessActionKind.mcq,
                      label: 'Practice MCQs',
                    ),
                  ),
                  child: const Text('Practice MCQs'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SyllabusMix extends StatelessWidget {
  const _SyllabusMix({required this.analysis});

  final WeaknessAnalysisResult analysis;

  @override
  Widget build(BuildContext context) {
    Widget row(String title, List<TopicWeaknessReport> items) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              if (items.isEmpty)
                const Text(
                  'Not enough data',
                  style: TextStyle(color: AppColors.textSecondary),
                )
              else
                for (final t in items)
                  CourseDynamicText(
                    '${t.subjectTitle} → ${t.label} (${t.accuracyPercent.round()}%)',
                  ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        row('Weak + incomplete', analysis.weakIncomplete),
        row('Weak + completed', analysis.weakCompleted),
        row('Strong + completed', analysis.strongCompleted),
      ],
    );
  }
}

class _ActionsList extends StatelessWidget {
  const _ActionsList({required this.analysis, required this.onAction});

  final WeaknessAnalysisResult analysis;
  final void Function(WeaknessAction action, TopicWeaknessReport topic)
  onAction;

  @override
  Widget build(BuildContext context) {
    final topics = analysis.priorityWeakAreas.take(5).toList();
    if (topics.isEmpty) {
      return const Text(
        'No recommended actions until a weak topic is recorded.',
        style: TextStyle(color: AppColors.textSecondary),
      );
    }
    return Column(
      children: [
        for (final topic in topics)
          for (final action
              in topic.actions
                  .where(
                    (action) =>
                        enableAiVideoFeature ||
                        action.kind != WeaknessActionKind.aiTeacher,
                  )
                  .take(2))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.orange,
              ),
              title: _ActionLabel(action: action, topic: topic),
              subtitle: CourseDynamicText(topic.label),
              onTap: () => onAction(action, topic),
            ),
      ],
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel({required this.action, required this.topic, this.style});

  final WeaknessAction action;
  final TopicWeaknessReport topic;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final marathi = action.kind == WeaknessActionKind.syllabus
        ? '${topic.label} पूर्ण करा'
        : switch (action.label) {
            'Practice targeted MCQs' => 'निवडक MCQ चा सराव करा',
            'Attempt related PYQs' => 'संबंधित PYQ सोडवा',
            _ => null,
          };
    return marathi == null
        ? CourseDynamicText(action.label, style: style)
        : CourseText(marathi, english: action.label, style: style);
  }
}

class _BandChip extends StatelessWidget {
  const _BandChip({required this.band});

  final WeaknessBand band;

  @override
  Widget build(BuildContext context) {
    final color = switch (band) {
      WeaknessBand.critical => Colors.red.shade700,
      WeaknessBand.weak => Colors.red.shade700,
      WeaknessBand.improving => AppColors.orange,
      WeaknessBand.strong => Colors.green.shade700,
      WeaknessBand.insufficient => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        band.label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

String _statusMr(SyllabusTopicStatus status) {
  switch (status) {
    case SyllabusTopicStatus.completed:
      return 'Completed';
    case SyllabusTopicStatus.inProgress:
      return 'In progress';
    case SyllabusTopicStatus.pending:
      return 'Pending';
  }
}
