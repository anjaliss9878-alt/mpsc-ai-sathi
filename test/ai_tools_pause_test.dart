import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_screen.dart';
import 'package:mpsc_combine_ai/screens/study_content/study_content_screen.dart';
import 'package:mpsc_combine_ai/services/ai_backend_base.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/gemini_rest_client.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lesson_generation_service.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/subject_teacher.dart';
import 'package:mpsc_combine_ai/services/ai_tts_service.dart';
import 'package:mpsc_combine_ai/services/rag_backend_client.dart';

void main() {
  testWidgets('AI screens show the pause message without starting a session',
      (tester) async {
    expect(kEnablePaidAiDoubtAndTranslate, isFalse);
    for (final screen in [
      const AiTeacherScreen(),
      const StudyContentScreen(initialTopic: 'Geography'),
    ]) {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
      expect(find.text(kAiToolsPausedMessage), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
  });

  test('RAG, Gemini, lesson and TTS requests stop before HTTP', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response('{}', 200);
    });
    final rag = RagBackendClient(client: client, baseUrl: 'https://example.test');
    final gemini = GeminiRestClient(client: client, apiKey: 'test-key');
    final lesson = GeminiLessonGenerationService(client: client);
    final tts = AiTtsService(client: client);

    await expectLater(rag.retrieveChunks(query: 'topic'), throwsStateError);
    await expectLater(rag.embed(texts: ['topic']), throwsStateError);
    await expectLater(rag.learn({'topic': 'topic'}), throwsStateError);
    await expectLater(
      gemini.generateJson(systemPrompt: 'test', userText: 'topic'),
      throwsStateError,
    );
    await expectLater(
      gemini.generateText(systemPrompt: 'test', userText: 'topic'),
      throwsStateError,
    );
    await expectLater(lesson.generateLesson(question: 'topic'), throwsStateError);
    await expectLater(
      tts.synthesizeLesson(text: 'topic', subject: MpscTeachingSubject.polity),
      throwsStateError,
    );
    expect(requests, 0);
    client.close();
  });
}
