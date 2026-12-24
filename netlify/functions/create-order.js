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
  hasPaidOrLegacyStatus,
  siteUrl,
  requireUser,
  validatePaymentConfig,
  PaymentError,
  paymentFailure,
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
  const { uid, email: tokenEmail, phone_number: tokenPhone } = gated.decoded;
  const email = typeof tokenEmail === 'string' ? tokenEmail.trim() : '';

  try {
    validatePaymentConfig();
    const base = siteUrl();

    let body = {};
    try {
      body = JSON.parse(event.body || '{}');
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return json(400, { error: 'invalid request' }, event);
      }
    } catch (_) {
      return json(400, { error: 'invalid request' }, event);
    }

    const firestore = db();
    const entitlement = await firestore
      .collection('entitlements')
      .doc(entitlementId(uid))
      .get();
    if (entitlement.exists && entitlement.data().unlocked === true) {
      const data = entitlement.data();
      if (data.uid !== uid || data.batchId !== BATCH_ID || !hasPaidOrLegacyStatus(data)) {
        throw new PaymentError(500, 'invalid_entitlement', 'Payment access could not be verified. Contact support.');
      }
      return json(409, { error: 'already enrolled' }, event);
    }

    let phone = normalizePhone(body.phone) || normalizePhone(tokenPhone);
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
    if (email && !email.toLowerCase().endsWith('@mpscaisaarthi.app')) {
      customer.customer_email = email;
    }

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
      throw new PaymentError(
        502, 'invalid_gateway_response', 'Cashfree returned no checkout session. Please retry.',
      );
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
    return paymentFailure(e, event, 'order_creation_failed');
  }
};

exports.normalizePhone = normalizePhone;
