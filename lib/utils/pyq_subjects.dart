import 'package:mpsc_combine_ai/models/pyq_video_item.dart';

/// The seven Group C subjects used to organise PYQ papers and videos.
class PyqSubject {
  const PyqSubject({
    required this.id,
    required this.label,
    required this.labelMr,
    required this.subjectIds,
    required this.keywords,
  });

  final String id;
  final String label;
  final String labelMr;
  final Set<String> subjectIds;
  final List<String> keywords;
}

const kPyqSubjects = <PyqSubject>[
  PyqSubject(
    id: 'polity',
    label: 'Polity',
    labelMr: 'राज्यशास्त्र',
    subjectIds: {
      'polity',
      'group_c_starter_polity',
      'group_c_prelims_rajyashastra',
    },
    keywords: [
      'polity',
      'political',
      'राज्यशास्त्र',
      'राज्यघटना',
      'नागरिकशास्त्र',
    ],
  ),
  PyqSubject(
    id: 'geography',
    label: 'Geography',
    labelMr: 'भूगोल',
    subjectIds: {'geography', 'group_c_prelims_bhugol'},
    keywords: ['geograph', 'भूगोल'],
  ),
  PyqSubject(
    id: 'history',
    label: 'History',
    labelMr: 'इतिहास',
    subjectIds: {
      'history',
      'group_c_starter_history',
      'group_c_prelims_itihas',
    },
    keywords: ['histor', 'इतिहास'],
  ),
  PyqSubject(
    id: 'economy',
    label: 'Economics',
    labelMr: 'अर्थव्यवस्था',
    subjectIds: {
      'economy',
      'economics',
      'group_c_starter_economy',
      'group_c_prelims_arthavyavastha',
    },
    keywords: ['econom', 'अर्थ'],
  ),
  PyqSubject(
    id: 'science',
    label: 'Science',
    labelMr: 'सामान्य विज्ञान',
    subjectIds: {
      'science',
      'group_c_starter_science',
      'group_c_prelims_samanya_vigyan',
    },
    keywords: ['science', 'विज्ञान'],
  ),
  PyqSubject(
    id: 'aptitude',
    label: 'Maths & Reasoning',
    labelMr: 'अंकगणित व बुद्धिमत्ता',
    subjectIds: {
      'aptitude',
      'maths',
      'reasoning',
      'group_c_prelims_ankganit',
      'group_c_prelims_buddhibatta',
    },
    keywords: ['math', 'reason', 'aptitude', 'गणित', 'बुद्धि', 'तर्क'],
  ),
  PyqSubject(
    id: 'current_affairs',
    label: 'Current Affairs',
    labelMr: 'चालू घडामोडी',
    subjectIds: {'current_affairs', 'group_c_prelims_chalu_ghadamodi'},
    keywords: ['current', 'चालू', 'घडामोडी'],
  ),
];

/// Resolves a stored PYQ/video subject (id first, then free-text name such as
/// "History", "इतिहास (History)" or "Maths / Reasoning") to one of the seven
/// subjects, or null when it is not one of them.
PyqSubject? pyqSubjectFor({String subjectId = '', String subject = ''}) {
  final id = subjectId.trim().toLowerCase();
  for (final entry in kPyqSubjects) {
    if (id.isNotEmpty && entry.subjectIds.contains(id)) return entry;
  }
  final text = '$subject $id'.trim().toLowerCase();
  if (text.isEmpty) return null;
  for (final entry in kPyqSubjects) {
    if (entry.keywords.any(text.contains)) return entry;
  }
  return null;
}

class PyqVideoSubjectGroup {
  const PyqVideoSubjectGroup({required this.subject, required this.videos});

  final PyqSubject subject;
  final List<PyqVideoItem> videos;
}

class PyqVideoYearSection {
  const PyqVideoYearSection({required this.year, required this.subjects});

  final int? year;
  final List<PyqVideoSubjectGroup> subjects;
}

const _otherVideoSubject = PyqSubject(
  id: 'other',
  label: 'Other subjects',
  labelMr: 'इतर विषय',
  subjectIds: {},
  keywords: [],
);

/// Year-wise sections (latest first, undated last); inside each year one
/// group per subject in the standard Group C subject order. Students only see
/// published videos; admins pass [includeHidden] to manage everything.
List<PyqVideoYearSection> groupPyqVideosByYearAndSubject(
  Iterable<PyqVideoItem> videos, {
  String subjectId = '',
  bool includeHidden = false,
}) {
  final byYear = <int?, Map<String, List<PyqVideoItem>>>{};
  for (final video in videos) {
    if (!includeHidden && !video.isStudentVisible) continue;
    final subject = pyqSubjectFor(
      subjectId: video.subjectId,
      subject: video.subject,
    );
    if (subjectId.isNotEmpty && subject?.id != subjectId) continue;
    byYear
        .putIfAbsent(video.year, () => {})
        .putIfAbsent(subject?.id ?? 'other', () => [])
        .add(video);
  }
  final years = byYear.keys.toList()
    ..sort((a, b) => (b ?? -1).compareTo(a ?? -1));
  return [
    for (final year in years)
      PyqVideoYearSection(
        year: year,
        subjects: [
          for (final subject in [...kPyqSubjects, _otherVideoSubject])
            if (byYear[year]![subject.id] != null)
              PyqVideoSubjectGroup(
                subject: subject,
                videos: List.unmodifiable(
                  byYear[year]![subject.id]!
                    ..sort((a, b) => a.title.compareTo(b.title)),
                ),
              ),
        ],
      ),
  ];
}
