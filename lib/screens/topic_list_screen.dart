import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/data/student_curriculum.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_mcq_bank_screen.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';
import 'package:mpsc_combine_ai/widgets/notes_widgets.dart';

class TopicListScreen extends StatefulWidget {
  const TopicListScreen({
    super.key,
    required this.subject,
    this.syllabusAreaId = '',
    this.parentChapter,
    this.repository,
    this.mcqRepository,
    this.examId = '',
    this.uid,
    this.canAccessPaidContent,
  });

  final SubjectItem subject;
  final String syllabusAreaId;
  final ChapterItem? parentChapter;
  final NotesRepository? repository;
  final McqRepository? mcqRepository;
  final String examId;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  State<TopicListScreen> createState() => _TopicListScreenState();
}

class _TopicListScreenState extends State<TopicListScreen> {
  String _query = '';

  NotesRepository get _repository => widget.repository ?? notesRepository;
  late final CrashCourseRepository _courseRepository = CrashCourseRepository(
    firestore: _repository.firestore,
  );
  String get _effectiveExamId =>
      widget.examId.isNotEmpty ? widget.examId : widget.subject.examId;
  McqRepository get _mcqRepository =>
      widget.mcqRepository ??
      McqRepository(
        firestore: _repository.firestore,
        includeGroupCCourseContent:
            _effectiveExamId == kGroupCPrelimsExamId ||
            isGroupCPrelimsSubjectId(widget.subject.id),
      );

