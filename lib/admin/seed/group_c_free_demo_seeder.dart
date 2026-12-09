import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

const groupCFreeDemoId = 'free_demo';
const groupCFreeDemoTitle = 'Free Demo / मोफत डेमो चाचणी';

TestQuestion _question(
  String question,
  List<String> options,
  int correct,
  String explanation,
  String subject,
  String title,
  String chapter,
) {
  return TestQuestion(
    question: question,
    options: options,
    correctIndex: correct,
    explanation: explanation,
    subjectId: subject,
    subjectTitle: title,
    chapterId: chapter,
  );
}

final groupCFreeDemoQuestions = <TestQuestion>[
  _question(
    'भारतीय राष्ट्रीय काँग्रेसची स्थापना कोणत्या वर्षी झाली?\nIn which year was the Indian National Congress founded?',
    ['१८८५ / 1885', '१८५७ / 1857', '१९०५ / 1905', '१९४२ / 1942'],
    0,
    'काँग्रेसची स्थापना १८८५ मध्ये झाली. / The Congress was founded in 1885.',
    'group_c_starter_history',
    'History',
    'group_c_starter_history_modern_india',
  ),
  _question(
    '१८५७ च्या उठावाची सुरुवात कुठे झाली?\nWhere did the Revolt of 1857 begin?',
    ['मेरठ / Meerut', 'मुंबई / Mumbai', 'पुणे / Pune', 'चेन्नई / Chennai'],
    0,
    'उठावाची सुरुवात मेरठ येथे झाली. / The revolt began at Meerut.',
    'group_c_starter_history',
    'History',
    'group_c_starter_history_modern_india',
  ),
  _question(
    'भारत छोडो आंदोलन कोणत्या वर्षी सुरू झाले?\nIn which year was the Quit India Movement launched?',
    ['१९४२ / 1942', '१९१९ / 1919', '१९२८ / 1928', '१९५० / 1950'],
    0,
    'भारत छोडो आंदोलन १९४२ मध्ये सुरू झाले. / It was launched in 1942.',
    'group_c_starter_history',
    'History',
    'group_c_starter_history_modern_india',
  ),
  _question(
    'भारतीय संविधान कधी लागू झाले?\nWhen did the Constitution of India come into effect?',
    [
      '२६ जानेवारी १९५० / 26 January 1950',
      '१५ ऑगस्ट १९४७ / 15 August 1947',
      '२६ नोव्हेंबर १९४९ / 26 November 1949',
      '१ मे १९६० / 1 May 1960',
    ],
    0,
    'संविधान २६ जानेवारी १९५० रोजी लागू झाले. / It came into effect on 26 January 1950.',
    'group_c_starter_polity',
    'Polity',
    'group_c_starter_polity_constitution',
  ),
  _question(
    'समतेचा अधिकार कोणत्या कलमापासून सुरू होतो?\nWhich article begins the Right to Equality?',
    [
      'कलम १४ / Article 14',
      'कलम २१ / Article 21',
      'कलम ३२ / Article 32',
      'कलम ५१ / Article 51',
    ],
    0,
    'कलम १४ कायद्यापुढे समानतेची हमी देते. / Article 14 guarantees equality before the law.',
    'group_c_starter_polity',
    'Polity',
    'group_c_starter_polity_constitution',
  ),
  _question(
    'मसुदा समितीचे अध्यक्ष कोण होते?\nWho chaired the Drafting Committee?',
    [
      'डॉ. बाबासाहेब आंबेडकर / Dr B. R. Ambedkar',
      'जवाहरलाल नेहरू / Jawaharlal Nehru',
      'राजेंद्र प्रसाद / Rajendra Prasad',
      'सरदार पटेल / Sardar Patel',
    ],
    0,
    'मसुदा समितीचे अध्यक्ष डॉ. आंबेडकर होते. / Dr Ambedkar chaired the Drafting Committee.',
    'group_c_starter_polity',
    'Polity',
    'group_c_starter_polity_constitution',
  ),
  _question(
    'भारतीय रिझर्व्ह बँकेची स्थापना कोणत्या वर्षी झाली?\nIn which year was the Reserve Bank of India established?',
    ['१९३५ / 1935', '१९४७ / 1947', '१९५० / 1950', '१९९१ / 1991'],
    0,
    'RBI ची स्थापना १९३५ मध्ये झाली. / The RBI was established in 1935.',
    'group_c_starter_economy',
    'Economy',
    'group_c_starter_economy_banking',
  ),
  _question(
    'रेपो दर म्हणजे काय?\nWhat is the repo rate?',
    [
      'RBI बँकांना कर्ज देते तो दर / Rate at which RBI lends to banks',
      'बँक ठेवींचा दर / Bank deposit rate',
      'आयकर दर / Income tax rate',
      'विनिमय दर / Exchange rate',
    ],
    0,
    'रेपो दर हा RBI बँकांना कर्ज देते तो दर आहे. / It is the rate at which RBI lends to banks.',
    'group_c_starter_economy',
    'Economy',
    'group_c_starter_economy_banking',
  ),
  _question(
    'प्रकाशसंश्लेषणासाठी वनस्पती कोणता वायू वापरतात?\nWhich gas do plants use for photosynthesis?',
    [
      'कार्बन डायऑक्साइड / Carbon dioxide',
      'ऑक्सिजन / Oxygen',
      'नायट्रोजन / Nitrogen',
      'हायड्रोजन / Hydrogen',
    ],
    0,
    'वनस्पती प्रकाशसंश्लेषणात कार्बन डायऑक्साइड वापरतात. / Plants use carbon dioxide in photosynthesis.',
    'group_c_starter_science',
    'General Science',
    'group_c_starter_science_biology',
  ),
  _question(
    'प्रकाशसंश्लेषण मुख्यतः पेशीतील कोणत्या घटकात होते?\nIn which cell organelle does photosynthesis mainly occur?',
    [
      'हरितलवक / Chloroplast',
      'केंद्रक / Nucleus',
      'तंतुकणिका / Mitochondrion',
      'रिक्तिका / Vacuole',
    ],
    0,
    'हरितलवकात प्रकाशसंश्लेषण होते. / Photosynthesis occurs in chloroplasts.',
    'group_c_starter_science',
    'General Science',
    'group_c_starter_science_biology',
  ),
];

