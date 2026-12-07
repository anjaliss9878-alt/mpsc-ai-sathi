const test = require('node:test');
const assert = require('node:assert/strict');

const auth = require('./auth');
auth.withAuth = async () => ({ halt: null });
const { handler } = require('../functions/ai-tts');

test('TTS sends every chunk of a long script and rejects incomplete output', async () => {
  const previousFetch = global.fetch;
  const previousKey = process.env.AI_API_KEY;
  process.env.AI_API_KEY = 'test-key';
  const spoken = [];
  let finishReason = 'STOP';
  global.fetch = async (_url, options) => {
    const request = JSON.parse(options.body);
    spoken.push(request.contents[0].parts[0].text.split('Read exactly:\n')[1]);
    return {
      ok: true,
      text: async () => JSON.stringify({
        candidates: [{
          finishReason,
          content: { parts: [{ inlineData: {
            data: Buffer.alloc(48000).toString('base64'),
            mimeType: 'audio/L16;rate=24000',
          } }] },
        }],
      }),
    };
  };
  try {
    const text = 'अ'.repeat(2200);
    const response = await handler({ body: JSON.stringify({ text }) });
    assert.equal(response.statusCode, 200);
    assert.equal(spoken.join(''), text);
    assert.ok(spoken.every((chunk) => chunk.length <= 900));
    assert.equal(JSON.parse(response.body).durationMs, 3000);
    finishReason = 'MAX_TOKENS';
    const incomplete = await handler({ body: JSON.stringify({ text: 'अ' }) });
    assert.equal(incomplete.statusCode, 502);
  } finally {
    global.fetch = previousFetch;
    if (previousKey === undefined) delete process.env.AI_API_KEY;
    else process.env.AI_API_KEY = previousKey;
  }
});
