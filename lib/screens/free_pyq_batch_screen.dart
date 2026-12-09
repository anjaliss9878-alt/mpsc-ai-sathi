import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_video_player_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/models/video_item.dart'
    show youtubeThumbnailFor;

class FreePyqBatchScreen extends StatefulWidget {
  const FreePyqBatchScreen({
    super.key,
    this.repository,
    this.videoRepository,
    this.uid,
    this.canAccessPaidContent,
  });

  final PyqRepository? repository;
  final PyqVideoRepository? videoRepository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<FreePyqBatchScreen> createState() => _FreePyqBatchScreenState();
}

class _FreePyqBatchScreenState extends State<FreePyqBatchScreen> {
  late final PyqRepository _repository;
  late final Stream<List<PyqItem>> _publishedPyqs;
  late final Stream<List<PyqVideoItem>> _publishedVideos;
  String _pyqSubject = '';
  String _pyqYear = '';
  String _videoSubject = '';
  String _videoYear = '';

  String? get _uid => widget.uid ?? authService.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? pyqRepository;
    _publishedPyqs = _repository.watchPublished();
    _publishedVideos =
        (widget.videoRepository ??
                PyqVideoRepository(firestore: _repository.firestore))
            .watchPublished();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('PYQ बॅच FREE'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'PYQ सराव व स्पष्टीकरण'),
              Tab(text: 'PYQ व्हिडिओ'),
            ],
          ),
        ),
        body: StreamBuilder<List<PyqItem>>(
          stream: _publishedPyqs,
          builder: (context, pyqSnapshot) => StreamBuilder<List<PyqVideoItem>>(
            stream: _publishedVideos,
            builder: (context, videoSnapshot) => TabBarView(
              children: [
                _buildPyqTab(context, pyqSnapshot),
                _buildVideoTab(context, videoSnapshot),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPyqTab(
    BuildContext context,
    AsyncSnapshot<List<PyqItem>> pyqSnapshot,
  ) {
    final published = pyqSnapshot.data ?? const <PyqItem>[];
    final visible = published.where((item) => item.isStudentVisible).toList();
    if (pyqSnapshot.hasError) {
      return ErrorState(message: 'Could not load PYQs: ${pyqSnapshot.error}');
    }
    if (!pyqSnapshot.hasData) return const LoadingState();
    if (visible.isEmpty) {
      return const EmptyState(
        icon: Icons.history_edu_outlined,
        message: 'PYQ संच लवकरच अपलोड केले जातील',
      );
    }
    final subjects =
        visible.map((item) => _pyqSubjectName(item)).toSet().toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final years =
        visible.map((item) => item.year).whereType<int>().toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    final selectedSubject = subjects.contains(_pyqSubject) ? _pyqSubject : '';
    final selectedYear = years.any((year) => '$year' == _pyqYear)
        ? _pyqYear
        : '';
    final filtered = visible.where((item) {
      return (selectedSubject.isEmpty ||
              _pyqSubjectName(item) == selectedSubject) &&
          (selectedYear.isEmpty || item.year?.toString() == selectedYear);
    }).toList();
    final sets = groupFreePyqSets(filtered);
    final papers = filtered
        .where(
          (item) =>
              !item.isStructuredQuestion && item.fileUrl.trim().isNotEmpty,
        )
        .toList();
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
                  'FREE PYQ Practice',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Solve official previous-year questions, review detailed '
                  'explanations and see your score for free.',
                  style: TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _filterControls(
          subjects: subjects,
          years: years,
          subject: selectedSubject,
          year: selectedYear,
          onSubjectChanged: (value) => setState(() => _pyqSubject = value),
          onYearChanged: (value) => setState(() => _pyqYear = value),
        ),
        if (sets.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'PYQ संच',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final set in sets)
            Card(
              child: ListTile(
                leading: const Icon(Icons.quiz_outlined, color: AppColors.navy),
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
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
        if (sets.isEmpty && papers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'निवडलेल्या विषयासाठी किंवा वर्षासाठी PYQ उपलब्ध नाहीत.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _buildVideoTab(
    BuildContext context,
    AsyncSnapshot<List<PyqVideoItem>> snapshot,
  ) {
    if (snapshot.hasError) {
      return ErrorState(
        message: 'Could not load PYQ videos: ${snapshot.error}',
      );
    }
    if (!snapshot.hasData) return const LoadingState();
    final videos = snapshot.data!
        .where((item) => item.isStudentVisible)
        .toList();
    if (videos.isEmpty) {
      return const EmptyState(
        icon: Icons.ondemand_video_outlined,
        message: 'PYQ स्पष्टीकरण व्हिडिओ लवकरच अपलोड केले जातील',
      );
    }
    final subjects = videos.map((item) => item.subject).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final years =
        videos.map((item) => item.year).whereType<int>().toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    final selectedSubject = subjects.contains(_videoSubject)
        ? _videoSubject
        : '';
    final selectedYear = years.any((year) => '$year' == _videoYear)
        ? _videoYear
        : '';
    final filtered = videos.where((item) {
      return (selectedSubject.isEmpty || item.subject == selectedSubject) &&
          (selectedYear.isEmpty || item.year?.toString() == selectedYear);
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _filterControls(
          subjects: subjects,
          years: years,
          subject: selectedSubject,
          year: selectedYear,
          onSubjectChanged: (value) => setState(() => _videoSubject = value),
          onYearChanged: (value) => setState(() => _videoYear = value),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'निवडलेल्या विषयासाठी किंवा वर्षासाठी व्हिडिओ उपलब्ध नाहीत.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final video in filtered)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    youtubeThumbnailFor(video.videoUrl) ?? '',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: AppColors.navy,
                      child: Center(
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          color: AppColors.gold,
                          size: 56,
                        ),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  title: Text(video.title),
                  subtitle: Text(
                    [
                      video.subject,
                      if (video.year != null) '${video.year}',
                      if (video.topic.isNotEmpty) video.topic,
                      if (video.description.isNotEmpty) video.description,
                    ].join(' · '),
                  ),
                  trailing: const Icon(
                    Icons.play_circle_outline_rounded,
                    color: AppColors.navy,
                  ),
                  onTap: () => _openVideo(video),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _filterControls({
    required List<String> subjects,
    required List<int> years,
    required String subject,
    required String year,
    required ValueChanged<String> onSubjectChanged,
    required ValueChanged<String> onYearChanged,
  }) => Wrap(
    spacing: 12,
    runSpacing: 8,
    children: [
      SizedBox(
        width: 190,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: subject,
          decoration: const InputDecoration(labelText: 'विषय (Subject)'),
          items: [
            const DropdownMenuItem(value: '', child: Text('सर्व विषय')),
            for (final value in subjects)
              DropdownMenuItem(value: value, child: Text(value)),
          ],
          onChanged: (value) => onSubjectChanged(value ?? ''),
        ),
      ),
      SizedBox(
        width: 160,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: year,
          decoration: const InputDecoration(labelText: 'वर्ष (Year)'),
          items: [
            const DropdownMenuItem(value: '', child: Text('सर्व वर्ष')),
            for (final value in years)
              DropdownMenuItem(value: '$value', child: Text('$value')),
          ],
          onChanged: (value) => onYearChanged(value ?? ''),
        ),
      ),
    ],
  );

  String _pyqSubjectName(PyqItem item) => item.subject.trim().isNotEmpty
      ? item.subject.trim()
      : item.subjectId.trim().isNotEmpty
      ? item.subjectId.trim()
      : 'Other subjects';

  Future<void> _openVideo(PyqVideoItem video) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PyqVideoPlayerScreen(video: video)),
  );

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
    final key =
        '${subject.toLowerCase()}\u0000${item.year ?? ''}\u0000${examName.toLowerCase()}';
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

class FreePyqAnswer {
  const FreePyqAnswer({required this.item, required this.selectedIndex});

  final PyqItem item;
  final int? selectedIndex;

  bool get isCorrect => !item.isCancelled && selectedIndex == item.correctIndex;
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
      hasPaidAccess =
          await (widget.canAccessPaidContent ??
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
        final scoredAnswers = answers.where(
          (answer) => !answer.item.isCancelled,
        );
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
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          for (
            var questionIndex = 0;
            questionIndex < widget.set.questions.length;
            questionIndex++
          )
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
                for (
                  var optionIndex = 0;
                  optionIndex < item.options.length;
                  optionIndex++
                )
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

  int get _scoredCount =>
      answers.where((answer) => !answer.item.isCancelled).length;
  int get _correctCount => answers.where((answer) => answer.isCorrect).length;
  int get _attemptedCount => answers
      .where(
        (answer) => !answer.item.isCancelled && answer.selectedIndex != null,
      )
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
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          for (var index = 0; index < answers.length; index++)
            _answerCard(context, index + 1, answers[index]),
        ],
      ),
    );
  }

  Widget _answerCard(BuildContext context, int number, FreePyqAnswer answer) {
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
              Text('स्पष्टीकरण: ${item.explanation}'),
            if (item.videoUrl.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: ValueKey('watch-pyq-video-${item.id}'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PyqVideoPlayerScreen(
                      video: PyqVideoItem(
                        id: item.id,
                        title: '${item.subject} · ${item.year ?? ''} PYQ',
                        subject: item.subject,
                        subjectId: item.subjectId,
                        year: item.year,
                        topic: item.examName,
                        description: item.explanation,
                        videoUrl: item.videoUrl,
                      ),
                    ),
                  ),
                ),
                icon: const Icon(Icons.play_circle_outline_rounded),
                label: const Text('Watch Video Explanation'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
