import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/group_c_content_upload_tab.dart';
import 'package:mpsc_combine_ai/admin/group_c_course_upload_screen.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_word_importer.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_prelims.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';

void main() {
  testWidgets('year PYQ preview requires a subject and reimports overrides', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      '1. कोणता पर्याय योग्य आहे?',
      'Which option is correct?',
      '(A) पहिला / First',
      '(B) दुसरा / Second',
      '(C) तिसरा / Third',
      '(D) चौथा / Fourth',
      'Answer: B',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'paper.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: GroupCContentUploadTab(
        repository: repository,
        importer: GroupCWordImporter(firestore: firestore, repo: repository),
        initialType: GroupCUploadType.yearPyq,
      )),
    ));
    await tester.tap(find.text('Choose one year-wise .docx file'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Confirm & Import');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(find.textContaining('Which option is correct?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('year-pyq-subject-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('year-pyq-paper.docx')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    var docs = await firestore.collection('pyqs').get();
    expect(docs.docs, hasLength(1));
    expect(docs.docs.single.data()['subject'], 'History');

    await tester.ensureVisible(find.byKey(const ValueKey('year-pyq-subject-1')));
    await tester.tap(find.byKey(const ValueKey('year-pyq-subject-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geography').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    docs = await firestore.collection('pyqs').get();
    expect(docs.docs, hasLength(1));
    expect(docs.docs.single.data()['subject'], 'Geography');
    expect(docs.docs.single.data()['examYear'], 2024);
    expect(docs.docs.single.data()['isPyq'], isTrue);
  });

  testWidgets('Maths and Reasoning modules map and display in order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      for (var n = 8; n >= 1; n--)
        PlatformFile(name: 'M $n.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maths / Reasoning').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    for (final title in kGroupCMathsReasoningModules) {
      expect(find.text(title), findsWidgets);
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.ensureVisible(find.text('Upload to Firestore'));
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
      final notes = await repository.notes('aptitude').first;
      expect(notes.map((note) => note.title), kGroupCMathsReasoningModules);
      expect(notes.map((note) => note.order), [1, 2, 3, 4, 5, 6, 7, 8]);
    }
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
    await tester.tap(find.text('Maths / Reasoning'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    for (var i = 0; i < kGroupCMathsReasoningModules.length; i++) {
      expect(find.text(kGroupCMathsReasoningModules[i]), findsOneWidget);
      if (i > 0) {
        expect(
          tester.getTopLeft(find.text(kGroupCMathsReasoningModules[i])).dy,
          greaterThan(
            tester
                .getTopLeft(find.text(kGroupCMathsReasoningModules[i - 1]))
                .dy,
          ),
        );
      }
    }
  });

  testWidgets('Maths and Reasoning bank aliases update the same set', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'MM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maths / Reasoning').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('MRM5'), findsOneWidget);
    await tester.ensureVisible(find.text('Upload to Firestore'));
    await tester.tap(find.text('Upload to Firestore'));
    await tester.pumpAndSettle();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'MRM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.ensureVisible(find.textContaining('files selected'));
    await tester.tap(find.textContaining('files selected'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Upload to Firestore'));
    await tester.tap(find.text('Upload to Firestore'));
    await tester.pumpAndSettle();
    final tests = await repository.watchMcqTests('aptitude').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('MRM5'));
  });

  testWidgets('out-of-range Maths and Reasoning note requires a module', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'M 9.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maths / Reasoning').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Module number not detected from the file name.'),
      findsOneWidget,
    );
    final upload = find.widgetWithText(FilledButton, 'Upload to Firestore');
    expect(tester.widget<FilledButton>(upload).onPressed, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupCMathsReasoningModules.first).last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(upload).onPressed, isNotNull);
  });

  testWidgets('Current Affairs bulk notes and student modules are ordered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'CA 8.docx', size: bytes.length, bytes: bytes),
      PlatformFile(name: 'Module 1.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current Affairs').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text(kGroupCCurrentAffairsModules.first), findsWidgets);
    expect(find.text(kGroupCCurrentAffairsModules.last), findsWidgets);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
      final notes = await repository.notes('current_affairs').first;
      expect(notes.map((note) => note.title), [
        kGroupCCurrentAffairsModules.first,
        kGroupCCurrentAffairsModules.last,
      ]);
      expect(notes.map((note) => note.order), [1, 8]);
    }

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
    await tester.tap(find.text('Current Affairs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    for (var i = 0; i < kGroupCCurrentAffairsModules.length; i++) {
      expect(find.text(kGroupCCurrentAffairsModules[i]), findsOneWidget);
      if (i > 0) {
        expect(
          tester.getTopLeft(find.text(kGroupCCurrentAffairsModules[i])).dy,
          greaterThan(
            tester
                .getTopLeft(find.text(kGroupCCurrentAffairsModules[i - 1]))
                .dy,
          ),
        );
      }
    }
  });

  testWidgets('Current Affairs MCQ aliases re-upload the same set', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'CM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current Affairs').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('CAM5'), findsOneWidget);
    await tester.ensureVisible(find.text('Upload to Firestore'));
    await tester.tap(find.text('Upload to Firestore'));
    await tester.pumpAndSettle();

    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'CAM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.ensureVisible(find.textContaining('files selected'));
    await tester.tap(find.textContaining('files selected'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Upload to Firestore'));
    await tester.tap(find.text('Upload to Firestore'));
    await tester.pumpAndSettle();
    final tests = await repository.watchMcqTests('current_affairs').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('CAM5'));
  });

  testWidgets('out-of-range Current Affairs note requires a module', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'CA 9.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current Affairs').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Module number not detected from the file name.'),
      findsOneWidget,
    );
    final upload = find.widgetWithText(FilledButton, 'Upload to Firestore');
    expect(tester.widget<FilledButton>(upload).onPressed, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupCCurrentAffairsModules.first).last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(upload).onPressed, isNotNull);
  });

  testWidgets('Science bulk notes and student syllabus are ordered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'S 12.docx', size: bytes.length, bytes: bytes),
      PlatformFile(name: 'Science 1.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text(kGroupCScienceChapters.first), findsWidgets);
    expect(find.text(kGroupCScienceChapters.last), findsWidgets);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
      final notes = await repository.notes('science').first;
      expect(notes.map((note) => note.title), [
        kGroupCScienceChapters.first,
        kGroupCScienceChapters.last,
      ]);
      expect(notes.map((note) => note.order), [1, 12]);
    }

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
    await tester.tap(find.text('Science'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    for (var i = 0; i < kGroupCScienceChapters.length; i++) {
      expect(find.text(kGroupCScienceChapters[i]), findsOneWidget);
      if (i > 0) {
        expect(
          tester.getTopLeft(find.text(kGroupCScienceChapters[i])).dy,
          greaterThan(
            tester.getTopLeft(find.text(kGroupCScienceChapters[i - 1])).dy,
          ),
        );
      }
    }
  });

  testWidgets('Science MCQ bank uses its numbered set identity', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'SM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('SM5'), findsOneWidget);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.ensureVisible(find.text('Upload to Firestore'));
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
    }
    final tests = await repository.watchMcqTests('science').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('SM5'));
  });

  testWidgets('out-of-range Science note requires a chapter selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'S 13.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Chapter number not detected from the file name.'),
      findsOneWidget,
    );
    final upload = find.widgetWithText(FilledButton, 'Upload to Firestore');
    expect(tester.widget<FilledButton>(upload).onPressed, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupCScienceChapters.first).last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(upload).onPressed, isNotNull);
  });

  testWidgets('Economics bulk notes and student syllabus are ordered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'E 10.docx', size: bytes.length, bytes: bytes),
      PlatformFile(name: 'Economics 1.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Economy').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text(kGroupCEconomicsChapters.first), findsWidgets);
    expect(find.text(kGroupCEconomicsChapters.last), findsWidgets);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
      final notes = await repository.notes('economy').first;
      expect(notes.map((note) => note.title), [
        kGroupCEconomicsChapters.first,
        kGroupCEconomicsChapters.last,
      ]);
      expect(notes.map((note) => note.order), [1, 10]);
    }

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
    await tester.tap(find.text('Economy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    for (var i = 0; i < kGroupCEconomicsChapters.length; i++) {
      expect(find.text(kGroupCEconomicsChapters[i]), findsOneWidget);
      if (i > 0) {
        expect(
          tester.getTopLeft(find.text(kGroupCEconomicsChapters[i])).dy,
          greaterThan(
            tester.getTopLeft(find.text(kGroupCEconomicsChapters[i - 1])).dy,
          ),
        );
      }
    }
  });

  testWidgets('Economics MCQ bank uses its numbered set identity', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'EM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Economy').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('EM5'), findsOneWidget);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.ensureVisible(find.text('Upload to Firestore'));
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
    }
    final tests = await repository.watchMcqTests('economy').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('EM5'));
  });

  testWidgets('out-of-range Economics note requires a chapter selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'E 11.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Economy').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Chapter number not detected from the file name.'),
      findsOneWidget,
    );
    final upload = find.widgetWithText(FilledButton, 'Upload to Firestore');
    expect(tester.widget<FilledButton>(upload).onPressed, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupCEconomicsChapters.first).last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(upload).onPressed, isNotNull);
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(
      (await repository.notes('economy').first).single.title,
      kGroupCEconomicsChapters.first,
    );
  });

  testWidgets('Geography bulk notes and student syllabus are ordered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _notesDocx();
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'G 10.docx', size: bytes.length, bytes: bytes),
      PlatformFile(name: 'Geo 1.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geography').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text(kGroupCGeographyChapters.first), findsWidgets);
    expect(find.text(kGroupCGeographyChapters.last), findsWidgets);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
      final notes = await repository.notes('geography').first;
      expect(notes.map((note) => note.title), [
        kGroupCGeographyChapters.first,
        kGroupCGeographyChapters.last,
      ]);
      expect(notes.map((note) => note.order), [1, 10]);
    }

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
    await tester.tap(find.text('Geography'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    for (var i = 0; i < kGroupCGeographyChapters.length; i++) {
      expect(find.text(kGroupCGeographyChapters[i]), findsOneWidget);
      if (i > 0) {
        expect(
          tester.getTopLeft(find.text(kGroupCGeographyChapters[i])).dy,
          greaterThan(
            tester.getTopLeft(find.text(kGroupCGeographyChapters[i - 1])).dy,
          ),
        );
      }
    }
  });

  testWidgets('Geography MCQ bank uses its numbered set identity', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'GM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geography').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('GM5'), findsOneWidget);
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.ensureVisible(find.text('Upload to Firestore'));
      await tester.tap(find.text('Upload to Firestore'));
      await tester.pumpAndSettle();
    }
    final tests = await repository.watchMcqTests('geography').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('GM5'));
  });

  testWidgets(
    'bulk Polity notes map to ordered chapters and re-upload safely',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final firestore = FakeFirebaseFirestore();
      final repository = CrashCourseRepository(firestore: firestore);
      final bytes = _notesDocx();
      FilePicker.platform = _TestPicker([
        PlatformFile(name: 'P 10.docx', size: bytes.length, bytes: bytes),
        PlatformFile(name: 'Polity 1.docx', size: bytes.length, bytes: bytes),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GroupCContentUploadTab(
              repository: repository,
              importer: GroupCWordImporter(
                firestore: firestore,
                repo: repository,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose .docx files (multiple allowed)'));
      await tester.pumpAndSettle();
      expect(find.text(kGroupCPolityChapters.first), findsWidgets);
      expect(find.text(kGroupCPolityChapters.last), findsWidgets);

      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.tap(find.text('Upload to Firestore'));
        await tester.pumpAndSettle();
        final notes = await repository.notes('polity').first;
        expect(notes.map((note) => note.title), [
          kGroupCPolityChapters.first,
          kGroupCPolityChapters.last,
        ]);
        expect(notes.map((note) => note.order), [1, 10]);
      }
    },
  );

  testWidgets('student Polity tabs list the ordered syllabus', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    await repository.ensureSubject(
      subjectId: 'polity',
      title: 'Polity',
      order: 0,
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
    for (final title in kGroupCPolityChapters) {
      expect(find.text(title), findsOneWidget);
    }
    for (var i = 1; i < kGroupCPolityChapters.length; i++) {
      expect(
        tester.getTopLeft(find.text(kGroupCPolityChapters[i])).dy,
        greaterThan(
          tester.getTopLeft(find.text(kGroupCPolityChapters[i - 1])).dy,
        ),
      );
    }
  });

  testWidgets('bulk Polity MCQ filename selects a stable numbered set', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final bytes = _docx([
      'प्र. 1. प्रश्न?',
      '(1) योग्य',
      '(2) ब',
      '(3) क',
      '(4) ड',
      'उत्तर: (1)',
      'स्पष्टीकरण: कारण',
    ]);
    FilePicker.platform = _TestPicker([
      PlatformFile(name: 'PM5.docx', size: bytes.length, bytes: bytes),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupCContentUploadTab(
            repository: repository,
            importer: GroupCWordImporter(
              firestore: firestore,
              repo: repository,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('hub-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCQ Bank .docx').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose .docx files (multiple allowed)'));
    await tester.pumpAndSettle();
    expect(find.text('PM5'), findsOneWidget);
    await tester.ensureVisible(find.text('Upload to Firestore'));
    await tester.tap(find.text('Upload to Firestore'));
    await tester.pumpAndSettle();
    final tests = await repository.watchMcqTests('polity').first;
    expect(tests, hasLength(1));
    expect(tests.single.test.order, 501);
    expect(tests.single.test.title, contains('PM5'));
  });

  test('extracts YouTube IDs from supported unlisted-video URLs', () {
    expect(
      extractYouTubeVideoId('https://youtu.be/dQw4w9WgXcQ?si=abc'),
      'dQw4w9WgXcQ',
    );
    expect(
      extractYouTubeVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
      'dQw4w9WgXcQ',
    );
    expect(
      extractYouTubeVideoId('https://youtube.com/shorts/dQw4w9WgXcQ'),
      'dQw4w9WgXcQ',
    );
    expect(extractYouTubeVideoId('https://example.com/dQw4w9WgXcQ'), isNull);
    expect(extractYouTubeVideoId('https://youtu.be/too-short'), isNull);
  });

  test(
    'Group C uploads are streamed from the student course repository',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repository = CrashCourseRepository(firestore: firestore);
      final videoId = await repository.saveVideo(
        subjectId: 'polity',
        subjectTitle: 'Polity',
        subjectOrder: 0,
        title: '2024 Polity PYQ Review',
        year: 2024,
        videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
        videoId: 'dQw4w9WgXcQ',
        summary: 'Constitution questions',
        isFreePreview: true,
      );
      final noteId = await repository.saveNote(
        subjectId: 'polity',
        subjectTitle: 'Polity',
        subjectOrder: 0,
        title: 'Fundamental Rights',
        markdown: '## Article 14',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: false,
      );

      expect((await repository.subjects().first).single.id, 'polity');
      final videos = await repository.videos('polity').first;
      expect(videos.single.id, videoId);
      expect(videos.single.videoId, 'dQw4w9WgXcQ');
      expect(videos.single.isFreePreview, isTrue);
      final notes = await repository.notes('polity').first;
      expect(notes.single.id, noteId);
      expect(notes.single.markdown, '## Article 14');

      await repository.setVideoFreePreview(
        subjectId: 'polity',
        id: videoId,
        value: false,
      );
      expect(
        (await repository.videos('polity').first).single.isFreePreview,
        isFalse,
      );
      await repository.deleteNote('polity', noteId);
      expect(await repository.notes('polity').first, isEmpty);
    },
  );

  testWidgets('admin Group C upload hub exposes its three content tabs', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final notes = NotesRepository(firestore: firestore);
    await notes.ensureMpscGroupCPrelimsStructure();
    await tester.pumpWidget(
      MaterialApp(
        home: AdminGroupCCourseUploadScreen(
          repository: CrashCourseRepository(firestore: firestore),
          pyqs: PyqRepository(firestore: firestore),
          contentIndexRepository: notes,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PYQ Videos'), findsOneWidget);
    expect(find.text('Revision Notes'), findsOneWidget);
    expect(find.text('PYQ Questions'), findsOneWidget);
    expect(find.text('YouTube Unlisted Video URL'), findsOneWidget);

    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Text / Markdown notes (optional)'), findsOneWidget);

    await tester.tap(find.text('PYQ Questions'));
    await tester.pumpAndSettle();
    expect(find.text('Add Group C PYQ'), findsOneWidget);
    await tester.tap(find.text('Add Group C PYQ'));
    await tester.pumpAndSettle();
    expect(find.text('MPSC Combine Group C Prelims'), findsOneWidget);
    expect(find.text('Free Preview / Demo'), findsOneWidget);
  });

  testWidgets('student course shows uploaded content and free-preview locks', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    final pyqs = PyqRepository(firestore: firestore);
    await repository.course.collection('subjects').doc('polity').set({
      'title': 'Polity',
      'order': 0,
    });
    await repository.saveVideo(
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      title: 'Free Polity Demo',
      year: 2024,
      videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
      videoId: 'dQw4w9WgXcQ',
      summary: 'Demo video',
      isFreePreview: true,
    );
    await repository.saveVideo(
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      title: 'Enrolled Polity Video',
      year: 2023,
      videoUrl: 'https://youtu.be/abcdefghijk',
      videoId: 'abcdefghijk',
      summary: '',
      isFreePreview: false,
    );
    await repository.saveNote(
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      title: 'Free Revision Note',
      markdown: 'Free note text',
      pdfUrl: '',
      pdfFileName: '',
      isFreePreview: true,
    );
    await repository.saveNote(
      subjectId: 'polity',
      subjectTitle: 'Polity',
      subjectOrder: 0,
      title: 'Enrolled Revision Note',
      markdown: 'Enrolled note text',
      pdfUrl: '',
      pdfFileName: '',
      isFreePreview: false,
    );
    await pyqs.add(
      PyqItem(
        id: '',
        title: 'Group C Polity Question',
        subtitle: '',
        fileUrl: '',
        order: 0,
        year: 2024,
        examName: 'MPSC Group C Prelims',
        question: 'Which article guarantees equality?',
        answer: 'A',
        explanation: 'Article 14 guarantees equality before law.',
        subjectId: 'group_c_starter_polity',
        chapterId: 'fundamental_rights',
        subject: 'Polity',
        published: true,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        options: const ['Article 14', 'Article 19', 'Article 21', 'Article 32'],
        isFreePreview: true,
      ),
    );
    await pyqs.add(
      PyqItem(
        id: '',
        title: 'Enrolled Group C Question',
        subtitle: '',
        fileUrl: '',
        order: 1,
        year: 2023,
        examName: 'MPSC Group C Prelims',
        question: 'Which article protects life?',
        answer: 'C',
        explanation: 'Article 21 protects life and personal liberty.',
        subjectId: 'group_c_starter_polity',
        chapterId: 'fundamental_rights',
        subject: 'Polity',
        published: true,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        options: const ['Article 14', 'Article 19', 'Article 21', 'Article 32'],
        isFreePreview: false,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GroupCCrashCourseScreen(
          repository: repository,
          pyqRepository: pyqs,
          uid: 'student-1',
          canAccessPaidContent: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Polity'));
    await tester.pumpAndSettle();

    expect(find.text('Free Polity Demo'), findsOneWidget);
    expect(find.text('Enrolled Polity Video'), findsOneWidget);
    expect(find.text('FREE DEMO'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

    await tester.tap(find.text('Revision Notes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Free Revision Note'),
      400,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('group-c-notes-list')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Free Revision Note'), findsOneWidget);
    expect(find.text('Enrolled Revision Note'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

    await tester.tap(find.text('PYQ Questions'));
    await tester.pumpAndSettle();
    expect(find.text('Group C Polity Question'), findsOneWidget);
    expect(find.text('Enrolled Group C Question'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
  });
}

class _TestPicker extends FilePicker {
  _TestPicker(this.files);

  final List<PlatformFile> files;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult(files);
}

Uint8List _notesDocx() => _docx(['Polity note content']);

Uint8List _docx(List<String> paragraphs) {
  final content = utf8.encode(
    '<w:document xmlns:w="urn:test"><w:body>'
    '${paragraphs.map((text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>').join()}'
    '</w:body></w:document>',
  );
  final archive = Archive()
    ..addFile(ArchiveFile('word/document.xml', content.length, content));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
