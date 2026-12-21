const crypto = require('crypto');
const { json, optionsResponse } = require('../lib/cors');
const {
  AMOUNT_INR,
  BATCH_ID,
  firebaseAdmin,
  db,
  cashfreeMode,
  cashfreeRequest,
  entitlementId,
  siteUrl,
  requireUser,
} = require('./_lib/payments');

/** Normalizes +91/91/0 prefixes; returns a 10-digit Indian mobile or ''. */
function normalizePhone(raw) {
  let digits = `${raw || ''}`.replace(/\D/g, '');
  if (digits.length === 12 && digits.startsWith('91')) digits = digits.slice(2);
  if (digits.length === 11 && digits.startsWith('0')) digits = digits.slice(1);
  return /^[6-9]\d{9}$/.test(digits) ? digits : '';
}

exports.handler = async (event) => {
  if (event.httpMethod === 'OPTIONS') return optionsResponse(event);
  if (event.httpMethod !== 'POST') {
    return json(405, { error: 'method not allowed' }, event);
  }

  const gated = await requireUser(event);
  if (gated.halt) return gated.halt;
  const { uid, email } = gated.decoded;

  try {
    const base = siteUrl();
    if (!base) return json(500, { error: 'server not configured' }, event);

    let body = {};
    try {
      body = JSON.parse(event.body || '{}');
    } catch (_) {
      return json(400, { error: 'invalid request' }, event);
    }

    const firestore = db();
    const entitlement = await firestore
      .collection('entitlements')
      .doc(entitlementId(uid))
      .get();
    if (entitlement.exists && entitlement.data().unlocked === true) {
      return json(409, { error: 'already enrolled' }, event);
    }

    let phone = normalizePhone(body.phone);
    if (!phone) {
      const profile = await firestore.collection('students').doc(uid).get();
      phone = normalizePhone(profile.exists ? profile.data().mobile : '');
    }
    if (!phone) {
      return json(400, { error: 'valid 10-digit phone required' }, event);
    }

    const orderId = `m24_${Date.now().toString(36)}_${crypto
      .randomBytes(6)
      .toString('hex')}`;

    await firestore.collection('payments').doc(orderId).set({
      uid,
      email: email || '',
      phone,
      amount: AMOUNT_INR,
      batchId: BATCH_ID,
      status: 'PENDING',
      unlocked: false,
      createdAt: firebaseAdmin().firestore.FieldValue.serverTimestamp(),
    });

    const customer = {
      customer_id: uid.replace(/[^a-zA-Z0-9_-]/g, '').slice(0, 50) || 'student',
      customer_phone: phone,
    };
    if (email) customer.customer_email = email;

    const order = await cashfreeRequest('POST', '/pg/orders', {
      order_id: orderId,
      order_amount: AMOUNT_INR,
      order_currency: 'INR',
      customer_details: customer,
      order_note: 'Mission 24 Jan: 30-Days Smart Revision',
      order_meta: {
        return_url: `${base}/?order_id={order_id}`,
        notify_url: `${base}/.netlify/functions/cashfree-webhook`,
      },
    });

    if (!order.payment_session_id) {
      throw new Error('Cashfree returned no payment_session_id');
    }
    return json(
      200,
      {
        order_id: orderId,
        payment_session_id: order.payment_session_id,
        mode: cashfreeMode(),
      },
      event,
    );
  } catch (e) {
    console.error('create-order failed', e.message, e.cashfreeBody || '');
    return json(500, { error: 'could not create order' }, event);
  }
};

exports.normalizePhone = normalizePhone;
