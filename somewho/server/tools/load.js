// Load test: how many people can chat at once on one server.
//
//   1. a server of its own, never the production one:
//        PORT=8799 DATA_DIR=/tmp/sw-load MAX_CONNECTIONS=200000 node src/index.js
//   2. node tools/load.js [stage ...]                      e.g. node tools/load.js 1000 5000 10000
//        URL=ws://localhost:8799/ws   where the server is
//        PID=<pid of the server>      to read its processor and memory use (same machine only)
//        WORKERS=3                    processes that play the people
//        RATE=400                     arrivals per second while a stage fills up
//        HOLD=40                      seconds measured at each stage
//
// Each simulated person behaves like the app: says hello with a card, looks for a chat (mostly one to one),
// answers the proposal after a second or two (now and then passes), writes a message every few seconds,
// leaves after a minute or two and looks again. Every person comes from their own address (x-real-ip).
// A stage is held while the delay between a message sent and received is measured.
import { fork } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import crypto from 'node:crypto';
import WebSocket from 'ws';

const URL_ = process.env.URL || 'ws://localhost:8799/ws';
const rnd = (a, b) => a + Math.random() * (b - a);
const COUNTRIES = ['FR', 'US', 'BR', 'JP', 'DE', 'IN', 'ES', 'IT', 'TR', 'ID', 'KR', 'MX', 'GB', 'CA', 'EG'];
const TAGS = ['music', 'films', 'books', 'games', 'sport', 'travel', 'food', 'art', 'tech', 'nature', 'languages', 'humor'];
const SYLLABLES = ['ka', 'mi', 'lo', 'ra', 'ne', 'su', 'ti', 'ba', 'do', 'li', 'na', 'yo', 'el', 'sa', 'ri'];
const nameOf = () => Array.from({ length: 3 }, () => SYLLABLES[Math.floor(Math.random() * SYLLABLES.length)]).join('');

// ------------------------------------------------------------------ one process of simulated people

function worker() {
  const people = new Set();
  let stat = fresh();
  function fresh() {
    return { delays: [], matchTimes: [], sent: 0, received: 0, refused: 0, errors: 0, full: 0, dropped: 0, passed: 0, lag: 0 };
  }
  // How late this process itself runs: a late generator would be blamed on the server.
  let tick = Date.now();
  setInterval(() => {
    const now = Date.now();
    stat.lag = Math.max(stat.lag, now - tick - 500);
    tick = now;
  }, 500);

  function person(n) {
    const ip = `10.${(n >> 16) & 255}.${(n >> 8) & 255}.${n & 255}`;
    const ws = new WebSocket(URL_, { headers: { 'x-real-ip': ip, 'x-country-code': COUNTRIES[n % COUNTRIES.length] }, perMessageDeflate: false });
    const me = { ws, ready: false, wanted: true, timers: new Set(), asked: 0 };
    people.add(me);
    const say = (o) => ws.readyState === ws.OPEN && ws.send(JSON.stringify(o));
    const later = (ms, fn) => {
      const t = setTimeout(() => {
        me.timers.delete(t);
        fn();
      }, ms);
      me.timers.add(t);
    };
    const quiet = () => {
      for (const t of me.timers) clearTimeout(t);
      me.timers.clear();
    };
    const find = () => {
      me.asked = Date.now();
      const dice = Math.random();
      say({ t: 'find', size: dice < 0.8 ? 2 : dice < 0.9 ? 3 : 4 });
    };
    const talk = () => {
      later(rnd(3000, 12000), () => {
        say({ t: 'msg', m: `hello ${Date.now().toString(36)} from load`, id: crypto.randomUUID() });
        stat.sent++;
        talk();
      });
    };
    ws.on('open', () => say({ t: 'hello', v: 4, device: crypto.randomUUID(), lang: 'en', card: { name: nameOf(), tags: [TAGS[n % TAGS.length]] } }));
    ws.on('message', (raw) => {
      const msg = JSON.parse(raw);
      if (msg.t === 'ready') {
        me.ready = true;
        later(rnd(200, 3000), find);
      } else if (msg.t === 'proposal' && !msg.accepted) {
        later(rnd(500, 2500), () => {
          const ok = Math.random() > 0.06;
          if (!ok) stat.passed++;
          say({ t: 'answer', ok });
        });
      } else if (msg.t === 'matched') {
        stat.matchTimes.push(Date.now() - me.asked);
        quiet();
        talk();
        // The chat lasts a minute or two, then this person looks for someone else.
        later(rnd(45_000, 150_000), () => {
          quiet();
          say({ t: 'leave' });
          later(rnd(500, 3000), find);
        });
      } else if (msg.t === 'msg' && typeof msg.m === 'string' && msg.m.startsWith('hello ')) {
        const sentAt = parseInt(msg.m.split(' ')[1], 36);
        if (Number.isFinite(sentAt)) stat.delays.push(Date.now() - sentAt);
        stat.received++;
      } else if (msg.t === 'passed' && msg.by === 'time') {
        later(rnd(500, 2000), find);
      } else if (msg.t === 'ended' || (msg.t === 'left' && msg.alone)) {
        quiet();
        later(rnd(500, 3000), find);
      } else if (msg.t === 'notice') {
        stat.refused++;
      } else if (msg.t === 'full') {
        stat.full++;
      }
    });
    ws.on('error', () => stat.errors++);
    ws.on('close', () => {
      quiet();
      people.delete(me);
      if (me.wanted) stat.dropped++;
    });
  }

  let next = Number(process.env.FIRST || 0);
  process.on('message', (order) => {
    if (order.t === 'add') for (let i = 0; i < order.n; i++) person(next++);
    if (order.t === 'report') {
      let open = 0;
      let ready = 0;
      for (const p of people) {
        if (p.ws.readyState === WebSocket.OPEN) open++;
        if (p.ready) ready++;
      }
      process.send({ ...stat, open, ready });
      stat = fresh();
    }
    if (order.t === 'stop') {
      for (const p of people) {
        p.wanted = false;
        p.ws.close();
      }
      setTimeout(() => process.exit(0), 1500);
    }
  });
}

