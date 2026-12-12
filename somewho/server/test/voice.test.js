import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createVoices, sniff } from '../src/voice.js';

const fixtures = path.join(path.dirname(fileURLToPath(import.meta.url)), 'fixtures');
const m4a = fs.readFileSync(path.join(fixtures, 'clip.m4a'));
const webm = fs.readFileSync(path.join(fixtures, 'clip.webm'));

test('a sound file is recognised by its first bytes, whatever it is said to be', () => {
  assert.equal(sniff(m4a), 'm4a');
  assert.equal(sniff(webm), 'webm');
  assert.equal(sniff(Buffer.from('<html><script>alert(1)</script></html>')), null);
  assert.equal(sniff(Buffer.from('RIFF....WAVEfmt ')), null);
  assert.equal(sniff(Buffer.alloc(4)), null);
  assert.equal(sniff('ftyp'), null);
});

test('a clip is kept under a name nobody can guess and given back as it came', () => {
  const voices = createVoices({ perRoom: 5, budgetBytes: 1e6, lingerMs: 1000 });
  const room = {};
  const clip = voices.put(room, m4a, 2000);
  assert.match(clip.k, /^[0-9a-f]{32}$/);
  assert.deepEqual({ x: clip.x, ms: clip.ms }, { x: 'm4a', ms: 2000 });
  assert.equal(voices.get(clip.k).data, m4a);
  assert.equal(voices.get(clip.k).type, 'audio/mp4');
  assert.equal(voices.put(room, webm, 1500).x, 'webm');
  assert.equal(voices.put(room, Buffer.from('not a sound file at all'), 1000), null);
  assert.equal(voices.get('0'.repeat(32)), null);
  assert.deepEqual(voices.stats(), { clips: 2, bytes: m4a.length + webm.length });
});

test('a chat keeps its latest clips only, and all the clips together stay within the memory allowed', () => {
  const voices = createVoices({ perRoom: 2, budgetBytes: m4a.length * 3, lingerMs: 1000 });
  const one = {};
  const first = voices.put(one, m4a, 1000);
  const second = voices.put(one, m4a, 1000);
  const third = voices.put(one, m4a, 1000);
  assert.equal(voices.get(first.k), null);
  assert.ok(voices.get(second.k) && voices.get(third.k));
  // Two more from another chat: the oldest clip of all goes.
  const other = {};
  const fourth = voices.put(other, m4a, 1000);
  const fifth = voices.put(other, m4a, 1000);
  assert.equal(voices.get(second.k), null);
  assert.ok(voices.get(third.k) && voices.get(fourth.k) && voices.get(fifth.k));
  assert.equal(voices.stats().bytes, m4a.length * 3);
});

test('the clips of a chat are forgotten a little after it ends, not before', () => {
  const voices = createVoices({ perRoom: 5, budgetBytes: 1e6, lingerMs: 1000 });
  const room = {};
  const still = {};
  const clip = voices.put(room, m4a, 1000);
  const kept = voices.put(still, webm, 1000);
  voices.sweep(5000);
  assert.ok(voices.get(clip.k));
  voices.close(room, 10_000);
  voices.sweep(10_500);
  assert.ok(voices.get(clip.k), 'a report filed just after the chat can still carry it');
  voices.sweep(11_000);
  assert.equal(voices.get(clip.k), null);
  assert.ok(voices.get(kept.k));
  assert.deepEqual(voices.stats(), { clips: 1, bytes: webm.length });
});