  List<ChapterItem> _filter(List<ChapterItem> chapters) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return chapters;
    return chapters.where((c) {
      return c.title.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q) ||
          c.titleEn.toLowerCase().contains(q) ||
          syllabusAreaTitle(chapterSyllabusAreaId(c)).toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openChapter(ChapterItem chapter, int topicNumber) async {
    final children = (await _repository.getChildChaptersOnce(
      chapter.id,
    )).where((c) => c.published).toList();
    if (!mounted) return;
    if (children.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TopicListScreen(
            subject: widget.subject,
            syllabusAreaId: widget.syllabusAreaId,
            parentChapter: chapter,
            repository: _repository,
            mcqRepository: _mcqRepository,
            examId: _effectiveExamId,
            uid: widget.uid,
            canAccessPaidContent: widget.canAccessPaidContent,
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotesDetailScreen(
          subjectTitle: widget.syllabusAreaId.isNotEmpty
              ? syllabusAreaTitle(widget.syllabusAreaId)
              : widget.subject.title,
          chapter: chapter,
          topicNumber: topicNumber,
          repository: _repository,
          mcqRepository: _mcqRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subject = widget.subject;
    final parent = widget.parentChapter;
    final showAreas = shouldShowGroupBPrelimsAreaPicker(
      subject: subject,
      syllabusAreaId: widget.syllabusAreaId,
      parentChapterId: parent?.id ?? '',
    );
    final title = parent != null
        ? parent.title
        : (widget.syllabusAreaId.isNotEmpty
              ? syllabusAreaTitle(widget.syllabusAreaId)
              : subject.title);
    final titleEn = parent != null
        ? parent.titleEn
        : (widget.syllabusAreaId.isNotEmpty ? '' : subject.nameEn);
    return Scaffold(
      appBar: NotesAppBar(title: title, titleEn: titleEn),
      body: StreamBuilder<List<ChapterItem>>(
        stream: parent != null
            ? _repository.watchChildChapters(parent.id)
            : _repository.watchPublishedChapters(subject.id),
        builder: (context, snapshot) {
          final raw = snapshot.data ?? const <ChapterItem>[];
          if (showAreas) {
            if (snapshot.hasError) {
              return const ResponsiveScrollView(
                children: [
                  ErrorState(
                    message:
                        'टॉपिक लोड करता आले नाहीत.\n(Could not load topics.)',
                  ),
                ],
              );
            }
            if (!snapshot.hasData) {
              return const ResponsiveScrollView(children: [LoadingState()]);
            }
            return _areaPage(raw);
          }
          final scoped = parent != null
              ? raw.where((c) => c.published).toList()
              : (widget.syllabusAreaId.isNotEmpty
                    ? chaptersForSyllabusArea(raw, widget.syllabusAreaId)
                    : raw);
          if (showAreas && snapshot.hasData) {
            return _areaPage(raw);
          }
          final chapters = _filter(scoped);
          final groups = groupChaptersBySyllabusArea(chapters);
          final showAreaHeaders =
              widget.syllabusAreaId.isEmpty &&
              parent == null &&
              groups.length > 1;
          final showingChapters =
              scoped.isNotEmpty && scoped.every((c) => c.isGroupingChapter);
          final courseSubjects = groupCCrashCourseSubjects.where(
            (item) =>
                item.id == subject.id ||
                item.pyqSubjectIds.contains(subject.id),
          );
          final courseSubjectId =
              _effectiveExamId == kGroupCPrelimsExamId &&
                  courseSubjects.isNotEmpty
              ? courseSubjects.first.id
              : null;
          return ResponsiveScrollView(
            children: [
              NotesHeaderCard(
                icon: subject.icon,
                title: title,
                titleEn: titleEn,
                description: parent != null
                    ? 'Topics in this chapter'
                    : (widget.syllabusAreaId.isNotEmpty
                          ? subject.title
                          : subject.subtitle),
                trailing: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    showingChapters
                        ? 'एकूण ${scoped.length} अध्याय'
                        : 'एकूण ${scoped.length} टॉपिक',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (parent == null && widget.syllabusAreaId.isEmpty) ...[
                SubjectMcqBankCard(
                  subject: subject,
                  examId: _effectiveExamId,
                  repository: _mcqRepository,
                  uid: widget.uid,
                  canAccessPaidContent: widget.canAccessPaidContent,
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                decoration: InputDecoration(
                  hintText: showingChapters
                      ? 'अध्याय शोधा… / Search chapters'
                      : 'टॉपिक शोधा… / Search topics',
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 24),
              NotesSectionTitle(
                title: showingChapters ? 'अध्याय निवडा' : 'टॉपिक निवडा',
              ),
              const SizedBox(height: 12),
              if (snapshot.hasError)
                ErrorState(
                  message:
                      'टॉपिक लोड करता आले नाहीत.\n'
                      '(Could not load topics.)\n'
                      '${snapshot.error}',
                )
              else if (!snapshot.hasData)
                const LoadingState()
              else if (scoped.isEmpty)
                const EmptyState(
                  message:
                      'या विषयासाठी अजून प्रकाशित अध्याय नाहीत.\n'
                      'Published Chapters येथे दिसतील '
                      '(Draft दिसणार नाहीत).\n'
                      '(No published chapters for this subject yet.)',
                  icon: Icons.menu_book_outlined,
                )
              else if (chapters.isEmpty)
                const EmptyState(
                  message:
                      'शोध निकष जुळले नाहीत.\n(No topics match your search.)',
                  icon: Icons.search_off_rounded,
                )
              else if (courseSubjectId != null)
                GroupCChapterNoteTitles(
                  repository: _courseRepository,
                  subjectId: courseSubjectId,
                  builder: (context, notes) => Column(
                    children: _chapterTiles(
                      groups: groups,
                      showAreaHeaders: showAreaHeaders,
                      all: scoped,
                      subject: subject,
                      courseNotes: notes,
                    ),
                  ),
                )
              else
                ..._chapterTiles(
                  groups: groups,
                  showAreaHeaders: showAreaHeaders,
                  all: scoped,
                  subject: subject,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _areaPage(List<ChapterItem> all) {
    final q = _query.trim().toLowerCase();
    final areas = kGroupBPrelimsAreaIds.where((id) {
      if (q.isEmpty) return true;
      return syllabusAreaTitle(id).toLowerCase().contains(q);
    });
    return ResponsiveScrollView(
      children: [
        NotesHeaderCard(
          icon: widget.subject.icon,
          title: 'General Ability Test',
          description:
              'Select an area. Official Prelims paper remains General Ability Test.',
        ),
        const SizedBox(height: 16),
        TextField(
          decoration: const InputDecoration(
            hintText: 'क्षेत्र शोधा… / Search areas',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 24),
        const NotesSectionTitle(title: 'विषय / क्षेत्र निवडा'),
        const SizedBox(height: 12),
        for (final areaId in areas)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NotesListTile(
              title: syllabusAreaTitle(areaId),
              subtitle:
                  '${chaptersForSyllabusArea(all, areaId).length} chapters',
              leading: _numBox(kGroupBPrelimsAreaIds.indexOf(areaId) + 1),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TopicListScreen(
                      subject: widget.subject,
                      syllabusAreaId: areaId,
                      examId: _effectiveExamId,
                      mcqRepository: _mcqRepository,
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  List<Widget> _chapterTiles({
    required List<MapEntry<String, List<ChapterItem>>> groups,
    required bool showAreaHeaders,
    required List<ChapterItem> all,
    required SubjectItem subject,
    List<GroupCCrashCourseNote>? courseNotes,
  }) {
    final out = <Widget>[];
    for (final group in groups) {
      if (showAreaHeaders && group.key.isNotEmpty) {
        out.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: NotesSectionTitle(title: syllabusAreaTitle(group.key)),
          ),
        );
      }
      for (final chapter in group.value) {
        final minutes = chapter.estimatedStudyMinutes;
        final topicNumber = all.indexOf(chapter) + 1;
        out.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NotesListTile(
              title: chapter.title,
              titleEn: courseNotes == null
                  ? chapter.titleEn
                  : groupCChapterEnglishTitle(
                      chapterId: chapter.id,
                      chapterTitle: chapter.title,
                      chapterTitleEn: chapter.titleEn,
                      notes: courseNotes,
                    ),
              subtitle: minutes > 0
                  ? 'अध्याय $topicNumber · ~$minutes मिनिटे'
                  : 'अध्याय $topicNumber',
              subtitleEn: minutes > 0
                  ? 'Chapter $topicNumber · ~$minutes min'
                  : 'Chapter $topicNumber',
              leading: _numBox(topicNumber),
              onTap: () => _openChapter(chapter, topicNumber),
            ),
          ),
        );
      }
    }
    return out;
  }

  Widget _numBox(int n) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$n',
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
    );
  }
}
