'use strict';
// Open-loop load generator: starts requests at a fixed rate, whether or not earlier ones finished.
// Read-only traffic: home page, application form, and status lookups of ids that do not exist (404 expected).
const http = require('node:http');
const { randomUUID } = require('node:crypto');

const target = process.env.TARGET || 'http://web.loan-portal.svc.cluster.local';
// "requestsPerSecond:seconds" for each phase
const phases = (process.env.PHASES || '5:60,100:180,250:240,5:60').split(',').map((p) => p.split(':').map(Number));
const TIMEOUT_MS = 5000;
const MAX_IN_FLIGHT = 500;
const MAX_ERROR_SHARE = 0.2; // two bad windows in a row stop the test
const WINDOW_MS = 10000;
const agent = new http.Agent({ keepAlive: true, maxSockets: MAX_IN_FLIGHT });

let inFlight = 0;
let sent = 0;
let stopped = false;
let badWindows = 0;
let win = fresh();
let phase = fresh();
function fresh() { return { ok: 0, errors: 0, skipped: 0, ms: [], reasons: {} }; }

function pick() {
  const n = sent % 10;
  if (n < 6) return { path: '/', expect: 200 };
  if (n < 8) return { path: '/apply', expect: 200 };
  return { path: `/status?id=${randomUUID()}`, expect: 404 };
}
function record(ok, ms, reason) {
  for (const s of [win, phase]) {
    s[ok ? 'ok' : 'errors'] += 1;
    s.ms.push(ms);
    if (!ok) s.reasons[reason] = (s.reasons[reason] || 0) + 1;
  }
}
function fire() {
  if (inFlight >= MAX_IN_FLIGHT) { win.skipped += 1; phase.skipped += 1; return; }
  const { path, expect } = pick();
  sent += 1;
  inFlight += 1;
  const started = performance.now();
  let done = false;
  const finish = (ok, reason) => {
    if (done) return;
    done = true;
    inFlight -= 1;
    record(ok, performance.now() - started, reason);
  };
  // Every 20th request closes its connection, so new pods get a share of the traffic.
  const headers = sent % 20 === 0 ? { connection: 'close' } : {};
  const req = http.get(target + path, { agent, headers }, (res) => {
    res.resume();
    res.on('end', () => finish(res.statusCode === expect, `${path.split('?')[0]} ${res.statusCode}`));
    res.on('error', () => finish(false, 'response error'));
  });
  req.setTimeout(TIMEOUT_MS, () => req.destroy(new Error('timeout')));
  req.on('error', (e) => finish(false, e.code || e.message));
}
function summary(s) {
  const ms = s.ms.sort((a, b) => a - b);
  const p = (q) => (ms.length ? Math.round(ms[Math.min(ms.length - 1, Math.floor(ms.length * q))] * 10) / 10 : null);
  return { ok: s.ok, errors: s.errors, notSent: s.skipped, p50ms: p(0.5), p95ms: p(0.95), p99ms: p(0.99), maxMs: p(1), reasons: s.reasons };
}
const log = (o) => console.log(JSON.stringify({ time: new Date().toISOString(), ...o }));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const timer = setInterval(() => {
  const s = win;
  win = fresh();
  const total = s.ok + s.errors + s.skipped;
  log({ event: 'window', inFlight, ...summary(s) });
  badWindows = total > 0 && (s.errors + s.skipped) / total > MAX_ERROR_SHARE ? badWindows + 1 : 0;
  if (badWindows >= 2) stopped = true;
}, WINDOW_MS);

(async () => {
  for (const [rate, seconds] of phases) {
    phase = fresh();
    log({ event: 'phase-start', rate, seconds });
    const started = performance.now();
    let due = 0;
    while (!stopped && performance.now() - started < seconds * 1000) {
      const should = Math.floor(((performance.now() - started) / 1000) * rate);
      while (due < should) { fire(); due += 1; }
      await sleep(10);
    }
    for (let i = 0; i < 60 && inFlight > 0; i += 1) await sleep(100);
    log({ event: 'phase-end', rate, actualSeconds: Math.round((performance.now() - started) / 100) / 10, ...summary(phase) });
    if (stopped) { log({ event: 'stopped-early', why: 'too many errors' }); break; }
  }
  clearInterval(timer);
  agent.destroy();
  process.exitCode = stopped ? 1 : 0;
})();
