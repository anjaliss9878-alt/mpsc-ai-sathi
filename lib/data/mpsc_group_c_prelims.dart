import 'package:mpsc_combine_ai/data/subject_notes_data.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';

/// One prepared chapter package to import into the Group C curriculum.
///
/// [chapterTitle] must exactly match a topic in the subject catalog so the
/// bundle is linked to the same stable chapter ID used by Notes and revision.
class GroupCChapterBundle {
  const GroupCChapterBundle({
    required this.subjectKey,
    required this.chapterTitle,
    required this.note,
    this.pyqs = const [],
    this.mcqs = const [],
  });

  final String subjectKey;
  final String chapterTitle;
  final NoteItem note;
  final List<PyqItem> pyqs;
  final List<McqItem> mcqs;
}

/// The exact 12 Group C Prelims History chapters, in syllabus order.
const _historyChapter1 =
    'प्रकरण १: ब्रिटिश सत्तेचा विस्तार, गव्हर्नर जनरल, जमीन महसूल पद्धती आणि १८५७ चा उठाव';

const List<String> kGroupCHistoryChapters = [
  _historyChapter1,
  'प्रकरण २: भारतीय राष्ट्रीय काँग्रेस १८८५–१९२०, बंगालची फाळणी, होमरूल चळवळ आणि ब्रिटिश कायदे',
  'प्रकरण ३: गांधीयुग १९१५–१९४७, भारत सरकार कायदा १९३५ आणि क्रांतिकारी चळवळ',
  'प्रकरण ४: महाराष्ट्राचा इतिहास — शेतकरी व कामगार चळवळी, वृत्तपत्रे, १९४२ चे प्रतिसरकार, हैदराबाद मुक्ती संग्राम आणि संयुक्त महाराष्ट्र चळवळ',
  'प्रकरण ५: महाराष्ट्रातील समाजसुधारक, स्त्री सुधारक आणि शैक्षणिक संस्था',
  'प्रकरण ६: ब्रिटिशकालीन शिक्षण धोरणे आणि वृत्तपत्र कायदे',
  'प्रकरण ७: भारतातील सामाजिक-धार्मिक सुधारणा चळवळी — १९ वे व २० वे शतक',
  'प्रकरण ८: भारतातील आदिवासी, शेतकरी आणि कामगार उठाव व संघटना',
  'प्रकरण ९: महाराष्ट्रातील जिल्हावार स्वातंत्र्यलढा १८५७–१९४७, क्रांतिकारी केंद्रे आणि गोवा मुक्ती संग्राम',
  'प्रकरण १०: महात्मा जोतीराव फुले, सावित्रीबाई फुले आणि राजर्षी छत्रपती शाहू महाराज — सखोल अभ्यास',
  'प्रकरण ११: भारतरत्न डॉ. बाबासाहेब आंबेडकर — सखोल अभ्यास',
  'प्रकरण १२: महर्षी कर्वे, वि.रा. शिंदे, आगरकर, लोकहितवादी, टिळक, स्त्री सुधारक आणि १०० प्रश्नांची इतिहास मेगा टेस्ट',
];

const _polityChapter1 =
    'प्रकरण १: संविधान निर्मिती, उद्देशिका, मूलभूत हक्क — कलम १२ ते ३५ आणि मार्गदर्शक तत्त्वे — कलम ३६ ते ५१';

