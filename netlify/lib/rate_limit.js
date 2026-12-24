const crypto = require('crypto');
const { json } = require('./cors');
const { db } = require('../functions/_lib/payments');

const REQUEST_LIMIT = 30;
const WINDOW_MS = 60 * 1000;

async function consumeRequest(uid, now = Date.now()) {
  const key = crypto.createHash('sha256').update(uid).digest('hex');
  const window = Math.floor(now / WINDOW_MS);
  const firestore = db();
  const ref = firestore.collection('apiRateLimits').doc(key);

  return firestore.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const data = snapshot.exists ? snapshot.data() : {};
    const count = data.window === window && Number.isSafeInteger(data.count)
      ? data.count
      : 0;
    if (count >= REQUEST_LIMIT) return false;
    transaction.set(ref, { window, count: count + 1 });
    return true;
  });
}

async function enforceRateLimit(uid, event) {
  try {
    if (await consumeRequest(uid)) return null;
    return json(429, { error: 'rate_limit_exceeded' }, event);
  } catch (error) {
    const code = typeof error.code === 'string' ? error.code : 'unavailable';
    console.error('AI rate limiter unavailable', code);
    return json(503, { error: 'rate_limiter_unavailable' }, event);
  }
}

module.exports = { enforceRateLimit, consumeRequest, REQUEST_LIMIT, WINDOW_MS };
