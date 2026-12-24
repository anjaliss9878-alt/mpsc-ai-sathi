/**
 * Shared helpers for the ₹99 Mission 24 Jan Cashfree checkout.
 *
 * Required env: FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY,
 * CASHFREE_CLIENT_ID, CASHFREE_CLIENT_SECRET, CASHFREE_ENV, CASHFREE_API_VERSION,
 * SITE_URL.
 */

const admin = require('firebase-admin');
const { json } = require('../../lib/cors');

const AMOUNT_INR = 99;
const BATCH_ID = 'mission-24-jan-99';

class PaymentError extends Error {
  constructor(statusCode, code, message, upstreamStatus) {
    super(message);
    this.statusCode = statusCode;
    this.code = code;
    this.upstreamStatus = upstreamStatus;
  }
}

function envValue(name) {
  const value = `${process.env[name] || ''}`.trim();
  if (
    (value.startsWith('"') && value.endsWith('"')) ||
    (value.startsWith("'") && value.endsWith("'"))
  ) {
    return value.slice(1, -1).trim();
  }
  return value;
}

function requireEnv(names) {
  if (names.some((name) => !envValue(name))) {
    throw new PaymentError(
      500, 'missing_env', 'Payment service is not configured. Contact support.',
    );
  }
}

function normalizePrivateKey(value) {
  return value.replace(/\\+r\\+n/g, '\n').replace(/\\+n/g, '\n').replace(/\r\n/g, '\n');
}

function paymentFailure(error, event, fallbackCode = 'payment_verification_failed') {
  const known = error instanceof PaymentError;
  const status = known ? error.statusCode : 500;
  const code = known ? error.code : fallbackCode;
  // Never log provider response bodies, credentials, tokens, or SDK errors.
  console.error('mission payment failed', code, status,
    known ? error.upstreamStatus || '' : '');
  return json(status, {
    error: code,
    code,
    message: known ? error.message : 'Payment service failed. Please retry or contact support.',
    ...(known && error.upstreamStatus ? { upstream_status: error.upstreamStatus } : {}),
  }, event);
}

