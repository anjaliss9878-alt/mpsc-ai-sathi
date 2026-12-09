import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

class CrashCourseSeedResult {
  const CrashCourseSeedResult({required this.created, required this.existing});
  final int created;
  final int existing;
}

class _SeedDoc {
  const _SeedDoc(this.ref, this.data);
  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> data;
}

/// Creates only missing documents in the isolated crash-course subtree.
Future<CrashCourseSeedResult> seedGroupCCrashCourse({
  required FirebaseFirestore firestore,
}) async {
  final course = CrashCourseRepository(firestore: firestore).course;
  final docs = <_SeedDoc>[
    _SeedDoc(course, {
      'title': kGroupCRevisionCourseTitle,
      'sellingPrice': kGroupCRevisionCoursePrice,
      'mrp': kGroupCRevisionCoursePrice,
      'offerLabel': '30-Day Smart Revision Plan',
    }),
  ];
  for (var i = 0; i < _starter.length; i++) {
    final subject = _starter[i];
    final subjectRef = course.collection('subjects').doc(subject.id);
    docs.add(_SeedDoc(subjectRef, {'title': subject.title, 'order': i}));
    for (var j = 0; j < subject.chapters.length; j++) {
      final chapter = subject.chapters[j];
      final chapterRef = subjectRef.collection('chapters').doc(chapter.id);
      docs.add(_SeedDoc(chapterRef, {'title': chapter.title, 'order': j}));
      for (var k = 0; k < chapter.topics.length; k++) {
        final topic = chapter.topics[k];
        docs.add(
          _SeedDoc(chapterRef.collection('topics').doc(topic.id), {
            'title': topic.title,
            'order': k,
          }),
        );
      }
    }
  }

  var created = 0;
  // Keep the transaction small enough for Firestore security-rule access limits.
  for (var start = 0; start < docs.length; start += 10) {
    final end = (start + 10).clamp(0, docs.length);
    final batch = docs.sublist(start, end);
    try {
      created += await firestore.runTransaction<int>((transaction) async {
        final missing = <_SeedDoc>[];
        for (final doc in batch) {
          if (!(await transaction.get(doc.ref)).exists) missing.add(doc);
        }
        for (final doc in missing) {
          transaction.set(doc.ref, doc.data);
        }
        return missing.length;
      });
    } on FirebaseException catch (error) {
      throw FirebaseException(
        plugin: error.plugin,
        code: error.code,
        message:
            'Crash course import failed after $created documents were '
            'created: ${error.message}',
      );
    }
  }
  return CrashCourseSeedResult(
    created: created,
    existing: docs.length - created,
  );
}

class _Subject {
  const _Subject(this.id, this.title, this.chapters);
  final String id;
  final String title;
  final List<_Chapter> chapters;
}

class _Chapter {
  const _Chapter(this.id, this.title, this.topics);
  final String id;
  final String title;
  final List<_Topic> topics;
}

class _Topic {
  const _Topic(this.id, this.title);
  final String id;
  final String title;
}

