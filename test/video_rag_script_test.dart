import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpsc_combine_ai/models/rag_chunk.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lesson_generation_service.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_rag_context.dart';
import 'package:mpsc_combine_ai/services/rag_retrieval_service.dart';

RagHit hit(String text, {bool published = true, String domain = 'notes_rag'}) =>
    RagHit(
      score: 1,
      chunk: RagChunk(
        id: 'chunk',
        sourceId: 'source',
        sourceTitle: '  PDF  ',
        subject: '',
        chapter: '',
        text: text,
        embedding: const [],
        language: 'mr',
        sourceType: 'pdf',
        published: published,
        ragDomain: domain,
        pageNumber: 3,
      ),
    );

void main() {
  test('video context contains only nonempty published study excerpts', () {
    final context = videoRagContext([
      hit('  '),
      hit('private', published: false),
      hit('performance', domain: 'student_performance_rag'),
      hit('  राज्यघटनेतील समानता  '),
    ]);
    expect(context, [
      {'text': 'राज्यघटनेतील समानता', 'source': 'PDF', 'page': 3},
    ]);
    expect(
      videoRagContext(List.generate(6, (_) => hit('a' * 4000))),
      hasLength(4),
    );
    expect(videoRagContext([hit('a' * 4000)]).first['text'].length, 3000);
  });

  test(
    'direct Gemini receives structured excerpts and rejects missing narration',
    () async {
      Map<String, dynamic>? sent;
      var valid = true;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        final lesson = {
          'title': 'समानता',
          'subject': 'Polity',
          'slides': [
            for (var i = 0; i < 4; i++)
              {
                'title': 'अधिकार',
                'bullets': ['समानता'],
                'narration': valid ? 'सर्वांना समानता आहे.' : '',
                'sceneType': i == 0 ? 'introduction' : 'mainExplanation',
              },
          ],
        };
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': jsonEncode(lesson)},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final generator = GeminiLessonGenerationService(
        apiKey: 'test',
        client: client,
        useBackend: false,
      );
      final context = videoRagContext([hit('राज्यघटनेतील समानता')]);
      final lesson = await generator.generateLesson(
        question: 'समानता',
        ragContext: context,
      );
      expect(lesson.slides.first.narration, 'सर्वांना समानता आहे.');
      final prompt = sent!['contents'][0]['parts'][0]['text'] as String;
      expect(prompt, contains('"text":"राज्यघटनेतील समानता"'));
      expect(prompt, contains('"page":3'));
      valid = false;
      await expectLater(
        generator.generateLesson(question: 'समानता', ragContext: context),
        throwsA(isA<LessonGenerationException>()),
      );
    },
  );
}