const List<String> kGroupCPolityChapters = [
  _polityChapter1,
  'प्रकरण २: केंद्र शासन: राष्ट्रपती, उपराष्ट्रपती, पंतप्रधान, केंद्रीय मंत्रिमंडळ, महान्यायवादी आणि संसद',
  'प्रकरण ३: राज्य शासन: राज्यपाल, मुख्यमंत्री, राज्य मंत्रिमंडळ, राज्याचा महाधिवक्ता आणि राज्य विधिमंडळ',
  'प्रकरण ४: भारतीय न्यायव्यवस्था: सर्वोच्च न्यायालय, उच्च न्यायालय, दुय्यम न्यायालये आणि जनहित याचिका',
  'प्रकरण ५: पंचायत राज आणि नागरी स्थानिक स्वराज्य संस्था: ७३ वी व ७४ वी घटनादुरुस्ती, समित्या व महाराष्ट्र पंचायत राज',
  'प्रकरण ६: केंद्र-राज्य संबंध: कायदेविषयक, प्रशासकीय व वित्तीय संबंध, सरकारिया व पंछी आयोग, आंतरराज्य परिषद आणि ७ वी अनुसूची',
  'प्रकरण ७: घटनात्मक व वैधानिक आयोग: निवडणूक आयोग, UPSC व MPSC, CAG, मानवाधिकार आयोग, महिला आयोग आणि माहिती आयोग',
  'प्रकरण ८: आणीबाणीच्या तरतुदी कलम ३५२ ते ३६०, घटनादुरुस्ती प्रक्रिया कलम ३६८ आणि प्रमुख घटनादुरुस्त्या',
  'प्रकरण ९: नागरी स्थानिक स्वराज्य संस्था आणि राज्य व जिल्हा प्रशासन: मुख्य सचिव, विभागीय आयुक्त, जिल्हाधिकारी व तहसीलदार',
  'प्रकरण १०: भारतीय संविधानातील भाग, परिशिष्टे/अनुसूची १ ते १२ आणि महत्त्वाची कलमे — Quick Revision',
];

const _geographyChapter3 =
    'प्रकरण ३: महाराष्ट्रातील नदी प्रणाली — गोदावरी, भीमा, कृष्णा, तापी-पूर्णा, कोकणातील नद्या व प्रमुख धरणे — नकाशासह';
const _geographyChapter4 =
    'प्रकरण ४: महाराष्ट्रातील हवामान, पर्जन्यमान, मृदा, वने आणि राष्ट्रीय उद्याने व अभयारण्ये — नकाशासह';

const List<String> kGroupCGeographyChapters = [
  'प्रकरण १: महाराष्ट्राचे स्थान, विस्तार, राजकीय व नैसर्गिक सीमा आणि प्राकृतिक विभाग — कोकण, सह्याद्री व महाराष्ट्र पठार',
  'प्रकरण २: महाराष्ट्रातील प्रमुख पर्वतरांगा, डोंगररांगा, शिखरे, घाट आणि पठारे — नकाशासह',
  _geographyChapter3,
  _geographyChapter4,
  'प्रकरण ५: महाराष्ट्रातील खनिज संपत्ती, ऊर्जा साधने आणि प्रमुख उद्योगधंदे — नकाशासह',
  'प्रकरण ६: महाराष्ट्रातील शेती, सिंचन, वाहतूक — राष्ट्रीय महामार्ग, रेल्वे व बंदरे आणि पर्यटन स्थळे — नकाशासह',
  'प्रकरण ७: महाराष्ट्राची लोकसंख्या — जनगणना २०११: साक्षरता, लिंगगुणोत्तर, घनता, नागरीकरण आणि प्रमुख आदिवासी जमाती — नकाशा व आलेखासह',
  'प्रकरण ८: भारताचा प्राकृतिक भूगोल — स्थान, विस्तार, आंतरराष्ट्रीय सीमा, हिमालय, उत्तर भारतीय मैदान, द्वीपकल्पीय पठार, किनारपट्टी व बेटे — नकाशासह',
  'प्रकरण ९: भारतातील प्रमुख नद्या — गंगा, सिंधू, ब्रह्मपुत्रा व द्वीपकल्पीय नद्या, हवामान/मान्सून, मृदा आणि वने — नकाशासह',
  'प्रकरण १०: भारतातील खनिज संपत्ती, कृषी व क्रांत्या, वाहतूक आणि भारताची जनगणना २०११ — नकाशा व आलेखासह',
];

const _economicsChapter2 =
    'प्रकरण २: रिझर्व्ह बँक ऑफ इंडिया — RBI, चलनविषयक धोरण, बँकिंग व्यवस्था, महागाई व वित्तीय धोरण — आलेखासह';

