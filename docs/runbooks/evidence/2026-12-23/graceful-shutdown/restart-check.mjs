// Sends 4 requests a second to the public site while web restarts, and reports every failure.
// Usage: node restart-check.mjs <output.json> [seconds]   With seconds it just runs that long (a trial).
import https from 'node:https';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
const [out, trial] = process.argv.slice(2);
const kube = (path) => execFileSync('kubectl', ['get', 'deploy', 'web', '-n', 'loan-portal', '-o', `jsonpath=${path}`], { encoding: 'utf8' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const restarted = () => kube('{.spec.template.metadata.annotations.kubectl\\.kubernetes\\.io/restartedAt}');
if (!trial) {
  const first = restarted();
  const until = Date.now() + 3600e3;
  for (;;) {
    let now = first;
    try { now = restarted(); } catch { /* a short VPN hiccup: try again */ }
    if (now !== first) break;
    if (Date.now() > until) { console.log('no restart within the hour'); process.exit(0); }
    await sleep(1000);
  }
}
const checks = [];
function check() {
  const started = Date.now();
  let done = false;
  const end = (result) => { if (!done) { done = true; checks.push({ at: new Date(started).toISOString(), result, ms: Date.now() - started }); } };
  const req = https.get('https://loan-portal.lab.shravanbotuku.dev/', { agent: false, headers: { 'user-agent': 'restart-check/1.0' } }, (res) => { res.resume(); res.on('end', () => end(res.statusCode)); });
  req.setTimeout(5000, () => req.destroy(new Error('no answer in 5 s')));
  req.on('error', (e) => end(e.message));
}
const from = Date.now();
const seconds = Number(trial) || 180; // the rollout, the 20 s wait, and time for the load balancer to settle
while (Date.now() - from < seconds * 1000) { check(); await sleep(250); }
await sleep(6000);
const failed = checks.filter((c) => c.result !== 200);
const summary = { from: new Date(from).toISOString(), seconds, checks: checks.length, failed: failed.length, slowestMs: Math.max(...checks.map((c) => c.ms)), failures: failed };
fs.writeFileSync(out, JSON.stringify({ ...summary, all: checks }, null, 1));
console.log(JSON.stringify(summary, null, 1));
