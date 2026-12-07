const { json } = require('../lib/cors');
const { withAuth } = require('../lib/auth');
const { generateContent, compactLessonPrompt } = require('../lib/gemini');

exports.handler = async (event) => {
  const gated = await withAuth(event);
  if (gated.halt) return gated.halt;
  try {
    const map = JSON.parse(event.body || '{}');
    const topic = `${map.topic || ''}`.trim();
    const teachingSubject = `${map.teachingSubject || ''}`.trim();
    if (!topic) return json(400, { error: 'topic required' }, event);
    let ragContext = [];
    if (map.ragContext !== undefined) {
      if (!Array.isArray(map.ragContext) || !map.ragContext.length ||
          map.ragContext.length > 4 || map.ragContext.some((chunk) =>
            !chunk || typeof chunk !== 'object' || Array.isArray(chunk) ||
            typeof chunk.text !== 'string' || !chunk.text.trim() ||
            chunk.text.length > 3000 ||
            (chunk.source !== undefined && (typeof chunk.source !== 'string' ||
              !chunk.source.trim() || chunk.source.length > 300)) ||
            (chunk.page !== undefined && (!Number.isInteger(chunk.page) || chunk.page < 1)))) {
        return json(400, { error: 'invalid RAG context' }, event);
      }
      ragContext = map.ragContext.map(({ text, source, page }) => ({
        text: text.trim(),
        ...(source === undefined ? {} : { source: source.trim() }),
        ...(page === undefined ? {} : { page }),
      }));
    }
    const prompt = compactLessonPrompt(topic, teachingSubject, ragContext);
    const lesson = await generateContent({
      systemPrompt: prompt.system,
      userText: prompt.user,
      jsonMode: true,
    });
    if (!lesson || typeof lesson !== 'object') {
      return json(500, { error: 'response parsing error' }, event);
    }
    const sceneTypes = new Set(['introduction', 'mainExplanation', 'importantPoints', 'examples', 'summary']);
    if (ragContext.length && (typeof lesson.title !== 'string' || !lesson.title.trim() ||
        !Array.isArray(lesson.slides) || lesson.slides.length < 4 ||
        lesson.slides.some((slide) => !slide || typeof slide.title !== 'string' ||
          !slide.title.trim() || typeof slide.narration !== 'string' || !slide.narration.trim() ||
          !sceneTypes.has(slide.sceneType)) ||
        new Set(lesson.slides.map((slide) => slide.sceneType)).size < 2)) {
      return json(502, { error: 'incomplete grounded lesson' }, event);
    }
    if (!lesson.topicName) lesson.topicName = lesson.title || topic;
    if (!lesson.subjectName) {
      lesson.subjectName = lesson.subject || teachingSubject || 'MPSC Combine';
    }
    lesson.question = topic;
    return json(200, { lesson }, event);
  } catch (e) {
    return json(500, { error: e.publicMessage || 'invalid request' }, event);
  }
};