const List<String> kGroupCEconomicsChapters = [
  'प्रकरण १: अर्थव्यवस्थेचे प्रकार, राष्ट्रीय उत्पन्न संकल्पना — GDP, GNP, NNP, PCI, पंचवार्षिक योजना व नीती आयोग — आलेखासह',
  _economicsChapter2,
  'प्रकरण ३: दारिद्र्य व बेरोजगारी, १९९१ चे नवीन आर्थिक धोरण — LPG, परकीय व्यापार — BoP आणि आंतरराष्ट्रीय आर्थिक संस्था — आलेखासह',
  'प्रकरण ४: कृषी अर्थव्यवस्था, उद्योग व पायाभूत सुविधा, महाराष्ट्राची अर्थव्यवस्था आणि प्रमुख शासकीय विकास योजना — आलेखासह',
  'प्रकरण ५: शाश्वत विकास उद्दिष्टे — SDGs, मानवी विकास निर्देशांक — HDI, GII, PQLI, लोकसंख्याशास्त्रीय लाभांश आणि भारतातील व महाराष्ट्रातील सहकारी चळवळ — आलेखासह',
  'प्रकरण ६: भारतीय वित्तीय बाजार — नाणेबाजार, भांडवल बाजार, SEBI, विमा क्षेत्र — LIC/IRDAI आणि पेन्शन निधी — PFRDA/NPS — आलेखासह',
  'प्रकरण ७: लोकसंख्याशास्त्र, मानवी संसाधन व सामाजिक पायाभूत सुविधा — लोकसंख्या संक्रमण सिद्धांत, राष्ट्रीय लोकसंख्या धोरण २०००, आरोग्य, शिक्षण NEP 2020 व कौशल्य विकास — आलेखासह',
  'प्रकरण ८: सार्वजनिक वित्त, तुटीचा अर्थभरणा, सार्वजनिक कर्ज, १४ वा–१५ वा–१६ वा वित्त आयोग आणि GST चे बारकावे — आलेखासह',
  'प्रकरण ९: परकीय व्यापार, SEZ, प्रादेशिक आर्थिक गट आणि डिजिटल अर्थव्यवस्था — आलेखासह',
  'प्रकरण १०: महाराष्ट्राची अर्थव्यवस्था — विशेष सखोल: आर्थिक पाहणी कल, राज्य अर्थसंकल्प व महसूल स्रोत, सिंचन, ऊर्जा, उद्योग व महाराष्ट्र शासनाच्या प्रमुख कल्याणकारी योजना — आलेखासह',
];

const _scienceChapter8 =
    'प्रकरण ८: जीवशास्त्र २: वनस्पती सृष्टीचे वर्गीकरण आणि वनस्पती कार्यशास्त्र — आलेखासह';
const _scienceChapter10 =
    'प्रकरण १०: जीवशास्त्र ४: मानवी शरीरशास्त्र १ — पचनसंस्था, श्वसनसंस्था, रक्ताभिसरण संस्था व उत्सर्जन संस्था — आलेखासह';

const List<String> kGroupCScienceChapters = [
  'प्रकरण १: भौतिकशास्त्र १: मोजमाप व SI एकके, गतीचे नियम, बल, कार्य-ऊर्जा-शक्ती, गुरुत्वाकर्षण आणि प्रवाही यांत्रिकी — आलेखासह',
  'प्रकरण २: भौतिकशास्त्र २: प्रकाश, मानवी डोळा व ध्वनी — आलेखासह',
  'प्रकरण ३: भौतिकशास्त्र ३: उष्णता व ऊष्मागतिकी, विद्युतधारा, चुंबकत्व, अणुऊर्जा आणि अवकाश तंत्रज्ञान — ISRO — आलेखासह',
  'प्रकरण ४: रसायनशास्त्र १: द्रव्य व त्याच्या अवस्था, अणू संरचना, रासायनिक बंध आणि आधुनिक आवर्तसारणी — आलेखासह',
  'प्रकरण ५: रसायनशास्त्र २: आम्ल, आम्लारी व क्षार, pH मापनश्रेणी, धातू-अधातू, धातुशास्त्र व प्रमुख संमिश्रे — आलेखासह',
  'प्रकरण ६: रसायनशास्त्र ३: कार्बन संयुगे, बहुवारिके आणि दैनंदिन जीवनातील रसायनशास्त्र',
  'प्रकरण ७: जीवशास्त्र १: सजीवांचे वर्गीकरण — ५ सृष्टी पद्धत, पेशीशास्त्र, पेशीविभाजन, ऊती आणि आनुवंशिकता — आलेखासह',
  _scienceChapter8,
  'प्रकरण ९: जीवशास्त्र ३: प्राणी सृष्टीचे वर्गीकरण — असमपृष्ठरज्जू व समपृष्ठरज्जू — आलेखासह',
  _scienceChapter10,
  'प्रकरण ११: जीवशास्त्र ५: मानवी शरीरशास्त्र २ — चेतासंस्था व मेंदू, अंतःस्रावी ग्रंथी व संप्रेरके, अस्थिसंस्था-स्नायू आणि मानवी प्रजनन संस्था — आलेखासह',
  'प्रकरण १२: जीवशास्त्र ६: मानवी पोषण, मानवी रोग, लसीकरण आणि जैवतंत्रज्ञान — आलेखासह',
];

