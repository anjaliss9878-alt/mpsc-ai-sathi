const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { test } = require('node:test');

const functions = path.join(__dirname, '..', 'netlify', 'functions');
const cors = {
  json: (statusCode, body) => ({ statusCode, body: JSON.stringify(body) }),
  optionsResponse: () => ({ statusCode: 204 }),
};

function load(file, dependencies, globals = {}) {
  const module = { exports: {} };
  vm.runInNewContext(fs.readFileSync(path.join(functions, file), 'utf8'), {
    module,
    exports: module.exports,
    require: (name) => {
      if (Object.hasOwn(dependencies, name)) return dependencies[name];
      throw new Error(`Unexpected dependency: ${name}`);
    },
    URL,
    AbortSignal,
    Buffer,
    ...globals,
  }, { filename: file });
  return module.exports;
}

function fixture(overrides = {}) {
  const env = {
    FIREBASE_PROJECT_ID: 'test-project',
    FIREBASE_CLIENT_EMAIL: 'service@example.invalid',
    FIREBASE_PRIVATE_KEY: 'test-only-not-a-real-key',
    CASHFREE_CLIENT_ID: 'test-only-id',
    CASHFREE_CLIENT_SECRET: 'test-only-not-a-secret',
    CASHFREE_ENV: 'sandbox',
    CASHFREE_API_VERSION: '2025-01-01',
    SITE_URL: 'https://example.com/',
    ...overrides,
  };
  const calls = [];
  const writes = [];
  const logs = [];
  let tokenError;
  let initializationError;
  let initializeAppError;
  let authError;
  let otherError;
  let providerStatus = 200;
  const decoded = { uid: 'student-test', phone_number: '+919876543210' };
  const firestore = () => ({
    collection: (collection) => ({
      doc: (id) => ({
        get: async () => ({ exists: false }),
        set: async (data) => writes.push({ collection, id, data }),
      }),
    }),
  });
  firestore.FieldValue = { serverTimestamp: () => 'server-time' };
  const apps = [];
  const admin = {
    get apps() {
      if (otherError) throw otherError;
      return apps;
    },
    credential: { cert: (value) => {
      if (initializationError) throw initializationError;
      calls.push({ credential: value });
      return {};
    } },
    initializeApp: () => {
      if (initializeAppError) throw initializeAppError;
      apps.push({});
    },
    auth: () => {
      if (authError) throw authError;
      return { verifyIdToken: async () => {
        if (tokenError) throw tokenError;
        return decoded;
      } };
    },
    firestore,
  };
  const payments = load(path.join('_lib', 'payments.js'), {
    'firebase-admin': admin,
    '../../lib/cors': cors,
  }, {
    process: { env },
    console: { error: (...args) => logs.push(args) },
    fetch: async (url, options) => {
      calls.push({ url, options });
      return {
        ok: providerStatus === 200,
        status: providerStatus,
        json: async () => ({ payment_session_id: 'test-session' }),
      };
    },
  });
  const createOrder = load('create-order.js', {
    crypto: require('node:crypto'),
    '../lib/cors': cors,
    './_lib/payments': payments,
  }).handler;
  const verifyOrder = load('verify-order.js', {
    '../lib/cors': cors,
    './_lib/payments': payments,
  }).handler;
  const webhook = load('cashfree-webhook.js', {
    crypto: require('node:crypto'),
    './_lib/payments': payments,
  }).handler;
  return {
    payments, createOrder, verifyOrder, webhook, calls, writes, logs, decoded,
    setTokenError: (error) => { tokenError = error; },
    setInitializationError: (error) => { initializationError = error; },
    setInitializeAppError: (error) => { initializeAppError = error; },
    setAuthError: (error) => { authError = error; },
    setOtherError: (error) => { otherError = error; },
    setProviderStatus: (status) => { providerStatus = status; },
  };
}

const request = {
  httpMethod: 'POST',
  headers: { authorization: 'Bearer test-token' },
  body: '{}',
};

