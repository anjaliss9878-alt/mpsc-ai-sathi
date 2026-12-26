import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/result_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/daily_planner_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/test_attempt_progress_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';

/// Full-screen timed CBT/mock test attempt.
///
/// Questions, duration and the marking scheme all come from [test] (loaded
/// from Firestore by [MockTestsScreen]) instead of being hardcoded, so any
/// test added/edited from the Admin Panel is immediately attemptable here.
class CbtTestScreen extends StatefulWidget {
  const CbtTestScreen({
    super.key,
    required this.test,
    this.attemptProgressRepository,
    this.testResultRepository,
    this.shuffleOptions = false,
    this.saveMistakes,
    this.refreshDemoPlanner,
  });

  final TestItem test;
  final TestAttemptProgressRepository? attemptProgressRepository;
  final TestResultRepository? testResultRepository;
  final bool shuffleOptions;
  final bool? saveMistakes;
  final Future<void> Function()? refreshDemoPlanner;

  @override
  State<CbtTestScreen> createState() => _CbtTestScreenState();
}

class _CbtTestScreenState extends State<CbtTestScreen>
    with WidgetsBindingObserver {
  int currentQuestion = 0;
  late int remainingSeconds = widget.test.durationSeconds;
  Timer? timer;
  late final TestAttemptProgressRepository _attemptProgressRepository =
      widget.attemptProgressRepository ?? TestAttemptProgressRepository();
  bool _attemptReady = false;
  bool _submitting = false;
  String? _attemptError;
  int _secondsSinceSave = 0;
  TestResult? _pendingResult;

  late final List<int?> selectedAnswers = List.filled(
    widget.test.questions.length,
    null,
  );

  List<TestQuestion> get questions => widget.test.questions;

  late final List<List<int>> _optionOrders = [
    for (final question in questions)
      if (widget.shuffleOptions ||
          (widget.test.examId == kGroupCPrelimsExamId &&
              widget.test.courseTestType == 'mcq_bank'))
        shuffledMcqOptionIndices(
          question.options,
          seed: 'student-view-v1:${question.question}',
        )
      else
        List<int>.generate(question.options.length, (index) => index),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreAttempt();
  }

  Future<void> _restoreAttempt() async {
    try {
      final saved = await _attemptProgressRepository.load(widget.test.id);
      if (saved != null && saved.answers.length == selectedAnswers.length) {
        for (var index = 0; index < selectedAnswers.length; index++) {
          final answer = saved.answers[index];
          if (answer != null &&
              answer >= 0 &&
              answer < questions[index].options.length) {
            selectedAnswers[index] = answer;
          }
        }
        currentQuestion = saved.currentQuestion
            .clamp(0, (questions.length - 1).clamp(0, questions.length))
            .toInt();
        remainingSeconds = saved.remainingSeconds
            .clamp(1, widget.test.durationSeconds)
            .toInt();
      }
    } catch (error) {
      _attemptError = 'Could not restore saved attempt: $error';
    } finally {
      if (mounted) {
        setState(() => _attemptReady = true);
        if (questions.isNotEmpty) startTimer();
      }
    }
  }

  void startTimer() {
    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingSeconds > 0) {
        setState(() {
          remainingSeconds--;
          _secondsSinceSave++;
        });
        if (_secondsSinceSave >= 10) _saveProgress();
      } else {
        timer.cancel();
        submitTest();
      }
    });
  }

  String get timerText {
    final m = remainingSeconds ~/ 60;
    final s = remainingSeconds % 60;
    return "${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}";
  }

  void nextQuestion() {
    if (currentQuestion < questions.length - 1) {
      setState(() {
        currentQuestion++;
      });
      _saveProgress();
    }
  }

  void previousQuestion() {
    if (currentQuestion > 0) {
      setState(() {
        currentQuestion--;
      });
      _saveProgress();
    }
  }

  Future<void> _saveProgress() async {
    _secondsSinceSave = 0;
    try {
      await _attemptProgressRepository.save(
        testId: widget.test.id,
        answers: selectedAnswers,
        currentQuestion: currentQuestion,
        remainingSeconds: remainingSeconds,
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _attemptError = 'Could not save attempt progress: $error',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _saveProgress();
    }
  }

  Future<void> submitTest() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    timer?.cancel();

    final timeTakenSeconds = widget.test.durationSeconds - remainingSeconds;

    final questionResults = List.generate(questions.length, (i) {
      final q = questions[i];
      final order = _optionOrders[i];
      final selected = selectedAnswers[i];
      return QuestionResult(
        question: q.question,
        options: [for (final index in order) q.options[index]],
        correctIndex: order.indexOf(q.correctIndex),
        selectedIndex: selected == null ? null : order.indexOf(selected),
        explanation: q.explanation,
        questionEn: q.questionEn,
        optionsEn: q.optionsEn.length == q.options.length &&
                q.optionsEn.isNotEmpty &&
                q.optionsEn.every((option) => option.trim().isNotEmpty)
            ? [for (final index in order) q.optionsEn[index]]
            : const [],
        explanationEn: q.explanationEn,
        subjectId: q.subjectId,
        subjectTitle: q.subjectTitle,
        chapterId: q.chapterId,
        examYear: q.examYear,
      );
    });

    final attempted = questionResults.where((q) => q.isAttempted).length;
    final correct = questionResults.where((q) => q.isCorrect).length;
    final wrong = attempted - correct;
    final correctMarks = widget.test.correctMarks;
    final negativeMarks = widget.test.negativeMarks;
    final maxScore = questions.length * correctMarks;
    final score = (correct * correctMarks) - (wrong * negativeMarks);
    final percentage = maxScore == 0 ? 0.0 : (score / maxScore) * 100;

    final result = _pendingResult ??= TestResult(
      testTitle: courseLanguageController.isEnglish &&
              widget.test.titleEn.trim().isNotEmpty
          ? widget.test.titleEn
          : widget.test.title,
      dateTime: DateTime.now(),
      totalQuestions: questions.length,
      attempted: attempted,
      correct: correct,
      wrong: wrong,
      score: score,
      maxScore: maxScore,
      percentage: percentage,
      timeTakenSeconds: timeTakenSeconds,
      questionResults: questionResults,
    );

    try {
      final saveMistakes = await _shouldSaveMistakes();
      await (widget.testResultRepository ?? TestResultRepository.instance)
          .saveResult(
            result,
            testId: widget.test.id,
            subjectId: widget.test.subjectId,
            chapterId: widget.test.chapterId,
            recordMistakes: saveMistakes,
          );
    } catch (error) {
      if (mounted) {
        setState(
          () {
            _submitting = false;
            _attemptError = error is FirebaseException &&
                    error.code == 'permission-denied'
                ? 'Could not save your result: permission denied. '
                      'Please sign in again or contact support.'
                : 'Could not save your result. Please submit again: $error';
          },
        );
      }
      return;
    }
    try {
      await _attemptProgressRepository.clear(widget.test.id);
    } catch (error) {
      _attemptError =
          'Test completed, but saved attempt cleanup failed: $error';
    }
    if (widget.test.isFreeDemo) {
      try {
        await (widget.refreshDemoPlanner ?? _refreshDemoPlanner)();
      } catch (error) {
        _attemptError = [
          ?_attemptError,
          'Result saved, but the Daily Planner could not be updated: $error. Open the planner to retry.',
        ].join('\n');
      }
    }

    if (!mounted) return;
    if (_attemptError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_attemptError!)));
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          test: widget.test,
          shuffleOptions: widget.shuffleOptions,
        ),
      ),
    );
  }

  Future<bool> _shouldSaveMistakes() async {
    final override = widget.saveMistakes;
    if (override != null) return override;
    final uid = authService.currentUser?.uid;
    if (uid == null) return false;
    try {
      return await groupCContentAccess.canAccessPaidContent(uid);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not verify paid access; wrong answers were not saved: $error',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _refreshDemoPlanner() async {
    final uid = authService.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to update your planner.');
    await dailyPlannerService.refreshAfterDemo(uid);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_attemptReady) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            courseLanguageController.isEnglish &&
                    widget.test.titleEn.trim().isNotEmpty
                ? widget.test.titleEn
                : widget.test.title,
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            courseLanguageController.isEnglish &&
                    widget.test.titleEn.trim().isNotEmpty
                ? widget.test.titleEn
                : widget.test.title,
          ),
        ),
        body: const Center(child: Text('This test has no questions yet.')),
      );
    }

    final question = questions[currentQuestion];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Exit test?'),
            content: const Text('Your progress in this attempt will be lost.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Exit'),
              ),
            ],
          ),
        );
        if (shouldExit ?? false) {
          await _saveProgress();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            courseLanguageController.isEnglish &&
                    widget.test.titleEn.trim().isNotEmpty
                ? widget.test.titleEn
                : widget.test.title,
            overflow: TextOverflow.ellipsis,
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(48),
            child: CourseLanguageToggle(),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  timerText,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: courseLanguageController,
          builder: (context, _) {
            final english = courseLanguageController.isEnglish;
            final questionText = english && question.questionEn.trim().isNotEmpty
                ? question.questionEn
                : question.question;
            final options = english &&
                    question.optionsEn.isNotEmpty &&
                    question.optionsEn.length == question.options.length &&
                    question.optionsEn.every((option) => option.trim().isNotEmpty)
                ? question.optionsEn
                : question.options;
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Question ${currentQuestion + 1}/${questions.length}",
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(questionText, style: const TextStyle(fontSize: 20)),
                  if (_attemptError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _attemptError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Expanded(
                    child: RadioGroup<int>(
                      groupValue: selectedAnswers[currentQuestion],
                      onChanged: (value) {
                        setState(() {
                          selectedAnswers[currentQuestion] = value;
                        });
                        _saveProgress();
                      },
                      child: ListView(
                        children: _optionOrders[currentQuestion]
                            .map(
                              (index) => RadioListTile<int>(
                                title: Text(options[index]),
                                value: index,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ElevatedButton(
                        onPressed:
                            currentQuestion == 0 ? null : previousQuestion,
                        child: const Text("Previous"),
                      ),
                      currentQuestion == questions.length - 1
                          ? ElevatedButton(
                              onPressed: _submitting ? null : submitTest,
                              child: const Text("Submit"),
                            )
                          : ElevatedButton(
                              onPressed: nextQuestion,
                              child: const Text("Next"),
                            ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