const _currentAffairsModule4 =
    'मॉड्युल ४: भारतीय अर्थव्यवस्था, केंद्रीय अर्थसंकल्प, RBI आणि जागतिक निर्देशांक';
const _currentAffairsModule8 =
    'मॉड्युल ८: चर्चित व्यक्ती व प्रमुख नियुक्त्या, प्रसिद्ध पुस्तके व लेखक, महत्त्वाचे दिनविशेष आणि निधनवार्ता';

const List<String> kGroupCCurrentAffairsModules = [
  'मॉड्युल १: महाराष्ट्र विशेष (Maharashtra Special)',
  'मॉड्युल २: राष्ट्रीय व राजकीय घडामोडी (National & Political Current Affairs)',
  'मॉड्युल ३: आंतरराष्ट्रीय घडामोडी व परिषदा (International Affairs & Summits)',
  _currentAffairsModule4,
  'मॉड्युल ५: पुरस्कार व सन्मान (Awards & Honours)',
  'मॉड्युल ६: क्रीडा घडामोडी (Sports Affairs)',
  'मॉड्युल ७: विज्ञान, संरक्षण व पर्यावरण (Science & Tech, Defence & Environment)',
  _currentAffairsModule8,
];

const _mathsModule2 =
    'मॉड्युल २: टक्केवारी, नफा-तोटा व व्याज — शेकडेवारी, नफा-तोटा व सूट (Discount), सरळव्याज (SI) व चक्रवाढ व्याज (CI) यांच्या शॉर्टकट ट्रिक्स';
const _mathsModule3 =
    'मॉड्युल ३: गुणोत्तर, सरासरी व भागीदारी — गुणोत्तर व प्रमाण, वयवारी (Ages), सरासरी (Average), मिश्रण (Alligation) आणि भागीदारी';
const _mathsModule6 =
    'मॉड्युल ६: मालिका व सांकेतिक भाषा — संख्यामालिका (Number Series), अक्षरमालिका, सांकेतिक भाषा (Coding-Decoding) व विसंगत घटक';
const _mathsModule7 =
    'मॉड्युल ७: नातेसंबंध, दिशा व बैठक व्यवस्था — नातेसंबंध (Blood Relations), दिशाज्ञान, रांगेतील स्थान, तुलना आणि बैठक व्यवस्था (Seating Arrangement)';

const List<String> kGroupCMathsReasoningModules = [
  'मॉड्युल १: संख्याज्ञान व मूलभूत क्रिया — लसावि-मसावि (LCM-HCF), अपूर्णांक, घातांक व करणी, BODMAS नियम आणि विभाज्यतेच्या कसोट्या',
  _mathsModule2,
  _mathsModule3,
  'मॉड्युल ४: काळ-काम-वेग व नळ-टाकी — काळ व काम (Time & Work), नळ व टाकी, वेग-अंतर-वेळ, रेल्वे आणि बोट-प्रवाह',
  'मॉड्युल ५: क्षेत्रफळ, घनफळ व संभाव्यता — भूमितीची सूत्रे (त्रिकोण, चौकोन, वर्तुळ, घन, इष्टिकाचिती, दंडगोल), क्रमचय-संयोजन व संभाव्यता (Probability)',
  _mathsModule6,
  _mathsModule7,
  'मॉड्युल ८: तर्क व अनुमान, घड्याळ व दिनदर्शिका — वेन आकृत्या (Venn Diagrams), विधाने व निष्कर्ष (Syllogism), घड्याळ, दिनदर्शिका (Calendar), ठोकळा (Dice) व डेटा इंटरप्रिटेशन (DI)',
];

