// Contract tests for the HTTP surface. Spawns the real server with no MongoDB
// (the documented no-database mode) and asserts the status codes, bodies and
// headers clients depend on. Each run gets its own port and temp APK fixture.
const test = require('node:test');
const assert = require('node:assert/strict');
const net = require('net');
const os = require('os');
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');

const ENTRY = path.join(__dirname, 'index.js');

function freePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.once('error', reject);
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address();
      srv.close(() => resolve(port));
    });
  });
}

async function startServer(extraEnv) {
  const port = await freePort();
  const child = spawn(process.execPath, [ENTRY], {
    cwd: __dirname,
    env: {
      ...process.env,
      PORT: String(port),
      MONGODB_URI: '',
      WORD_SYNC_ENABLED: 'false',
      ...extraEnv,
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  const base = `http://127.0.0.1:${port}`;
  const deadline = Date.now() + 15000;
  for (;;) {
    if (child.exitCode !== null) throw new Error(`server exited early (${child.exitCode})`);
    try {
      const res = await fetch(`${base}/health`);
      if (res.ok) return { base, child, stop: () => child.kill() };
    } catch { /* not listening yet */ }
    if (Date.now() > deadline) {
      child.kill();
      throw new Error('server did not become ready in 15s');
    }
    await new Promise((r) => setTimeout(r, 50));
  }
}

let apkDir;
let apkPath;

test.before(() => {
  apkDir = fs.mkdtempSync(path.join(os.tmpdir(), 'bluff-apk-'));
  apkPath = path.join(apkDir, 'fixture.apk');
  fs.writeFileSync(apkPath, Buffer.from('PK\u0003\u0004fixture-apk-bytes'));
});

test.after(() => {
  fs.rmSync(apkDir, { recursive: true, force: true });
});

test('health reports db status and the no-database mode', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/health`);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true, mongo: false });
});

test('landing page renders and shows the in-memory status', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type'), /text\/html/);
  const html = await res.text();
  assert.match(html, /Bluff Master server/);
  assert.match(html, /in-memory \(no MongoDB\)/);
});

test('security headers are set and upgrade-insecure-requests stays out', async (t) => {  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/health`);
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(res.headers.get('x-frame-options'), 'SAMEORIGIN');
  assert.doesNotMatch(res.headers.get('content-security-policy') || '', /upgrade-insecure-requests/);
});

test('install page exists and links back to the game', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/download`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type') || '', /text\/html/);
  const html = await res.text();
  assert.match(html, /Install it on the phone you play with/);
  assert.match(html, /Back to the game/);
});

test('unknown routes answer 404, not the landing page', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/nope`);
  assert.equal(res.status, 404);
});

test('leaderboard, recent and history degrade to empty arrays without MongoDB', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  for (const url of ['/api/leaderboard', '/api/recent', '/api/history/some-uid']) {
    const res = await fetch(server.base + url);
    assert.equal(res.status, 200, url);
    assert.deepEqual(await res.json(), [], url);
  }
});

test('deleting a malformed history id is rejected with 400', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/api/history/not-an-object-id/uid1`, { method: 'DELETE' });
  assert.equal(res.status, 400);
  assert.deepEqual(await res.json(), { error: 'invalid id' });
});

test('deleting a well-formed id without MongoDB reports ok:false, never a 500', async (t) => {
  const server = await startServer();
  t.after(server.stop);
  const res = await fetch(`${server.base}/api/history/0123456789abcdef01234567/uid1`, { method: 'DELETE' });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: false });
});

test('APK download serves the file under its release name', async (t) => {
  const server = await startServer({ APK_PATH: apkPath });
  t.after(server.stop);
  const res = await fetch(`${server.base}/download/app-release.apk`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-disposition') || '', /attachment; filename="BluffMaster-release\.apk"/);
  assert.equal(Buffer.from(await res.arrayBuffer()).toString(), 'PK\u0003\u0004fixture-apk-bytes');
});

test('APK download redirects to the landing page when the build is missing', async (t) => {
  const server = await startServer({ APK_PATH: path.join(apkDir, 'absent.apk') });
  t.after(server.stop);
  const res = await fetch(`${server.base}/download/app-release.apk`, { redirect: 'manual' });
  assert.equal(res.status, 302);
  assert.equal(res.headers.get('location'), '/');
});