function firebaseAdmin() {
  requireEnv(['FIREBASE_PROJECT_ID', 'FIREBASE_CLIENT_EMAIL', 'FIREBASE_PRIVATE_KEY']);
  if (!admin.apps.length) {
    let credential;
    try {
      credential = admin.credential.cert({
        projectId: envValue('FIREBASE_PROJECT_ID'),
        clientEmail: envValue('FIREBASE_CLIENT_EMAIL'),
        privateKey: normalizePrivateKey(envValue('FIREBASE_PRIVATE_KEY')),
      });
    } catch (error) {
      const raw = process.env.FIREBASE_PRIVATE_KEY || '';
      const trimmed = raw.trim();
      const errorName = error && error.name;
      console.error('firebase config diagnostic', {
        firebase_config_stage: 'cert',
        has_begin: raw.includes('-----BEGIN PRIVATE KEY-----'),
        has_end: raw.includes('-----END PRIVATE KEY-----'),
        has_double_escaped_nl: raw.includes('\\\\n'),
        has_escaped_nl: raw.includes('\\n'),
        has_real_nl: raw.includes('\n'),
        has_trailing_comma: trimmed.endsWith(','),
        has_outer_quote: /^["']|["']$/.test(trimmed),
        line_count: normalizePrivateKey(envValue('FIREBASE_PRIVATE_KEY')).split('\n').length,
        err_name: ['Error', 'TypeError', 'FirebaseAppError'].includes(errorName)
          ? errorName : 'other',
      });
      throw new PaymentError(
        500, 'firebase_config_error', 'Payment authentication is not configured correctly. Contact support.',
      );
    }
    try {
      admin.initializeApp({ credential });
    } catch (_) {
      console.error('firebase config diagnostic', { firebase_config_stage: 'initialize_app' });
      throw new PaymentError(
        500, 'firebase_config_error', 'Payment authentication is not configured correctly. Contact support.',
      );
    }
  }
  return admin;
}

function db() {
  return firebaseAdmin().firestore();
}

function cashfreeMode() {
  requireEnv(['CASHFREE_ENV']);
  const mode = envValue('CASHFREE_ENV').toLowerCase();
  if (mode !== 'production' && mode !== 'sandbox') {
    throw new PaymentError(500, 'invalid_env', 'Payment environment is invalid. Contact support.');
  }
  return mode;
}

function cashfreeBaseUrl() {
  return cashfreeMode() === 'production'
    ? 'https://api.cashfree.com'
    : 'https://sandbox.cashfree.com';
}

function cashfreeHeaders() {
  requireEnv(['CASHFREE_CLIENT_ID', 'CASHFREE_CLIENT_SECRET']);
  const version = envValue('CASHFREE_API_VERSION') || '2025-01-01';
  if (!/^\d{4}-\d{2}-\d{2}$/.test(version)) {
    throw new PaymentError(500, 'invalid_env', 'Payment API version is invalid. Contact support.');
  }
  return {
    'Content-Type': 'application/json',
    'x-client-id': envValue('CASHFREE_CLIENT_ID'),
    'x-client-secret': envValue('CASHFREE_CLIENT_SECRET'),
    // Cashfree docs list 2026-01-01 as the latest version; 2025-01-01 is the
    // fallback. Only fields common to both versions are used.
    'x-api-version': version,
  };
}

async function cashfreeRequest(method, path, body) {
  const url = `${cashfreeBaseUrl()}${path}`;
  const headers = cashfreeHeaders();
  let res;
  try {
    res = await fetch(url, {
      method,
      headers,
      body: body ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(20000),
    });
  } catch (_) {
    throw new PaymentError(502, 'cashfree_network_error', 'Could not reach Cashfree. Please retry.');
  }
  if (!res.ok) {
    throw new PaymentError(
      502, 'cashfree_api_error', 'Cashfree could not process the order. Contact support.',
      res.status,
    );
  }
  let data;
  try {
    data = await res.json();
  } catch (_) {
    throw new PaymentError(502, 'invalid_gateway_response', 'Cashfree returned an invalid response.');
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    throw new PaymentError(502, 'invalid_gateway_response', 'Cashfree returned an invalid response.');
  }
  return data;
}

// Mirrors kGroupCRevisionCourseId in lib/data/mpsc_group_c_revision_course.dart.
const REVISION_COURSE_ID = 'mpsc_group_c_revision_40_day';
const BATCH_START_DATE = '2026-12-23';

/**
 * Value for students/{uid}/revisionCourses/{id}.startedAt. The app stores a
 * local-midnight ISO string without zone (DateTime(y, m, d).toIso8601String()),
 * and "Day N" is today minus that date. Early buyers start on the batch date;
 * late buyers start on the payment day (IST).
 */
function enrollmentStartedAt(now = new Date()) {
  const istToday = new Date(now.getTime() + 330 * 60 * 1000)
    .toISOString()
    .slice(0, 10);
  const day = istToday > BATCH_START_DATE ? istToday : BATCH_START_DATE;
  return `${day}T00:00:00.000`;
}

function entitlementId(uid) {
  return `${uid}_${BATCH_ID}`;
}

function hasPaidOrLegacyStatus(data) {
  return !Object.hasOwn(data, 'status') || data.status === 'PAID';
}

function siteUrl() {
  const base = (envValue('SITE_URL') || envValue('URL')).replace(/\/+$/, '');
  if (!base) {
    throw new PaymentError(500, 'missing_env', 'Payment site URL is not configured. Contact support.');
  }
  try {
    const url = new URL(base);
    if (!['https:', 'http:'].includes(url.protocol) ||
        url.username || url.password || url.search || url.hash) {
      throw new Error('invalid site URL');
    }
  } catch (_) {
    throw new PaymentError(500, 'invalid_env', 'Payment site URL is invalid. Contact support.');
  }
  return base;
}

function validatePaymentConfig() {
  siteUrl();
  cashfreeMode();
  cashfreeHeaders();
}

function bearerToken(event) {
  const headers = event.headers || {};
  for (const [k, v] of Object.entries(headers)) {
    if (k.toLowerCase() === 'authorization') {
      const m = /^Bearer\s+(.+)$/i.exec(`${v || ''}`.trim());
      return m ? m[1].trim() : '';
    }
  }
  return '';
}

/** Returns { decoded } or { halt } (a ready 401 response). */
async function requireUser(event) {
  const token = bearerToken(event);
  if (!token) {
    return { halt: json(401, {
      error: 'firebase_auth_failed', code: 'firebase_auth_failed',
      message: 'Please log in again before paying.',
    }, event) };
  }
  let firebase;
  try {
    firebase = firebaseAdmin();
  } catch (error) {
    if (!(error instanceof PaymentError)) {
      console.error('firebase config diagnostic', { firebase_config_stage: 'other' });
    }
    return { halt: paymentFailure(error, event, 'firebase_config_error') };
  }
  let auth;
  try {
    auth = firebase.auth();
  } catch (error) {
    if (!(error instanceof PaymentError)) {
      console.error('firebase config diagnostic', { firebase_config_stage: 'auth' });
    }
    return { halt: paymentFailure(error, event, 'firebase_config_error') };
  }
  try {
    const decoded = await auth.verifyIdToken(token);
    return { decoded };
  } catch (error) {
    const unavailable = ![
      'auth/argument-error', 'auth/id-token-expired', 'auth/id-token-revoked',
      'auth/invalid-id-token', 'auth/invalid-argument', 'auth/user-disabled',
    ].includes(error.code);
    return { halt: paymentFailure(new PaymentError(
      unavailable ? 503 : 401,
      unavailable ? 'firebase_auth_unavailable' : 'firebase_auth_failed',
      unavailable
        ? 'Payment authentication is unavailable. Please retry or contact support.'
        : 'Your login could not be verified. Please log in again.',
    ), event) };
  }
}

/**
 * Idempotent: confirms the order is PAID for exactly ₹99 with Cashfree, then
 * atomically writes payments/{orderId} and entitlements/{uid}_mission-24-jan-99.
 * Returns { status, unlocked }.
 */
async function unlockOrderIfPaid(orderId) {
  const firestore = db();
  const paymentRef = firestore.collection('payments').doc(orderId);

  const existing = await paymentRef.get();
  if (!existing.exists) return { status: 'NOT_FOUND', unlocked: false };
  if (existing.data().unlocked === true) {
    return hasPaidOrLegacyStatus(existing.data())
      ? { status: 'PAID', unlocked: true }
      : { status: 'INVALID_PAYMENT', unlocked: false };
  }

  const order = await cashfreeRequest(
    'GET',
    `/pg/orders/${encodeURIComponent(orderId)}`,
  );
  const status = `${order.order_status || ''}`;
  if (status !== 'PAID') return { status, unlocked: false };
  if (
    Number(order.order_amount) !== AMOUNT_INR ||
    order.order_currency !== 'INR'
  ) {
    console.error('payment amount mismatch', orderId, order.order_amount);
    return { status: 'AMOUNT_MISMATCH', unlocked: false };
  }

  const FieldValue = firebaseAdmin().firestore.FieldValue;
  return firestore.runTransaction(async (tx) => {
    const snap = await tx.get(paymentRef);
    if (!snap.exists) return { status: 'NOT_FOUND', unlocked: false };
    const payment = snap.data();
    if (payment.unlocked === true) {
      return hasPaidOrLegacyStatus(payment)
        ? { status: 'PAID', unlocked: true }
        : { status: 'INVALID_PAYMENT', unlocked: false };
    }
    if (payment.amount !== AMOUNT_INR || payment.batchId !== BATCH_ID) {
      return { status: 'INVALID_PAYMENT', unlocked: false };
    }
    const uid = payment.uid;
    const enrollmentRef = firestore
      .collection('students')
      .doc(uid)
      .collection('revisionCourses')
      .doc(REVISION_COURSE_ID);
    // All reads must happen before the first write in a transaction.
    const enrollmentSnap = await tx.get(enrollmentRef);

    tx.set(
      paymentRef,
      {
        status: 'PAID',
        unlocked: true,
        paidAt: FieldValue.serverTimestamp(),
        cfOrderId: `${order.cf_order_id || ''}`,
      },
      { merge: true },
    );
    tx.set(firestore.collection('entitlements').doc(entitlementId(uid)), {
      uid,
      batchId: BATCH_ID,
      unlocked: true,
      status: 'PAID',
      orderId,
      paidAt: FieldValue.serverTimestamp(),
    });
    // An existing valid enrollment keeps its startedAt.
    const existing = enrollmentSnap.exists ? enrollmentSnap.data() : null;
    const hasValidStart = existing && typeof existing.startedAt === 'string' &&
      Number.isFinite(Date.parse(existing.startedAt));
    tx.set(
      enrollmentRef,
      {
        courseId: REVISION_COURSE_ID,
        ...(!hasValidStart ? { startedAt: enrollmentStartedAt() } : {}),
        status: 'PAID',
        updatedAt: new Date().toISOString(),
        paymentOrderId: orderId,
        source: 'cashfree-web',
      },
      { merge: true },
    );
    return { status: 'PAID', unlocked: true };
  });
}

module.exports = {
  PaymentError,
  envValue,
  normalizePrivateKey,
  paymentFailure,
  validatePaymentConfig,
  AMOUNT_INR,
  BATCH_ID,
  firebaseAdmin,
  db,
  cashfreeMode,
  cashfreeRequest,
  entitlementId,
  hasPaidOrLegacyStatus,
  enrollmentStartedAt,
  REVISION_COURSE_ID,
  siteUrl,
  requireUser,
  unlockOrderIfPaid,
};