List<String>? groupCCourseChapterTitles(String subjectId) => switch (subjectId) {
  'history' => kGroupCHistoryChapters,
  'polity' => kGroupCPolityChapters,
  'geography' => kGroupCGeographyChapters,
  'economy' => kGroupCEconomicsChapters,
  'science' => kGroupCScienceChapters,
  'current_affairs' => kGroupCCurrentAffairsModules,
  'aptitude' => kGroupCMathsReasoningModules,
  _ => null,
};

class GroupCPrelimsSubjectData {
  const GroupCPrelimsSubjectData({
    required this.subjectKey,
    required this.iconName,
  });

  final String subjectKey;
  final String iconName;

  SubjectNotesData get subject => subjectById(subjectKey);

  /// Chapter titles for this Group C subject, in display order.
  List<String> get topics => switch (subjectKey) {
    'itihas' => kGroupCHistoryChapters,
    'rajyashastra' => kGroupCPolityChapters,
    'bhugol' => kGroupCGeographyChapters,
    'arthavyavastha' => kGroupCEconomicsChapters,
    'samanya_vigyan' => kGroupCScienceChapters,
    'chalu_ghadamodi' => kGroupCCurrentAffairsModules,
    'ankganit' => kGroupCMathsReasoningModules.sublist(0, 5),
    'buddhibatta' => kGroupCMathsReasoningModules.sublist(5),
    _ => subject.topics,
  };
  String get id =>
      _legacySubjectIds[subjectKey] ?? 'group_c_prelims_$subjectKey';
  String get slug => _legacySubjectIds[subjectKey] ?? id;
}

const _legacySubjectIds = {
  'itihas': 'group_c_starter_history',
  'rajyashastra': 'group_c_starter_polity',
  'arthavyavastha': 'group_c_starter_economy',
  'samanya_vigyan': 'group_c_starter_science',
};

const List<GroupCPrelimsSubjectData> mpscGroupCPrelimsSubjects = [
  GroupCPrelimsSubjectData(subjectKey: 'itihas', iconName: 'history'),
  GroupCPrelimsSubjectData(subjectKey: 'bhugol', iconName: 'public'),
  GroupCPrelimsSubjectData(
    subjectKey: 'rajyashastra',
    iconName: 'account_balance',
  ),
  GroupCPrelimsSubjectData(
    subjectKey: 'arthavyavastha',
    iconName: 'trending_up',
  ),
  GroupCPrelimsSubjectData(subjectKey: 'samanya_vigyan', iconName: 'science'),
  GroupCPrelimsSubjectData(
    subjectKey: 'chalu_ghadamodi',
    iconName: 'newspaper',
  ),
  GroupCPrelimsSubjectData(subjectKey: 'ankganit', iconName: 'calculate'),
  GroupCPrelimsSubjectData(subjectKey: 'buddhibatta', iconName: 'psychology'),
];

const _legacyChapterIds = {
  'itihas': {
    _historyChapter1: 'group_c_starter_history_modern_india',
  },
  'rajyashastra': {_polityChapter1: 'group_c_starter_polity_constitution'},
  'arthavyavastha': {_economicsChapter2: 'group_c_starter_economy_banking'},
  'samanya_vigyan': {_scienceChapter8: 'group_c_starter_science_biology'},
};

