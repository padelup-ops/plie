// The other person of the Android try-out: waits for a one-to-one chat, accepts the proposal, says hello.
// They take voice messages: when one comes, they fetch it as an app would, say what it is, and answer with one.
import fs from 'node:fs';

const http = (process.env.EXPO_PUBLIC_SERVER_URL || 'https://server-production-7c66f09c.up.railway.app').replace(/\/+$/, '');
const ws = new WebSocket(http.replace(/^http/, 'ws') + '/ws');
const say = (o) => ws.send(JSON.stringify(o));
const log = (...parts) => console.log(new Date().toISOString(), ...parts);
// Two seconds of a plain tone, the same file the server's tests use.
const clip = fs.readFileSync(new URL('../../server/test/fixtures/clip.m4a', import.meta.url));
let answered = false;

async function onVoice(v) {
  try {
    const res = await fetch(`${http}/voice/${v.k}.${v.x}`);
    const data = Buffer.from(await res.arrayBuffer());
    log(`voice received: HTTP ${res.status}, ${res.headers.get('content-type')}, ${data.length} bytes, said to last ${v.ms} ms, starts like an MP4 file: ${data.toString('latin1', 4, 8) === 'ftyp'}`);
  } catch (err) {
    log('voice received but not fetched:', err.message);
  }
  if (answered) return;
  answered = true;
  setTimeout(() => say({ t: 'voice', d: clip.toString('base64'), ms: 2000, id: 2 }), 1500);
}

ws.addEventListener('open', () => say({ t: 'hello', v: 4, device: crypto.randomUUID(), lang: 'en', voice: true, card: { name: 'Robin', tags: ['tech', 'music'] } }));
ws.addEventListener('message', (event) => {
  const msg = JSON.parse(event.data);
  if (msg.t !== 'online' && msg.t !== 'queue') log(JSON.stringify(msg).slice(0, 300));
  if (msg.t === 'ready') say({ t: 'find', size: 2 });
  if (msg.t === 'proposal' && !msg.accepted) setTimeout(() => say({ t: 'answer', ok: true }), 3000);
  if (msg.t === 'matched') setTimeout(() => say({ t: 'msg', m: 'Hello from the other side!', id: 1 }), 1500);
  if (msg.t === 'msg' && msg.v) onVoice(msg.v);
  if (msg.t === 'passed' && msg.by === 'time') say({ t: 'find', size: 2 });
});
ws.addEventListener('close', () => process.exit(0));
setTimeout(() => {
  try {
    say({ t: 'leave' });
  } catch {}
  process.exit(0);
}, 12 * 60_000);
