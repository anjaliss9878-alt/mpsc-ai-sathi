const { json } = require('../lib/cors');
const { withAuth } = require('../lib/auth');
const { generateContent } = require('../lib/gemini');

const SYSTEM = `You are "AI Teacher" inside the MPSC COMBINE AI app — an expert, patient tutor
for the Maharashtra Public Service Commission (MPSC) Combine examination.
If the student asks in Marathi, reply in Marathi. Stay exam-focused.
Never invent facts. Keep answers concise and structured.`;

const TRANSLATION_SYSTEM = `Translate the JSON string values from Marathi to
English. Preserve all keys, Markdown, line breaks, numbers and proper nouns.
Return only the JSON object, without commentary.`;

exports.handler = async (event) => {
  const gated = await withAuth(event);
  if (gated.halt) return gated.halt;
  try {
    const map = JSON.parse(event.body || '{}');
    const message = `${map.message || ''}`.trim();
    if (!message) return json(400, { error: 'message required' }, event);
    const extra = `${map.extraContext || ''}`.trim();
    const translation = map.mode === 'translation';
    const systemPrompt = translation ? TRANSLATION_SYSTEM : extra
      ? `${SYSTEM}\n\nRelevant study material context:\n${extra}`
      : SYSTEM;
    const history = Array.isArray(map.history) ? map.history : [];
    const historyText = history
      .map((item) => `${item.role || 'user'}: ${item.content || ''}`)
      .filter((line) => line.trim().length > 6)
      .slice(-8)
      .join('\n');
    const userText = !translation && historyText
      ? `${historyText}\nuser: ${message}`
      : message;
    const reply = await generateContent({
      systemPrompt,
      userText,
      jsonMode: translation,
    });
    return json(200, { reply: translation ? JSON.stringify(reply) : `${reply}`.trim() }, event);
  } catch (e) {
    return json(500, { error: e.publicMessage || 'invalid request' }, event);
  }
};
