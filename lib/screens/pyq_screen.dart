import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/models/test_result.dart';
import 'package:mpsc_combine_ai/services/test_result_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';

class PyqScreen extends StatefulWidget {
  const PyqScreen({
    super.key,
    this.initialSubjectIds = const [],
    this.examId,
    this.title = 'Previous Year Questions',
    this.repository,
  });

  final List<String> initialSubjectIds;
  final String? examId;
  final String title;
  final PyqRepository? repository;

  @override
  State<PyqScreen> createState() => _PyqScreenState();
}

class _PyqScreenState extends State<PyqScreen> {
  int? _year;
  String? _exam;
  String _query = '';
  bool _hasPaidAccess = false;
  bool _accessLoaded = false;

  Stream<List<PyqItem>> get _publishedPyqs {
    final repository = widget.repository;
    return repository == null
        ? pyqRepository.watchPublished()
        : repository.watchPublished();
  }

  @override
  void initState() {
    super.initState();
    _loadPaidAccess();
  }

  Future<void> _loadPaidAccess() async {
    final uid = authService.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _accessLoaded = true);
      return;
    }
    try {
      final canAccess = await groupCContentAccess.canAccessPaidContent(uid);
      if (mounted) {
        setState(() {
          _hasPaidAccess = canAccess;
          _accessLoaded = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _accessLoaded = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'कोर्स प्रवेश तपासता आला नाही. कृपया पुन्हा प्रयत्न करा.\n'
            '(Could not verify course enrollment: $e)',
          ),
        ),
      );
    }
  }

  bool _isGroupC(PyqItem item) =>
      item.targetGroup == 'groupC' || item.targetGroup == 'both';

  Future<void> _promptEnrollment() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Group C Course'),
        content: const Text(
          'हा प्रश्न कोर्समध्ये प्रवेश घेतलेल्या विद्यार्थ्यांसाठी आहे. '
          'मोफत डेमोसाठी FREE DEMO चिन्ह असलेले प्रश्न उघडा.\n'
          '(Enroll in the Group C course to unlock this item.)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('समजले / OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: StreamBuilder<List<PyqItem>>(
        stream: _publishedPyqs,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              message: 'Could not load PYQs.\n${snapshot.error}',
            );
          }
          if (!snapshot.hasData) return const LoadingState();

          final all = snapshot.data!.where((item) {
            return (widget.examId == null || item.examId == widget.examId) &&
                (widget.initialSubjectIds.isEmpty ||
                    widget.initialSubjectIds.contains(item.subjectId));
          }).toList();
          final years = all.map((e) => e.year).whereType<int>().toSet().toList()
            ..sort((a, b) => b.compareTo(a));
          final exams =
              all
                  .map((e) => e.examName.trim())
                  .where((e) => e.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();

          var items = all;
          if (_year != null) {
            items = items.where((e) => e.year == _year).toList();
          }
          if (_exam != null && _exam!.isNotEmpty) {
            items = items.where((e) => e.examName == _exam).toList();
          }
          if (_query.trim().isNotEmpty) {
            final q = _query.trim().toLowerCase();
            items = items
                .where(
                  (e) =>
                      e.title.toLowerCase().contains(q) ||
                      e.subtitle.toLowerCase().contains(q) ||
                      e.question.toLowerCase().contains(q) ||
                      e.examName.toLowerCase().contains(q),
                )
                .toList();
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search PYQ…',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All years'),
                      selected: _year == null,
                      onSelected: (_) => setState(() => _year = null),
                    ),
                    const SizedBox(width: 8),
                    ...years.map(
                      (y) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text('$y'),
                          selected: _year == y,
                          onSelected: (_) => setState(() => _year = y),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (exams.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All exams'),
                        selected: _exam == null,
                        onSelected: (_) => setState(() => _exam = null),
                      ),
                      const SizedBox(width: 8),
                      ...exams.map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(e),
                            selected: _exam == e,
                            onSelected: (_) => setState(() => _exam = e),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: items.isEmpty
                    ? EmptyState(
                        message: all.isEmpty
                            ? 'या विषयाचे मागील प्रश्न लवकरच अपलोड होतील.'
                            : 'निवडलेल्या फिल्टरसाठी प्रश्न उपलब्ध नाहीत.',
                        icon: Icons.history_edu_outlined,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final locked =
                              _isGroupC(item) &&
                              !item.isFreePreview &&
                              !_hasPaidAccess;
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                locked
                                    ? Icons.lock_outline_rounded
                                    : Icons.description_rounded,
                                color: locked ? Colors.grey : AppColors.navy,
                              ),
                              title: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  if (item.year != null) '${item.year}',
                                  if (item.examName.isNotEmpty) item.examName,
                                  if (item.subtitle.isNotEmpty) item.subtitle,
                                  if (item.isCancelled) 'CANCELLED (Bonus)',
                                  if (item.isFreePreview) 'FREE DEMO',
                                ].join(' · '),
                              ),
                              trailing: item.isFreePreview
                                  ? const _FreeDemoBadge()
                                  : Icon(
                                      locked
                                          ? Icons.lock_outline_rounded
                                          : Icons.chevron_right_rounded,
                                    ),
                              onTap: () => _openItem(context, item),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openItem(BuildContext context, PyqItem item) async {
    if (_isGroupC(item) && !item.isFreePreview) {
      if (!_accessLoaded) await _loadPaidAccess();
      if (!context.mounted) return;
      if (!_hasPaidAccess) {
        await _promptEnrollment();
        return;
      }
    }
    if (item.isStructuredQuestion) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => _StructuredPyqAttemptSheet(item: item),
      );
      return;
    }
    if (!context.mounted) return;
    if (item.fileUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No file linked for this PYQ yet.')),
      );
      return;
    }
    await openExternalLink(context, item.fileUrl);
  }
}