// ------------------------------------------------------------------ the one that leads the test

async function lead() {
  const stages = process.argv.slice(2).map(Number).filter(Boolean);
  if (!stages.length) stages.push(1000, 2500, 5000);
  const WORKERS = Number(process.env.WORKERS || 3);
  const RATE = Number(process.env.RATE || 400);
  const HOLD = Number(process.env.HOLD || 40);
  const PID = process.env.PID;
  const http = URL_.replace(/^ws/, 'http').replace(/\/ws$/, '');
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const workers = Array.from({ length: WORKERS }, (_, i) => fork(fileURLToPath(import.meta.url), [], { env: { ...process.env, LOAD_WORKER: '1', FIRST: String(i * 5_000_000) } }));
  const ask = () =>
    Promise.all(workers.map((w) => new Promise((res) => (w.once('message', res), w.send({ t: 'report' }))))).then((parts) => {
      const sum = (k) => parts.reduce((a, p) => a + p[k], 0);
      return {
        open: sum('open'), ready: sum('ready'), sent: sum('sent'), received: sum('received'), refused: sum('refused'), errors: sum('errors'), full: sum('full'),
        dropped: sum('dropped'), passed: sum('passed'), lag: Math.max(...parts.map((p) => p.lag)),
        delays: parts.flatMap((p) => p.delays).sort((a, b) => a - b), matchTimes: parts.flatMap((p) => p.matchTimes).sort((a, b) => a - b),
      };
    });
  const at = (sorted, q) => (sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * q))] : NaN);
  const cpu = () => {
    if (!PID) return null;
    const f = readFileSync(`/proc/${PID}/stat`, 'utf8').split(') ')[1].split(' ');
    return (Number(f[11]) + Number(f[12])) * 10; // ms of processor used so far (100 ticks a second)
  };
  const memory = () => (PID ? Math.round(Number(/VmRSS:\s+(\d+)/.exec(readFileSync(`/proc/${PID}/status`, 'utf8'))[1]) / 1024) : NaN);
  const health = async () => {
    const t = Date.now();
    try {
      const r = await fetch(`${http}/health`, { signal: AbortSignal.timeout(10_000) });
      await r.text();
      return Date.now() - t;
    } catch {
      return NaN;
    }
  };

  console.log('people | connected | msg/s | delay ms p50 / p95 / p99 / max | match s p50 / p95 | server cpu % | memory MB | health ms | errors full dropped | generator lag ms');
  let total = 0;
  for (const stage of stages) {
    // Arrivals, spread over the workers.
    while (total < stage) {
      const n = Math.min(Math.ceil(RATE / 4), stage - total);
      for (let i = 0; i < WORKERS; i++) {
        const share = Math.floor(n / WORKERS) + (i < n % WORKERS ? 1 : 0);
        if (share) workers[i].send({ t: 'add', n: share });
      }
      total += n;
      await sleep(250);
    }
    await sleep(8000); // time to be matched
    await ask(); // forget what was measured while filling up
    const cpu0 = cpu();
    const t0 = Date.now();
    let worstHealth = 0;
    for (let s = 0; s < HOLD; s += 5) {
      await sleep(5000);
      worstHealth = Math.max(worstHealth, await health());
    }
    const r = await ask();
    const seconds = (Date.now() - t0) / 1000;
    const used = PID ? Math.round((cpu() - cpu0) / (seconds * 10)) : NaN;
    console.log(
      [
        stage, r.open, Math.round(r.received / seconds),
        `${at(r.delays, 0.5)} / ${at(r.delays, 0.95)} / ${at(r.delays, 0.99)} / ${r.delays.at(-1)}`,
        `${(at(r.matchTimes, 0.5) / 1000).toFixed(1)} / ${(at(r.matchTimes, 0.95) / 1000).toFixed(1)}`,
        used, memory(), worstHealth, `${r.errors} ${r.full} ${r.dropped}`, r.lag,
      ].join(' | '),
    );
  }
  for (const w of workers) w.send({ t: 'stop' });
  await sleep(2500);
  process.exit(0);
}

if (process.env.LOAD_WORKER) worker();
else lead();
