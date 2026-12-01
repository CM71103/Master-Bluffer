// Pulls similar-word pairs from the Datamuse API and caches them in MongoDB.
// Words are only fetched on a schedule (and on boot when the cache is stale);
// the game itself always reads from the database, never from the API.
const mongo = require('./db');
const { CATEGORIES } = require('./word_bank');

const API = (process.env.WORDS_API_URL || 'https://api.datamuse.com').replace(/\/+$/, '');
const SYNC_HOURS = Math.max(1, Number(process.env.WORD_SYNC_HOURS) || 24);
const ENABLED = String(process.env.WORD_SYNC_ENABLED || 'true').toLowerCase() !== 'false';
const PAIRS_PER_SEED = 2;
const REQUEST_TIMEOUT_MS = 8000;
// Pause between API calls so a sync stays polite; tests set this to 0.
const REQUEST_GAP_MS = Math.max(0, Number(process.env.WORD_SYNC_GAP_MS ?? 120) || 0);

// Seed words fix the category: every neighbour Datamuse returns for a seed is
// treated as the same category, so a pair can never mix categories. Seeds are
// deliberately concrete, single-sense words; a polysemous seed ("cheese",
// "bridge") drags in neighbours from its other meaning ("high mallow").
const SEEDS = Object.freeze({
  foods: ['pizza', 'burger', 'pasta', 'bread', 'soup', 'sushi', 'steak', 'pancake',
    'sandwich', 'salad', 'coffee', 'chocolate', 'taco', 'waffle', 'croissant', 'dumpling'],
  football: ['goalkeeper', 'striker', 'midfielder', 'defender', 'tournament', 'offside',
    'semifinal', 'stadium', 'referee', 'kickoff', 'jersey', 'derby', 'halftime'],
  animals: ['lion', 'tiger', 'elephant', 'giraffe', 'zebra', 'penguin', 'panda',
    'dolphin', 'whale', 'shark', 'rabbit', 'turtle', 'squirrel', 'kangaroo'],
  places: ['museum', 'library', 'airport', 'hotel', 'castle', 'beach', 'mountain',
    'hospital', 'school', 'factory', 'temple', 'harbor', 'village', 'cathedral', 'lighthouse'],
});

// Words that should never reach a game screen, however similar they are.
const BLOCKED = new Set([
  'sex', 'sexy', 'porn', 'nude', 'naked', 'rape', 'slut', 'whore', 'bitch',
  'dick', 'cock', 'penis', 'vagina', 'anus', 'boob', 'tit', 'tits', 'fuck',
  'shit', 'bullshit', 'cunt', 'pussy', 'ass', 'damn', 'hell', 'nigger', 'faggot',
  'retard', 'wetback', 'greaser', 'spic', 'chink', 'kike', 'coon', 'gook',
  'raghead', 'tranny', 'dyke', 'paki', 'wop', 'kraut',
]);

// A candidate only counts if its own dictionary definition names something in
// the category. This is what rejects the other-sense neighbours Datamuse
// returns for a word like "shark" (loan shark) or "waffle" (to waffle).
const DEF_KEYWORDS = {
  animals: new Set(['animal', 'mammal', 'bird', 'fish', 'reptile', 'amphibian',
    'insect', 'arachnid', 'creature', 'species', 'genus', 'vertebrate', 'feline',
    'canine', 'rodent', 'primate', 'cetacean', 'marsupial', 'ungulate', 'carnivore',
    'herbivore', 'predator', 'wildlife', 'zoo', 'cat', 'dog', 'horse', 'beast']),
  foods: new Set(['food', 'dish', 'meal', 'meat', 'bread', 'pastry', 'dessert',
    'drink', 'beverage', 'edible', 'cuisine', 'baked', 'cooked', 'snack', 'fruit',
    'vegetable', 'cheese', 'soup', 'noodle', 'dough', 'cake', 'sweet', 'spice',
    'confection', 'dumpling', 'sausage', 'seafood', 'pasta', 'rice', 'sauce']),
  football: new Set(['football', 'soccer', 'sport', 'goalkeeper', 'pitch', 'match',
    'player', 'team', 'tournament', 'kick', 'referee', 'defender', 'midfielder',
    'striker', 'venue', 'ground', 'building', 'game', 'league', 'club', 'goal',
    'athlete', 'competition']),
  places: new Set(['place', 'building', 'structure', 'town', 'city', 'area',
    'region', 'facility', 'landmark', 'establishment', 'institution', 'site',
    'port', 'village', 'settlement', 'district', 'location', 'premises',
    'resort', 'venue']),
};

const WORD_RE = /^[a-z][a-z'-]{1,19}$/;

/** Crude singular form, enough to match "turtles" against "turtle". */
function stem(word) {
  if (word.length > 4 && word.endsWith('ies')) return word.slice(0, -3) + 'y';
  if (word.length > 4 && /(?:ss|x|z|ch|sh)es$/.test(word)) return word.slice(0, -2);
  if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) return word.slice(0, -1);
  return word;
}

// Keywords are stemmed once so a plural in a definition matches its keyword.
const STEMMED_KEYWORDS = Object.fromEntries(Object.entries(DEF_KEYWORDS)
  .map(([category, words]) => [category, new Set([...words].map(stem))]));

