const crypto = require('crypto');
const { JWT } = require('google-auth-library');
const { withAuth } = require('../lib/auth');
const { json } = require('../lib/cors');
const {
  db, firebaseAdmin, BATCH_ID, REVISION_COURSE_ID, enrollmentStartedAt,
  envValue, normalizePrivateKey,
} = require('./_lib/payments');

const PRODUCT_ID = 'mpsc_group_c_prelims_2027';
const DEFAULT_PACKAGE = 'com.mpscaisaarthi.app';
const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';

class PlayError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function credentials() {
  let email = (process.env.GOOGLE_PLAY_CLIENT_EMAIL || '').trim();
  let key = (process.env.GOOGLE_PLAY_PRIVATE_KEY || '').trim();
  const raw = (process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON || '').trim();
  if (raw) {
    try {
      const account = JSON.parse(raw);
      email = typeof account.client_email === 'string' ? account.client_email.trim() : '';
      key = typeof account.private_key === 'string' ? account.private_key.trim() : '';
    } catch (_) {
      throw new PlayError(500, 'play_config_invalid', 'Play billing configuration is invalid.');
    }
  } else if (!email && !key && (process.env.FIREBASE_CLIENT_EMAIL || process.env.FIREBASE_PRIVATE_KEY)) {
    email = envValue('FIREBASE_CLIENT_EMAIL');
    key = normalizePrivateKey(envValue('FIREBASE_PRIVATE_KEY'));
  }
  if (!email || !key) {
    throw new PlayError(500, 'play_config_missing', 'Play billing is not configured.');
  }
  return { email, key: key.replace(/\\n/g, '\n') };
}

async function playAccessToken() {
  try {
    const client = new JWT({ ...credentials(), scopes: [SCOPE] });
    const result = await client.getAccessToken();
    if (!result.token) throw new Error('No access token');
    return result.token;
  } catch (error) {
    if (error instanceof PlayError) throw error;
    throw new PlayError(503, 'play_auth_unavailable', 'Play verification is temporarily unavailable.');
  }
}

