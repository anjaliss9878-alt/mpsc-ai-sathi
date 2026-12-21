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

function firebaseAdmin() {
  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert({
        projectId: process.env.FIREBASE_PROJECT_ID,
        clientEmail: process.env.FIREBASE_CLIENT_EMAIL,
        privateKey: `${process.env.FIREBASE_PRIVATE_KEY || ''}`.replace(
          /\\n/g,
          '\n',
        ),
      }),
    });
  }
  return admin;
}

function db() {
  return firebaseAdmin().firestore();
}

function cashfreeMode() {
  return process.env.CASHFREE_ENV === 'production' ? 'production' : 'sandbox';
}

function cashfreeBaseUrl() {
  return cashfreeMode() === 'production'
    ? 'https://api.cashfree.com'
    : 'https://sandbox.cashfree.com';
}

function cashfreeHeaders() {
  return {
    'Content-Type': 'application/json',
    'x-client-id': process.env.CASHFREE_CLIENT_ID || '',
    'x-client-secret': process.env.CASHFREE_CLIENT_SECRET || '',
    // Cashfree docs list 2026-01-01 as the latest version; 2025-01-01 is the
    // fallback. Only fields common to both versions are used.
    'x-api-version': process.env.CASHFREE_API_VERSION || '2025-01-01',
  };
}

async function cashfreeRequest(method, path, body) {
  const res = await fetch(`${cashfreeBaseUrl()}${path}`, {
    method,
    headers: cashfreeHeaders(),
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = new Error(`Cashfree ${method} ${path} failed (${res.status})`);
    err.cashfreeStatus = res.status;
    err.cashfreeBody = data;
    throw err;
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

function siteUrl() {
  return `${process.env.SITE_URL || process.env.URL || ''}`
    .trim()
    .replace(/\/+$/, '');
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
  if (!token) return { halt: json(401, { error: 'unauthorized' }, event) };
  try {
    const decoded = await firebaseAdmin().auth().verifyIdToken(token);
    return { decoded };
  } catch (_) {
    return { halt: json(401, { error: 'unauthorized' }, event) };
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
    return { status: 'PAID', unlocked: true };
  }

  const order = await cashfreeRequest(
    'GET',
    `/pg/orders/${encodeURIComponent(orderId)}`,
  );
  const status = `${order.order_status || ''}`;
  if (status !== 'PAID') return { status, unlocked: false };
  if (
    Number(order.order_amount) !== AMOUNT_INR ||
    (order.order_currency && order.order_currency !== 'INR')
  ) {
    console.error('payment amount mismatch', orderId, order.order_amount);
    return { status: 'AMOUNT_MISMATCH', unlocked: false };
  }

  const FieldValue = firebaseAdmin().firestore.FieldValue;
  return firestore.runTransaction(async (tx) => {
    const snap = await tx.get(paymentRef);
    if (!snap.exists) return { status: 'NOT_FOUND', unlocked: false };
    const payment = snap.data();
    if (payment.unlocked === true) return { status: 'PAID', unlocked: true };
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
      orderId,
      paidAt: FieldValue.serverTimestamp(),
    });
    // Unlocks the course in the app. An existing valid enrollment keeps its
    // startedAt untouched. Extra fields are ignored by the Dart parser, which
    // only reads `startedAt`.
    const existing = enrollmentSnap.exists ? enrollmentSnap.data() : null;
    if (!existing || typeof existing.startedAt !== 'string') {
      tx.set(
        enrollmentRef,
        {
          courseId: REVISION_COURSE_ID,
          startedAt: enrollmentStartedAt(),
          updatedAt: new Date().toISOString(),
          paymentOrderId: orderId,
          source: 'cashfree-web',
        },
        { merge: true },
      );
    }
    return { status: 'PAID', unlocked: true };
  });
}

module.exports = {
  AMOUNT_INR,
  BATCH_ID,
  firebaseAdmin,
  db,
  cashfreeMode,
  cashfreeRequest,
  entitlementId,
  enrollmentStartedAt,
  REVISION_COURSE_ID,
  siteUrl,
  requireUser,
  unlockOrderIfPaid,
};