test('Firebase key accepts actual newlines, escaped newlines and surrounding quotes', () => {
  const expected = 'TEST\nKEY';
  for (const value of [
    'TEST\nKEY', 'TEST\\nKEY', 'TEST\\\\nKEY', 'TEST\\r\\nKEY',
    '"TEST\\nKEY"', "'TEST\nKEY'",
  ]) {
    const f = fixture({ FIREBASE_PRIVATE_KEY: value });
    f.payments.firebaseAdmin();
    assert.equal(f.calls[0].credential.privateKey, expected);
  }
});

test('normalizes mode, API version, and trailing slash without switching production to sandbox', async () => {
  const f = fixture({
    CASHFREE_ENV: ' Production ',
    CASHFREE_API_VERSION: ' 2026-01-01 ',
    SITE_URL: ' "https://example.com///" ',
  });
  assert.equal((await f.createOrder(request)).statusCode, 200);
  const { url, options } = f.calls.find((call) => call.url);
  assert.equal(url, 'https://api.cashfree.com/pg/orders');
  assert.equal(options.headers['x-api-version'], '2026-01-01');
  const payload = JSON.parse(options.body);
  assert.equal(payload.order_meta.return_url, 'https://example.com/?order_id={order_id}');
  assert.equal(payload.order_meta.notify_url, 'https://example.com/.netlify/functions/cashfree-webhook');
});

test('OTP-only student can create an order without email or a Firestore phone lookup', async () => {
  const f = fixture();
  const response = await f.createOrder(request);
  assert.equal(response.statusCode, 200);
  const payload = JSON.parse(f.calls.find((call) => call.url).options.body);
  assert.equal(payload.customer_details.customer_phone, '9876543210');
  assert.equal(Object.hasOwn(payload.customer_details, 'customer_email'), false);
  assert.equal(f.writes.length, 1);
  assert.equal(f.writes[0].collection, 'payments');
  assert.equal(payload.order_amount, 99);
});

test('omits synthetic login email but preserves a real customer email', async () => {
  for (const email of ['919876543210@mpscaisaarthi.app', 'student@example.invalid']) {
    const f = fixture();
    f.decoded.email = email;
    assert.equal((await f.createOrder(request)).statusCode, 200);
    const customer = JSON.parse(f.calls.find((call) => call.url).options.body).customer_details;
    assert.equal(customer.customer_email,
      email.endsWith('@mpscaisaarthi.app') ? undefined : email);
  }
});

test('missing configuration and invalid modes fail before writing an order', async () => {
  for (const [env, expected] of [
    [{ CASHFREE_CLIENT_SECRET: '' }, 'missing_env'],
    [{ FIREBASE_PRIVATE_KEY: '' }, 'missing_env'],
    [{ CASHFREE_ENV: 'prodution' }, 'invalid_env'],
    [{ CASHFREE_API_VERSION: 'wrong' }, 'invalid_env'],
  ]) {
    const f = fixture(env);
    const response = await f.createOrder(request);
    assert.equal(response.statusCode, 500);
    assert.equal(JSON.parse(response.body).code, expected);
    assert.equal(f.writes.length, 0);
  }
});

test('distinguishes Firebase initialization failure from expired student token without exposing SDK errors', async () => {
  for (const configurationFailure of [true, false]) {
    const f = fixture();
    const error = new Error('test-only-sensitive-diagnostic');
    if (configurationFailure) {
      f.setInitializationError(error);
    } else {
      error.code = 'auth/id-token-expired';
      f.setTokenError(error);
    }
    const response = await f.createOrder(request);
    assert.equal(response.statusCode, configurationFailure ? 500 : 401);
    assert.equal(JSON.parse(response.body).code,
      configurationFailure ? 'firebase_config_error' : 'firebase_auth_failed');
    assert.equal(JSON.stringify([response, f.logs]).includes(error.message), false);
    assert.equal(f.writes.length, 0);
  }
});