String groupCPrelimsChapterId({
  required GroupCPrelimsSubjectData subject,
  required String topicTitle,
  required int order,
}) {
  if (subject.subjectKey == 'bhugol' && topicTitle == _geographyChapter3) {
    // Keep the earlier Maharashtra geography chapter ID for linked content.
    return '${subject.id}_${topicSlug(subject.slug, 'महाराष्ट्राचा भूगोल', 19)}';
  }
  if (subject.subjectKey == 'chalu_ghadamodi' &&
      topicTitle == _currentAffairsModule4) {
    // Keep the earlier India current-affairs chapter ID for linked content.
    return '${subject.id}_${topicSlug(subject.slug, 'भारत', 0)}';
  }
  final legacyMathTopic = switch ((subject.subjectKey, topicTitle)) {
    ('ankganit', _mathsModule2) => 'टक्केवारी',
    ('buddhibatta', _mathsModule6) => 'मालिका',
    ('buddhibatta', _mathsModule7) => 'क्रमवारी',
    _ => null,
  };
  if (legacyMathTopic != null) {
    return '${subject.id}_${topicSlug(subject.slug, legacyMathTopic, 0)}';
  }
  return _legacyChapterIds[subject.subjectKey]?[topicTitle] ??
      '${subject.id}_${topicSlug(subject.slug, topicTitle, order)}';
}

