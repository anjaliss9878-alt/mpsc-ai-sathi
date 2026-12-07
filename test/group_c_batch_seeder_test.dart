import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_batch_seeder.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/note_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';

void main() {
  test('imports the isolated Group C Prelims course and linked MCQs', () async {
    final firestore = FakeFirebaseFirestore();
    final result = await seedGroupCStarterContent(firestore: firestore);
    expect(result.created, 95);
    expect(result.existing, 0);

    final exam = await firestore
        .collection('exams')
        .doc(kGroupCPrelimsExamId)
        .get();
    final examItem = ExamItem.fromMap(exam.data()!, exam.id);
    expect(examItem.stages.map((stage) => stage.id), [kExamStagePrelims]);
    expect(examItem.papers.single.id, kGroupCPrelimsPaper);
    expect(examItem.papers.single.questionType, 'objective_mcq');

    final subjects = await firestore.collection('subjects').get();
    final chapters = await firestore.collection('chapters').get();
    final questions = await firestore.collection('mcqs').get();
    expect(subjects.docs, hasLength(8));
    expect(chapters.docs, hasLength(70));
    final historyChapters = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_starter_history')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(
      historyChapters.map((chapter) => chapter.title),
      kGroupCHistoryChapters,
    );
    expect(historyChapters, hasLength(12));
    final polityChapters = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_starter_polity')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(polityChapters.map((chapter) => chapter.title), [
      'प्रकरण १: संविधान निर्मिती, उद्देशिका, मूलभूत हक्क — कलम १२ ते ३५ आणि मार्गदर्शक तत्त्वे — कलम ३६ ते ५१',
      'प्रकरण २: केंद्र शासन: राष्ट्रपती, उपराष्ट्रपती, पंतप्रधान, केंद्रीय मंत्रिमंडळ, महान्यायवादी आणि संसद',
      'प्रकरण ३: राज्य शासन: राज्यपाल, मुख्यमंत्री, राज्य मंत्रिमंडळ, राज्याचा महाधिवक्ता आणि राज्य विधिमंडळ',
      'प्रकरण ४: भारतीय न्यायव्यवस्था: सर्वोच्च न्यायालय, उच्च न्यायालय, दुय्यम न्यायालये आणि जनहित याचिका',
      'प्रकरण ५: पंचायत राज आणि नागरी स्थानिक स्वराज्य संस्था: ७३ वी व ७४ वी घटनादुरुस्ती, समित्या व महाराष्ट्र पंचायत राज',
      'प्रकरण ६: केंद्र-राज्य संबंध: कायदेविषयक, प्रशासकीय व वित्तीय संबंध, सरकारिया व पंछी आयोग, आंतरराज्य परिषद आणि ७ वी अनुसूची',
      'प्रकरण ७: घटनात्मक व वैधानिक आयोग: निवडणूक आयोग, UPSC व MPSC, CAG, मानवाधिकार आयोग, महिला आयोग आणि माहिती आयोग',
      'प्रकरण ८: आणीबाणीच्या तरतुदी कलम ३५२ ते ३६०, घटनादुरुस्ती प्रक्रिया कलम ३६८ आणि प्रमुख घटनादुरुस्त्या',
      'प्रकरण ९: नागरी स्थानिक स्वराज्य संस्था आणि राज्य व जिल्हा प्रशासन: मुख्य सचिव, विभागीय आयुक्त, जिल्हाधिकारी व तहसीलदार',
      'प्रकरण १०: भारतीय संविधानातील भाग, परिशिष्टे/अनुसूची १ ते १२ आणि महत्त्वाची कलमे — Quick Revision',
    ]);
    expect(polityChapters.first.id, 'group_c_starter_polity_constitution');
    final geographyChapters = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_prelims_bhugol')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(geographyChapters.map((chapter) => chapter.title), [
      'प्रकरण १: महाराष्ट्राचे स्थान, विस्तार, राजकीय व नैसर्गिक सीमा आणि प्राकृतिक विभाग — कोकण, सह्याद्री व महाराष्ट्र पठार',
      'प्रकरण २: महाराष्ट्रातील प्रमुख पर्वतरांगा, डोंगररांगा, शिखरे, घाट आणि पठारे — नकाशासह',
      'प्रकरण ३: महाराष्ट्रातील नदी प्रणाली — गोदावरी, भीमा, कृष्णा, तापी-पूर्णा, कोकणातील नद्या व प्रमुख धरणे — नकाशासह',
      'प्रकरण ४: महाराष्ट्रातील हवामान, पर्जन्यमान, मृदा, वने आणि राष्ट्रीय उद्याने व अभयारण्ये — नकाशासह',
      'प्रकरण ५: महाराष्ट्रातील खनिज संपत्ती, ऊर्जा साधने आणि प्रमुख उद्योगधंदे — नकाशासह',
      'प्रकरण ६: महाराष्ट्रातील शेती, सिंचन, वाहतूक — राष्ट्रीय महामार्ग, रेल्वे व बंदरे आणि पर्यटन स्थळे — नकाशासह',
      'प्रकरण ७: महाराष्ट्राची लोकसंख्या — जनगणना २०११: साक्षरता, लिंगगुणोत्तर, घनता, नागरीकरण आणि प्रमुख आदिवासी जमाती — नकाशा व आलेखासह',
      'प्रकरण ८: भारताचा प्राकृतिक भूगोल — स्थान, विस्तार, आंतरराष्ट्रीय सीमा, हिमालय, उत्तर भारतीय मैदान, द्वीपकल्पीय पठार, किनारपट्टी व बेटे — नकाशासह',
      'प्रकरण ९: भारतातील प्रमुख नद्या — गंगा, सिंधू, ब्रह्मपुत्रा व द्वीपकल्पीय नद्या, हवामान/मान्सून, मृदा आणि वने — नकाशासह',
      'प्रकरण १०: भारतातील खनिज संपत्ती, कृषी व क्रांत्या, वाहतूक आणि भारताची जनगणना २०११ — नकाशा व आलेखासह',
    ]);
    final economicsChapters = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_starter_economy')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(economicsChapters.map((chapter) => chapter.title), [
      'प्रकरण १: अर्थव्यवस्थेचे प्रकार, राष्ट्रीय उत्पन्न संकल्पना — GDP, GNP, NNP, PCI, पंचवार्षिक योजना व नीती आयोग — आलेखासह',
      'प्रकरण २: रिझर्व्ह बँक ऑफ इंडिया — RBI, चलनविषयक धोरण, बँकिंग व्यवस्था, महागाई व वित्तीय धोरण — आलेखासह',
      'प्रकरण ३: दारिद्र्य व बेरोजगारी, १९९१ चे नवीन आर्थिक धोरण — LPG, परकीय व्यापार — BoP आणि आंतरराष्ट्रीय आर्थिक संस्था — आलेखासह',
      'प्रकरण ४: कृषी अर्थव्यवस्था, उद्योग व पायाभूत सुविधा, महाराष्ट्राची अर्थव्यवस्था आणि प्रमुख शासकीय विकास योजना — आलेखासह',
      'प्रकरण ५: शाश्वत विकास उद्दिष्टे — SDGs, मानवी विकास निर्देशांक — HDI, GII, PQLI, लोकसंख्याशास्त्रीय लाभांश आणि भारतातील व महाराष्ट्रातील सहकारी चळवळ — आलेखासह',
      'प्रकरण ६: भारतीय वित्तीय बाजार — नाणेबाजार, भांडवल बाजार, SEBI, विमा क्षेत्र — LIC/IRDAI आणि पेन्शन निधी — PFRDA/NPS — आलेखासह',
      'प्रकरण ७: लोकसंख्याशास्त्र, मानवी संसाधन व सामाजिक पायाभूत सुविधा — लोकसंख्या संक्रमण सिद्धांत, राष्ट्रीय लोकसंख्या धोरण २०००, आरोग्य, शिक्षण NEP 2020 व कौशल्य विकास — आलेखासह',
      'प्रकरण ८: सार्वजनिक वित्त, तुटीचा अर्थभरणा, सार्वजनिक कर्ज, १४ वा–१५ वा–१६ वा वित्त आयोग आणि GST चे बारकावे — आलेखासह',
      'प्रकरण ९: परकीय व्यापार, SEZ, प्रादेशिक आर्थिक गट आणि डिजिटल अर्थव्यवस्था — आलेखासह',
      'प्रकरण १०: महाराष्ट्राची अर्थव्यवस्था — विशेष सखोल: आर्थिक पाहणी कल, राज्य अर्थसंकल्प व महसूल स्रोत, सिंचन, ऊर्जा, उद्योग व महाराष्ट्र शासनाच्या प्रमुख कल्याणकारी योजना — आलेखासह',
    ]);
    expect(economicsChapters[1].id, 'group_c_starter_economy_banking');
    final scienceChapters = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_starter_science')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(scienceChapters.map((chapter) => chapter.title), [
      'प्रकरण १: भौतिकशास्त्र १: मोजमाप व SI एकके, गतीचे नियम, बल, कार्य-ऊर्जा-शक्ती, गुरुत्वाकर्षण आणि प्रवाही यांत्रिकी — आलेखासह',
      'प्रकरण २: भौतिकशास्त्र २: प्रकाश, मानवी डोळा व ध्वनी — आलेखासह',
      'प्रकरण ३: भौतिकशास्त्र ३: उष्णता व ऊष्मागतिकी, विद्युतधारा, चुंबकत्व, अणुऊर्जा आणि अवकाश तंत्रज्ञान — ISRO — आलेखासह',
      'प्रकरण ४: रसायनशास्त्र १: द्रव्य व त्याच्या अवस्था, अणू संरचना, रासायनिक बंध आणि आधुनिक आवर्तसारणी — आलेखासह',
      'प्रकरण ५: रसायनशास्त्र २: आम्ल, आम्लारी व क्षार, pH मापनश्रेणी, धातू-अधातू, धातुशास्त्र व प्रमुख संमिश्रे — आलेखासह',
      'प्रकरण ६: रसायनशास्त्र ३: कार्बन संयुगे, बहुवारिके आणि दैनंदिन जीवनातील रसायनशास्त्र',
      'प्रकरण ७: जीवशास्त्र १: सजीवांचे वर्गीकरण — ५ सृष्टी पद्धत, पेशीशास्त्र, पेशीविभाजन, ऊती आणि आनुवंशिकता — आलेखासह',
      'प्रकरण ८: जीवशास्त्र २: वनस्पती सृष्टीचे वर्गीकरण आणि वनस्पती कार्यशास्त्र — आलेखासह',
      'प्रकरण ९: जीवशास्त्र ३: प्राणी सृष्टीचे वर्गीकरण — असमपृष्ठरज्जू व समपृष्ठरज्जू — आलेखासह',
      'प्रकरण १०: जीवशास्त्र ४: मानवी शरीरशास्त्र १ — पचनसंस्था, श्वसनसंस्था, रक्ताभिसरण संस्था व उत्सर्जन संस्था — आलेखासह',
      'प्रकरण ११: जीवशास्त्र ५: मानवी शरीरशास्त्र २ — चेतासंस्था व मेंदू, अंतःस्रावी ग्रंथी व संप्रेरके, अस्थिसंस्था-स्नायू आणि मानवी प्रजनन संस्था — आलेखासह',
      'प्रकरण १२: जीवशास्त्र ६: मानवी पोषण, मानवी रोग, लसीकरण आणि जैवतंत्रज्ञान — आलेखासह',
    ]);
    expect(scienceChapters[7].id, 'group_c_starter_science_biology');
    final currentAffairs = chapters.docs
        .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
        .where((chapter) => chapter.subjectId == 'group_c_prelims_chalu_ghadamodi')
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(currentAffairs.map((chapter) => chapter.title), [
      'मॉड्युल १: महाराष्ट्र विशेष (Maharashtra Special)',
      'मॉड्युल २: राष्ट्रीय व राजकीय घडामोडी (National & Political Current Affairs)',
      'मॉड्युल ३: आंतरराष्ट्रीय घडामोडी व परिषदा (International Affairs & Summits)',
      'मॉड्युल ४: भारतीय अर्थव्यवस्था, केंद्रीय अर्थसंकल्प, RBI आणि जागतिक निर्देशांक',
      'मॉड्युल ५: पुरस्कार व सन्मान (Awards & Honours)',
      'मॉड्युल ६: क्रीडा घडामोडी (Sports Affairs)',
      'मॉड्युल ७: विज्ञान, संरक्षण व पर्यावरण (Science & Tech, Defence & Environment)',
      'मॉड्युल ८: चर्चित व्यक्ती व प्रमुख नियुक्त्या, प्रसिद्ध पुस्तके व लेखक, महत्त्वाचे दिनविशेष आणि निधनवार्ता',
    ]);
    final currentAffairsSubject = mpscGroupCPrelimsSubjects.firstWhere(
      (subject) => subject.subjectKey == 'chalu_ghadamodi',
    );
    expect(
      currentAffairs[3].id,
      groupCPrelimsChapterId(
        subject: currentAffairsSubject,
        topicTitle: 'भारत',
        order: 0,
      ),
    );
    final mathsReasoning = <ChapterItem>[];
    for (final subjectId in [
      'group_c_prelims_ankganit',
      'group_c_prelims_buddhibatta',
    ]) {
      final subjectChapters = chapters.docs
          .map((doc) => ChapterItem.fromMap(doc.data(), doc.id))
          .where((chapter) => chapter.subjectId == subjectId)
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order));
      mathsReasoning.addAll(subjectChapters);
    }
    expect(mathsReasoning.map((chapter) => chapter.title), [
      'मॉड्युल १: संख्याज्ञान व मूलभूत क्रिया — लसावि-मसावि (LCM-HCF), अपूर्णांक, घातांक व करणी, BODMAS नियम आणि विभाज्यतेच्या कसोट्या',
      'मॉड्युल २: टक्केवारी, नफा-तोटा व व्याज — शेकडेवारी, नफा-तोटा व सूट (Discount), सरळव्याज (SI) व चक्रवाढ व्याज (CI) यांच्या शॉर्टकट ट्रिक्स',
      'मॉड्युल ३: गुणोत्तर, सरासरी व भागीदारी — गुणोत्तर व प्रमाण, वयवारी (Ages), सरासरी (Average), मिश्रण (Alligation) आणि भागीदारी',
      'मॉड्युल ४: काळ-काम-वेग व नळ-टाकी — काळ व काम (Time & Work), नळ व टाकी, वेग-अंतर-वेळ, रेल्वे आणि बोट-प्रवाह',
      'मॉड्युल ५: क्षेत्रफळ, घनफळ व संभाव्यता — भूमितीची सूत्रे (त्रिकोण, चौकोन, वर्तुळ, घन, इष्टिकाचिती, दंडगोल), क्रमचय-संयोजन व संभाव्यता (Probability)',
      'मॉड्युल ६: मालिका व सांकेतिक भाषा — संख्यामालिका (Number Series), अक्षरमालिका, सांकेतिक भाषा (Coding-Decoding) व विसंगत घटक',
      'मॉड्युल ७: नातेसंबंध, दिशा व बैठक व्यवस्था — नातेसंबंध (Blood Relations), दिशाज्ञान, रांगेतील स्थान, तुलना आणि बैठक व्यवस्था (Seating Arrangement)',
      'मॉड्युल ८: तर्क व अनुमान, घड्याळ व दिनदर्शिका — वेन आकृत्या (Venn Diagrams), विधाने व निष्कर्ष (Syllogism), घड्याळ, दिनदर्शिका (Calendar), ठोकळा (Dice) व डेटा इंटरप्रिटेशन (DI)',
    ]);
    for (final (index, subjectKey, oldTitle) in [
      (1, 'ankganit', 'टक्केवारी'),
      (5, 'buddhibatta', 'मालिका'),
      (6, 'buddhibatta', 'क्रमवारी'),
    ]) {
      final subject = mpscGroupCPrelimsSubjects.firstWhere(
        (subject) => subject.subjectKey == subjectKey,
      );
      expect(mathsReasoning[index].id, groupCPrelimsChapterId(
        subject: subject,
        topicTitle: oldTitle,
        order: 0,
      ));
    }
    expect(questions.docs, hasLength(16));
    final subjectIds = subjects.docs.map((d) => d.id).toSet();
    expect(subjectIds.length, mpscGroupCPrelimsSubjects.length);
    expect(
      subjects.docs
          .map((doc) => SubjectItem.fromMap(doc.data(), doc.id))
          .every(
            (subject) =>
                subject.examId == kGroupCPrelimsExamId &&
                subject.stageId == kExamStagePrelims &&
                subject.paperId == kGroupCPrelimsPaper,
          ),
      isTrue,
    );
    final chapterMap = {for (final doc in chapters.docs) doc.id: doc.data()};
    for (final doc in chapters.docs) {
      final chapter = ChapterItem.fromMap(doc.data(), doc.id);
      expect(subjectIds, contains(chapter.subjectId));
      expect(chapter.isStudentLeaf, isTrue);
      expect(chapter.examId, kGroupCPrelimsExamId);
    }
    for (final doc in questions.docs) {
      final question = McqItem.fromMap(doc.data(), doc.id);
      expect(question.isStudentVisible, isTrue);
      expect(question.targetGroup, 'groupC');
      expect(question.examId, kGroupCPrelimsExamId);
      expect(question.options, hasLength(4));
      expect(question.correctIndex, inInclusiveRange(0, 3));
      expect(question.explanation, isNotEmpty);
      expect(subjectIds, contains(question.subjectId));
      expect(chapterMap[question.chapterId]?['subjectId'], question.subjectId);
      expect(question.topicId, question.chapterId);
    }
  });

  test('imports chapter bundles once with stable links and IDs', () async {
    final firestore = FakeFirebaseFirestore();
    final bundle = _testChapterBundle();

    final first = await seedGroupCChapterBundles(
      firestore: firestore,
      bundles: [bundle],
    );
    expect(first.notesCreated, 1);
    expect(first.pyqsCreated, 1);
    expect(first.mcqsCreated, 1);
    expect(first.notesExisting, 0);

    final chapterId = 'group_c_starter_history_modern_india';
    final noteId = 'group_c_bundle_${chapterId}_notes';
    final note = await firestore.collection('notes').doc(noteId).get();
    expect(note.data()?['examId'], kGroupCPrelimsExamId);
    expect(note.data()?['subjectId'], 'group_c_starter_history');
    expect(note.data()?['chapterId'], chapterId);
    expect(note.data()?['topicId'], chapterId);
    expect(note.data()?['contentMarkdown'], '# History note');

    final pyqs = await firestore.collection('pyqs').get();
    expect(pyqs.docs, hasLength(1));
    expect(pyqs.docs.single.id, startsWith('group_c_bundle_${chapterId}_pyq_'));
    expect(pyqs.docs.single.data()['year'], 2022);
    expect(pyqs.docs.single.data()['explanation'], 'Historical explanation');
    expect(pyqs.docs.single.data()['chapterId'], chapterId);
    expect(pyqs.docs.single.data()['examId'], kGroupCPrelimsExamId);
    expect(pyqs.docs.single.data()['targetGroup'], 'groupC');

    final mcqs = await firestore.collection('mcqs').get();
    expect(mcqs.docs, hasLength(1));
    expect(mcqs.docs.single.id, startsWith('group_c_bundle_${chapterId}_mcq_'));
    expect(mcqs.docs.single.data()['chapterId'], chapterId);
    expect(mcqs.docs.single.data()['examId'], kGroupCPrelimsExamId);
    expect(mcqs.docs.single.data()['targetGroup'], 'groupC');

    await note.reference.update({'title': 'Admin note edit'});
    await pyqs.docs.single.reference.update({'explanation': 'Admin PYQ edit'});
    await mcqs.docs.single.reference.update({'question': 'Admin MCQ edit'});

    final second = await seedGroupCChapterBundles(
      firestore: firestore,
      bundles: [bundle],
    );
    expect(second.notesCreated, 0);
    expect(second.pyqsCreated, 0);
    expect(second.mcqsCreated, 0);
    expect(second.notesExisting, 1);
    expect(second.pyqsExisting, 1);
    expect(second.mcqsExisting, 1);
    expect((await note.reference.get()).data()?['title'], 'Admin note edit');
    expect(
      (await pyqs.docs.single.reference.get()).data()?['explanation'],
      'Admin PYQ edit',
    );
    expect(
      (await mcqs.docs.single.reference.get()).data()?['question'],
      'Admin MCQ edit',
    );
  });

  test(
    'does not duplicate equivalent chapter content already in Firestore',
    () async {
      final firestore = FakeFirebaseFirestore();
      const chapterId = 'group_c_starter_history_modern_india';
      await firestore.collection('notes').doc('existing-note').set({
        'chapterId': chapterId,
        'topicId': chapterId,
        'contentMarkdown': 'Existing notes',
      });
      await firestore.collection('pyqs').doc('existing-pyq').set({
        'chapterId': chapterId,
        'year': 2022,
        'examName': 'MPSC Group C',
        'question': 'Who led this movement?',
      });
      await firestore.collection('mcqs').doc('existing-mcq').set({
        'chapterId': chapterId,
        'question': 'Select the correct historical fact.',
        'options': ['Fact A', 'Fact B', 'Fact C', 'Fact D'],
      });

      final result = await seedGroupCChapterBundles(
        firestore: firestore,
        bundles: [_testChapterBundle()],
      );

      expect(result.notesCreated, 0);
      expect(result.pyqsCreated, 0);
      expect(result.mcqsCreated, 0);
      expect((await firestore.collection('notes').get()).docs, hasLength(1));
      expect((await firestore.collection('pyqs').get()).docs, hasLength(1));
      expect((await firestore.collection('mcqs').get()).docs, hasLength(1));
    },
  );

  test(
    'rejects unknown chapter bundles before writing curriculum data',
    () async {
      final firestore = FakeFirebaseFirestore();
      final bundle = GroupCChapterBundle(
        subjectKey: 'itihas',
        chapterTitle: 'Unknown chapter',
        note: _testChapterBundle().note,
      );

      await expectLater(
        seedGroupCChapterBundles(firestore: firestore, bundles: [bundle]),
        throwsArgumentError,
      );
      expect((await firestore.collection('subjects').get()).docs, isEmpty);
    },
  );

  test('reruns preserve edits and restore only missing documents', () async {
    final firestore = FakeFirebaseFirestore();
    await seedGroupCStarterContent(firestore: firestore);
    final subject = firestore
        .collection('subjects')
        .doc('group_c_starter_history');
    final question = firestore
        .collection('mcqs')
        .doc('group_c_starter_history_modern_india_mcq_1');
    await subject.update({'subtitle': 'Admin edit'});
    await question.delete();

    final result = await seedGroupCStarterContent(firestore: firestore);
    expect(result.created, 1);
    expect(result.existing, 94);
    expect((await subject.get()).data()?['subtitle'], 'Admin edit');
    expect((await question.get()).exists, isTrue);
    final again = await seedGroupCStarterContent(firestore: firestore);
    expect(again.created, 0);
    expect(again.existing, 95);
  });

  test(
    'reuses and migrates legacy starter IDs without overwriting edits',
    () async {
      final firestore = FakeFirebaseFirestore();
      await firestore
          .collection('subjects')
          .doc('group_c_starter_history')
          .set({
            'title': 'Admin history edit',
            'subtitle': 'Admin subtitle',
            'slug': 'group_c_starter_history',
            'examId': kDefaultExamId,
          });
      await firestore
          .collection('chapters')
          .doc('group_c_starter_history_modern_india')
          .set({
            'subjectId': 'group_c_starter_history',
            'title': 'Admin chapter edit',
            'examId': kDefaultExamId,
          });
      await firestore
          .collection('mcqs')
          .doc('group_c_starter_history_modern_india_mcq_1')
          .set({'question': 'Admin question edit', 'examId': kDefaultExamId});

      await seedGroupCStarterContent(firestore: firestore);

      final subject = await firestore
          .collection('subjects')
          .doc('group_c_starter_history')
          .get();
      final chapter = await firestore
          .collection('chapters')
          .doc('group_c_starter_history_modern_india')
          .get();
      final question = await firestore
          .collection('mcqs')
          .doc('group_c_starter_history_modern_india_mcq_1')
          .get();
      expect(subject.data()?['title'], 'Admin history edit');
      expect(subject.data()?['subtitle'], 'Admin subtitle');
      expect(subject.data()?['examId'], kGroupCPrelimsExamId);
      expect(chapter.data()?['title'], 'Admin chapter edit');
      expect(chapter.data()?['examId'], kGroupCPrelimsExamId);
      expect(question.data()?['question'], 'Admin question edit');
      expect(question.data()?['examId'], kGroupCPrelimsExamId);
      expect((await firestore.collection('subjects').get()).docs, hasLength(8));
    },
  );

  test('rejects a nonpositive timeout before writing', () async {
    final firestore = FakeFirebaseFirestore();
    await expectLater(
      seedGroupCStarterContent(firestore: firestore, timeout: Duration.zero),
      throwsArgumentError,
    );
    expect((await firestore.collection('subjects').get()).docs, isEmpty);
  });

  test('propagates denied reads instead of reporting success', () async {
    final firestore = FakeFirebaseFirestore(
      securityRules: '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /{collection}/{document} {
      allow write: if true;
      allow read: if false;
    }
  }
}''',
    );
    await expectLater(
      seedGroupCStarterContent(firestore: firestore),
      throwsException,
    );
  });
}

GroupCChapterBundle _testChapterBundle() {
  return GroupCChapterBundle(
    subjectKey: 'itihas',
    chapterTitle: 'प्रकरण १: ब्रिटिश सत्तेचा विस्तार, गव्हर्नर जनरल, जमीन महसूल पद्धती आणि १८५७ चा उठाव',
    note: const NoteItem(
      id: 'prepared-note',
      subjectId: '',
      chapterId: '',
      title: 'Prepared History Notes',
      importantPoints: ['A key point'],
      revisionSummary: [],
      contentMarkdown: '# History note',
    ),
    pyqs: const [
      PyqItem(
        id: 'prepared-pyq',
        title: '2022 PYQ',
        subtitle: '',
        fileUrl: '',
        order: 0,
        year: 2022,
        examName: 'MPSC Group C',
        question: 'Who led this movement?',
        answer: 'A historical leader',
        explanation: 'Historical explanation',
      ),
    ],
    mcqs: const [
      McqItem(
        id: 'prepared-mcq',
        setTitle: 'Prepared set',
        subject: 'History',
        difficulty: 'Medium',
        question: 'Select the correct historical fact.',
        options: ['Fact A', 'Fact B', 'Fact C', 'Fact D'],
        correctIndex: 0,
        explanation: 'Historical MCQ explanation',
        order: 0,
      ),
    ],
  );
}
