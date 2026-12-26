import 'dart:async';
import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/screens/notes_detail_screen.dart';
import 'package:mpsc_combine_ai/screens/mistake_book_screen.dart';
import 'package:mpsc_combine_ai/screens/planner/daily_planner_tab.dart';
import 'package:mpsc_combine_ai/screens/weakness/ai_weakness_tracker_screen.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_mcq_bank_screen.dart';
import 'package:mpsc_combine_ai/services/content_translator_service.dart';
import 'package:mpsc_combine_ai/services/translation_store.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/ai_backend_base.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_service.dart';
import 'package:mpsc_combine_ai/services/ai_weakness_tracker.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';
import 'package:mpsc_combine_ai/services/mistake_book_repository.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/services/study_planner_service.dart';
import 'package:mpsc_combine_ai/services/teaching_slide_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';
import 'package:mpsc_combine_ai/widgets/notes_widgets.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _dictionary = {
  'प्रश्न': 'Question',
  'एक': 'One',
  'दोन': 'Two',
  'कारण': 'Reason',
  'शीर्षक': 'Title',
  'मजकूर': 'Body',
  'धडा': 'Lesson',
  'सराव': 'Practice',
  'राज्यशास्त्र': 'Polity',
};

String _toEnglish(String text) => _dictionary.entries.fold(
  text,
  (value, entry) => value.replaceAll(entry.key, entry.value),
);

Future<Map<String, String>> _dictionaryTranslator(
  Map<String, String> fields,
) async => {for (final e in fields.entries) e.key: _toEnglish(e.value)};

class _MemoryMcqRepository extends Fake implements McqRepository {
  _MemoryMcqRepository(this.items);

  final List<McqItem> items;

  @override
  Stream<List<McqItem>> watchPublished() => Stream.value(items);
}

class _SignedOutAuth extends Fake implements AuthService {
  @override
  User? get currentUser => null;
}

class _WeaknessTracker extends AiWeaknessTracker {
  @override
  Future<WeaknessSnapshot> load(
    String uid, {
    SyllabusProgressSnapshot? syllabus,
    DateTime? now,
  }) async => const WeaknessSnapshot(
    signals: [],
    analysis: WeaknessAnalysisResult(
      topics: [
        TopicWeaknessReport(
          label: 'धडा',
          subjectTitle: 'राज्यशास्त्र',
          subjectId: 'polity',
          band: WeaknessBand.weak,
          trend: PerformanceTrend.stable,
          priority: 50,
          attempted: 2,
          correct: 1,
          wrong: 1,
          accuracyPercent: 50,
          actions: [
            WeaknessAction(kind: WeaknessActionKind.revise, label: 'सराव'),
          ],
        ),
      ],
      subjects: [],
      overallAttempted: 2,
      overallCorrect: 1,
      overallWrong: 1,
      overallAccuracy: 50,
      overallTrend: PerformanceTrend.stable,
      timeSpentSeconds: 60,
      attemptsThisWeek: 1,
      thresholds: WeaknessThresholds.defaults,
    ),
  );
}

