const crypto = require('crypto');
const { unlockOrderIfPaid, envValue, paymentFailure } = require('./_lib/payments');

function rawBody(event) {
  const body = event.body || '';
  return event.isBase64Encoded ? Buffer.from(body, 'base64').toString('utf8') : body;
}

function headerValue(event, name) {
  for (const [k, v] of Object.entries(event.headers || {})) {
    if (k.toLowerCase() === name) return `${v || ''}`;
  }
  return '';
}

/** Cashfree: base64(HMAC-SHA256(timestamp + rawBody, clientSecret)). */
function signatureValid(event, body) {
  const signature = headerValue(event, 'x-webhook-signature');
  const timestamp = headerValue(event, 'x-webhook-timestamp');
  const secret = envValue('CASHFREE_CLIENT_SECRET');
  if (!signature || !timestamp || !secret) return false;
  const expected = crypto
    .createHmac('sha256', secret)
    .update(timestamp + body)
    .digest('base64');
  const a = Buffer.from(expected);
  const b = Buffer.from(signature);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

exports.handler = async (event) => {
  if (event.httpMethod !== 'POST') return { statusCode: 405, body: '' };

  const body = rawBody(event);
  if (!signatureValid(event, body)) return { statusCode: 401, body: '' };

  let orderId = '';
  try {
    const payload = JSON.parse(body);
    orderId = `${(payload.data && payload.data.order && payload.data.order.order_id) || ''}`;
  } catch (_) {
    return { statusCode: 400, body: '' };
  }
  // Cashfree's dashboard "test" ping and unrelated events carry no known order.
  if (!orderId) return { statusCode: 200, body: 'OK' };

  try {
    // Unlocking re-checks the order with Cashfree server-side, so the webhook
    // body itself is never trusted for status or amount.
    await unlockOrderIfPaid(orderId);
    return { statusCode: 200, body: 'OK' };
  } catch (e) {
    // Non-2xx makes Cashfree retry the webhook.
    const failure = paymentFailure(e, event);
    return { statusCode: failure.statusCode, body: '' };
  }
};

exports.signatureValid = signatureValid;