async function playRequest(url, method, accessToken) {
  let response;
  try {
    response = await fetch(url, {
      method,
      headers: { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json' },
      ...(method === 'POST' ? { body: '{}' } : {}),
      signal: AbortSignal.timeout(20000),
    });
  } catch (_) {
    throw new PlayError(503, 'play_unavailable', 'Play verification is temporarily unavailable.');
  }
  if (!response.ok) {
    if (method === 'GET' && [400, 404, 410].includes(response.status)) {
      throw new PlayError(400, 'invalid_purchase', 'The Play purchase could not be verified.');
    }
    throw new PlayError(503, 'play_unavailable', 'Play verification is temporarily unavailable.');
  }
  if (method === 'POST') return null;
  try {
    return await response.json();
  } catch (_) {
    throw new PlayError(503, 'play_invalid_response', 'Play verification is temporarily unavailable.');
  }
}

async function reserveToken(firestore, tokenRef, uid, orderId, accountMatches) {
  await firestore.runTransaction(async (tx) => {
    const snapshot = await tx.get(tokenRef);
    if (snapshot.exists && snapshot.data().uid !== uid) {
      throw new PlayError(409, 'purchase_already_bound', 'This Play purchase belongs to another account.');
    }
    if (!snapshot.exists && !accountMatches) {
      throw new PlayError(403, 'purchase_account_unverified', 'This Play purchase cannot be linked to this account.');
    }
    if (!snapshot.exists) {
      tx.set(tokenRef, { uid, productId: PRODUCT_ID, orderId, status: 'PENDING' });
    }
  });
}

async function grantPurchase(firestore, tokenRef, uid, orderId, playOrderId, purchaseToken) {
  const enrollmentRef = firestore.collection('students').doc(uid)
    .collection('revisionCourses').doc(REVISION_COURSE_ID);
  const entitlementRef = firestore.collection('entitlements').doc(`${uid}_${BATCH_ID}`);
  const userRef = firestore.collection('users').doc(uid);
  const userEntitlementRef = userRef.collection('entitlements').doc(PRODUCT_ID);
  const paymentRef = firestore.collection('payments').doc(orderId);
  const timestamp = firebaseAdmin().firestore.FieldValue.serverTimestamp();

  await firestore.runTransaction(async (tx) => {
    const tokenSnap = await tx.get(tokenRef);
    const enrollmentSnap = await tx.get(enrollmentRef);
    const entitlementSnap = await tx.get(entitlementRef);
    if (!tokenSnap.exists || tokenSnap.data().uid !== uid) {
      throw new PlayError(409, 'purchase_already_bound', 'This Play purchase belongs to another account.');
    }
    const enrollment = enrollmentSnap.exists ? enrollmentSnap.data() : null;
    const hasStart = enrollment && typeof enrollment.startedAt === 'string' &&
      Number.isFinite(Date.parse(enrollment.startedAt));
    const entitlement = entitlementSnap.exists ? entitlementSnap.data() : null;
    const purchasedAt = entitlement?.purchasedAt || entitlement?.paidAt || timestamp;
    tx.set(userRef, {
      hasGroupCCourse: true,
      activeCourses: firebaseAdmin().firestore.FieldValue.arrayUnion(PRODUCT_ID),
    }, { merge: true });
    tx.set(userEntitlementRef, {
      uid, productId: PRODUCT_ID, status: 'PAID', unlocked: true, purchasedAt,
    }, { merge: true });
    if (tokenSnap.data().status === 'PAID' && hasStart &&
        enrollment.status === 'PAID' && enrollment.isPurchased === true &&
        enrollment.purchaseToken === purchaseToken &&
        entitlement && entitlement.uid === uid && entitlement.batchId === BATCH_ID &&
        entitlement.status === 'PAID' && entitlement.unlocked === true &&
        entitlement.courseId === REVISION_COURSE_ID && entitlement.isPurchased === true &&
        entitlement.purchaseToken === purchaseToken && entitlement.purchasedAt) return;
    const purchaseFields = {
      courseId: REVISION_COURSE_ID, isPurchased: true, purchaseToken, orderId,
      playOrderId, purchasedAt,
    };
    tx.set(tokenRef, { uid, productId: PRODUCT_ID, orderId, status: 'PAID' });
    tx.set(entitlementRef, {
      ...purchaseFields,
      uid, batchId: BATCH_ID, unlocked: true, status: 'PAID', orderId,
      paidAt: entitlement?.paidAt || purchasedAt,
    }, { merge: true });
    tx.set(enrollmentRef, {
      ...purchaseFields,
      ...(!hasStart ? { startedAt: enrollmentStartedAt() } : {}),
      status: 'PAID', updatedAt: new Date().toISOString(),
      paymentOrderId: orderId, source: 'google_play',
    }, { merge: true });
    tx.set(paymentRef, {
      ...purchaseFields, uid, batchId: BATCH_ID,
      provider: 'google_play', status: 'PAID', unlocked: true, paidAt: purchasedAt,
      productId: PRODUCT_ID, amountInr: 99,
    });
  });
}

exports.handler = async (event) => {
  const gated = await withAuth(event);
  if (gated.halt) return gated.halt;
  try {
    let body;
    try {
      body = JSON.parse(event.body || '{}');
    } catch (_) {
      throw new PlayError(400, 'invalid_request', 'Invalid purchase request.');
    }
    if (!body || body.productId !== PRODUCT_ID ||
        typeof body.purchaseToken !== 'string' ||
        !body.purchaseToken.trim() || body.purchaseToken.length > 4096) {
      throw new PlayError(400, 'invalid_request', 'Invalid purchase request.');
    }
    const token = body.purchaseToken.trim();
    const hash = crypto.createHash('sha256').update(token).digest('hex');
    const orderId = `play_${hash.slice(0, 40)}`;
    const packageName = (process.env.GOOGLE_PLAY_PACKAGE_NAME || DEFAULT_PACKAGE).trim();
    if (packageName !== DEFAULT_PACKAGE) {
      throw new PlayError(500, 'play_config_invalid', 'Play billing configuration is invalid.');
    }
    const accessToken = await playAccessToken();
    const base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' +
      `${encodeURIComponent(packageName)}/purchases/products/${encodeURIComponent(PRODUCT_ID)}` +
      `/tokens/${encodeURIComponent(token)}`;
    const purchase = await playRequest(base, 'GET', accessToken);
    if (!purchase || purchase.purchaseState !== 0) {
      throw new PlayError(403, 'purchase_not_completed', 'The Play purchase is not completed.');
    }
    const accountHash = crypto.createHash('sha256').update(gated.user.uid).digest('hex');
    if (purchase.obfuscatedExternalAccountId &&
        purchase.obfuscatedExternalAccountId !== accountHash) {
      throw new PlayError(403, 'purchase_account_mismatch', 'This Play purchase belongs to another account.');
    }
    if (![0, 1].includes(purchase.acknowledgementState)) {
      throw new PlayError(503, 'play_invalid_response', 'Play verification is temporarily unavailable.');
    }
    const firestore = db();
    const tokenRef = firestore.collection('playPurchaseTokens').doc(hash);
    await reserveToken(firestore, tokenRef, gated.user.uid, orderId,
      purchase.obfuscatedExternalAccountId === accountHash);
    if (purchase.acknowledgementState === 0) {
      await playRequest(`${base}:acknowledge`, 'POST', accessToken);
    }
    await grantPurchase(firestore, tokenRef, gated.user.uid, orderId,
      typeof purchase.orderId === 'string' ? purchase.orderId : '', token);
    return json(200, { status: 'PAID', unlocked: true, orderId }, event);
  } catch (error) {
    if (error instanceof PlayError) {
      return json(error.status, { error: error.code, message: error.message }, event);
    }
    console.error('Play purchase verification failed');
    return json(503, { error: 'verification_unavailable', message: 'Please retry purchase verification.' }, event);
  }
};
