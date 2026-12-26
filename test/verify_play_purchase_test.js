const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { test } = require('node:test');

function fixture() {
  const docs = new Map();
  const calls = [];
  const env = {
    GOOGLE_PLAY_CLIENT_EMAIL: 'test@example.invalid',
    GOOGLE_PLAY_PRIVATE_KEY: 'test-key',
  };
  let uid = 'student-a';
  let state = 0;
  let acknowledged = 0;
  let failAck = false;
  let accountId = require('node:crypto').createHash('sha256').update('student-a').digest('hex');
  const ref = (name) => ({
    path: name,
    collection: (child) => ({ doc: (id) => ref(`${name}/${child}/${id}`) }),
  });
  const firestore = {
    collection: (name) => ({ doc: (id) => ref(`${name}/${id}`) }),
    runTransaction: async (run) => {
      const writes = [];
      const result = await run({
        get: async (doc) => ({
          exists: docs.has(doc.path),
          data: () => docs.get(doc.path),
        }),
        set: (doc, value, options) => writes.push({ doc, value, options }),
      });
      for (const { doc, value, options } of writes) {
        const old = docs.get(doc.path) || {};
        for (const [key, field] of Object.entries(value)) {
          if (field && field.arrayUnion) {
            value[key] = [...new Set([...(old[key] || []), ...field.arrayUnion])];
          }
        }
        docs.set(doc.path, options?.merge
          ? { ...old, ...value }
          : value);
      }
      return result;
    },
  };
  const admin = { firestore: { FieldValue: {
    serverTimestamp: () => 'server-time',
    arrayUnion: (...values) => ({ arrayUnion: values }),
  } } };
  const deps = {
    crypto: require('node:crypto'),
    'google-auth-library': { JWT: class {
      async getAccessToken() { return { token: 'mock-access' }; }
    } },
    '../lib/auth': { withAuth: async () => ({ user: { uid } }) },
    '../lib/cors': { json: (statusCode, body) => ({ statusCode, body: JSON.stringify(body) }) },
    './_lib/payments': {
      db: () => firestore, firebaseAdmin: () => admin,
      BATCH_ID: 'mission-24-jan-99', REVISION_COURSE_ID: 'mpsc_group_c_revision_40_day',
      enrollmentStartedAt: () => '2026-12-23T00:00:00.000',
    },
  };
  const module = { exports: {} };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '..', 'netlify', 'functions',
    'verify-play-purchase.js'), 'utf8'), {
    module, exports: module.exports, require: (name) => deps[name],
    process: { env }, AbortSignal, console,
    fetch: async (url, options) => {
      calls.push({ url, method: options.method });
      if (options.method === 'POST' && failAck) return { ok: false, status: 503 };
      return {
        ok: true, status: 200,
        json: async () => ({
          purchaseState: state, acknowledgementState: acknowledged,
          orderId: 'GPA.test', obfuscatedExternalAccountId: accountId,
        }),
      };
    },
  });
  const call = (body = {}) => module.exports.handler({
    httpMethod: 'POST',
    body: JSON.stringify({ productId: 'mpsc_group_c_prelims_2027', purchaseToken: 'test-token', ...body }),
  });
  return {
    docs, calls, env, call,
    setUid: (value) => { uid = value; },
    setState: (value) => { state = value; },
    setAcknowledged: (value) => { acknowledged = value; },
    setFailAck: (value) => { failAck = value; },
    setAccountId: (value) => { accountId = value; },
  };
}

test('rejects wrong product and missing configuration before contacting Play', async () => {
  const f = fixture();
  assert.equal((await f.call({ productId: 'other' })).statusCode, 400);
  f.env.GOOGLE_PLAY_PRIVATE_KEY = '';
  assert.equal((await f.call()).statusCode, 500);
  assert.equal(f.calls.length, 0);
});

test('rejects pending and canceled purchases before writing anything', async () => {
  for (const state of [1, 2]) {
    const f = fixture();
    f.setState(state);
    assert.equal((await f.call()).statusCode, 403);
    assert.equal(f.docs.size, 0);
  }
});

test('requires a verified account for an unbound token', async () => {
  const f = fixture();
  f.setAccountId(null);
  assert.equal((await f.call()).statusCode, 403);
  assert.equal(f.docs.size, 0);
});