/** True when any of the word's definitions mentions something in the category. */
function definesCategory(defs, category) {
  const keywords = STEMMED_KEYWORDS[category];
  if (!keywords || !Array.isArray(defs)) return false;
  return defs.slice(0, 3).some((def) => {
    const tokens = String(def).toLowerCase().match(/[a-z]+/g) || [];
    return tokens.some((token) => keywords.has(stem(token)));
  });
}

function editDistance(a, b) {
  const dp = Array.from({ length: a.length + 1 }, (_, i) => [i]);
  for (let j = 1; j <= b.length; j++) dp[0][j] = j;
  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      dp[i][j] = Math.min(
        dp[i - 1][j] + 1,
        dp[i][j - 1] + 1,
        dp[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1),
      );
    }
  }
  return dp[a.length][b.length];
}

function titleCase(word) {
  return word.replace(/(^|[\s-])([a-z])/g, (_, sep, ch) => sep + ch.toUpperCase());
}

/** True when `candidate` is a usable imposter word for `seed`. */
function usable(seed, candidate) {
  const word = String(candidate || '').toLowerCase().trim();
  if (!WORD_RE.test(word)) return false;
  if (BLOCKED.has(word)) return false;
  if (word === seed) return false;
  // Reject plurals and other one-letter variations of the seed (cake / cakes).
  if (word.startsWith(seed) || seed.startsWith(word)) return false;
  if (editDistance(word, seed) < 3) return false;
  return true;
}

const OTHER_SPORTS = /basketball|baseball|cricket|tennis|hockey|bandy|rugby|golf|boxing|netball|handball|volleyball|badminton/i;

/** Corpus frequency in hits per million words; 0 when Datamuse has none. */
function frequency(entry) {
  const tag = (entry.tags || []).find((t) => t.startsWith('f:'));
  return tag ? Number(tag.slice(2)) || 0 : 0;
}

function knownWord(entry) {
  return frequency(entry) >= 0.005;
}

async function neighbours(seed, category) {
  const url = `${API}/words?ml=${encodeURIComponent(seed)}&md=d,f&max=25`;
  const res = await fetch(url, { signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) });
  if (!res.ok) throw new Error(`HTTP ${res.status} for "${seed}"`);
  const body = await res.json();
  if (!Array.isArray(body)) throw new Error(`Unexpected response for "${seed}"`);
  return body
    .filter((entry) => (entry.tags || []).some((tag) => tag === 'n' || tag === 'N'))
    .filter(knownWord)
    .filter((entry) => definesCategory(entry.defs, category))
    .filter((entry) => category !== 'football'
      || !(entry.defs || []).some((def) => OTHER_SPORTS.test(def)))
    .map((entry) => String(entry.word || '').toLowerCase().trim())
    .filter((word) => usable(seed, word));
}

/** Fetch word pairs for every category. Returns [{category, team, imposter}]. */
async function fetchPairs() {
  const pairs = [];
  const seen = new Set();
  for (const category of CATEGORIES) {
    for (const seed of SEEDS[category] || []) {
      let words;
      try {
        words = await neighbours(seed, category);
      } catch (e) {
        console.log(`word fetch failed for "${seed}":`, e.message);
        continue;
      }
      for (const word of words.slice(0, PAIRS_PER_SEED)) {
        const key = `${category}|${seed}|${word}`;
        if (seen.has(key)) continue;
        seen.add(key);
        pairs.push({ category, team: titleCase(seed), imposter: titleCase(word) });
      }
      await new Promise((r) => setTimeout(r, REQUEST_GAP_MS));
    }
  }
  return pairs;
}

/** Fetch from the API and cache the result in MongoDB. */
async function sync({ force = false } = {}) {
  if (!ENABLED) return { skipped: 'disabled' };
  if (!mongo.isConnected()) return { skipped: 'no database' };
  if (!force) {
    const last = await mongo.wordSyncState().catch(() => null);
    if (last && Date.now() - new Date(last).getTime() < SYNC_HOURS * 3600 * 1000) {
      return { skipped: 'cache is fresh', last };
    }
  }
  const pairs = await fetchPairs();
  if (!pairs.length) {
    console.log('word sync: API returned no usable pairs, keeping the existing cache');
    return { fetched: 0, added: 0 };
  }
  const added = await mongo.cacheWordPairs(pairs);
  await mongo.markWordSync(added);
  console.log(`word sync: ${pairs.length} pairs fetched, ${added} new rows cached`);
  return { fetched: pairs.length, added };
}

let started = false;

/** Run a sync now if the cache is stale, then re-check every hour. */
function start() {
  if (started || !ENABLED) return;
  started = true;
  const run = () => sync().catch((e) => console.log('word sync failed:', e.message));
  run();
  const timer = setInterval(run, 60 * 60 * 1000);
  if (timer.unref) timer.unref();
}

module.exports = {
  fetchPairs, sync, start, SEEDS,
  // Pure helpers, exported so the test suite can pin the filtering rules.
  __test: { stem, definesCategory, editDistance, usable, titleCase, frequency, knownWord, neighbours },
};

if (require.main === module) {
  mongo.connect()
    .then(() => sync({ force: true }))
    .then((result) => {
      console.log('word sync result:', result);
      process.exit(0);
    })
    .catch((e) => {
      console.log('word sync failed:', e.message);
      process.exit(1);
    });
}
