// Cache-gate tests: sync() must only reach the API when the cache is stale.
// Uses node:test module mocking, so run with --experimental-test-module-mocks.
process.env.WORD_SYNC_GAP_MS = '0';
const test = require('node:test');
const assert = require('node:assert/strict');
const { mock } = require('node:test');

const canMock = typeof mock.module === 'function';
const skip = canMock ? false : 'needs node --experimental-test-module-mocks';

const WIDE_DEF = ['food dish animal building football sport place'];

function stubApi() {
  const original = global.fetch;
  const calls = [];
  global.fetch = async (url) => {
    calls.push(String(url));
    return {
      ok: true,
      status: 200,
      json: async () => [
        { word: 'zephyrous', tags: ['n', 'f:12.5'], defs: WIDE_DEF },
        { word: 'quokkaly', tags: ['n', 'f:12.5'], defs: WIDE_DEF },
      ],
    };
  };
  return { calls, restore: () => { global.fetch = original; } };
}

/** Load word_source against a fake db module. */
function loadWithDb(t, db) {
  t.mock.module('./db.js', { exports: db });
  for (const file of ['./word_source', './db']) delete require.cache[require.resolve(file)];
  return require('./word_source');
}

test('fresh cache skips the API and the write path', { skip }, async (t) => {
  const api = stubApi();
  let wrote = false;
  const last = new Date();
  const source = loadWithDb(t, {
    isConnected: () => true,
    wordSyncState: async () => last,
    cacheWordPairs: async () => { wrote = true; return 0; },
    markWordSync: async () => { wrote = true; },
  });
  try {
    const result = await source.sync();
    assert.equal(result.skipped, 'cache is fresh');
    assert.equal(api.calls.length, 0);
    assert.equal(wrote, false);
  } finally {
    api.restore();
  }
});

test('stale cache fetches once and caches the pairs', { skip }, async (t) => {
  const api = stubApi();
  const marked = [];
  const source = loadWithDb(t, {
    isConnected: () => true,
    wordSyncState: async () => new Date(Date.now() - 48 * 3600 * 1000),
    cacheWordPairs: async (pairs) => pairs.length - 1,
    markWordSync: async (n) => { marked.push(n); },
  });
  try {
    const result = await source.sync();
    assert.ok(api.calls.length > 0);
    assert.equal(result.fetched, result.added + 1);
    assert.deepEqual(marked, [result.added]);
  } finally {
    api.restore();
  }
});

test('force ignores a fresh cache', { skip }, async (t) => {
  const api = stubApi();
  const source = loadWithDb(t, {
    isConnected: () => true,
    wordSyncState: async () => new Date(),
    cacheWordPairs: async (pairs) => pairs.length,
    markWordSync: async () => {},
  });
  try {
    const result = await source.sync({ force: true });
    assert.ok(api.calls.length > 0);
    assert.ok(result.fetched > 0);
  } finally {
    api.restore();
  }
});

test('no database means no API call', { skip }, async (t) => {
  const api = stubApi();
  const source = loadWithDb(t, {
    isConnected: () => false,
    wordSyncState: async () => null,
    cacheWordPairs: async () => 0,
    markWordSync: async () => {},
  });
  try {
    assert.deepEqual(await source.sync(), { skipped: 'no database' });
    assert.equal(api.calls.length, 0);
  } finally {
    api.restore();
  }
});
