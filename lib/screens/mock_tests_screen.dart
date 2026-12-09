import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/cbt_test_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/feature_screen_scaffold.dart';

class MockTestsScreen extends StatefulWidget {
  const MockTestsScreen({
    super.key,
    this.title = 'Mock Tests',
    this.examId,
    this.subjectId,
    this.chapterId,
    this.courseSlotId,
    this.courseTestType,
    this.testIds,
    this.repository,
    this.attempts,
    this.crashCourseRepository,
    this.crashCourseSubjectId,
    this.includeAllCrashCourseSubjects = false,
    this.uid,
    this.canAccessPaidContent,
    this.freePreview = false,
  });

  final String title;
  final String? examId;
  final String? subjectId;
  final String? chapterId;
  final String? courseSlotId;
  final String? courseTestType;
  final List<String>? testIds;
  final TestRepository? repository;
  final TestAttemptProgressRepository? attempts;
  final CrashCourseRepository? crashCourseRepository;
  final String? crashCourseSubjectId;
  final bool includeAllCrashCourseSubjects;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final bool freePreview;

  @override
  State<MockTestsScreen> createState() => _MockTestsScreenState();
}

class _MockTestsScreenState extends State<MockTestsScreen> {
  late final TestAttemptProgressRepository _attempts =
      widget.attempts ?? TestAttemptProgressRepository();
  Future<Map<String, TestAttemptDisplayStatus>>? _statusesFuture;
  String _statusKey = '';

  Future<Map<String, TestAttemptDisplayStatus>> _loadStatuses(
    List<TestItem> tests,
  ) {
    final key = tests.map((test) => test.id).join('|');
    if (_statusesFuture == null || _statusKey != key) {
      _statusKey = key;
      _statusesFuture =
          Future.wait(tests.map((test) => _attempts.loadStatus(test.id))).then((
            statuses,
          ) {
            return {
              for (var index = 0; index < tests.length; index++)
                tests[index].id: statuses[index],
            };
          });
    }
    return _statusesFuture!;
  }