// Keep the original subject and chapter IDs and order for existing imports.
const _starter = [
  _Subject('history', 'इतिहास', [
    _Chapter('modern_india', 'आधुनिक भारत', [
      _Topic('congress', 'भारतीय राष्ट्रीय काँग्रेसची स्थापना'),
      _Topic('quit_india', 'भारत छोडो आंदोलन'),
    ]),
    _Chapter('freedom_movement', 'भारतीय स्वातंत्र्य चळवळ', [
      _Topic('revolt_1857', '१८५७ चा उठाव'),
      _Topic('gandhian_movements', 'गांधीजींच्या नेतृत्वाखालील आंदोलने'),
      _Topic('revolutionaries', 'क्रांतिकारी स्वातंत्र्य चळवळ'),
    ]),
    _Chapter('maharashtra_history', 'महाराष्ट्राचा इतिहास', [
      _Topic('maratha_empire', 'मराठा साम्राज्य'),
      _Topic('social_reformers', 'महाराष्ट्रातील समाजसुधारक'),
      _Topic('samyukta_maharashtra', 'संयुक्त महाराष्ट्र चळवळ'),
    ]),
  ]),
  _Subject('polity', 'राज्यशास्त्र', [
    _Chapter('constitution', 'भारतीय संविधान', [
      _Topic('commencement', 'भारतीय संविधान अंमलात येणे'),
      _Topic('drafting_committee', 'संविधानाची मसुदा समिती'),
    ]),
    _Chapter('constitutional_principles', 'संविधानाची मूलतत्त्वे', [
      _Topic('preamble', 'भारतीय संविधानाची प्रस्तावना'),
      _Topic('fundamental_rights', 'मूलभूत हक्क आणि कर्तव्ये'),
      _Topic('directive_principles', 'राज्याच्या मार्गदर्शक तत्त्वे'),
    ]),
    _Chapter('government', 'शासन व्यवस्था', [
      _Topic('parliament', 'भारतीय संसद आणि केंद्र शासन'),
      _Topic('state_government', 'महाराष्ट्र राज्य शासन'),
      _Topic('local_government', 'पंचायत राज आणि स्थानिक स्वराज्य संस्था'),
    ]),
  ]),
  _Subject('economy', 'अर्थव्यवस्था', [
    _Chapter('banking', 'भारतीय बँकिंग', [
      _Topic('rbi_establishment', 'भारतीय रिझर्व्ह बँकेची स्थापना'),
      _Topic('monetary_policy', 'भारतीय रिझर्व्ह बँक आणि चलनविषयक धोरण'),
    ]),
    _Chapter('economic_basics', 'अर्थव्यवस्थेची मूलतत्त्वे', [
      _Topic('national_income', 'राष्ट्रीय उत्पन्न आणि GDP'),
      _Topic('inflation', 'महागाई आणि किंमत निर्देशांक'),
      _Topic('poverty_employment', 'दारिद्र्य आणि बेरोजगारी'),
    ]),
    _Chapter('public_finance', 'सार्वजनिक वित्त', [
      _Topic('budget', 'केंद्रीय आणि महाराष्ट्राचा अर्थसंकल्प'),
      _Topic('taxation', 'भारतीय करप्रणाली आणि GST'),
      _Topic('fiscal_policy', 'वित्तीय धोरण आणि सार्वजनिक खर्च'),
    ]),
  ]),
  _Subject('science', 'सामान्य विज्ञान', [
    _Chapter('biology', 'मूलभूत जीवशास्त्र', [
      _Topic('photosynthesis', 'वनस्पतींमधील प्रकाशसंश्लेषण'),
      _Topic('circulation', 'हृदय आणि रक्ताभिसरण'),
    ]),
    _Chapter('physics', 'मूलभूत भौतिकशास्त्र', [
      _Topic('motion_force', 'गती आणि बल'),
      _Topic('work_energy', 'कार्य आणि ऊर्जा'),
      _Topic('light_electricity', 'प्रकाश आणि विद्युत'),
    ]),
    _Chapter('chemistry', 'मूलभूत रसायनशास्त्र', [
      _Topic('matter', 'पदार्थ आणि त्याच्या अवस्था'),
      _Topic('elements_compounds', 'मूलद्रव्ये आणि संयुगे'),
      _Topic('acids_bases', 'आम्ले, क्षार आणि लवणे'),
    ]),
  ]),
  _Subject('current_affairs', 'चालू घडामोडी', [
    _Chapter('national_state', 'भारत आणि महाराष्ट्र', [
      _Topic('national', 'भारतातील चालू घडामोडी'),
      _Topic('maharashtra', 'महाराष्ट्रातील चालू घडामोडी'),
      _Topic('schemes', 'शासकीय योजना आणि धोरणांतील चालू घडामोडी'),
    ]),
    _Chapter('international_economy', 'आंतरराष्ट्रीय आणि आर्थिक घडामोडी', [
      _Topic('international', 'आंतरराष्ट्रीय चालू घडामोडी'),
      _Topic('economy', 'अर्थव्यवस्थेतील चालू घडामोडी'),
      _Topic('reports', 'अलीकडील अहवाल आणि निर्देशांक'),
    ]),
    _Chapter('science_society', 'विज्ञान आणि समाज', [
      _Topic('science_technology', 'विज्ञान व तंत्रज्ञानातील चालू घडामोडी'),
      _Topic('environment', 'पर्यावरणातील चालू घडामोडी'),
      _Topic('awards_sports', 'अलीकडील पुरस्कार आणि क्रीडा घडामोडी'),
    ]),
  ]),
  _Subject('aptitude', 'बुद्धिमत्ता व अंकगणित', [
    _Chapter('reasoning', 'तार्किक बुद्धिमत्ता', [
      _Topic('analogy_classification', 'साम्य आणि वर्गीकरण'),
      _Topic('series', 'संख्या आणि अक्षर मालिका'),
      _Topic('coding_decoding', 'सांकेतिक भाषा आणि कूटलेखन'),
    ]),
    _Chapter('analytical_reasoning', 'विश्लेषणात्मक बुद्धिमत्ता', [
      _Topic('directions', 'दिशा आणि अंतर'),
      _Topic('blood_relations', 'रक्तसंबंध'),
      _Topic('ordering', 'क्रमवारी आणि बैठक व्यवस्था'),
    ]),
    _Chapter('arithmetic', 'मूलभूत अंकगणित', [
      _Topic('percentages', 'टक्केवारी'),
      _Topic('ratio_average', 'गुणोत्तर आणि सरासरी'),
      _Topic('time_work', 'वेळ आणि काम'),
    ]),
  ]),
  _Subject('geography', 'भूगोल', [
    _Chapter('physical_geography', 'भौतिक भूगोल', [
      _Topic('earth_coordinates', 'पृथ्वी आणि अक्षांश-रेखांश'),
      _Topic('landforms', 'पर्वत, पठारे आणि मैदाने'),
      _Topic('climate_monsoon', 'हवामान आणि मान्सून'),
    ]),
    _Chapter('india_geography', 'भारताचा भूगोल', [
      _Topic('india_rivers', 'भारताच्या नद्या'),
      _Topic('india_soils', 'भारताची मृदा आणि शेती'),
      _Topic('india_resources', 'भारताची खनिज आणि नैसर्गिक संसाधने'),
    ]),
    _Chapter('maharashtra_geography', 'महाराष्ट्राचा भूगोल', [
      _Topic('maharashtra_landforms', 'महाराष्ट्राचे प्राकृतिक विभाग'),
      _Topic('maharashtra_rivers', 'महाराष्ट्रातील नद्या'),
      _Topic('maharashtra_agriculture', 'महाराष्ट्रातील शेती आणि पिके'),
    ]),
  ]),
];