PyqItem _marathiPyq() => PyqItem.fromMap({
  'year': 2023,
  'question': 'प्रश्न',
  'options': ['एक', 'दोन'],
  'correctIndex': 0,
  'explanation': 'कारण',
}, 'pyq-1');

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    contentTranslatorService
      ..translatorOverride = null
      ..retryDelays = const [Duration.zero, Duration.zero]
      ..clearMemoryCache();
    await courseLanguageController.select(CourseLanguage.marathi);
  });

  tearDown(() async {
    contentTranslatorService.translatorOverride = null;
    await courseLanguageController.select(CourseLanguage.marathi);
  });

  testWidgets('locked Group C notes show the Play purchase offer', (tester) async {
    final db = FakeFirebaseFirestore();
    await tester.pumpWidget(
      MaterialApp(
        home: NotesDetailScreen(
          subjectTitle: 'Geography',
          chapter: const ChapterItem(
            id: 'chapter',
            subjectId: 'group_c_prelims_bhugol',
            title: 'Topic',
            order: 0,
          ),
          topicNumber: 1,
          repository: NotesRepository(firestore: db),
          auth: _SignedOutAuth(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  group('ContentTranslatorService', () {
    test('release mobile defaults to the production AI backend', () {
      expect(
        resolveAiBackendBase(debug: false, isWeb: false),
        kProductionAiBackendOrigin,
      );
    });
    test(
      'translation sends the backend message contract and JSON headers',
      () async {
        final service = GeminiAiTeacherService(
          client: MockClient((request) async {
            expect(request.url.path, '/ai/doubt');
            expect(request.headers['content-type'], 'application/json');
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['message'], contains('प्रश्न'));
            expect(body['mode'], 'translation');
            expect(body['history'], isEmpty);
            return http.Response(
              jsonEncode({'reply': '{"question":"Question"}'}),
              200,
            );
          }),
        );
        final reply = await service.sendMessage(
          history: [],
          userMessage: 'प्रश्न',
          extraContext: 'TRANSLATION MODE: translate to English',
        );
        expect(parseTranslationReply(reply, ['question']), {
          'question': 'Question',
        });
      },
    );
    test(
      'batches at most eight requests and limits concurrency to two',
      () async {
        var active = 0;
        var maxActive = 0;
        final sizes = <int>[];
        final service = ContentTranslatorService(
          translator: (fields) async {
            active++;
            if (active > maxActive) maxActive = active;
            sizes.add(fields.length);
            await Future<void>.delayed(const Duration(milliseconds: 10));
            active--;
            return _dictionaryTranslator(fields);
          },
        );
        final results = await Future.wait([
          for (var i = 0; i < 20; i++)
            service.translate(
              id: 'batch:$i',
              original: {'question': 'प्रश्न $i'},
              english: {},
            ),
        ]);
        expect(sizes.every((size) => size <= 8), isTrue);
        expect(sizes.any((size) => size > 1), isTrue);
        expect(maxActive, 2);
        for (var i = 0; i < results.length; i++) {
          expect(results[i].fields['question'], 'Question $i');
        }
      },
    );

    test('returns stored *En fields without calling the AI', () async {
      var calls = 0;
      final service = ContentTranslatorService(
        translator: (fields) async {
          calls++;
          return fields;
        },
      );
      final note = await service.translateNote(
        id: 'notes:1',
        title: 'शीर्षक',
        markdown: '## शीर्षक\n\nमजकूर',
        titleEn: 'Title',
        markdownEn: '## Title\n\nBody',
      );
      final mcq = await service.translateQuestion(
        id: 'mcqs:1',
        question: 'प्रश्न',
        options: const ['एक', 'दोन'],
        explanation: 'कारण',
        questionEn: 'Question',
        optionsEn: const ['One', 'Two'],
        explanationEn: 'Reason',
      );
      expect(note.fields, {'title': 'Title', 'markdown': '## Title\n\nBody'});
      expect(mcq.fields, {
        'question': 'Question',
        'option0': 'One',
        'option1': 'Two',
        'explanation': 'Reason',
      });
      expect(note.failed || mcq.failed, isFalse);
      expect(calls, 0);
    });

    test('AI off-switch returns Marathi and never calls translator for missing *En', () async {
      var calls = 0;
      final service = ContentTranslatorService(
        aiEnabled: false,
        translator: (fields) async {
          calls++;
          return {'title': 'unexpected English'};
        },
      );
      final result = await service.translate(
        id: 'off-switch:1',
        original: {'title': 'मराठी शीर्षक'},
        english: {},
      );
      expect(result.fields['title'], 'मराठी शीर्षक');
      expect(result.failed, isFalse);
      expect(calls, 0);
    });

    test('disabled weekly planner uses its offline plan without calling AI', () async {
      var calls = 0;
      final ai = GeminiAiTeacherService(
        client: MockClient((request) async {
          calls++;
          return http.Response('', 500);
        }),
      );
      final plan = await StudyPlannerService(ai: ai).generateWeeklyPlan();
      expect(plan.dailySlots, hasLength(7));
      expect(calls, 0);
    });

    test('course note conversion retains English title and markdown', () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('crashCourses')
          .doc('group_c')
          .collection('subjects')
          .doc('geography')
          .collection('revisionNotes')
          .doc('note')
          .set({
            'subjectId': 'geography',
            'title': 'शीर्षक',
            'titleEn': 'English title',
            'markdown': 'मजकूर',
            'contentMarkdownEn': 'English body',
            'order': 1,
          });
      final repository = NotesRepository(firestore: db);
      final note = await repository
          .watchPublishedNoteForChapter(
            'note',
            chapterTitle: 'शीर्षक',
            subjectId: 'group_c_prelims_bhugol',
          )
          .firstWhere((note) => note != null);
      expect(note!.titleEn, 'English title');
      expect(note.contentMarkdownEn, 'English body');
      final chapters = await repository
          .watchPublishedChapters('group_c_prelims_bhugol')
          .firstWhere((chapters) => chapters.isNotEmpty);
      expect(chapters.single.titleEn, 'English title');
    });

    test(
      'caches by item id and source-text hash, in memory and on disk',
      () async {
        var calls = 0;
        final first = ContentTranslatorService(
          translator: (fields) async {
            calls++;
            return _dictionaryTranslator(fields);
          },
        );
        Future<ContentTranslation> run(
          ContentTranslatorService s,
          String text,
        ) => s.translate(
          id: 'pyqs:1',
          original: {'question': text},
          english: {},
        );
        expect((await run(first, 'प्रश्न')).fields['question'], 'Question');
        expect((await run(first, 'प्रश्न')).fields['question'], 'Question');
        expect(calls, 1);

        final offline = ContentTranslatorService(
          translator: (_) async => throw StateError('offline'),
          retryDelays: const [Duration.zero, Duration.zero],
        );
        expect((await run(offline, 'प्रश्न')).fields['question'], 'Question');
        final changed = await run(offline, 'प्रश्न एक');
        expect(changed.fields['question'], 'प्रश्न एक');
        expect(changed.failed, isTrue);
      },
    );

    test(
      'translates MCQ/PYQ stem, options and explanation as one JSON request',
      () async {
        final requests = <Map<String, String>>[];
        final service = ContentTranslatorService(
          translator: (fields) async {
            requests.add(fields);
            return _dictionaryTranslator(fields);
          },
        );
        final result = await service.translateQuestion(
          id: 'pyqs:2',
          question: 'प्रश्न',
          options: const ['एक', 'दोन'],
          explanation: 'कारण',
        );
        expect(requests, hasLength(1));
        expect(requests.single.keys, [
          'question',
          'option0',
          'option1',
          'explanation',
        ]);
        expect(result.fields, {
          'question': 'Question',
          'option0': 'One',
          'option1': 'Two',
          'explanation': 'Reason',
        });
      },
    );

    test(
      'splits long notes into small requests and keeps Markdown intact',
      () async {
        final markdown =
            '# शीर्षक\n\n${[for (var i = 0; i < 400; i++) '- **मजकूर** $i'].join('\n\n\n')}\n\n${'मजकूर ' * 600}';
        final sizes = <int>[];
        final service = ContentTranslatorService(
          translator: (fields) async {
            sizes.add(
              fields.values.fold(0, (sum, value) => sum + value.length),
            );
            return _dictionaryTranslator(fields);
          },
        );
        final result = await service.translateNote(
          id: 'notes:long',
          title: 'शीर्षक',
          markdown: markdown,
        );
        expect(sizes.length, greaterThan(1));
        expect(sizes.every((size) => size < 3500), isTrue);
        expect(result.failed, isFalse);
        expect(result.fields['markdown'], _toEnglish(markdown));
        expect(result.fields['title'], 'Title');
      },
    );

    test(
      'falls back to Marathi when offline, reports failure and succeeds on retry',
      () async {
        var online = false;
        final service = ContentTranslatorService(
          retryDelays: const [Duration.zero, Duration.zero],
          translator: (fields) async {
            if (!online) throw StateError('offline');
            return _dictionaryTranslator(fields);
          },
        );
        Future<ContentTranslation> run() => service.translate(
          id: 'notes:2',
          original: {'title': 'शीर्षक'},
          english: {},
        );
        final offline = await run();
        expect(offline.failed, isTrue);
        expect(offline.fields['title'], 'शीर्षक');
        online = true;
        final retry = await run();
        expect(retry.failed, isFalse);
        expect(retry.fields['title'], 'Title');
      },
    );

    test(
      'silently retries partial and mixed-language replies up to two times',
      () async {
        var calls = 0;
        final service = ContentTranslatorService(
          retryDelays: const [Duration.zero, Duration.zero],
          translator: (fields) async {
            calls++;
            if (calls == 1) return {'title': 'Title', 'body': 'मजकूर'};
            if (calls == 2) return {'body': 'Body मजकूर'};
            return _dictionaryTranslator(fields);
          },
        );
        final result = await service.translate(
          id: 'note:failed',
          original: {'title': 'शीर्षक', 'body': 'मजकूर'},
          english: {},
        );
        expect(result.failed, isFalse);
        expect(result.fields, {'title': 'Title', 'body': 'Body'});
        expect(calls, 3);
      },
    );

    test(
      'never returns a mix of English and Marathi when retries run out',
      () async {
        var calls = 0;
        final service = ContentTranslatorService(
          retryDelays: const [Duration.zero, Duration.zero],
          translator: (fields) async {
            calls++;
            return {
              for (final e in fields.entries)
                e.key: e.key == 'question' ? 'Question' : e.value,
            };
          },
        );
        final original = {'question': 'प्रश्न', 'option0': 'एक'};
        final result = await service.translate(
          id: 'mcq:mixed',
          original: original,
          english: {},
        );
        expect(calls, 3);
        expect(result.failed, isTrue);
        expect(result.fields, original);
        // The clean part is kept, so the next attempt only asks for the rest.
        expect(
          service.peek(id: 'mcq:mixed', original: original, english: {}),
          isNull,
        );
        final next = <Map<String, String>>[];
        final retry = ContentTranslatorService(
          translator: (fields) async {
            next.add(fields);
            return _dictionaryTranslator(fields);
          },
        );
        expect(
          (await retry.translate(
            id: 'mcq:mixed',
            original: original,
            english: {},
          )).failed,
          isFalse,
        );
        expect(next.single.keys, ['option0']);
      },
    );

    test('shares translations through the Firestore store', () async {
      final db = FakeFirebaseFirestore();
      var calls = 0;
      Future<Map<String, String>> translator(Map<String, String> fields) async {
        calls++;
        return _dictionaryTranslator(fields);
      }

      final first = ContentTranslatorService(
        translator: translator,
        store: FirestoreTranslationStore(firestore: db),
      );
      final original = {'question': 'प्रश्न', 'option0': 'एक'};
      expect(
        (await first.translate(
          id: 'mcqs:shared',
          original: original,
          english: {},
        )).fields,
        {'question': 'Question', 'option0': 'One'},
      );
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
      expect((await db.collection('translations').get()).docs, hasLength(1));

      // A different device (empty local caches) reads English from Firestore.
      SharedPreferences.setMockInitialValues({});
      final second = ContentTranslatorService(
        translator: (_) async => throw StateError('must not be called'),
        store: FirestoreTranslationStore(firestore: db),
      );
      final shared = await second.translate(
        id: 'mcqs:shared',
        original: original,
        english: {},
      );
      expect(shared.failed, isFalse);
      expect(shared.fields, {'question': 'Question', 'option0': 'One'});
      // Edited Marathi source no longer matches the stored hash.
      final edited = await second.translate(
        id: 'mcqs:shared',
        original: {'question': 'प्रश्न एक'},
        english: {},
      );
      expect(edited.failed, isTrue);
      expect(
        second.peek(id: 'mcqs:shared', original: original, english: {}),
        isNotNull,
      );
    });

    test('parses AI replies wrapped in code fences or commentary', () {
      expect(
        parseTranslationReply(
          'Here you go:\n```json\n{"title": "Title"}\n```',
          ['title', 'x'],
        ),
        {'title': 'Title'},
      );
      expect(
        () => parseTranslationReply('Sorry, I cannot help.', ['title']),
        throwsFormatException,
      );
      final markdown = '## Title\n\n```dart\nprint(1);\n```';
      expect(
        parseTranslationReply(
          '```json\n${jsonEncode({'markdown': markdown})}\n```',
          ['markdown'],
        ),
        {'markdown': markdown},
      );
    });
  });

  group('course labels', () {
    test('maps every standard MPSC subject instantly', () {
      const expected = {
        'राज्यशास्त्र': 'Polity',
        'भूगोल': 'Geography',
        'इतिहास': 'History',
        'अर्थशास्त्र': 'Economics',
        'सामान्य विज्ञान': 'General Science',
        'अंकगणित व बुद्धिमत्ता': 'Maths & Reasoning',
        'चालू घडामोडी': 'Current Affairs',
      };
      for (final entry in expected.entries) {
        expect(localizeCourseText(entry.key), entry.value);
      }
      expect(localizeCourseText('३०-दिवस प्लॅन (30-Day Plan)'), '30-Day Plan');
      expect(localizeCourseText('Free Demo / मोफत डेमो चाचणी'), 'Free Demo');
      expect(localizeCourseText('भूगोलाची तयारी'), 'भूगोलाची तयारी');
    });
  });

  group('Marathi | English toggle', () {
    testWidgets('disabled translation renders English or original immediately', (
      tester,
    ) async {
      var calls = 0;
      final controller = CourseLanguageController(
        service: ContentTranslatorService(
          aiEnabled: false,
          translator: (fields) async {
            calls++;
            return fields;
          },
        ),
      );
      addTearDown(controller.dispose);
      await controller.select(CourseLanguage.english);
      await tester.pumpWidget(
        MaterialApp(
          home: CourseTranslatedContent(
            id: 'disabled',
            controller: controller,
            hideWhileLoading: true,
            original: const {'title': 'शीर्षक', 'body': 'मजकूर'},
            english: const {'title': 'English title', 'body': '  '},
            builder: (context, fields, loading) => Column(
              children: [
                Text(fields['title']!),
                Text(fields['body']!),
                Text('loading: $loading'),
                const TranslatingIndicator(),
              ],
            ),
          ),
        ),
      );
      expect(find.text('English title'), findsOneWidget);
      expect(find.text('मजकूर'), findsOneWidget);
      expect(find.text('loading: false'), findsOneWidget);
      expect(find.text('Translating to English...'), findsNothing);
      expect(calls, 0);
    });

    testWidgets(
      'NotesDetailScreen translates and caches its title and markdown',
      (tester) async {
        var calls = 0;
        contentTranslatorService.translatorOverride = (fields) async {
          calls++;
          return _dictionaryTranslator(fields);
        };
        final db = FakeFirebaseFirestore();
        await db.collection('notes').doc('note').set({
          'subjectId': 'history',
          'chapterId': 'chapter',
          'title': 'शीर्षक',
          'contentMarkdown': '## शीर्षक\n\nमजकूर',
          'published': true,
          'status': 'published',
        });
        await tester.pumpWidget(
          MaterialApp(
            home: NotesDetailScreen(
              subjectTitle: 'History',
              chapter: const ChapterItem(
                id: 'chapter',
                subjectId: 'history',
                title: 'Topic',
                order: 0,
              ),
              topicNumber: 1,
              repository: NotesRepository(firestore: db),
              mcqRepository: McqRepository(firestore: db),
              auth: _SignedOutAuth(),
              slideRepository: TeachingSlideRepository(firestore: db),
              pyqRepository: PyqRepository(firestore: db),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('शीर्षक'), findsWidgets);
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(find.text('Title'), findsWidgets);
        final scrollable = find
            .descendant(
              of: find.byType(ResponsiveScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byType(NotesMarkdown),
          300,
          scrollable: scrollable,
        );
        expect(
          tester.widget<NotesMarkdown>(find.byType(NotesMarkdown)).data,
          '## Title\n\nBody',
        );
        expect(calls, 1);
        contentTranslatorService.clearMemoryCache();
        await tester.scrollUntilVisible(
          find.text('Marathi'),
          -300,
          scrollable: scrollable,
        );
        await tester.tap(find.text('Marathi'));
        await tester.pumpAndSettle();
        expect(find.text('शीर्षक'), findsWidgets);
        await tester.scrollUntilVisible(
          find.byType(NotesMarkdown),
          300,
          scrollable: scrollable,
        );
        expect(
          tester.widget<NotesMarkdown>(find.byType(NotesMarkdown)).data,
          '## शीर्षक\n\nमजकूर',
        );
        await tester.scrollUntilVisible(
          find.text('English'),
          -300,
          scrollable: scrollable,
        );
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(NotesMarkdown),
          300,
          scrollable: scrollable,
        );
        expect(
          tester.widget<NotesMarkdown>(find.byType(NotesMarkdown)).data,
          '## Title\n\nBody',
        );
        expect(calls, 1);
      },
    );

    testWidgets(
      'notes opened in English show a shimmer, then silently retry a failed translation',
      (tester) async {
        final pending = Completer<Map<String, String>>();
        var calls = 0;
        contentTranslatorService.translatorOverride = (fields) {
          calls++;
          if (calls == 1) return pending.future;
          return _dictionaryTranslator(fields);
        };
        final db = FakeFirebaseFirestore();
        await db.collection('notes').doc('retry').set({
          'subjectId': 'history',
          'chapterId': 'chapter',
          'title': 'शीर्षक',
          'contentMarkdown': 'मजकूर',
          'published': true,
          'status': 'published',
        });
        await courseLanguageController.select(CourseLanguage.english);
        await tester.pumpWidget(
          MaterialApp(
            home: NotesDetailScreen(
              subjectTitle: 'History',
              chapter: const ChapterItem(
                id: 'chapter',
                subjectId: 'history',
                title: 'Topic',
                order: 0,
              ),
              topicNumber: 1,
              repository: NotesRepository(firestore: db),
              mcqRepository: McqRepository(firestore: db),
              auth: _SignedOutAuth(),
              slideRepository: TeachingSlideRepository(firestore: db),
              pyqRepository: PyqRepository(firestore: db),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Translating note to English...'), findsOneWidget);
        expect(find.byType(TranslationShimmer), findsWidgets);
        expect(find.text('मजकूर'), findsNothing);
        pending.completeError(StateError('offline'));
        await tester.pumpAndSettle();
        expect(find.text('Title'), findsOneWidget);
        expect(find.text('Retry English'), findsNothing);
        expect(find.byType(TranslationShimmer), findsNothing);
        expect(calls, 2);
      },
    );

    testWidgets(
      'planner task switches and translates subject, topic and reason',
      (tester) async {
        contentTranslatorService.translatorOverride = _dictionaryTranslator;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(48),
                  child: CourseLanguageToggle(),
                ),
              ),
              body: const DailyPlannerTaskCard(
                task: DailyPlanTask(
                  id: 'task',
                  type: DailyPlanTaskType.study,
                  subject: 'राज्यशास्त्र',
                  topic: 'धडा',
                  reason: 'सराव',
                  durationMinutes: 30,
                ),
              ),
            ),
          ),
        );
        expect(find.text('Study · धडा'), findsOneWidget);
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(find.text('Study · Lesson'), findsOneWidget);
        expect(find.textContaining('Polity · 30 min'), findsOneWidget);
        expect(find.textContaining('Practice'), findsOneWidget);
        await tester.tap(find.text('Marathi'));
        await tester.pump();
        expect(find.text('Study · धडा'), findsOneWidget);
      },
    );

    testWidgets(
      'mistake book translates list and practice without changing answers',
      (tester) async {
        contentTranslatorService.translatorOverride = _dictionaryTranslator;
        final db = FakeFirebaseFirestore();
        await db.doc('students/student/mistakeBook/one').set({
          'questionText': 'प्रश्न',
          'options': ['एक', 'दोन'],
          'correctIndex': 0,
          'explanation': 'कारण',
          'subjectId': 'polity',
          'subjectName': 'राज्यशास्त्र',
          'status': 'wrong',
          'mistakeCount': 1,
          'isMastered': false,
        });
        await tester.pumpWidget(
          MaterialApp(
            home: MistakeBookScreen(
              uid: 'student',
              repository: MistakeBookRepository(firestore: db),
              canAccessPaidContent: (_) async => true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Question'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Question'), findsOneWidget);
        expect(find.textContaining('Polity'), findsWidgets);
        await tester.tap(find.text('Question'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('A. One'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('A. One'), findsOneWidget);
        expect(find.text('Reason'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.textContaining('Practice Mistakes'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.textContaining('Practice Mistakes'));
        await tester.pumpAndSettle();
        expect(find.text('Question'), findsOneWidget);
        expect(find.text('A. One'), findsOneWidget);
        await tester.tap(find.text('Marathi'));
        await tester.pump();
        expect(find.text('प्रश्न'), findsOneWidget);
        expect(find.text('A. एक'), findsOneWidget);
      },
    );

    testWidgets('weakness tracker translates topic, subject and actions', (
      tester,
    ) async {
      contentTranslatorService.translatorOverride = _dictionaryTranslator;
      await tester.pumpWidget(
        MaterialApp(
          home: AiWeaknessTrackerScreen(
            uid: 'student',
            tracker: _WeaknessTracker(),
            canAccessPaidContent: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Polity → Lesson'), findsOneWidget);
      expect(find.text('Practice'), findsWidgets);
      expect(find.text('Time: 1 min'), findsOneWidget);
      await tester.tap(find.text('Marathi'));
      await tester.pump();
      expect(find.text('राज्यशास्त्र → धडा'), findsOneWidget);
    });

    testWidgets('switches subject headings and back, and persists the choice', (
      tester,
    ) async {
      const subjects = [
        'राज्यशास्त्र',
        'भूगोल',
        'इतिहास',
        'अर्थशास्त्र',
        'सामान्य विज्ञान',
        'अंकगणित व बुद्धिमत्ता',
        'चालू घडामोडी',
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const CourseLanguageToggle(),
                for (final subject in subjects) CourseText(subject),
              ],
            ),
          ),
        ),
      );
      expect(find.text('राज्यशास्त्र'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pump();
      for (final english in [
        'Polity',
        'Geography',
        'History',
        'Economics',
        'General Science',
        'Maths & Reasoning',
        'Current Affairs',
      ]) {
        expect(find.text(english), findsOneWidget);
      }
      await tester.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getString('course_language'),
        'en',
      );

      await tester.tap(find.text('Marathi'));
      await tester.pump();
      for (final subject in subjects) {
        expect(find.text(subject), findsOneWidget);
      }
      expect(find.text('Polity'), findsNothing);
    });

    testWidgets(
      'revision course tabs and labels follow the toggle with no admin UI',
      (tester) async {
        final repository = GroupCRevisionCourseRepository(
          firestore: FakeFirebaseFirestore(),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: GroupCRevisionCourseScreen(
              repository: repository,
              uid: 'student',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('३०-दिवस प्लॅन (30-Day Plan)'), findsOneWidget);
        expect(find.text('Free Demo / मोफत डेमो चाचणी'), findsOneWidget);

        await tester.tap(find.text('English'));
        await tester.pump();
        expect(find.text('30-Day Plan'), findsOneWidget);
        expect(find.text('Subject-Wise'), findsOneWidget);
        expect(find.text('Free Demo'), findsOneWidget);
        expect(find.textContaining('Admin'), findsNothing);

        await tester.tap(find.text('Marathi'));
        await tester.pump();
        expect(find.text('३०-दिवस प्लॅन (30-Day Plan)'), findsOneWidget);
        expect(find.text('विषयनिहाय (Subject-Wise)'), findsOneWidget);
      },
    );

    testWidgets(
      'subject MCQ bank heading switches between Marathi and English',
      (tester) async {
        final bank = [
          for (var i = 0; i < 3; i++)
            McqItem(
              id: 'q$i',
              setTitle: 'Set',
              subject: 'राज्यशास्त्र',
              difficulty: 'Medium',
              question: 'प्रश्न $i',
              options: const ['एक', 'दोन', 'तीन', 'चार'],
              correctIndex: 0,
              explanation: 'कारण',
              order: i,
              subjectId: 'polity',
              examId: kGroupCPrelimsExamId,
            ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            home: SubjectMcqBankScreen(
              subject: const SubjectItem(
                id: 'polity',
                title: 'राज्यशास्त्र',
                subtitle: '',
                iconName: 'book',
                order: 0,
              ),
              examId: kGroupCPrelimsExamId,
              repository: _MemoryMcqRepository(bank),
              uid: 'student',
              canAccessPaidContent: (_) async => true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('राज्यशास्त्र · MCQ सराव बँक'), findsOneWidget);

        await tester.tap(find.text('English'));
        await tester.pump();
        expect(find.text('Polity · MCQ Practice Bank'), findsOneWidget);
        expect(find.textContaining('Admin'), findsNothing);

        await tester.tap(find.text('Marathi'));
        await tester.pump();
        expect(find.text('राज्यशास्त्र · MCQ सराव बँक'), findsOneWidget);
      },
    );

    testWidgets(
      'PYQ stem and options translate via the AI backend, show a banner, and restore Marathi',
      (tester) async {
        final pending = Completer<Map<String, String>>();
        contentTranslatorService.translatorOverride = (_) => pending.future;
        await tester.pumpWidget(
          MaterialApp(
            home: FreePyqQuizScreen(
              set: FreePyqSet(
                subject: 'History',
                year: 2023,
                examName: 'MPSC',
                questions: [_marathiPyq()],
              ),
              uid: 'student',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1. प्रश्न'), findsOneWidget);

        await tester.tap(find.text('English'));
        await tester.pump();
        expect(find.text('Translating to English...'), findsOneWidget);
        expect(find.byType(TranslationShimmer), findsWidgets);
        expect(find.text('1. प्रश्न'), findsNothing);

        pending.complete({
          'question': 'Question',
          'option0': 'One',
          'option1': 'Two',
          'explanation': 'Reason',
        });
        await tester.pumpAndSettle();
        expect(find.text('Translating to English...'), findsNothing);
        expect(find.text('1. Question'), findsOneWidget);
        expect(find.text('A. One'), findsOneWidget);
        expect(find.text('B. Two'), findsOneWidget);
        expect(find.textContaining('Admin'), findsNothing);

        await tester.tap(find.text('Marathi'));
        await tester.pump();
        expect(find.text('1. प्रश्न'), findsOneWidget);
        expect(find.text('A. एक'), findsOneWidget);
      },
    );

    testWidgets('offline translation keeps Marathi and offers Retry English', (
      tester,
    ) async {
      var online = false;
      contentTranslatorService.translatorOverride = (fields) async {
        if (!online) throw StateError('offline');
        return _dictionaryTranslator(fields);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: FreePyqQuizScreen(
            set: FreePyqSet(
              subject: 'History',
              year: 2023,
              examName: 'MPSC',
              questions: [_marathiPyq()],
            ),
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('1. प्रश्न'), findsOneWidget);
      expect(find.text('Retry English'), findsOneWidget);

      online = true;
      await tester.tap(find.text('Retry English'));
      await tester.pumpAndSettle();
      expect(find.text('1. Question'), findsOneWidget);
      expect(find.text('Retry English'), findsNothing);
    });

    testWidgets(
      'PYQ answer key shows the translated explanation and a localized label',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: FreePyqResultScreen(
              title: 'History',
              hasPaidAccess: true,
              answers: [
                FreePyqAnswer(
                  item: PyqItem.fromMap({
                    'year': 2023,
                    'question': 'प्रश्न',
                    'questionEn': 'Question',
                    'options': ['एक', 'दोन'],
                    'optionsEn': ['One', 'Two'],
                    'correctIndex': 0,
                    'explanation': 'कारण',
                    'explanationEn': 'Reason',
                  }, 'pyq-2'),
                  selectedIndex: 0,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('स्पष्टीकरण: कारण'), findsOneWidget);

        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(find.text('Explanation: Reason'), findsOneWidget);
        expect(find.text('1. Question'), findsOneWidget);

        await tester.tap(find.text('Marathi'));
        await tester.pumpAndSettle();
        expect(find.text('स्पष्टीकरण: कारण'), findsOneWidget);
      },
    );

    testWidgets('course note title and Markdown translate via the AI backend', (
      tester,
    ) async {
      contentTranslatorService.translatorOverride = _dictionaryTranslator;
      final repository = CrashCourseRepository(
        firestore: FakeFirebaseFirestore(),
      );
      await repository.revisionNotes('history').doc('note').set({
        'subjectId': 'history',
        'title': 'शीर्षक',
        'markdown': 'मजकूर',
        'isFreePreview': true,
      });
      await tester.pumpWidget(
        MaterialApp(
          home: GroupCCrashCourseNoteScreen(
            subjectId: 'history',
            noteId: 'note',
            uid: 'student',
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('शीर्षक'), findsOneWidget);
      expect(find.text('मजकूर'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Body'), findsOneWidget);
      expect(find.textContaining('Admin'), findsNothing);

      await tester.tap(find.text('Marathi'));
      await tester.pump();
      expect(find.text('शीर्षक'), findsOneWidget);
      expect(find.text('मजकूर'), findsOneWidget);
    });
  });
}