  Future<void> _openTest(TestItem test, {bool? isFreePreview}) async {
    if ((isFreePreview != null || test.isFreeDemo) &&
        (widget.uid ?? authService.currentUser?.uid) == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to open this test.')),
      );
      return;
    }
    final isFullLengthMock = widget.courseTestType == 'full_length';
    final requiresPaidAccess =
        isFullLengthMock || (isFreePreview == false && !test.isFreeDemo);
    var hasPaidAccess = false;
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid != null) {
      try {
        hasPaidAccess =
            await (widget.canAccessPaidContent ??
                groupCContentAccess.canAccessPaidContent)(uid);
      } catch (error) {
        if (!mounted) return;
        if (requiresPaidAccess) {
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Could not verify course enrollment'),
              content: Text('$error'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not verify paid access; this preview can continue, '
              'but mistakes will not be saved. $error',
            ),
          ),
        );
      }
    }
    if (requiresPaidAccess) {
      if (!mounted) return;
      if (!hasPaidAccess) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Group C Course'),
            content: const Text(
              'This item is available to enrolled students. Open content '
              'marked FREE DEMO for a free preview.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CbtTestScreen(
          test: test,
          attemptProgressRepository: widget.attempts,
          shuffleOptions: isFreePreview != null,
          saveMistakes: hasPaidAccess,
        ),
      ),
    );
    if (mounted) setState(() => _statusesFuture = null);
  }

  @override
  Widget build(BuildContext context) {
    final tests = (widget.repository ?? testRepository).watchPublished(
        examId: widget.examId,
        subjectId: widget.subjectId,
        chapterId: widget.chapterId,
        courseSlotId: widget.courseSlotId,
        courseTestType: widget.courseTestType,
      );
    return StreamBuilder<List<TestItem>>(
      stream: tests,
      builder: (context, snapshot) {
        if (widget.includeAllCrashCourseSubjects) {
          final repository =
              widget.crashCourseRepository ?? CrashCourseRepository();
          return StreamBuilder<List<GroupCMcqTest>>(
            stream: repository.watchAllPublishedMcqTests(),
            builder: (context, bankSnapshot) =>
                _buildList(snapshot, bankSnapshot),
          );
        }
        final subjectId = widget.crashCourseSubjectId;
        if (subjectId == null) return _buildList(snapshot);
        final repository =
            widget.crashCourseRepository ?? CrashCourseRepository();
        return StreamBuilder<List<CrashCourseItem>>(
          stream: repository.subjects(),
          builder: (context, subjectSnapshot) {
            if (subjectSnapshot.hasError) {
              return Center(
                child: Text(
                  'Could not load course subjects: ${subjectSnapshot.error}',
                ),
              );
            }
            if (!subjectSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final isFreeDemo =
                subjectSnapshot.data!
                    .where((subject) => subject.id == subjectId)
                    .firstOrNull
                    ?.isFreeDemo ==
                true;
            return StreamBuilder<List<CrashCourseItem>>(
              stream: repository.chapters(subjectId),
              builder: (context, chapterSnapshot) {
                if (chapterSnapshot.hasError) {
                  return Center(
                    child: Text(
                      'Could not load course chapters: ${chapterSnapshot.error}',
                    ),
                  );
                }
                if (!chapterSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final freeChapters = chapterSnapshot.data!
                    .where((chapter) => chapter.isFreeDemo)
                    .map((chapter) => chapter.id)
                    .toSet();
                return StreamBuilder<List<GroupCMcqTest>>(
                  stream: repository.watchPublishedMcqTests(subjectId),
                  builder: (context, bankSnapshot) => _buildList(
                    snapshot,
                    bankSnapshot,
                    isFreeDemo,
                    freeChapters,
                    widget.chapterId,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildList(
    AsyncSnapshot<List<TestItem>> snapshot, [
    AsyncSnapshot<List<GroupCMcqTest>>? bankSnapshot,
    bool subjectIsFreeDemo = false,
    Set<String> freeChapters = const {},
    String? chapterId,
  ]) {
    final bankItems = bankSnapshot?.data ?? const <GroupCMcqTest>[];
    final slotItems = [
      for (final test in snapshot.data ?? const <TestItem>[])
        if (widget.testIds == null || widget.testIds!.contains(test.id))
          if (chapterId == null ||
            chapterId.isEmpty ||
            test.chapterId == chapterId ||
            test.questions.any((question) => question.chapterId == chapterId))
          if (subjectIsFreeDemo || freeChapters.contains(test.chapterId))
            test.copyWith(isFreeDemo: true)
          else
            test,
    ];
    final filteredBankItems = [
      for (final item in bankItems)
        if (chapterId == null ||
            chapterId.isEmpty ||
            item.test.chapterId == chapterId ||
            item.test.questions.any(
              (question) => question.chapterId == chapterId,
            ))
          item,
    ];
    final items = [...slotItems, ...filteredBankItems.map((item) => item.test)];
    final hasError = snapshot.hasError || (bankSnapshot?.hasError ?? false);
    final loading = bankSnapshot == null
        ? !snapshot.hasData && !snapshot.hasError
        : !snapshot.hasData &&
              !snapshot.hasError &&
              !bankSnapshot.hasData &&
              !bankSnapshot.hasError;
    return FutureBuilder<Map<String, TestAttemptDisplayStatus>>(
      future: _loadStatuses(items),
      builder: (context, statusSnapshot) {
        final statuses = statusSnapshot.data ?? const {};
        return FeatureScreenScaffold(
          title: widget.title,
          icon: Icons.assignment_rounded,
          description: widget.courseTestType == 'full_length'
              ? 'Full-Length Test Series · 100 MCQs · 60 minutes per paper.'
              : 'Attempt published MPSC Combine tests with timed sessions.',
          headerAction: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.timer_rounded,
                  color: AppColors.navy,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    loading
                        ? 'Loading tests…'
                        : hasError
                        ? 'Could not load tests'
                        : '${items.length} test${items.length == 1 ? '' : 's'} available',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          isLoading: loading,
          emptyMessage: hasError
              ? 'चाचणी लोड करता आली नाही. (Could not load tests.)'
              : bankSnapshot != null && items.isEmpty
              ? 'या विषयाच्या सराव चाचण्या लवकरच अपलोड होतील.'
              : bankSnapshot != null
              ? ''
              : 'No tests are available yet.',
          items: hasError
              ? const [
                  PlaceholderListItem(
                    title: 'Could not load tests',
                    subtitle: 'Please check your connection and try again.',
                    icon: Icons.cloud_off_rounded,
                  ),
                ]
              : [
                  ...slotItems.map(
                    (test) => PlaceholderListItem(
                      title: test.title,
                      subtitle:
                          '${test.questions.length} questions · '
                          '${test.durationSeconds ~/ 60} min · '
                          '${test.isFreeDemo ? 'FREE DEMO · ' : ''}'
                          '${statuses[test.id]?.label ?? 'Loading attempt status…'}',
                      icon: Icons.assignment_turned_in_rounded,
                      onTap: test.questions.isEmpty
                          ? null
                          : () => _openTest(
                              test,
                              isFreePreview:
                                  widget.freePreview || test.isFreeDemo,
                            ),
                    ),
                  ),
                  ...filteredBankItems.map(
                    (item) => PlaceholderListItem(
                      title: item.test.title,
                      subtitle:
                          '${item.test.questions.length} questions · '
                          '${item.test.durationSeconds ~/ 60} min · '
                          '${item.isFreePreview || item.test.isFreeDemo || subjectIsFreeDemo || freeChapters.contains(item.test.chapterId) ? 'FREE DEMO · ' : ''}'
                          '${statuses[item.test.id]?.label ?? 'Loading attempt status…'}',
                      icon: Icons.assignment_turned_in_rounded,
                      onTap: item.test.questions.isEmpty
                          ? null
                          : () => _openTest(
                              subjectIsFreeDemo ||
                                      freeChapters.contains(item.test.chapterId)
                                  ? item.test.copyWith(isFreeDemo: true)
                                  : item.test,
                              isFreePreview:
                                  widget.freePreview || item.isFreePreview,
                            ),
                    ),
                  ),
                ],
        );
      },
    );
  }
}
