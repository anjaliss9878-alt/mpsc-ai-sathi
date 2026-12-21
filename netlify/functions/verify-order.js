const { json, optionsResponse } = require('../lib/cors');
const {
  db,
  entitlementId,
  requireUser,
  unlockOrderIfPaid,
} = require('./_lib/payments');

exports.handler = async (event) => {
  if (event.httpMethod === 'OPTIONS') return optionsResponse(event);
  if (event.httpMethod !== 'GET' && event.httpMethod !== 'POST') {
    return json(405, { error: 'method not allowed' }, event);
  }

  const gated = await requireUser(event);
  if (gated.halt) return gated.halt;
  const { uid } = gated.decoded;

  try {
    let orderId = `${(event.queryStringParameters || {}).order_id || ''}`.trim();
    if (!orderId && event.httpMethod === 'POST') {
      try {
        orderId = `${JSON.parse(event.body || '{}').order_id || ''}`.trim();
      } catch (_) {
        return json(400, { error: 'invalid request' }, event);
      }
    }

    if (!orderId) {
      const entitlement = await db()
        .collection('entitlements')
        .doc(entitlementId(uid))
        .get();
      const unlocked = entitlement.exists && entitlement.data().unlocked === true;
      return json(200, { status: unlocked ? 'PAID' : 'NONE', unlocked }, event);
    }

    if (!/^[A-Za-z0-9_-]{1,50}$/.test(orderId)) {
      return json(400, { error: 'invalid order_id' }, event);
    }

    const payment = await db().collection('payments').doc(orderId).get();
    // Same response for missing and foreign orders so ids can't be probed.
    if (!payment.exists || payment.data().uid !== uid) {
      return json(404, { error: 'order not found' }, event);
    }
    if (payment.data().unlocked === true) {
      return json(200, { status: 'PAID', unlocked: true }, event);
    }

    const result = await unlockOrderIfPaid(orderId);
    return json(200, { status: result.status, unlocked: result.unlocked }, event);
  } catch (e) {
    console.error('verify-order failed', e.message);
    return json(500, { error: 'could not verify payment' }, event);
  }
};
