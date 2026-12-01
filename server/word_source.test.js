// Offline tests for the Datamuse word source. The network is stubbed, so these
// pin the filtering rules and the pair plumbing without touching the real API.
process.env.WORD_SYNC_GAP_MS = '0';
const test = require('node:test');
const assert = require('node:assert/strict');
const wordSource = require('./word_source');
const { CATEGORIES } = require('./word_bank');

const { stem, definesCategory, editDistance, usable, titleCase, frequency, neighbours } = wordSource.__test;
const { fetchPairs, sync } = wordSource;

const NOUN = (word, defs) => ({ word, tags: ['n', 'f:12.5'], defs });

function stubFetch(handler) {
  const original = global.fetch;
  const calls = [];
  global.fetch = async (url) => {
    const target = String(url);
    calls.push(target);
    const body = handler(target);
    if (body instanceof Error) throw body;
    return { ok: true, status: 200, json: async () => body };
  };
  return { calls, restore: () => { global.fetch = original; } };
}

const seedOf = (url) => decodeURIComponent(new URL(url).searchParams.get('ml'));

test('stem reduces plurals to a comparable base', () => {
  assert.equal(stem('turtles'), 'turtle');
  assert.equal(stem('countries'), 'country');
  assert.equal(stem('boxes'), 'box');
  assert.equal(stem('horses'), 'horse');
  assert.equal(stem('cats'), 'cat');
  assert.equal(stem('glass'), 'glass');
  assert.equal(stem('cat'), 'cat');
});

test('definesCategory matches a keyword in the first three definitions only', () => {
  assert.equal(definesCategory(['a large wild cat'], 'animals'), true);
  assert.equal(definesCategory(['an Italian dish'], 'foods'), true);
  assert.equal(definesCategory(['several cats'], 'animals'), true);
  assert.equal(definesCategory(['a group of lions'], 'animals'), false);
  assert.equal(definesCategory(['a', 'b', 'c', 'a wild animal'], 'animals'), false);
  assert.equal(definesCategory(undefined, 'animals'), false);
  assert.equal(definesCategory(['anything'], 'not-a-category'), false);
});

test('usable rejects blocked, plural, near-identical and malformed words', () => {
  assert.equal(usable('lion', 'tiger'), true);
  assert.equal(usable('cake', 'pastry'), true);
  assert.equal(usable('lion', 'lion'), false);
  assert.equal(usable('lion', 'lioness'), false);
  assert.equal(usable('lion', 'lio'), false);
  assert.equal(usable('lion', 'lions'), false);
  assert.equal(usable('lion', ''), false);
  assert.equal(usable('lion', 'ice cream'), false);
  assert.equal(usable('lion', 'tits'), false);
  assert.equal(usable('lion', 'TiGeR'), true);
});

test('editDistance counts single-character edits', () => {
  assert.equal(editDistance('lion', 'lion'), 0);
  assert.equal(editDistance('lion', 'lions'), 1);
  assert.equal(editDistance('lion', 'liom'), 1);
  assert.equal(editDistance('lion', 'frog'), 3);
});

test('frequency reads the Datamuse f: tag', () => {
  assert.equal(frequency({ tags: ['n', 'f:3.25'] }), 3.25);
  assert.equal(frequency({ tags: ['n'] }), 0);
  assert.equal(frequency({}), 0);
});

test('titleCase capitalises words and keeps hyphenated parts', () => {
  assert.equal(titleCase('ice cream'), 'Ice Cream');
  assert.equal(titleCase('free-kick'), 'Free-Kick');
});

test('neighbours keeps only known nouns whose definition fits the category', async () => {
  const stub = stubFetch(() => [
    NOUN('tiger', ['a large wild cat']),            // kept
    NOUN('lioness', ['a female lion']),             // one-letter variation of the seed
    NOUN('tits', ['a wild cat']),                   // blocked word
    NOUN('pride', ['a group of lions']),            // abstract sense, no category keyword
    { word: 'flow', tags: ['v', 'f:12.5'], defs: ['a wild cat'] }, // not a noun
    { word: 'grue', tags: ['n'], defs: ['a wild cat'] }, // far too rare
  ]);
  try {
    assert.deepEqual(await neighbours('lion', 'animals'), ['tiger']);
  } finally {
    stub.restore();
  }
});

test('neighbours drops other sports from the football category', async () => {
  const stub = stubFetch(() => [
    NOUN('basketball', ['a sport played on a court, basketball']),
    NOUN('winger', ['a player who plays on the wing of a football pitch']),
  ]);
  try {
    assert.deepEqual(await neighbours('striker', 'football'), ['winger']);
  } finally {
    stub.restore();
  }
});

test('fetchPairs caps pairs per seed and never mixes categories', async () => {
  // A definition wide enough to satisfy every category keyword set.
  const wide = ['food dish animal building football sport place'];
  const stub = stubFetch(() => [
    NOUN('zephyrous', wide),
    NOUN('quokkaly', wide),
    NOUN('vorpalish', wide),
  ]);
  let pairs;
  try {
    pairs = await fetchPairs();
  } finally {
    stub.restore();
  }
  const seedCount = Object.values(wordSource.SEEDS).reduce((n, list) => n + list.length, 0);
  assert.equal(pairs.length, seedCount * 2);
  const keys = new Set();
  for (const { category, team, imposter } of pairs) {
    assert.ok(CATEGORIES.includes(category), `unknown category ${category}`);
    assert.ok(wordSource.SEEDS[category].includes(team.toLowerCase()), `${team} is not a ${category} seed`);
    assert.notEqual(team.toLowerCase(), imposter.toLowerCase());
    const key = `${category}|${team}|${imposter}`;
    assert.equal(keys.has(key), false, `duplicate pair ${key}`);
    keys.add(key);
  }
});

test('fetchPairs skips a seed whose request fails instead of aborting', async () => {
  const wide = ['food dish animal building football sport place'];
  const stub = stubFetch((url) => {
    if (seedOf(url) === 'pizza') return new Error('network down');
    return [NOUN('zephyrous', wide), NOUN('quokkaly', wide)];
  });
  let pairs;
  try {
    pairs = await fetchPairs();
  } finally {
    stub.restore();
  }
  assert.equal(pairs.some((p) => p.team === 'Pizza'), false);
  assert.ok(pairs.length > 0);
});

test('sync reports no database instead of throwing', async () => {
  assert.deepEqual(await sync(), { skipped: 'no database' });
});

test('WORD_SYNC_ENABLED=false turns the scheduled sync off', async () => {
  const before = process.env.WORD_SYNC_ENABLED;
  process.env.WORD_SYNC_ENABLED = 'false';
  const path = require.resolve('./word_source');
  delete require.cache[path];
  try {
    const fresh = require('./word_source');
    assert.deepEqual(await fresh.sync(), { skipped: 'disabled' });
    await fresh.sync();
    assert.equal(fresh.__test !== undefined, true);
  } finally {
    if (before === undefined) delete process.env.WORD_SYNC_ENABLED;
    else process.env.WORD_SYNC_ENABLED = before;
    delete require.cache[path];
    require('./word_source');
  }
});
