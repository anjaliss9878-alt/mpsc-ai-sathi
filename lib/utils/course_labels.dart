import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';

/// Marathi → English for the standard MPSC subjects and fixed course UI text.
/// Applied instantly (no network) when the Marathi | English toggle is English.
const kCourseLabelsEn = <String, String>{
  // Subjects
  'राज्यशास्त्र': 'Polity',
  'नागरिकशास्त्र': 'Civics',
  'भूगोल': 'Geography',
  'इतिहास': 'History',
  'अर्थशास्त्र': 'Economics',
  'अर्थव्यवस्था': 'Economy',
  'सामान्य विज्ञान': 'General Science',
  'अंकगणित व बुद्धिमत्ता': 'Maths & Reasoning',
  'बुद्धिमत्ता व अंकगणित': 'Maths & Reasoning',
  'अंकगणित': 'Arithmetic',
  'बुद्धिमत्ता': 'Reasoning',
  'चालू घडामोडी': 'Current Affairs',
  'इतर विषय': 'Other subjects',
  // Course / notes browsing
  'विषयनिहाय': 'Subject-Wise',
  'विषयवार नोट्स': 'Subject-wise Notes',
  'परीक्षा निवडा': 'Select Exam',
  'टप्पा निवडा': 'Select Stage',
  'पेपर निवडा': 'Select Paper',
  'विषय निवडा': 'Select Subject',
  'विषय / क्षेत्र निवडा': 'Select Subject / Area',
  'विषय': 'Subject',
  'पूर्व / मुख्य': 'Prelims / Mains',
  'मोफत डेमो चाचणी': 'Free Demo Test',
  'मोफत डेमो': 'Free Demo',
  'स्पष्टीकरण': 'Explanation',
  'प्रश्न': 'Question',
  'वर्ष': 'Year',
  // MCQ bank
  'MCQ सराव बँक': 'MCQ Practice Bank',
  'MCQ बँक लोड करता आली नाही.': 'Could not load the MCQ bank.',
  'या विषयासाठी MCQ सराव संच लवकरच उपलब्ध होतील.':
      'MCQ practice sets for this subject will be available soon.',
  // PYQ batch
  'PYQ बॅच FREE': 'PYQ Batch FREE',
  'PYQ सराव व स्पष्टीकरण': 'PYQ Practice & Explanations',
  'PYQ व्हिडिओ': 'PYQ Videos',
  'PYQ संच लवकरच अपलोड केले जातील': 'PYQ sets will be uploaded soon',
  'PYQ स्पष्टीकरण व्हिडिओ लवकरच अपलोड केले जातील':
      'PYQ explanation videos will be uploaded soon',
  'वर्षनिहाय PYQ पेपर': 'Year-wise PYQ Papers',
  'सर्व विषय': 'All Subjects',
  'निवडलेल्या विषयासाठी PYQ उपलब्ध नाहीत.':
      'No PYQs available for the selected subject.',
  'निवडलेल्या विषयासाठी व्हिडिओ उपलब्ध नाहीत.':
      'No videos available for the selected subject.',
};

final _devanagari = RegExp(r'[\u0900-\u097f]');
final _labelPattern = RegExp(
  '(?<![\u0900-\u097f])(?:${(kCourseLabelsEn.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|')})(?![\u0900-\u097f])',
);
// "मराठी (English)" and "English / मराठी" bilingual labels keep the English part.
final _marathiThenEnglish = RegExp(
  r'^(.*[\u0900-\u097f].*?)\s*\(([^()\u0900-\u097f]*[A-Za-z][^()\u0900-\u097f]*)\)\s*$',
);
final _englishThenMarathi = RegExp(
  r'^([^\u0900-\u097f/]*[A-Za-z][^\u0900-\u097f/]*?)\s*/\s*[^A-Za-z]*[\u0900-\u097f][^A-Za-z]*$',
);

/// English rendering of a Marathi UI string; [text] is returned unchanged when
/// it has no Marathi or no known mapping.
String localizeCourseText(String text) {
  if (!_devanagari.hasMatch(text)) return text;
  final exact = kCourseLabelsEn[text.trim()];
  if (exact != null) return exact;
  if (text.length <= 120 && !text.contains('\n')) {
    final bilingual =
        _marathiThenEnglish.firstMatch(text)?.group(2) ??
        _englishThenMarathi.firstMatch(text)?.group(1);
    if (bilingual != null) return localizeCourseText(bilingual.trim());
  }
  return text.replaceAllMapped(_labelPattern, (m) => kCourseLabelsEn[m.group(0)]!);
}

/// Display text for the current language. In English a non-empty [english]
/// (e.g. `SubjectItem.nameEn`) wins over the built-in label mapping.
String courseText(String text, {String english = ''}) {
  if (!courseLanguageController.isEnglish) return text;
  return english.trim().isNotEmpty ? english.trim() : localizeCourseText(text);
}

/// Rebuilds [builder] whenever the app language changes.
class CourseLanguageBuilder extends StatelessWidget {
  const CourseLanguageBuilder({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: courseLanguageController,
    builder: (context, _) => builder(context),
  );
}

/// [Text] that follows the Marathi | English toggle.
class CourseText extends StatelessWidget {
  const CourseText(
    this.text, {
    super.key,
    this.english = '',
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final String english;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => CourseLanguageBuilder(
    builder: (context) => Text(
      courseText(text, english: english),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    ),
  );
}
