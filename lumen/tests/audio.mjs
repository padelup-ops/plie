// Bruitages et musique : rendus hors ligne dans un navigateur (sans haut-parleur), puis vérifiés.
// Chaque bruitage doit se faire entendre, ne pas saturer et se taire à temps ; la musique aussi.
//
//   node tests/audio.mjs                 (serveur lancé ; URL=… pour une autre adresse)
//   OUT=/un/dossier node tests/audio.mjs  écrit aussi un fichier WAV par son, pour les écouter
import { createRequire } from 'node:module';
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
const { chromium } = createRequire(import.meta.url)('playwright');
const URL = process.env.URL || 'http://localhost:8791';
const OUT = process.env.OUT || '';
const RATE = 44100;

// Durée la plus longue admise (secondes) : au-delà, un son traînerait sur le suivant.
const LIMIT = { shot_pulse: 0.5, shot_arc: 0.5, shot_vortex: 0.3, shot_needle: 0.5, shot_echo: 0.6, hit: 0.2, ui: 0.15, empty: 0.2, countdown: 0.3 };

function wav(channels) {
  const n = channels[0].length, buf = Buffer.alloc(44 + n * channels.length * 2);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * channels.length * 2, 4); buf.write('WAVEfmt ', 8);
  buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(channels.length, 22); buf.writeUInt32LE(RATE, 24);
  buf.writeUInt32LE(RATE * channels.length * 2, 28); buf.writeUInt16LE(channels.length * 2, 32); buf.writeUInt16LE(16, 34);
  buf.write('data', 36); buf.writeUInt32LE(n * channels.length * 2, 40);
  for (let i = 0; i < n; i++) for (let c = 0; c < channels.length; c++) buf.writeInt16LE(Math.round(Math.max(-1, Math.min(1, channels[c][i])) * 32767), 44 + (i * channels.length + c) * 2);
  return buf;
}

const browser = await chromium.launch();
const page = await browser.newPage();
page.on('pageerror', (e) => console.log('[page]', e.message));
await page.goto(URL + '/privacy.html');   // une page légère du même site : seuls les modules audio sont chargés

// Rend un son dans un contexte hors ligne, à plein volume (le pire cas pour la saturation).
const render = (what, seconds) => page.evaluate(async ({ what, seconds, RATE }) => {
  let off = null;
  window.AudioContext = class extends OfflineAudioContext { constructor() { super(2, Math.ceil(RATE * seconds), RATE); off = this; } };
  const tag = `?t=${Math.random()}`;
  const sfx = await import('/js/sfx.js' + tag);
  if (what.sfx) {
    sfx.setVolume(1); sfx.unlock(); sfx.play(what.sfx);
  } else {
    // la musique doit recevoir le même module de bruitages que celui qui vient d'être créé : on la charge par une copie
    const src = (await (await fetch('/js/music.js')).text()).replace("'./sfx.js'", `'${location.origin}/js/sfx.js${tag}'`);
    const music = await import(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
    sfx.unlock(); music.preview(what.music, what.steps);
  }
  if (!off) return null;
  const buf = await off.startRendering();
  return [0, 1].map((c) => Array.from(buf.getChannelData(c)));
}, { what, seconds, RATE });

function measure(ch) {
  let peak = 0, sum = 0, lastLoud = 0, bad = 0;
  for (let i = 0; i < ch[0].length; i++) {
    const v = Math.max(Math.abs(ch[0][i]), Math.abs(ch[1][i]));
    if (!Number.isFinite(v)) bad++;
    if (v > peak) peak = v;
    if (v > 0.003) lastLoud = i;
    sum += ch[0][i] * ch[0][i];
  }
  return { peak, rms: Math.sqrt(sum / ch[0].length), length: lastLoud / RATE, bad };
}

const names = await page.evaluate(async () => (await import('/js/sfx.js')).NAMES);
let failed = 0;
const fail = (msg) => { failed++; console.log('✗', msg); };
if (OUT) mkdirSync(OUT, { recursive: true });

for (const name of names) {
  const ch = await render({ sfx: name }, 2.2);
  if (!ch) { fail(`${name} : aucun contexte audio créé`); continue; }
  const m = measure(ch);
  const limit = LIMIT[name] ?? 1.9;
  console.log(`${name.padEnd(13)} crête ${m.peak.toFixed(2)} | efficace ${m.rms.toFixed(3)} | ${m.length.toFixed(2)} s`);
  if (m.bad) fail(`${name} : valeurs invalides`);
  if (m.peak < 0.02) fail(`${name} : inaudible`);
  if (m.peak > 0.98) fail(`${name} : sature (${m.peak.toFixed(2)})`);
  if (m.length > limit) fail(`${name} : dure ${m.length.toFixed(2)} s, plus que ${limit} s`);
  if (OUT) writeFileSync(path.join(OUT, `${name}.wav`), wav(ch));
}

for (const [scene, steps, seconds] of [['menu', 256, 37], ['game', 256, 37]]) {
  const ch = await render({ music: scene, steps }, seconds);
  if (!ch) { fail(`musique ${scene} : aucun contexte audio créé`); continue; }
  const m = measure(ch);
  console.log(`musique ${scene.padEnd(5)} crête ${m.peak.toFixed(2)} | efficace ${m.rms.toFixed(3)} | ${m.length.toFixed(1)} s`);
  if (m.bad) fail(`musique ${scene} : valeurs invalides`);
  if (m.rms < 0.01) fail(`musique ${scene} : inaudible`);
  if (m.peak > 0.9) fail(`musique ${scene} : trop forte (${m.peak.toFixed(2)})`);
  if (OUT) writeFileSync(path.join(OUT, `musique-${scene}.wav`), wav(ch));
}

await browser.close();
console.log(failed ? `\n${failed} problème(s)` : `\n${names.length} bruitages et 2 musiques vérifiés`);
process.exit(failed ? 1 : 0);
