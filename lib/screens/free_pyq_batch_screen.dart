import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/test_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';

class FreePyqBatchScreen extends StatefulWidget {
  const FreePyqBatchScreen({
    super.key,
    this.repository,
    this.mcqRepository,
    this.notesRepository,
    this.testRepository,
    this.uid,
    this.canAccessPaidContent,
  });

  final PyqRepository? repository;
  final McqRepository? mcqRepository;
  final NotesRepository? notesRepository;
  final TestRepository? testRepository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<FreePyqBatchScreen> createState() => _FreePyqBatchScreenState();
}

class _FreePyqBatchScreenState extends State<FreePyqBatchScreen> {
  late final PyqRepository _repository;
  late final Stream<List<PyqItem>> _publishedPyqs;
  late final Stream<List<McqItem>> _publishedMcqs;
  late final Stream<List<NoteItem>> _publishedNotes;
  late final Stream<List<TestItem>> _publishedTests;

  String? get _uid => widget.uid ?? authService.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? pyqRepository;
    _publishedPyqs = _repository.watchPublished();
    _publishedMcqs =
        widget.mcqRepository?.watchPublished() ??
        McqRepository(
          firestore: _repository.firestore,
          includeGroupCCourseContent: true,
        ).watchPublished();
    _publishedNotes =
        widget.notesRepository?.watchPublishedNotes() ??
        NotesRepository(firestore: _repository.firestore).watchPublishedNotes();
    _publishedTests =
        widget.testRepository?.watchPublished() ??
        TestRepository(firestore: _repository.firestore).watchPublished();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PYQ बॅच FREE')),
      body: StreamBuilder<List<PyqItem>>(
        stream: _publishedPyqs,
        builder: (context, pyqSnapshot) => StreamBuilder<List<McqItem>>(
          stream: _publishedMcqs,
          builder: (context, mcqSnapshot) => StreamBuilder<List<NoteItem>>(
            stream: _publishedNotes,
            builder: (context, noteSnapshot) => StreamBuilder<List<TestItem>>(
              stream: _publishedTests,
              builder: (context, testSnapshot) => _buildContent(
                context,
                pyqSnapshot,
                mcqSnapshot,
                noteSnapshot,
                testSnapshot,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AsyncSnapshot<List<PyqItem>> pyqSnapshot,
    AsyncSnapshot<List<McqItem>> mcqSnapshot,
    AsyncSnapshot<List<NoteItem>> noteSnapshot,
    AsyncSnapshot<List<TestItem>> testSnapshot,
  ) {
    final snapshots = [
      pyqSnapshot,
      mcqSnapshot,
      noteSnapshot,
      testSnapshot,
    ];
    if (snapshots.every((snapshot) => snapshot.hasError)) {
      return ErrorState(
        message:
            'Could not load uploaded PYQ or practice questions.\n'
            '${pyqSnapshot.error}\n${mcqSnapshot.error}\n${testSnapshot.error}',
      );
    }
    if (snapshots.any(
      (snapshot) => !snapshot.hasData && !snapshot.hasError,
    )) {
      return const LoadingState();
    }

    final published = pyqSnapshot.data ?? const <PyqItem>[];
    final practiceItems = buildFreePyqPracticeItems(
      pyqs: published,
      mcqs: mcqSnapshot.data ?? const <McqItem>[],
      notes: noteSnapshot.data ?? const <NoteItem>[],
      tests: testSnapshot.data ?? const <TestItem>[],
    );
    final sets = groupFreePyqSets(practiceItems);
    final papers = published
        .where(
          (item) =>
              item.isStudentVisible &&
              !item.isStructuredQuestion &&
              item.fileUrl.trim().isNotEmpty,
        )
        .toList();
    final sourceErrors = [
      for (final snapshot in snapshots)
        if (snapshot.hasError) snapshot.error.toString(),
    ];
    if (sets.isEmpty && papers.isEmpty && sourceErrors.isEmpty) {
      return const EmptyState(
        icon: Icons.history_edu_outlined,
        message: 'No published PYQ or chapter-practice questions are available yet.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (sourceErrors.isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Some question sources could not be loaded; showing available '
                'content.\n${sourceErrors.join('\n')}',
              ),
            ),
          ),
        Card(
          color: AppColors.navy,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FREE PYQ Practice',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Attempt published PYQ and chapter-practice questions by '
                  'subject and year. Your score, accuracy, and answer key are free.',
                  style: TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        if (sets.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Subject-wise & Year-wise Sets',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final set in sets)
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.quiz_outlined,
                  color: AppColors.navy,
                ),
                title: Text(set.title),
                subtitle: Text('${set.questions.length} questions · FREE'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openSet(set),
              ),
            ),
        ],
        if (papers.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Uploaded PYQ Papers',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final paper in papers)
            Card(
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(paper.title.isEmpty ? 'PYQ paper' : paper.title),
                subtitle: Text(
                  [
                    if (paper.subject.trim().isNotEmpty) paper.subject,
                    if (paper.year != null) '${paper.year}',
                    if (paper.examName.trim().isNotEmpty) paper.examName,
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => openExternalLink(context, paper.fileUrl),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _openSet(FreePyqSet set) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to attempt a free PYQ set.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FreePyqQuizScreen(
          set: set,
          uid: uid,
          canAccessPaidContent: widget.canAccessPaidContent,
        ),
      ),
    );
  }
}

class FreePyqSet {
  const FreePyqSet({
    required this.subject,
    required this.year,
    required this.examName,
    required this.questions,
  });

  final String subject;
  final int? year;
  final String examName;
  final List<PyqItem> questions;

  String get title => [
    subject,
    year == null ? 'Year not specified' : '$year',
    if (examName.isNotEmpty) examName,
  ].join(' · ');
}

List<FreePyqSet> groupFreePyqSets(Iterable<PyqItem> published) {
  final grouped = <String, List<PyqItem>>{};
  final metadata = <String, (String, int?, String)>{};
  for (final item in published) {
    if (!item.isStudentVisible ||
        !item.isStructuredQuestion ||
        item.options.length < 2 ||
        item.correctIndex < 0 ||
        item.correctIndex >= item.options.length) {
      continue;
    }
    final subject = item.subject.trim().isNotEmpty
        ? item.subject.trim()
        : item.subjectId.trim().isNotEmpty
        ? item.subjectId.trim()
        : 'Other subjects';
    final examName = item.examName.trim();
    final key = '${subject.toLowerCase()}\u0000${item.year ?? ''}\u0000${examName.toLowerCase()}';
    grouped.putIfAbsent(key, () => []).add(item);
    metadata.putIfAbsent(key, () => (subject, item.year, examName));
  }
  final sets = [
    for (final entry in grouped.entries)
      FreePyqSet(
        subject: metadata[entry.key]!.$1,
        year: metadata[entry.key]!.$2,
        examName: metadata[entry.key]!.$3,
        questions: List.unmodifiable(entry.value),
      ),
  ];
  sets.sort((a, b) {
    final subjectOrder = a.subject.toLowerCase().compareTo(
      b.subject.toLowerCase(),
    );
    if (subjectOrder != 0) return subjectOrder;
    final yearOrder = (b.year ?? -1).compareTo(a.year ?? -1);
    if (yearOrder != 0) return yearOrder;
    return a.examName.toLowerCase().compareTo(b.examName.toLowerCase());
  });
  return List.unmodifiable(sets);
}

List<PyqItem> buildFreePyqPracticeItems({
  required Iterable<PyqItem> pyqs,
  required Iterable<McqItem> mcqs,
  Iterable<NoteItem> notes = const <NoteItem>[],
  required Iterable<TestItem> tests,
}) {
  final candidates = <PyqItem>[
    ...pyqs.where((item) => item.isStudentVisible),
    for (final item in mcqs)
      if (item.isStudentVisible &&
          !item.isAiPracticeQuestion &&
          item.options.length >= 2 &&
          item.correctIndex >= 0 &&
          item.correctIndex < item.options.length)
        PyqItem(
          id: 'mcq:${item.id}',
          title: item.setTitle,
          subtitle: item.difficulty,
          fileUrl: '',
          order: item.order,
          year: _extractQuestionYear([
            item.setTitle,
            ...item.tags,
          ].join(' ')),
          examName: item.setTitle.trim().isEmpty
              ? 'Chapter MCQ Practice'
              : item.setTitle.trim(),
          question: item.question,
          answer: item.options[item.correctIndex],
          explanation: item.explanation,
          subjectId: item.subjectId,
          chapterId: item.chapterId,
          subject: item.subject,
          published: true,
          examId: item.examId,
          targetGroup: item.targetGroup,
          topicId: item.topicId,
          options: item.options,
          correctIndex: item.correctIndex,
          source: 'mcqs',
        ),
    for (final note in notes)
      if (note.isStudentVisible)
        for (var index = 0; index < note.mcqs.length; index++)
          if (note.mcqs[index].question.trim().isNotEmpty &&
          note.mcqs[index].options.length >= 2 &&
          note.mcqs[index].correctIndex >= 0 &&
          note.mcqs[index].correctIndex < note.mcqs[index].options.length)
        PyqItem(
          id: 'note:${note.id}:$index',
          title: note.title,
          subtitle: note.description,
          fileUrl: '',
          order: index,
          year: _extractQuestionYear(
            '${note.title} ${note.tags.join(' ')}',
          ),
          examName: note.title.trim().isEmpty
              ? 'Chapter Note Practice'
              : note.title.trim(),
          question: note.mcqs[index].question,
          answer: note.mcqs[index].options[note.mcqs[index].correctIndex],
          explanation: note.mcqs[index].explanation,
          subjectId: note.subjectId,
          chapterId: note.chapterId,
          subject: note.subjectId.replaceAll('_', ' '),
          published: true,
          examId: note.examId,
          topicId: note.topicId,
          options: note.mcqs[index].options,
          correctIndex: note.mcqs[index].correctIndex,
          source: 'chapter-notes',
        ),
    for (final test in tests)
      if (test.isStudentVisible && test.courseTestType != 'full_length')
        for (var index = 0; index < test.questions.length; index++)
          if (test.questions[index].question.trim().isNotEmpty &&
              test.questions[index].options.length >= 2 &&
              test.questions[index].correctIndex >= 0 &&
              test.questions[index].correctIndex <
                  test.questions[index].options.length)
            PyqItem(
              id: 'test:${test.id}:$index',
              title: test.title,
              subtitle: test.subtitle,
              fileUrl: '',
              order: test.order * 1000 + index,
              year: test.questions[index].examYear,
              examName: test.title,
              question: test.questions[index].question,
              answer: test.questions[index]
                  .options[test.questions[index].correctIndex],
              explanation: test.questions[index].explanation,
              subjectId: test.questions[index].subjectId.isNotEmpty
                  ? test.questions[index].subjectId
                  : test.subjectId,
              chapterId: test.questions[index].chapterId.isNotEmpty
                  ? test.questions[index].chapterId
                  : test.chapterId,
              subject: test.questions[index].subjectTitle,
              published: true,
              examId: test.examId,
              targetGroup: test.targetGroup,
              topicId: test.topicId,
              options: test.questions[index].options,
              correctIndex: test.questions[index].correctIndex,
              source: 'tests',
            ),
  ];
  final seen = <String>{};
  return [
    for (final item in candidates)
      if (seen.add(_freeQuestionIdentity(item))) item,
  ];
}

int? _extractQuestionYear(String source) {
  final match = RegExp(r'\b(?:19|20)\d{2}\b').firstMatch(source);
  return match == null ? null : int.tryParse(match.group(0)!);
}

String _freeQuestionIdentity(PyqItem item) => [
  item.subjectId.trim().toLowerCase(),
  item.question.trim().toLowerCase(),
  item.options.map((option) => option.trim().toLowerCase()).join('\u0000'),
  item.correctIndex,
].join('\u0001');

class FreePyqAnswer {
  const FreePyqAnswer({required this.item, required this.selectedIndex});

  final PyqItem item;
  final int? selectedIndex;

  bool get isCorrect =>
      !item.isCancelled && selectedIndex == item.correctIndex;
}

class FreePyqQuizScreen extends StatefulWidget {
  const FreePyqQuizScreen({
    super.key,
    required this.set,
    required this.uid,
    this.canAccessPaidContent,
    this.testResultRepository,
  });

  final FreePyqSet set;
  final String uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final TestResultRepository? testResultRepository;

  @override
  State<FreePyqQuizScreen> createState() => _FreePyqQuizScreenState();
}

class _FreePyqQuizScreenState extends State<FreePyqQuizScreen> {
  late final List<int?> _selectedAnswers = List.filled(
    widget.set.questions.length,
    null,
  );
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final answers = [
      for (var index = 0; index < widget.set.questions.length; index++)
        FreePyqAnswer(
          item: widget.set.questions[index],
          selectedIndex: _selectedAnswers[index],
        ),
    ];
    late final bool hasPaidAccess;
    try {
      hasPaidAccess = await (widget.canAccessPaidContent ??
          groupCContentAccess.canAccessPaidContent)(widget.uid);
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not verify course access: $error')),
      );
      return;
    }
    if (hasPaidAccess) {
      try {
        final scoredAnswers = answers.where((answer) => !answer.item.isCancelled);
        await (widget.testResultRepository ?? TestResultRepository.instance)
            .savePracticeAttempt(
          title: widget.set.title,
          kind: 'pyq',
          subjectId: widget.set.questions.first.subjectId,
          questionResults: [
            for (final answer in scoredAnswers)
              QuestionResult(
                question: answer.item.question,
                options: answer.item.options,
                correctIndex: answer.item.correctIndex,
                selectedIndex: answer.selectedIndex,
                explanation: answer.item.explanation,
                subjectId: answer.item.subjectId,
                subjectTitle: answer.item.subject,
                chapterId: answer.item.chapterId,
                examYear: answer.item.year,
              ),
          ],
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Your result is ready, but Mistake Book saving failed: $error',
            ),
          ),
        );
      }
    }
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => FreePyqResultScreen(
          title: widget.set.title,
          answers: answers,
          hasPaidAccess: hasPaidAccess,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Free PYQ Practice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.set.title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          for (var questionIndex = 0;
              questionIndex < widget.set.questions.length;
              questionIndex++)
            _questionCard(widget.set.questions[questionIndex], questionIndex),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: Text(_submitting ? 'Submitting…' : 'Submit PYQ Set'),
          ),
        ],
      ),
    );
  }

  Widget _questionCard(PyqItem item, int questionIndex) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${questionIndex + 1}. ${item.question}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (item.isCancelled)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Cancelled question · not scored'),
            ),
          RadioGroup<int>(
            groupValue: _selectedAnswers[questionIndex],
            onChanged: (value) {
              if (_submitting || item.isCancelled) return;
              setState(() => _selectedAnswers[questionIndex] = value);
            },
            child: Column(
              children: [
                for (var optionIndex = 0;
                    optionIndex < item.options.length;
                    optionIndex++)
                  RadioListTile<int>(
                    contentPadding: EdgeInsets.zero,
                    enabled: !_submitting && !item.isCancelled,
                    value: optionIndex,
                    title: Text(
                      '${String.fromCharCode(65 + optionIndex)}. ${item.options[optionIndex]}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class FreePyqResultScreen extends StatelessWidget {
  const FreePyqResultScreen({
    super.key,
    required this.title,
    required this.answers,
    required this.hasPaidAccess,
  });

  final String title;
  final List<FreePyqAnswer> answers;
  final bool hasPaidAccess;

  int get _scoredCount => answers.where((answer) => !answer.item.isCancelled).length;
  int get _correctCount => answers.where((answer) => answer.isCorrect).length;
  int get _attemptedCount => answers
      .where((answer) => !answer.item.isCancelled && answer.selectedIndex != null)
      .length;
  int get _wrongCount => answers
      .where(
        (answer) =>
            !answer.item.isCancelled &&
            answer.selectedIndex != null &&
            !answer.isCorrect,
      )
      .length;
  double get _accuracy =>
      _attemptedCount == 0 ? 0 : _correctCount / _attemptedCount * 100;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PYQ Result')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Score: $_correctCount / $_scoredCount',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('Accuracy: ${_accuracy.toStringAsFixed(1)}%'),
                ],
              ),
            ),
          ),
          if (!hasPaidAccess) ...[
            const SizedBox(height: 8),
            Card(
              color: const Color(0xFFFFF5D6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.gold),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'तुमचे $_wrongCount प्रश्न चुकले आहेत — हे सर्व प्रश्न ऑटो मिस्टेक बुकमध्ये सेव्ह करण्यासाठी आणि ३० दिवसांचा स्मार्ट प्लॅनर, प्रिंटेबल नोट्स व वीकनेस ट्रॅकर अनलॉक करण्यासाठी फक्त ₹99 मध्ये जॉईन करा.',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      key: const ValueKey('free-pyq-upgrade-cta'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GroupCRevisionCourseScreen(),
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                      ),
                      child: const Text('View Mission 24 Jan · ₹99'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Answer Key',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          for (var index = 0; index < answers.length; index++)
            _answerCard(index + 1, answers[index]),
        ],
      ),
    );
  }

  Widget _answerCard(int number, FreePyqAnswer answer) {
    final item = answer.item;
    final correctAnswer = item.options[item.correctIndex];
    final selected = answer.selectedIndex;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. ${item.question}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              item.isCancelled
                  ? 'Cancelled · not scored'
                  : selected == null
                  ? 'Not attempted'
                  : answer.isCorrect
                  ? 'Correct'
                  : 'Wrong',
            ),
            if (selected != null)
              Text('Your answer: ${item.options[selected]}'),
            Text('Correct answer: $correctAnswer'),
            if (item.explanation.trim().isNotEmpty)
              Text('Explanation: ${item.explanation}'),
          ],
        ),
      ),
    );
  }
}


