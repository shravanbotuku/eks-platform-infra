// Checks the public site while one worker node is lost. Read-only: it never touches the node itself.
// Usage: node node-loss-check.mjs <instance-id> <output.json> [trial seconds]
// Waits up to an hour for the instance to stop running and keeps the 20 s before that. Then it goes on for at least
// 3 minutes and until everything has answered for a minute (10 minutes at most).
import https from 'node:https';
import { execFile } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
const [instance, out, trial] = process.argv.slice(2);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const run = (cmd, args) => new Promise((r) => execFile(cmd, args, { encoding: 'utf8', timeout: 15000 }, (e, so) => r(e ? null : so.trim())));
const site = 'https://loan-portal.lab.shravanbotuku.dev';
let checks = [], pods = [], lostAt = null, stop = false;
function check(name, path, want) {
  const started = Date.now();
  let done = false;
  const end = (result) => { if (!done) { done = true; checks.push({ t: started, name, result, ok: result === want, ms: Date.now() - started }); } };
  const req = https.get(site + path, { agent: false, headers: { 'user-agent': 'node-loss-check/1.0' } }, (res) => { res.resume(); res.on('end', () => end(res.statusCode)); res.on('error', (e) => end(e.message)); });
  req.setTimeout(5000, () => req.destroy(new Error('no answer in 5 s')));
  req.on('error', (e) => end(e.message));
}
async function watchInstance() {
  while (!stop && !lostAt) {
    const s = await run('aws', ['ec2', 'describe-instances', '--instance-ids', instance, '--query', 'Reservations[0].Instances[0].State.Name', '--output', 'text']);
    if (s && s !== 'running') { lostAt = Date.now(); console.log(new Date(lostAt).toISOString(), 'instance is', s); }
    await sleep(1500);
  }
}
async function watchPods() {
  let last = '';
  while (!stop) {
    const t = Date.now();
    const parts = await Promise.all(['loan-portal', 'loan-review'].map((n) => run('kubectl', ['get', 'deploy', '-n', n, '-o', 'jsonpath={range .items[*]}{.metadata.name}={.status.readyReplicas}/{.spec.replicas} {end}'])));
    const nodes = await run('kubectl', ['get', 'nodes', '--no-headers', '-o', 'custom-columns=N:.metadata.name,R:.status.conditions[?(@.type=="Ready")].status']);
    const line = `${parts.join('| ')} || ${(nodes || '').replace(/\s*\n/g, ', ').replace(/ +/g, ' ')}`;
    if (line !== last) pods.push({ t, line });
    last = line;
    await sleep(2000);
  }
}
watchInstance(); watchPods();
const from = Date.now();
for (let i = 0; ; i++) {
  check('home', '/', 200);
  if (i % 2 === 0) check('status', `/status?id=${randomUUID()}`, 404); // 404: portal, status-api and loan-review api all answered
  await sleep(500);
  const now = Date.now();
  if (trial) { if (now - from > trial * 1000) break; continue; }
  if (!lostAt) { checks = checks.filter((c) => c.t > now - 20000); if (now - from > 3600e3) { console.log('the instance kept running for an hour'); process.exit(0); } continue; }
  const lastBad = Math.max(0, ...checks.filter((c) => !c.ok).map((c) => c.t));
  if ((now - lostAt > 180e3 && now - lastBad > 60e3) || now - lostAt > 600e3) break;
}
await sleep(6000); stop = true;
const iso = (t) => new Date(t).toISOString();
const summary = { lostAt: lostAt && iso(lostAt) };
for (const name of ['home', 'status']) {
  const all = checks.filter((c) => c.name === name).sort((a, b) => a.t - b.t), bad = all.filter((c) => !c.ok), kinds = {};
  for (const b of bad) kinds[b.result] = (kinds[b.result] || 0) + 1;
  summary[name] = { checks: all.length, failed: bad.length, kinds, first: bad[0] && iso(bad[0].t), last: bad.length ? iso(bad.at(-1).t) : undefined, seconds: bad.length ? (bad.at(-1).t - bad[0].t) / 1000 : 0 };
}
fs.writeFileSync(out, JSON.stringify({ summary, pods: pods.map((p) => ({ at: iso(p.t), state: p.line })), checks: checks.map((c) => ({ ...c, t: iso(c.t) })) }, null, 1));
console.log(JSON.stringify(summary, null, 1)); process.exit(0);
