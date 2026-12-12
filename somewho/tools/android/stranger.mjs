// The other person of the Android try-out: waits for a one-to-one chat, accepts the proposal, says hello.
const url = (process.env.EXPO_PUBLIC_SERVER_URL || 'https://server-production-7c66f09c.up.railway.app').replace(/^http/, 'ws') + '/ws';
const ws = new WebSocket(url);
const say = (o) => ws.send(JSON.stringify(o));
ws.addEventListener('open', () => say({ t: 'hello', v: 4, device: crypto.randomUUID(), lang: 'en', card: { name: 'Robin', tags: ['tech', 'music'] } }));
ws.addEventListener('message', (event) => {
  const msg = JSON.parse(event.data);
  if (msg.t !== 'online' && msg.t !== 'queue') console.log(new Date().toISOString(), JSON.stringify(msg).slice(0, 300));
  if (msg.t === 'ready') say({ t: 'find', size: 2 });
  if (msg.t === 'proposal' && !msg.accepted) setTimeout(() => say({ t: 'answer', ok: true }), 3000);
  if (msg.t === 'matched') setTimeout(() => say({ t: 'msg', m: 'Hello from the other side!', id: crypto.randomUUID() }), 1500);
  if (msg.t === 'passed' && msg.by === 'time') say({ t: 'find', size: 2 });
});
ws.addEventListener('close', () => process.exit(0));
setTimeout(() => {
  try {
    say({ t: 'leave' });
  } catch {}
  process.exit(0);
}, 12 * 60_000);
