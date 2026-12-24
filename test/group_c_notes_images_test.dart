import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/mcq_option_shuffle.dart';

Future<FakeFirebaseFirestore> _openNote(
  WidgetTester tester,
  String url, {
  String? markdown,
  List<TestQuestion> practiceQuestions = const [],
  Size size = const Size(1000, 1000),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final firestore = FakeFirebaseFirestore();
  final repository = CrashCourseRepository(firestore: firestore);
  await repository.saveNote(
    subjectId: 'polity',
    subjectTitle: 'Polity',
    subjectOrder: 0,
    title: kGroupCPolityChapters.first,
    markdown: markdown ?? 'नकाशा\n\n![चित्र]($url)',
    pdfUrl: '',
    pdfFileName: '',
    isFreePreview: true,
    practiceQuestions: practiceQuestions,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: GroupCCrashCourseScreen(
        repository: repository,
        uid: 'student',
        canAccessPaidContent: (_) async => false,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Polity'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Revision Notes'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(kGroupCPolityChapters.first));
  await tester.pumpAndSettle();
  return firestore;
}

void main() {
  testWidgets('wide GFM tables scroll and display table-cell images', (
    tester,
  ) async {
    await _openNote(
      tester,
      'https://example.test/missing.png',
      size: const Size(360, 800),
      markdown:
          '''
| मोठे शीर्षक ${'अभ्यासक्रम' * 8} | नकाशा |
| --- | --- |
| पहिला घटक | ![चित्र](https://example.test/missing.png) |
''',
    );
    final table = tester.widget<Table>(find.byType(Table));
    expect(table.defaultColumnWidth, isA<IntrinsicColumnWidth>());
    expect(table.border, isNotNull);
    final horizontal = find.ancestor(
      of: find.byType(Table),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
    );
    expect(horizontal, findsOneWidget);
    final scrollable = find.descendant(
      of: horizontal,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            widget.axisDirection == AxisDirection.right,
      ),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('चित्र लोड करता आले नाही.'), findsOneWidget);
    await tester.tap(
      find
          .ancestor(
            of: find.text('चित्र लोड करता आले नाही.'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chapter practice scores the shuffled correct option', (
    tester,
  ) async {
    const options = ['योग्य उत्तर', 'पर्याय दोन', 'पर्याय तीन', 'पर्याय चार'];
    final question = List.generate(100, (i) => 'सराव प्रश्न $i').firstWhere(
      (text) =>
          shuffledMcqOptionIndices(
            options,
            seed: 'student-view-v1:$text',
          ).indexOf(0) >
          0,
    );
    final firestore = await _openNote(
      tester,
      '',
      markdown: 'अभ्यास',
      practiceQuestions: [
        TestQuestion(
          question: question,
          options: options,
          correctIndex: 0,
          explanation: 'स्पष्टीकरण',
        ),
      ],
    );
    final radios = tester
        .widgetList<RadioListTile<int>>(find.byType(RadioListTile<int>))
        .toList();
    expect(radios.first.value, isNot(0));
    final correctTile = find.ancestor(
      of: find.text('योग्य उत्तर'),
      matching: find.byType(RadioListTile<int>),
    );
    await tester.tapAt(
      tester.getTopLeft(correctTile) +
          Offset(20, tester.getSize(correctTile).height / 2),
    );
    await tester.pump();
    await tester.tap(find.text('Submit & show answers'));
    await tester.pumpAndSettle();
    expect(find.text('Score: 1 / 1'), findsOneWidget);
    final attempts = await firestore
        .collection('students')
        .doc('student')
        .collection('testAttempts')
        .get();
    expect(attempts.docs, hasLength(1));
    expect(attempts.docs.single.data()['correct'], 1);
    expect(attempts.docs.single.data()['chapterId'], isNotEmpty);
  });

  testWidgets('note images show an error fallback and open a zoom dialog', (
    tester,
  ) async {
    await _openNote(tester, 'https://example.test/missing.png');
    expect(find.text('चित्र लोड करता आले नाही.'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(image.fit, BoxFit.contain);
    expect(
      (image.image as NetworkImage).webHtmlElementStrategy,
      WebHtmlElementStrategy.fallback,
    );
    await tester.tap(
      find
          .ancestor(
            of: find.text('चित्र लोड करता आले नाही.'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('बंद करा'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('a loaded image is rendered inline and can be zoomed', (
    tester,
  ) async {
    const url = 'https://example.test/loaded.png';
    final image = await tester.runAsync(() async {
      final data = await rootBundle.load(
        'assets/branding/mpsc_ai_sathi_logo.png',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    });
    final provider = NetworkImage(
      url,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
    );
    PaintingBinding.instance.imageCache.putIfAbsent(
      provider,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image!)),
      ),
    );
    addTearDown(() => PaintingBinding.instance.imageCache.evict(provider));
    await _openNote(
      tester,
      url,
      markdown:
          'नकाशा\n\n![चित्र]($url)\n\n'
          '| तक्ता | नकाशा |\n| --- | --- |\n| भाग | ![चित्र]($url) |',
    );
    expect(find.text('चित्र लोड करता आले नाही.'), findsNothing);
    expect(find.byType(Image), findsNWidgets(2));
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      expect(image.fit, BoxFit.contain);
    }
    await tester.tap(
      find
          .ancestor(
            of: find.descendant(
              of: find.byType(Table),
              matching: find.byType(Image),
            ),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('चित्र लोड करता आले नाही.'), findsNothing);
  });
}