class _FreeDemoBadge extends StatelessWidget {
  const _FreeDemoBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.green.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: const Text(
      'FREE DEMO',
      style: TextStyle(
        color: Colors.green,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _StructuredPyqAttemptSheet extends StatefulWidget {
  const _StructuredPyqAttemptSheet({required this.item});

  final PyqItem item;

  @override
  State<_StructuredPyqAttemptSheet> createState() =>
      _StructuredPyqAttemptSheetState();
}

class _StructuredPyqAttemptSheetState
    extends State<_StructuredPyqAttemptSheet> {
  int? _selected;
  bool _saved = false;
  bool _skipped = false;
  bool _saveFailed = false;
  DateTime? _completedAt;

  PyqItem get item => widget.item;

  Future<void> _persist() async {
    if (_saved || item.isCancelled) return;
    _saved = true;
    try {
      await TestResultRepository.instance.savePracticeAttempt(
      title: item.title.isNotEmpty ? item.title : 'PYQ',
      kind: 'pyq',
      subjectId: item.subjectId,
      chapterId: item.chapterId,
      completedAt: _completedAt ??= DateTime.now(),
      questionResults: [
        QuestionResult(
          question: item.question,
          options: item.options,
          correctIndex: item.correctIndex,
          selectedIndex: _selected,
          explanation: item.explanation,
          subjectId: item.subjectId,
          subjectTitle: item.subject,
          chapterId: item.chapterId,
          examYear: item.year,
        ),
      ],
      );
    } catch (error) {
      _saved = false;
      if (mounted) {
        setState(() => _saveFailed = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save PYQ score: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final revealed =
        item.isCancelled || item.options.isEmpty || _selected != null || _skipped;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (item.isCancelled) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'CANCELLED by MPSC (bonus question) – not counted in your '
                    'score.',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(item.question, style: const TextStyle(height: 1.45)),
              if (item.options.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...List.generate(item.options.length, (i) {
                  final letter = String.fromCharCode(65 + i);
                  final selected = _selected == i;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: _selected == null && !_skipped && !item.isCancelled
                          ? () {
                              setState(() => _selected = i);
                              _persist();
                            }
                          : null,
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        foregroundColor: selected
                            ? (i == item.correctIndex
                                  ? Colors.green.shade800
                                  : Colors.red.shade700)
                            : AppColors.navy,
                      ),
                      child: Text('$letter. ${item.options[i]}'),
                    ),
                  );
                }),
              ],
              if (!item.isCancelled && item.options.isNotEmpty &&
                  _selected == null && !_skipped)
                TextButton(
                  onPressed: () {
                    setState(() => _skipped = true);
                    _persist();
                  },
                  child: const Text('Skip and save for revision'),
                ),
              if (_saveFailed)
                TextButton(
                  onPressed: () {
                    setState(() => _saveFailed = false);
                    _persist();
                  },
                  child: const Text('Retry saving'),
                ),
              if (revealed && item.answer.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Answer',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(item.answer),
              ],
              if (revealed && item.explanation.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Explanation',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(item.explanation),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final uid = authService.currentUser?.uid;
                        if (uid == null) return;
                        await studentProgressRepository.toggleBookmark(
                          uid: uid,
                          id: 'pyq_${item.id}',
                          type: 'pyq',
                          title: item.title,
                          subtitle: item.subtitle,
                          refId: item.id,
                        );
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.bookmark_border_rounded),
                      label: const Text('Bookmark'),
                    ),
                  ),
                  if (item.fileUrl.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () =>
                            openExternalLink(context, item.fileUrl),
                        child: const Text('Open PDF'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
