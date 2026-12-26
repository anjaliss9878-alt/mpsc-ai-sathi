import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_video_player_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/utils/pyq_subjects.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/widgets/header_tab_bar.dart';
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
  String _videoSubject = '';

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
          title: const CourseText('PYQ बॅच FREE'),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(112),
            child: Column(children: [
              CourseLanguageToggle(),
              HeaderTabBar(
                labels: [
                  CourseText('PYQ सराव व स्पष्टीकरण'),
                  CourseText('PYQ व्हिडिओ'),
                ],
              ),
            ]),
          ),
        ),
        body: CourseLanguageBuilder(
          builder: (context) => StreamBuilder<List<PyqItem>>(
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
      ),
    );
  }

  Widget _buildPyqTab(
    BuildContext context,
    AsyncSnapshot<List<PyqItem>> pyqSnapshot,
  ) {
    if (pyqSnapshot.hasError) {
      return ErrorState(message: 'Could not load PYQs: ${pyqSnapshot.error}');
    }
    if (!pyqSnapshot.hasData) return const LoadingState();
    final visible = pyqSnapshot.data!
        .where((item) => item.isStudentVisible && item.isFree)
        .toList();
    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.history_edu_outlined,
        message: courseText('PYQ संच लवकरच अपलोड केले जातील'),
      );
    }
    final papers = groupFreePyqYearPapers(visible, subjectId: _pyqSubject);
    final linkedPapers = visible
        .where(
          (item) =>
              !item.isStructuredQuestion &&
              item.fileUrl.trim().isNotEmpty &&
              (_pyqSubject.isEmpty ||
                  pyqSubjectFor(
                        subjectId: item.subjectId,
                        subject: item.subject,
                      )?.id ==
                      _pyqSubject),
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
                  'Solve full year-wise PYQ papers, review detailed '
                  'explanations and see your score for free.',
                  style: TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _subjectChips(
          selected: _pyqSubject,
          onSelected: (value) => setState(() => _pyqSubject = value),
        ),
        if (papers.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            courseText('वर्षनिहाय PYQ पेपर'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final paper in papers)
            Card(
              child: ListTile(
                key: ValueKey('pyq-year-paper-${paper.year ?? 'none'}'),
                leading: const Icon(Icons.quiz_outlined, color: AppColors.navy),
                title: Text(paper.title),
                subtitle: Text(
                  '${paper.questions.length} questions'
                  '${paper.subjectCount > 1 ? ' · ${paper.subjectCount} subjects' : ''}'
                  ' · FREE',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openSet(paper),
              ),
            ),
        ],
        if (linkedPapers.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Uploaded PYQ Papers',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final paper in linkedPapers)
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
        if (papers.isEmpty && linkedPapers.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              courseText('निवडलेल्या विषयासाठी PYQ उपलब्ध नाहीत.'),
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
        .where((item) => item.isStudentVisible && item.isFree)
        .toList();
    if (videos.isEmpty) {
      return EmptyState(
        icon: Icons.ondemand_video_outlined,
        message: courseText('PYQ स्पष्टीकरण व्हिडिओ लवकरच अपलोड केले जातील'),
      );
    }
    final sections = groupPyqVideosByYearAndSubject(
      videos,
      subjectId: _videoSubject,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _subjectChips(
          selected: _videoSubject,
          onSelected: (value) => setState(() => _videoSubject = value),
        ),
        const SizedBox(height: 12),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              courseText('निवडलेल्या विषयासाठी व्हिडिओ उपलब्ध नाहीत.'),
              textAlign: TextAlign.center,
            ),
          ),
        for (final year in sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              year.year == null ? 'Year not specified' : '${year.year}',
              key: ValueKey('pyq-video-year-${year.year ?? 'none'}'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          for (final group in year.subjects)
            Card(
              key: ValueKey(
                'pyq-video-${year.year ?? 'none'}-${group.subject.id}',
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: AppColors.navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      '${group.subject.label} · ${group.videos.length} '
                      '${group.videos.length == 1 ? 'video' : 'videos'}',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  for (final video in group.videos)
                    ListTile(
                      key: ValueKey('pyq-video-${video.key}'),
                      leading: SizedBox(
                        width: 96,
                        child: AspectRatio(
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
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      title: Text(video.title),
                      subtitle: Text(
                        [
                          if (video.topic.isNotEmpty) video.topic,
                          if (video.description.isNotEmpty) video.description,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
      ],
    );
  }

  Widget _subjectChips({
    required String selected,
    required ValueChanged<String> onSelected,
  }) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      ChoiceChip(
        key: const ValueKey('pyq-subject-chip-all'),
        label: Text(courseText('सर्व विषय')),
        selected: selected.isEmpty,
        onSelected: (_) => onSelected(''),
      ),
      for (final subject in kPyqSubjects)
        ChoiceChip(
          key: ValueKey('pyq-subject-chip-${subject.id}'),
          label: Text(subject.label),
          selected: selected == subject.id,
          onSelected: (_) => onSelected(subject.id),
        ),
    ],
  );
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
    this.label,
  });

  final String subject;
  final int? year;
  final String examName;
  final List<PyqItem> questions;

  /// Overrides [title], e.g. "2023 Paper" for a year-wise paper.
  final String? label;

  String get title =>
      label ??
      [
        subject,
        year == null ? 'Year not specified' : '$year',
        if (examName.isNotEmpty) examName,
      ].join(' · ');

  /// Number of distinct Group C subjects covered by this set's questions.
  int get subjectCount => {
    for (final question in questions)
      pyqSubjectFor(
            subjectId: question.subjectId,
            subject: question.subject,
          )?.id ??
          'other',
  }.length;
}

bool _isPlayablePyq(PyqItem item) =>
    item.isStudentVisible &&
    item.isStructuredQuestion &&
    item.options.length >= 2 &&
    item.correctIndex >= 0 &&
    item.correctIndex < item.options.length;

/// Groups uploaded PYQs into year-wise papers ("2023 Paper"), latest year
/// first and undated questions last. With a [subjectId] each paper holds only
/// that subject's questions. Every playable question lands in exactly one paper.
List<FreePyqSet> groupFreePyqYearPapers(
  Iterable<PyqItem> published, {
  String subjectId = '',
}) {
  final byYear = <int?, List<PyqItem>>{};
  for (final item in published) {
    if (!_isPlayablePyq(item)) continue;
    if (subjectId.isNotEmpty &&
        pyqSubjectFor(subjectId: item.subjectId, subject: item.subject)?.id !=
            subjectId) {
      continue;
    }
    byYear.putIfAbsent(item.year, () => []).add(item);
  }
  final subject = kPyqSubjects.where((s) => s.id == subjectId).firstOrNull;
  final papers = [
    for (final entry in byYear.entries)
      FreePyqSet(
        subject: subject?.label ?? 'सर्व विषय',
        year: entry.key,
        examName: '',
        label:
            '${entry.key == null ? 'Year not specified' : '${entry.key} Paper'}'
            '${subject == null ? '' : ' · ${subject.label}'}',
        questions: List.unmodifiable(
          entry.value..sort((a, b) {
            final order = a.order.compareTo(b.order);
            return order != 0 ? order : a.id.compareTo(b.id);
          }),
        ),
      ),
  ];
  papers.sort((a, b) => (b.year ?? -1).compareTo(a.year ?? -1));
  return List.unmodifiable(papers);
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
    bool? hasPaidAccess;
    try {
      hasPaidAccess =
          await (widget.canAccessPaidContent ??
                  groupCContentAccess.canAccessPaidContent)(widget.uid)
              .timeout(const Duration(seconds: 10));
    } catch (error) {
      debugPrint('Could not verify course access: ${error.runtimeType}');
    }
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
                  question: answer.item.marathiQuestion,
                  options: answer.item.marathiOptions,
                  correctIndex: answer.item.correctIndex,
                  selectedIndex: answer.selectedIndex,
                  explanation: answer.item.marathiExplanation,
                  subjectId: answer.item.subjectId,
                  subjectTitle: answer.item.subject,
                  chapterId: answer.item.chapterId,
                  examYear: answer.item.year,
                ),
            ],
          ).timeout(const Duration(seconds: 10));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Your result is ready, but Mistake Book saving could not be confirmed: $error',
          ),
        ),
      );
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
      appBar: AppBar(
        title: const Text('Free PYQ Practice'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: CourseLanguageToggle(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CourseText(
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

  Widget _questionCard(PyqItem item, int questionIndex) => CourseTranslatedContent(
    id: 'pyqs:${item.id}',
    hideWhileLoading: true,
    // The explanation is only shown on the result screen.
    original: courseQuestionFields(item.marathiQuestion, item.marathiOptions, ''),
    english: courseQuestionEnglish(item.englishQuestion, item.englishOptions, '', item.options.length),
    builder: (context, translated, translating) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          translating && translated['question']!.isEmpty
              ? const TranslationShimmer(lines: 2)
              : Text(
                  '${questionIndex + 1}. ${translated['question']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
          const TranslatingIndicator(),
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
                    title: translating && translated['option$optionIndex']!.isEmpty
                        ? const TranslationShimmer(lines: 1)
                        : Text(
                            '${String.fromCharCode(65 + optionIndex)}. ${translated['option$optionIndex']}',
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
  final bool? hasPaidAccess;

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
      appBar: AppBar(
        title: const Text('PYQ Result'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: CourseLanguageToggle(),
        ),
      ),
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
          if (hasPaidAccess == null) ...[
            const SizedBox(height: 8),
            const CourseText(
              'कोर्स प्रवेश तपासता आला नाही. इंटरनेट तपासून पुन्हा प्रयत्न करा.',
              english: 'Course access could not be verified. Check your connection and retry.',
            ),
          ],
          if (hasPaidAccess == false) ...[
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
                    CourseLanguageBuilder(
                      builder: (_) => Text(
                        courseLanguageController.isEnglish
                            ? 'You missed $_wrongCount questions — join today to unlock the 30-day smart planner and printable notes.'
                            : 'तुमचे $_wrongCount प्रश्न चुकले आहेत — ३० दिवसांचा स्मार्ट प्लॅनर आणि प्रिंटेबल नोट्स अनलॉक करण्यासाठी आजच जॉईन करा.',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w600,
                        ),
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
                      child: const ViewMissionLabel(),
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
    final selected = answer.selectedIndex;
    return CourseTranslatedContent(
      id: 'pyqs:${item.id}',
      original: courseQuestionFields(item.marathiQuestion, item.marathiOptions, item.marathiExplanation),
      english: courseQuestionEnglish(item.englishQuestion, item.englishOptions, item.englishExplanation, item.options.length),
      builder: (context, translated, translating) => Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. ${translated['question']}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const TranslatingIndicator(),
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
              Text('Your answer: ${translated['option$selected']}'),
            Text('Correct answer: ${translated['option${item.correctIndex}']}'),
            if (translated['explanation']!.trim().isNotEmpty)
              Text('${courseText('स्पष्टीकरण')}: ${translated['explanation']}'),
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
                        description: item.marathiExplanation,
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
      ),
    );
  }
}
