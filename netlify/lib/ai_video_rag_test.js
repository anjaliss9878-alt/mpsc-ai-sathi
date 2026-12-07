const test = require('node:test');
const assert = require('node:assert/strict');

const auth = require('./auth');
const gemini = require('./gemini');
auth.withAuth = async () => ({ halt: null });
let request;
let output;
gemini.generateContent = async (value) => {
  request = value;
  return output;
};
const { handler } = require('../functions/ai-lesson');

test('lesson sends structured excerpts to Gemini and rejects incomplete slides', async () => {
  const event = { body: JSON.stringify({
    topic: 'समानता',
    ragContext: [{ text: 'सर्वांना समानता', source: 'PDF', page: 2 }],
  }) };
  output = { title: 'समानता', slides: Array.from({ length: 4 }, (_, i) => ({
    title: 'अधिकार', narration: 'समानता आहे.',
    sceneType: i === 0 ? 'introduction' : 'mainExplanation',
  })) };
  const response = await handler(event);
  assert.equal(response.statusCode, 200);
  assert.match(request.userText, /"text":"सर्वांना समानता"/);
  assert.match(request.userText, /"page":2/);
  output = { slides: [{ title: '', narration: 'मजकूर' }] };
  assert.equal((await handler(event)).statusCode, 502);
  event.body = JSON.stringify({ topic: 'समानता', ragContext: [{ text: ' ' }] });
  assert.equal((await handler(event)).statusCode, 400);
});