test('binds a token to one user and grants matching enrollment idempotently', async () => {
  const f = fixture();
  f.docs.set('users/student-a', { activeCourses: ['another-course'], name: 'Student' });
  assert.equal((await f.call()).statusCode, 200);
  const tokenPath = [...f.docs.keys()].find((key) => key.startsWith('playPurchaseTokens/'));
  const orderId = f.docs.get(tokenPath).orderId;
  assert.deepEqual(JSON.parse(JSON.stringify(f.docs.get(`entitlements/student-a_mission-24-jan-99`))), {
    uid: 'student-a', batchId: 'mission-24-jan-99', unlocked: true,
    status: 'PAID', orderId, paidAt: 'server-time',
    courseId: 'mpsc_group_c_revision_40_day', isPurchased: true,
    purchaseToken: 'test-token', playOrderId: 'GPA.test', purchasedAt: 'server-time',
  });
  assert.equal(f.docs.get('students/student-a/revisionCourses/mpsc_group_c_revision_40_day').source, 'google_play');
  assert.equal(f.docs.get(`payments/${orderId}`).playOrderId, 'GPA.test');
  assert.equal(f.docs.get('students/student-a/revisionCourses/mpsc_group_c_revision_40_day').purchaseToken, 'test-token');
  assert.deepEqual(JSON.parse(JSON.stringify(f.docs.get('users/student-a'))), {
    activeCourses: ['another-course', 'mpsc_group_c_prelims_2027'],
    name: 'Student',
    hasGroupCCourse: true,
  });
  assert.deepEqual(JSON.parse(JSON.stringify(f.docs.get('users/student-a/entitlements/mpsc_group_c_prelims_2027'))), {
    uid: 'student-a', productId: 'mpsc_group_c_prelims_2027',
    status: 'PAID', unlocked: true, purchasedAt: 'server-time',
  });
  f.docs.delete('users/student-a/entitlements/mpsc_group_c_prelims_2027');
  f.setAcknowledged(1);
  assert.equal((await f.call()).statusCode, 200);
  assert.equal(f.docs.get('users/student-a/entitlements/mpsc_group_c_prelims_2027').unlocked, true);
  assert.deepEqual(Array.from(f.docs.get('users/student-a').activeCourses), [
    'another-course', 'mpsc_group_c_prelims_2027',
  ]);
  f.setUid('student-b');
  assert.equal((await f.call()).statusCode, 403);
  assert.equal(f.docs.has('entitlements/student-b_mission-24-jan-99'), false);
});

test('acknowledgment failure reserves ownership but does not unlock', async () => {
  const f = fixture();
  f.setFailAck(true);
  assert.equal((await f.call()).statusCode, 503);
  assert.equal(f.docs.has('entitlements/student-a_mission-24-jan-99'), false);
  assert.equal(f.docs.has('users/student-a'), false);
  assert.equal(f.docs.has('users/student-a/entitlements/mpsc_group_c_prelims_2027'), false);
  f.setUid('student-b');
  assert.equal((await f.call()).statusCode, 403);
  f.setUid('student-a');
  f.setFailAck(false);
  assert.equal((await f.call()).statusCode, 200);
});

test('preserves an existing course start date', async () => {
  const f = fixture();
  const path = 'students/student-a/revisionCourses/mpsc_group_c_revision_40_day';
  f.docs.set(path, { startedAt: '2026-12-25T00:00:00.000' });
  assert.equal((await f.call()).statusCode, 200);
  assert.equal(f.docs.get(path).startedAt, '2026-12-25T00:00:00.000');
  assert.equal(f.docs.get(path).status, 'PAID');
});

test('restore repairs legacy records without resetting purchase date or user data', async () => {
  const f = fixture();
  assert.equal((await f.call()).statusCode, 200);
  const entitlementPath = 'entitlements/student-a_mission-24-jan-99';
  const enrollmentPath = 'students/student-a/revisionCourses/mpsc_group_c_revision_40_day';
  const original = f.docs.get(entitlementPath);
  f.docs.set(entitlementPath, {
    uid: original.uid, batchId: original.batchId, status: 'PAID', unlocked: true,
    orderId: original.orderId, paidAt: 'original-purchase-date', supportNote: 'keep',
  });
  f.docs.set(enrollmentPath, { startedAt: '2026-12-23T00:00:00.000', completedDays: [1, 2] });
  const mistakePath = 'students/student-a/mistakeBook/question';
  f.docs.set(mistakePath, { mistakeCount: 3 });
  f.setAcknowledged(1);

  assert.equal((await f.call({ orderId: 'untrusted-client-order' })).statusCode, 200);
  assert.equal(f.docs.get(entitlementPath).purchasedAt, 'original-purchase-date');
  assert.equal(f.docs.get(entitlementPath).supportNote, 'keep');
  assert.equal(f.docs.get(entitlementPath).playOrderId, 'GPA.test');
  assert.equal(f.docs.get(entitlementPath).orderId, original.orderId);
  assert.equal(f.docs.get(enrollmentPath).startedAt, '2026-12-23T00:00:00.000');
  assert.deepEqual(f.docs.get(enrollmentPath).completedDays, [1, 2]);
  assert.equal(f.docs.get(mistakePath).mistakeCount, 3);
  assert.equal((await f.call()).statusCode, 200);
  assert.equal(f.docs.get(entitlementPath).purchasedAt, 'original-purchase-date');
});