class GroupCPrelimsQuestionData {
  const GroupCPrelimsQuestionData({
    required this.subjectKey,
    required this.topicTitle,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  final String subjectKey;
  final String topicTitle;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
}

const List<GroupCPrelimsQuestionData> mpscGroupCPrelimsQuestions = [
  GroupCPrelimsQuestionData(
    subjectKey: 'itihas',
    topicTitle: _historyChapter1,
    question: 'भारतीय राष्ट्रीय काँग्रेसची स्थापना कोणत्या वर्षी झाली?',
    options: ['1885', '1905', '1919', '1942'],
    correctIndex: 0,
    explanation: 'भारतीय राष्ट्रीय काँग्रेसची स्थापना 1885 मध्ये झाली.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'itihas',
    topicTitle: _historyChapter1,
    question: 'भारत छोडो आंदोलन कोणत्या वर्षी सुरू झाले?',
    options: ['1920', '1930', '1942', '1947'],
    correctIndex: 2,
    explanation: 'भारत छोडो आंदोलन ऑगस्ट 1942 मध्ये सुरू झाले.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'rajyashastra',
    topicTitle: _polityChapter1,
    question: 'भारतीय संविधान कधी अंमलात आले?',
    options: [
      '15 ऑगस्ट 1947',
      '26 नोव्हेंबर 1949',
      '26 जानेवारी 1950',
      '1 मे 1960',
    ],
    correctIndex: 2,
    explanation: 'भारतीय संविधान 26 जानेवारी 1950 रोजी अंमलात आले.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'rajyashastra',
    topicTitle: _polityChapter1,
    question: 'संविधानाच्या मसुदा समितीचे अध्यक्ष कोण होते?',
    options: [
      'डॉ. बाबासाहेब आंबेडकर',
      'डॉ. राजेंद्र प्रसाद',
      'जवाहरलाल नेहरू',
      'सरदार पटेल',
    ],
    correctIndex: 0,
    explanation: 'डॉ. बाबासाहेब आंबेडकर हे मसुदा समितीचे अध्यक्ष होते.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'arthavyavastha',
    topicTitle: _economicsChapter2,
    question: 'भारतीय रिझर्व्ह बँकेची स्थापना कोणत्या वर्षी झाली?',
    options: ['1935', '1947', '1950', '1969'],
    correctIndex: 0,
    explanation: 'भारतीय रिझर्व्ह बँकेची स्थापना 1 एप्रिल 1935 रोजी झाली.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'arthavyavastha',
    topicTitle: _economicsChapter2,
    question: 'भारतात चलनविषयक धोरण ठरविणारी प्रमुख संस्था कोणती?',
    options: [
      'भारतीय रिझर्व्ह बँक',
      'निवडणूक आयोग',
      'सर्वोच्च न्यायालय',
      'नियंत्रक व महालेखापरीक्षक',
    ],
    correctIndex: 0,
    explanation: 'भारतीय रिझर्व्ह बँक चलनविषयक धोरणाची जबाबदारी सांभाळते.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'samanya_vigyan',
    topicTitle: _scienceChapter8,
    question: 'प्रकाशसंश्लेषणासाठी वनस्पती कोणता वायू वापरतात?',
    options: ['प्राणवायू', 'कार्बन डायऑक्साइड', 'नायट्रोजन', 'हायड्रोजन'],
    correctIndex: 1,
    explanation: 'वनस्पती प्रकाशसंश्लेषणात कार्बन डायऑक्साइड वापरतात.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'samanya_vigyan',
    topicTitle: _scienceChapter10,
    question: 'मानवी शरीरातील रक्ताभिसरणासाठी कोणता अवयव रक्त पंप करतो?',
    options: ['मूत्रपिंड', 'यकृत', 'हृदय', 'फुफ्फुस'],
    correctIndex: 2,
    explanation: 'हृदय रक्तवाहिन्यांमधून रक्त पंप करते.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'bhugol',
    topicTitle: _geographyChapter3,
    question: 'महाराष्ट्रातील सर्वात लांब नदी कोणती?',
    options: ['गोदावरी', 'कृष्णा', 'तापी', 'भीमा'],
    correctIndex: 0,
    explanation: 'गोदावरी ही महाराष्ट्रातील सर्वात लांब नदी आहे.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'bhugol',
    topicTitle: _geographyChapter4,
    question: 'महाराष्ट्रात प्रामुख्याने कोणत्या प्रकारची मृदा आढळते?',
    options: ['काळी मृदा', 'लाल मृदा', 'जांभी मृदा', 'वाळवंटी मृदा'],
    correctIndex: 0,
    explanation:
        'दख्खनच्या पठारातील महाराष्ट्रात काळी मृदा मोठ्या प्रमाणात आढळते.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'chalu_ghadamodi',
    topicTitle: _currentAffairsModule4,
    question: 'भारताचा केंद्रीय अर्थसंकल्प संसदेत कोण सादर करतात?',
    options: ['अर्थमंत्री', 'राष्ट्रपती', 'लोकसभाध्यक्ष', 'कॅबिनेट सचिव'],
    correctIndex: 0,
    explanation: 'केंद्रीय अर्थमंत्री संसदेत केंद्रीय अर्थसंकल्प सादर करतात.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'chalu_ghadamodi',
    topicTitle: _currentAffairsModule8,
    question: 'भारतामध्ये राष्ट्रीय मतदार दिन कोणत्या दिवशी साजरा केला जातो?',
    options: ['25 जानेवारी', '26 जानेवारी', '15 ऑगस्ट', '2 ऑक्टोबर'],
    correctIndex: 0,
    explanation:
        'निवडणूक आयोगाच्या स्थापना दिनानिमित्त 25 जानेवारीला राष्ट्रीय मतदार दिन साजरा होतो.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'ankganit',
    topicTitle: _mathsModule2,
    question: 'एका संख्येच्या 25% ची किंमत 40 आहे. ती संख्या किती?',
    options: ['120', '140', '160', '180'],
    correctIndex: 2,
    explanation: 'संख्या = 40 ÷ 0.25 = 160.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'ankganit',
    topicTitle: _mathsModule3,
    question: '10, 20 आणि 30 यांची सरासरी किती?',
    options: ['15', '20', '25', '30'],
    correctIndex: 1,
    explanation: '(10 + 20 + 30) ÷ 3 = 20.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'buddhibatta',
    topicTitle: _mathsModule6,
    question: 'मालिका पूर्ण करा: 2, 4, 8, 16, __',
    options: ['20', '24', '30', '32'],
    correctIndex: 3,
    explanation: 'प्रत्येक पद मागील पदाच्या दुप्पट आहे; पुढील पद 32.',
  ),
  GroupCPrelimsQuestionData(
    subjectKey: 'buddhibatta',
    topicTitle: _mathsModule7,
    question:
        'एका रांगेत सीमा डावीकडून 7वी आणि उजवीकडून 9वी आहे. रांगेत एकूण किती जण आहेत?',
    options: ['14', '15', '16', '17'],
    correctIndex: 1,
    explanation:
        'एकूण व्यक्ती = डावीकडील स्थान + उजवीकडील स्थान - 1 = 7 + 9 - 1 = 15.',
  ),
];