test('Firebase setup logs only the allowlisted failing stage', async () => {
  for (const [setter, stage] of [
    ['setInitializeAppError', 'initialize_app'],
    ['setAuthError', 'auth'],
    ['setOtherError', 'other'],
  ]) {
    const f = fixture();
    f[setter](new Error('test-only-sensitive-diagnostic'));
    const response = await f.createOrder(request);
    assert.equal(response.statusCode, 500);
    assert.equal(JSON.parse(response.body).code, 'firebase_config_error');
    const diagnostic = f.logs.find(([message]) => message === 'firebase config diagnostic');
    assert.deepEqual(JSON.parse(JSON.stringify(diagnostic[1])), { firebase_config_stage: stage });
    assert.equal(JSON.stringify([response, f.logs]).includes('test-only-sensitive-diagnostic'), false);
    assert.equal(f.writes.length, 0);
  }
});

test('certificate failure logs only safe key-format diagnostics', async () => {
  const cases = [
    {
      key: '"-----BEGIN PRIVATE KEY-----\\\\nTEST\\nKEY\n-----END PRIVATE KEY-----"',
      expected: {
        has_begin: true, has_end: true, has_double_escaped_nl: true,
        has_escaped_nl: true, has_real_nl: true, has_trailing_comma: false,
        has_outer_quote: true, line_count: 4, err_name: 'TypeError',
      },
      errorName: 'TypeError',
    },
    {
      key: "TEST-ONLY-KEY,",
      expected: {
        has_begin: false, has_end: false, has_double_escaped_nl: false,
        has_escaped_nl: false, has_real_nl: false, has_trailing_comma: true,
        has_outer_quote: false, line_count: 1, err_name: 'other',
      },
      errorName: 'test-only-sensitive-name',
    },
  ];
  for (const { key, expected, errorName } of cases) {
    const f = fixture({ FIREBASE_PRIVATE_KEY: key });
    const error = new Error('test-only-sensitive-diagnostic');
    error.name = errorName;
    f.setInitializationError(error);
    const response = await f.createOrder(request);
    assert.equal(response.statusCode, 500);
    assert.equal(JSON.parse(response.body).code, 'firebase_config_error');
    const diagnostic = f.logs.find(([message]) => message === 'firebase config diagnostic');
    assert.deepEqual(JSON.parse(JSON.stringify(diagnostic[1])), {
      firebase_config_stage: 'cert', ...expected,
    });
    const output = JSON.stringify([response, f.logs]);
    assert.equal(output.includes(key), false);
    assert.equal(output.includes(error.message), false);
    assert.equal(output.includes('test-only-sensitive-name'), false);
    assert.equal(f.writes.length, 0);
  }
});

test('Cashfree HTTP failure returns only a safe code, message, and upstream status', async () => {
  const f = fixture();
  f.setProviderStatus(400);
  const response = await f.createOrder(request);
  const body = JSON.parse(response.body);
  assert.equal(response.statusCode, 502);
  assert.equal(body.code, 'cashfree_api_error');
  assert.equal(body.upstream_status, 400);
  assert.equal(JSON.stringify([response, f.logs]).includes('test-only-not-a-secret'), false);
});

test('verification stays authenticated and does not create enrollment for an unpaid student', async () => {
  const f = fixture();
  const unauthorized = await f.verifyOrder({ httpMethod: 'GET', headers: {} });
  assert.equal(unauthorized.statusCode, 401);
  const response = await f.verifyOrder({ ...request, httpMethod: 'GET' });
  assert.equal(response.statusCode, 200);
  assert.equal(JSON.parse(response.body).unlocked, false);
  assert.equal(f.writes.length, 0);
});

test('webhook uses the same normalized secret and still rejects unsigned requests', async () => {
  const f = fixture({ CASHFREE_CLIENT_SECRET: ' "test-only-not-a-secret" ' });
  const body = '{}';
  const timestamp = '1234567890';
  const signature = require('node:crypto')
    .createHmac('sha256', 'test-only-not-a-secret')
    .update(timestamp + body)
    .digest('base64');
  const unsigned = await f.webhook({ httpMethod: 'POST', headers: {}, body });
  assert.equal(unsigned.statusCode, 401);
  const signed = await f.webhook({
    httpMethod: 'POST', body,
    headers: {
      'x-webhook-signature': signature,
      'x-webhook-timestamp': timestamp,
    },
  });
  assert.equal(signed.statusCode, 200);
  assert.equal(f.writes.length, 0);
});
