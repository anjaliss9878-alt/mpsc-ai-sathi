import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/mistake_book_repository.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';

const _subjects = [
  'All',
  'History',
  'Geography',
  'Polity',
  'Economy',
  'Science',
  'Math & Reasoning',
  'Current Affairs',
];

String mistakeSubject(MistakeBookItem item) {
  return canonicalMistakeSubject(item.subjectId, item.subjectName);
}

String readableMistakeFormula(String text) => text.replaceAllMapped(
  RegExp(r'\$?NNP_\{(FC|MP)\}\$?', caseSensitive: false),
  (match) => 'NNP (${match[1]!.toUpperCase()})',
);

Map<String, String> _readableQuestionFields(Map<String, String> fields) =>
    fields.map((key, value) => MapEntry(key, readableMistakeFormula(value)));

class MistakeBookEntry extends StatelessWidget {
  const MistakeBookEntry({
    super.key,
    required this.uid,
    this.repository,
    this.canAccessPaidContent,
  });
  final String uid;
  final MistakeBookRepository? repository;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) {
    final repo = repository ?? MistakeBookRepository();
    return FutureBuilder<bool>(
      future:
          (canAccessPaidContent ?? groupCContentAccess.canAccessPaidContent)(
            uid,
          ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('Auto Mistake Book'),
              subtitle: Text('Could not verify access: ${snapshot.error}'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.lock_clock_outlined),
              title: Text('Auto Mistake Book'),
              subtitle: Text('Verifying course access…'),
            ),
          );
        }
        if (snapshot.data == false) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.lock_outline_rounded),
              title: const CourseText(
                'ऑटो मिस्टेक बुक · आजच जॉईन करा',
                english: 'Auto Mistake Book · Join today',
              ),
              subtitle: const Text(
                'Unlock wrong-question review with Mission 24 Jan',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GroupCRevisionCourseScreen(),
                ),
              ),
            ),
          );
        }
        return StreamBuilder<List<MistakeBookItem>>(
          stream: repo.watch(uid),
          builder: (context, snapshot) {
            final count = snapshot.data
                ?.where((item) => !item.isMastered)
                .length;
            return Card(
              child: ListTile(
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(
                  count == null
                      ? 'Mistake Book / Smart Revision'
                      : 'Mistake Book ($count Questions)',
                ),
                subtitle: Text(
                  snapshot.hasError
                      ? 'Could not load mistake count: ${snapshot.error}'
                      : 'चुकलेले व वगळलेले प्रश्न पुन्हा सोडवा',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MistakeBookScreen(uid: uid, repository: repo),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class MistakeBookScreen extends StatefulWidget {
  const MistakeBookScreen({
    super.key,
    this.uid,
    this.repository,
    this.canAccessPaidContent,
  });
  final String? uid;
  final MistakeBookRepository? repository;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<MistakeBookScreen> createState() => _MistakeBookScreenState();
}

class _MistakeBookScreenState extends State<MistakeBookScreen> {
  String _subject = 'All';
  String _status = 'All';
  late final String? _uid = widget.uid ?? authService.currentUser?.uid;
  late final MistakeBookRepository? _repository = _uid == null
      ? null
      : widget.repository ?? MistakeBookRepository();
  late final Future<bool>? _paidAccess = _uid == null
      ? null
      : (widget.canAccessPaidContent ??
            groupCContentAccess.canAccessPaidContent)(_uid);

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final repo = _repository;
    if (uid == null || repo == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mistake Book / Smart Revision'),
          bottom: const PreferredSize(preferredSize: Size.fromHeight(48), child: CourseLanguageToggle())),
        body: const Center(child: Text('Sign in to revise your mistakes.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Mistake Book / Smart Revision'),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(48), child: CourseLanguageToggle())),
      body: FutureBuilder<bool>(
        future: _paidAccess,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not verify course access: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.data!) {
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
                          'ऑटो मिस्टेक बुक मिशन २४ जाने बॅचमध्ये समाविष्ट आहे. '
                          'आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा.',
                          english: 'Auto Mistake Book is included in the Mission 24 Jan '
                              'batch. Join today and start from Day 1.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const GroupCRevisionCourseScreen(),
                            ),
                          ),
                          child: const ViewMissionLabel(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return StreamBuilder<List<MistakeBookItem>>(
            stream: repo.watch(uid),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load Mistake Book: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final visible = snapshot.data!.where((item) {
                final subjectMatches =
                    _subject == 'All' || mistakeSubject(item) == _subject;
                final statusMatches = switch (_status) {
                  'Wrong' => !item.isMastered && item.status == 'wrong',
                  'Skipped' => !item.isMastered && item.status == 'skipped',
                  'Mastered' => item.isMastered,
                  _ => true,
                };
                return subjectMatches && statusMatches;
              }).toList();
              final active = visible.where((item) => !item.isMastered).toList();
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final subject in _subjects)
                        ChoiceChip(
                          label: Text(subject),
                          selected: _subject == subject,
                          onSelected: (_) => setState(() => _subject = subject),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final status in [
                        'All',
                        'Wrong',
                        'Skipped',
                        'Mastered',
                      ])
                        ChoiceChip(
                          label: Text(status),
                          selected: _status == status,
                          onSelected: (_) => setState(() => _status = status),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: active.isEmpty
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MistakePracticeScreen(
                                uid: uid,
                                repository: repo,
                                questions: active,
                              ),
                            ),
                          ),
                    icon: const Icon(Icons.quiz_outlined),
                    label: Text(
                      'Practice Mistakes (Re-test) · ${active.length}',
                    ),
                  ),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('No questions match these filters.'),
                      ),
                    ),
                  for (final item in visible)
                    CourseTranslatedContent(
                      id: 'mistake:$uid:${item.questionId}',
                      original: {
                        ..._readableQuestionFields(courseQuestionFields(item.questionText, item.options, item.explanation)),
                        'subject': item.subjectName,
                      },
                      english: {
                        ..._readableQuestionFields(courseQuestionEnglish(
                          item.questionEn,
                          item.optionsEn,
                          item.explanationEn,
                          item.options.length,
                        )),
                        'subject': localizeCourseText(item.subjectName) == item.subjectName
                            ? '' : localizeCourseText(item.subjectName),
                      },
                      builder: (context, text, _) => Card(
                      child: ExpansionTile(
                        title: Text(readableMistakeFormula(text['question']!)),
                        subtitle: Text(
                          [
                            if (item.subjectName.isNotEmpty) text['subject']!,
                            if (item.examYear != null) '${item.examYear}',
                            item.isMastered ? 'Mastered' : item.status,
                            'Missed ${item.mistakeCount} times',
                          ].join(' · '),
                        ),
                        children: [
                          const TranslatingIndicator(),
                          for (var i = 0; i < item.options.length; i++)
                            ListTile(
                              title: Text(
                                '${String.fromCharCode(65 + i)}. ${readableMistakeFormula(text['option$i']!)}',
                              ),
                              trailing: i == item.correctIndex
                                  ? const Icon(
                                      Icons.check_circle,
                                      color: Colors.green,
                                    )
                                  : null,
                            ),
                          if (item.explanation.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(readableMistakeFormula(text['explanation']!)),
                            ),
                        ],
                      ),
                    )),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class MistakePracticeScreen extends StatefulWidget {
  const MistakePracticeScreen({
    super.key,
    required this.uid,
    required this.repository,
    required this.questions,
  });
  final String uid;
  final MistakeBookRepository repository;
  final List<MistakeBookItem> questions;

  @override
  State<MistakePracticeScreen> createState() => _MistakePracticeScreenState();
}

class _MistakePracticeScreenState extends State<MistakePracticeScreen> {
  int _index = 0;
  bool _saving = false;
  bool _answered = false;
  int? _selected;

  Future<void> _answer(int? selected) async {
    if (_saving || _answered) return;
    setState(() => _saving = true);
    try {
      await widget.repository.revise(
        widget.uid,
        widget.questions[_index],
        selected,
      );
      if (mounted) {
        setState(() {
          _selected = selected;
          _answered = true;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save revision: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.questions[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('Practice ${_index + 1}/${widget.questions.length}'),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(48), child: CourseLanguageToggle()),
      ),
      body: CourseTranslatedContent(
        id: 'mistake:${widget.uid}:${item.questionId}',
        original: _readableQuestionFields(courseQuestionFields(item.questionText, item.options, item.explanation)),
        english: _readableQuestionFields(courseQuestionEnglish(
          item.questionEn,
          item.optionsEn,
          item.explanationEn,
          item.options.length,
        )),
        builder: (context, text, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            readableMistakeFormula(text['question']!),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          const TranslatingIndicator(),
          for (var i = 0; i < item.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: _saving || _answered ? null : () => _answer(i),
                child: Text(
                  '${String.fromCharCode(65 + i)}. ${readableMistakeFormula(text['option$i']!)}',
                ),
              ),
            ),
          if (!_answered)
            TextButton(
              onPressed: _saving ? null : () => _answer(null),
              child: const Text('Skip'),
            ),
          if (_answered) ...[
            Text(
              _selected == item.correctIndex
                  ? 'Correct · Mastered'
                  : 'Review the correct answer',
            ),
            Text('Answer: ${readableMistakeFormula(text['option${item.correctIndex}']!)}'),
            if (item.explanation.isNotEmpty)
              Text(readableMistakeFormula(text['explanation']!)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                if (_index == widget.questions.length - 1) {
                  Navigator.of(context).pop();
                } else {
                  setState(() {
                    _index++;
                    _answered = false;
                    _selected = null;
                  });
                }
              },
              child: Text(
                _index == widget.questions.length - 1 ? 'Finish' : 'Next',
              ),
            ),
          ],
        ],
      )),
    );
  }
}