/// Creates missing demo documents without overwriting admin edits.
Future<int> seedGroupCFreeDemo({required FirebaseFirestore firestore}) async {
  final course = CrashCourseRepository(firestore: firestore).course;
  final module = course.collection('subjects').doc(groupCFreeDemoId);
  final test = TestItem(
    id: 'mini_practice',
    title: 'Mini PYQ-style Practice / सराव चाचणी',
    subtitle: 'Original practice questions, not official past-paper questions',
    durationSeconds: 900,
    correctMarks: 2,
    negativeMarks: 0.5,
    questions: groupCFreeDemoQuestions,
    order: 0,
    examId: kGroupCPrelimsExamId,
    targetGroup: 'groupC',
    isFreeDemo: true,
  );
  final documents = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{
    course: {
      'title': kGroupCRevisionCourseTitle,
      'sellingPrice': kGroupCRevisionCoursePrice,
      'mrp': kGroupCRevisionCoursePrice,
      'offerLabel': '30-Day Smart Revision Plan',
    },
    module: {'title': groupCFreeDemoTitle, 'order': -1, 'isFreeDemo': true},
    module.collection('revisionNotes').doc('revision_note'): {
      'subjectId': groupCFreeDemoId,
      'title':
          'महाराष्ट्राचा भूगोल व आधुनिक भारताचा इतिहास - शॉर्ट रिव्हिजन नोट्स',
      'markdown':
          '## महाराष्ट्राचा भूगोल\n\n- सह्याद्रीच्या पश्चिमेस कोकण किनारपट्टी आहे.\n- गोदावरीचा उगम त्र्यंबकेश्वर परिसरात होतो.\n\n## आधुनिक भारताचा इतिहास\n\n- १८५७ च्या उठावाची सुरुवात मेरठ येथे झाली.\n- भारतीय राष्ट्रीय काँग्रेसची स्थापना १८८५ मध्ये झाली.\n- भारत छोडो आंदोलन १९४२ मध्ये सुरू झाले.',
      'isFreeDemo': true,
      'order': 1,
    },
    module.collection('mcqTests').doc(test.id): {
      ...test.toMap(),
      'isPublished': true,
    },
  };
  return firestore.runTransaction<int>((transaction) async {
    final missing = <DocumentReference<Map<String, dynamic>>>[];
    for (final reference in documents.keys) {
      if (!(await transaction.get(reference)).exists) missing.add(reference);
    }
    for (final reference in missing) {
      transaction.set(reference, documents[reference]!);
    }
    return missing.length;
  });
}
