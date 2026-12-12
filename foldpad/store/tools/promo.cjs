// Foldpad : la vidéo des réseaux. Le Duo ouvert à plat se plie, le pavé monte, puis les gestes ; ensuite l'iPhone et
// l'iPad, et les trois appareils ensemble sous la carte de fin.
//
//   node store/tools/promo.cjs <duo.glb> [langue] [format] [sortie.mp4]
//
//   langue : en (par défaut) ou fr.
//   format : 9x16 (1080 × 1920, par défaut : TikTok, Reels, Shorts, X) ou 4x5 (1080 × 1350 : fils d'Instagram, X, Reddit).
//   sortie : store/video/promo-<langue>-<format>.mp4, 60 images par seconde.
//
// La voix : si store/video/voice/<langue>/ contient les phrases (voice.py les enregistre, d'après promo-voice.json),
// chacune est posée à son instant (VOICE, plus bas) et la vidéo sort avec le son ; sinon elle est muette.
//
// Rien ne tourne en temps réel : pour chaque image, la scène (promo.html) reçoit l'instant et se dessine, puis
// l'horloge de la page avance (un peu plus vite que la vidéo : les gestes de la démonstration sont joués à 1,25×).
// Pour régler :  FRAMES=0,120,300   n'enregistre que ces images, en PNG, à côté de la sortie ;
//                EVERY=30           une image sur 30, réunies en une planche ;
//                SCALE=0.5          tout à demi-taille (plus rapide) ;  FPS=30 ;  STOP=3  s'arrête après 3 secondes ;
//                JOBS=4             le nombre de navigateurs qui se partagent le rendu ;  KEEP=1  garde les images
//                                   et la vidéo sans le son ;  MUX=1  ne refait que le son, sur cette vidéo gardée ;
//                VOICE=0            sans la voix.
const { spawn, spawnSync } = require('child_process');
const fs = require('fs'), path = require('path');
const { launch, open, ROOT } = require('./lib.cjs');
const MODEL = process.argv[2], LANG = process.argv[3] || 'en', FORMAT = process.argv[4] || '9x16';
const OUT = process.argv[5] || path.join(ROOT, 'store', 'video', `promo-${LANG}-${FORMAT}.mp4`);
if (!MODEL || !fs.existsSync(MODEL)) { console.error('usage : node promo.cjs <duo.glb> [langue] [format] [sortie.mp4]'); process.exit(1); }
const FPS = +process.env.FPS || 60, SCALE = +process.env.SCALE || 1, SPEED = 1.25, SS = +process.env.SS || 2;
const EVERY = +process.env.EVERY || 0;

// ------------------------------------------------------------------ les formats
// top : où commence le texte (fraction de la hauteur) ; endTop : la carte de fin. Puis les rectangles de l'image
// (gauche, haut, droite, bas, en fractions) où les appareils doivent tenir, plan par plan : sous le texte, toujours.
const FORMATS = {
  '9x16': { w: 1080, h: 1920, top: 0.122, endTop: 0.135,
    open: [0.13, 0.385, 0.87, 0.93], duo: [0.07, 0.42, 0.93, 0.9], click: [-0.03, 0.405, 1.5, 1.0], pinch: [-0.14, 0.4, 1.14, 1.0],
    phone: [0.18, 0.385, 0.82, 0.93], pad: [0.09, 0.385, 0.91, 0.93], all: [0.035, 0.5, 0.965, 0.9] },
  '4x5': { w: 1080, h: 1350, top: 0.058, endTop: 0.06,
    open: [0.2, 0.4, 0.8, 0.96], duo: [0.16, 0.44, 0.84, 0.94], click: [0.1, 0.43, 1.3, 1.02], pinch: [0.05, 0.42, 0.95, 1.02],
    phone: [0.25, 0.4, 0.75, 0.96], pad: [0.2, 0.4, 0.8, 0.96], all: [0.1, 0.6, 0.9, 0.95] },
};
const F = FORMATS[FORMAT];
if (!F) { console.error('format inconnu :', FORMAT); process.exit(1); }

// ------------------------------------------------------------------ les textes
const COPY = {
  en: {
    tags: { duo: 'Safari · iPhone Duo', phone: 'Safari · iPhone', pad: 'Safari · iPad' },
    ask: { lines: ['What if Safari', 'had a <i>trackpad?</i>'] },
    meet: { lines: ['Now it', '<i>does.</i>'], sub: 'Foldpad adds a trackpad and a cursor to Safari.' },
    click: { lines: ['Tap', 'to <i>click.</i>'] },
    scroll: { lines: ['Two fingers', 'to <i>scroll.</i>'] },
    zoom: { lines: ['Pinch', 'to <i>zoom.</i>'] },
    all: { lines: ['Every gesture', 'of a <i>trackpad.</i>'], sub: 'Double-click, right-click, drag and drop.' },
    phone: { lines: ['Also on', '<i>iPhone.</i>'], sub: 'Every iPhone since iPhone 8, on iOS 16.4 or later.' },
    pad: { lines: ['And on', '<i>iPad.</i>'], sub: 'Every iPad on iPadOS 16.4 or later.' },
    end: { line: 'A trackpad for Safari', cta: 'Free on the App Store', tag: 'iPhone Duo · iPhone · iPad' },
  },
  fr: {
    tags: { duo: 'Safari · iPhone Duo', phone: 'Safari · iPhone', pad: 'Safari · iPad' },
    ask: { lines: ['Et si Safari', 'avait un <i>trackpad ?</i>'] },
    meet: { lines: ['C’est', '<i>fait.</i>'], sub: 'Foldpad ajoute un trackpad et un curseur à Safari.' },
    click: { lines: ['Touchez', 'pour <i>cliquer.</i>'] },
    scroll: { lines: ['Deux doigts', 'pour <i>défiler.</i>'] },
    zoom: { lines: ['Pincez', 'pour <i>zoomer.</i>'] },
    all: { lines: ['Tous les gestes', 'd’un <i>trackpad.</i>'], sub: 'Double-clic, clic droit, glisser-déposer.' },
    phone: { lines: ['Aussi sur', '<i>iPhone.</i>'], sub: 'Dès l’iPhone 8, sous iOS 16.4 ou plus récent.' },
    pad: { lines: ['Et sur', '<i>iPad.</i>'], sub: 'Tous les iPad sous iPadOS 16.4 ou plus récent.' },
    end: { line: 'Un trackpad pour Safari', cta: 'Gratuit sur l’App Store', tag: 'iPhone Duo · iPhone · iPad' },
  },
};
const C = COPY[LANG];
if (!C) { console.error('langue inconnue :', LANG); process.exit(1); }

// ------------------------------------------------------------------ le déroulé (en secondes de vidéo)
// Les coupes : le Duo ouvert qui se plie (0), puis un plan par geste, l'iPhone, l'iPad, les trois ensemble.
const T = { click: 4.5, scroll: 6.2, zoom: 8.65, all: 10.85, phone: 13.0, pad: 15.3, end: 17.6, stop: 22.4 };
// Un point de vue : ce qu'on regarde (en mètres ; le sol est y = 0, la charnière du Duo passe par l'origine), d'où
// (az, el, en radians), et le rectangle de l'image où les appareils doivent tenir (la scène en tire la distance).
const K = (t, at, az, el, fit, more = {}) => ({ t, x: at[0], y: at[1], z: at[2], az, el, fit, fov: 24, ...more });
// Le même rectangle, un peu plus petit : un plan qui commence là et finit sur le rectangle entier s'approche doucement.
const far = (r, k = 0.93) => { const cx = (r[0] + r[2]) / 2, cy = (r[1] + r[3]) / 2; return [cx + (r[0] - cx) * k, cy + (r[1] - cy) * k, cx + (r[2] - cx) * k, cy + (r[3] - cy) * k]; };
const DUO = [0, 0.03, 0.016], PHONE = [0, 0.074, 0], PAD = [0, 0.124, 0], ALL = [0.012, 0.1, 0.01];
const camera = [
  // Le Duo ouvert, vu de haut ; il se plie, et l'on descend devant lui.
  K(0, [0, 0, 0], 0.02, 1.2, far(F.open, 0.96)),
  K(0.9, [0, 0, 0], -0.02, 1.18, F.open),
  K(1.55, [0, 0.015, 0.008], -0.18, 0.92, F.duo),
  K(2.25, DUO, -0.36, 0.6, F.duo),
  K(T.click, DUO, -0.18, 0.56, F.duo),
  // Le clic : tout près de la page, du côté du bouton.
  K(T.click, DUO, -0.36, 0.5, far(F.click), { cut: true }),
  K(T.scroll, DUO, -0.22, 0.54, F.click),
  // Le défilement : de l'autre côté, un peu plus haut.
  K(T.scroll, DUO, 0.42, 0.72, far(F.duo), { cut: true }),
  K(T.zoom, DUO, 0.22, 0.66, F.duo),
  // Le pincement : au-dessus du pavé.
  K(T.zoom, DUO, -0.12, 0.98, far(F.pinch), { cut: true }),
  K(T.all, DUO, 0.08, 0.9, F.pinch),
  // Tous les gestes : de face, bas.
  K(T.all, DUO, -0.44, 0.46, far(F.duo), { cut: true }),
  K(T.phone, DUO, -0.26, 0.5, F.duo),
  // L'iPhone, debout.
  K(T.phone, PHONE, 0.36, 0.14, far(F.phone), { cut: true }),
  K(T.pad, PHONE, 0.16, 0.11, F.phone),
  // L'iPad, debout.
  K(T.pad, PAD, -0.38, 0.13, far(F.pad), { cut: true }),
  K(T.end, PAD, -0.18, 0.1, F.pad),
  // Les trois ensemble, sous la carte de fin.
  K(T.end, ALL, 0.12, 0.17, F.all, { cut: true }),
  K(T.end + 2.4, ALL, 0.02, 0.15, far(F.all, 0.97)),
  K(T.stop, ALL, -0.03, 0.145, far(F.all, 0.955), { stop: true }),
];
const ALONE = { duo: [0, 0, 0] };
const timeline = {
  top: F.top, endTop: F.endTop, camera,
  // Où sont les appareils : [x, z, tourné de, et d'où il arrive en tournant].
  sets: [
    { t: 0, place: ALONE },
    { t: T.phone, place: { phone: [0, 0, -0.3, -0.62] } },
    { t: T.pad, place: { pad: [0, 0, 0.3, 0.6] } },
    { t: T.end, place: { duo: [-0.118, 0.085, 0.44, 0.66], pad: [0.03, -0.035, 0.14, 0.32], phone: [0.142, 0.075, -0.36, -0.62] } },
  ],
  fold: [[0, 180], [0.9, 180], [2.1, 95, 'io']],           // l'angle du Duo, en degrés
  out: [[0, 0], [1.55, 0], [2.2, 1, 'out']],                // le pavé sorti (0 : la page seule, 1 : le pavé en bas)
  gain: [[0, 1]],                                           // la force du reflet du sol
  veil: [[0, 0]],
  head: [[0, 1], [T.end - 0.2, 1], [T.end, 0, 'lin']],
  tags: [{ t: 0, s: C.tags.duo }, { t: T.phone, s: C.tags.phone }, { t: T.pad, s: C.tags.pad }],
  captions: [
    { ...C.ask, t0: -2, t1: 1.9 },
    { ...C.meet, t0: 2.15, t1: T.click - 0.24 },
    { ...C.click, t0: T.click, t1: T.scroll - 0.24 },
    { ...C.scroll, t0: T.scroll, t1: T.zoom - 0.24 },
    { ...C.zoom, t0: T.zoom, t1: T.all - 0.24 },
    { ...C.all, t0: T.all, t1: T.phone - 0.24 },
    { ...C.phone, t0: T.phone, t1: T.pad - 0.24 },
    { ...C.pad, t0: T.pad, t1: T.end - 0.24 },
  ],
  // Les gestes : quel appareil, lequel, quand.
  cues: [
    { t: 2.3, dev: 'duo', play: 'tour' },
    { t: T.click + 0.02, dev: 'duo', play: 'click' },
    { t: T.scroll + 0.06, dev: 'duo', play: 'scroll' },
    { t: T.zoom + 0.06, dev: 'duo', play: 'zoom' },
    { t: T.all + 0.06, dev: 'duo', play: 'double' },
    { t: T.phone + 0.12, dev: 'phone', play: 'scroll' },
    { t: T.pad + 0.12, dev: 'pad', play: 'click' },
    { t: T.end + 0.02, dev: 'phone', play: 'rest' },
    { t: T.end + 0.5, dev: 'duo', play: 'right' },
    { t: T.end + 1.5, dev: 'pad', play: 'double' },
    { t: T.end + 2.4, dev: 'phone', play: 'click' },
    { t: T.end + 3.1, dev: 'duo', play: 'scroll' },
  ],
  end: { t: T.end + 0.25, icon: '/icon/icon-1024.png', ...C.end },
};

// La voix : quelle phrase, à quel instant (son premier son). Chaque phrase finit avant la coupe suivante.
const VOICE = {
  en: [['ask', 0.2], ['does', 2.3], ['meet', 3.4], ['click', T.click + 0.18], ['scroll', T.scroll + 0.16], ['zoom', T.zoom + 0.17], ['all', T.all + 0.15],
    ['phone', T.phone + 0.2], ['pad', T.pad + 0.2], ['end', T.end + 0.4]],
};

// ------------------------------------------------------------------ le rendu
// Les images coûtent cher (le navigateur dessine la 3D sans carte graphique) : le rendu est partagé entre plusieurs
// navigateurs, chacun rejouant le début du déroulé sans le dessiner pour arriver à sa part (PART=i/n) dans le même
// état que les autres. Les images vont dans un dossier, puis ffmpeg en fait la vidéo.
const W = Math.round(F.w * SCALE), H = Math.round(F.h * SCALE), N = Math.round(Math.min(T.stop, +process.env.STOP || 1e9) * FPS);
const only = process.env.FRAMES ? process.env.FRAMES.split(',').map(Number) : EVERY ? Array.from({ length: Math.ceil(N / EVERY) }, (_, i) => i * EVERY) : null;
const FRAMES = OUT.replace(/\.mp4$/, '-frames'), IMAGES = OUT.replace(/\.mp4$/, '-images'), SILENT = OUT.replace(/\.mp4$/, '.video.mp4');
const name = n => path.join(FRAMES, String(n).padStart(5, '0') + '.jpg');

async function render(from, to, keep) {
  const browser = await launch(), { page } = await open(browser, MODEL, LANG, W, H, 'promo.html', `&ss=${SS}`);
  const fitted = await page.evaluate(tl => window.promo.init(tl), timeline);
  if (from === 0) fitted.titles.forEach((k, i) => { if (k < 0.86) console.warn(`à revoir : le titre ${i + 1} est réduit à ${Math.round(k * 100)} %`); });
  if (process.env.TRACE) console.log(fitted.camera.map(k => JSON.stringify(k)).join('\n'));
  let carry = 0;
  for (let n = 0; n < to; n++) {
    const draw = n >= from && (!keep || keep.includes(n));
    await page.evaluate(([t, draw]) => window.promo.at(t, draw), [n / FPS, draw]);
    if (draw) await page.screenshot(keep ? { path: path.join(IMAGES, String(n).padStart(4, '0') + '.png') } : { path: name(n), type: 'jpeg', quality: 97 });
    carry += 1000 / FPS * SPEED; const ms = Math.floor(carry); carry -= ms; await page.clock.runFor(ms);
  }
  await browser.close();
}

/** Pose la voix sur la vidéo muette : chaque phrase à son instant, puis le tout au niveau sonore des réseaux
 *  (−14 LUFS). Sans voix pour cette langue, la vidéo reste muette. */
function sound(silent, out) {
  const dir = path.join(ROOT, 'store', 'video', 'voice', LANG), lines = process.env.VOICE === '0' ? null : VOICE[LANG];
  if (!lines || !lines.every(([n]) => fs.existsSync(path.join(dir, n + '.wav')))) { fs.copyFileSync(silent, out); return 'sans voix'; }
  const seconds = f => +spawnSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f]).stdout.toString();
  const total = seconds(silent);
  lines.forEach(([n, t], i) => { const end = t + seconds(path.join(dir, n + '.wav')) - 0.15, next = i + 1 < lines.length ? lines[i + 1][1] : total; if (end > next) console.warn(`à revoir : « ${n} » finit à ${end.toFixed(2)} s, après le début de la phrase suivante (${next} s)`); });
  const inputs = lines.flatMap(([n]) => ['-i', path.join(dir, n + '.wav')]);
  const mix = first => lines.map(([, t], i) => `[${i + first}:a]adelay=${Math.round(t * 1000)}:all=1[v${i}]`).join(';') + ';' + lines.map((_, i) => `[v${i}]`).join('')
    + `amix=inputs=${lines.length}:normalize=0:dropout_transition=0,apad=whole_dur=${total},highpass=f=70,acompressor=threshold=-20dB:ratio=2.5:attack=8:release=140,aresample=48000,pan=stereo|c0=c0|c1=c0`;
  // D'abord mesurer le niveau du mixage (tel qu'il sortira : la même voix dans les deux oreilles), puis le monter d'un
  // seul gain : la voix garde ses nuances. Le limiteur ne sert qu'à retenir une pointe.
  const LEVEL = -14;
  const probe = spawnSync('ffmpeg', ['-hide_banner', ...inputs, '-filter_complex', mix(0) + `,loudnorm=I=${LEVEL}:TP=-1.5:LRA=11:print_format=json`, '-f', 'null', '-']).stderr.toString();
  const level = +(/"input_i"\s*:\s*"(-?[\d.]+)"/.exec(probe) || [])[1];
  if (!isFinite(level)) { console.error('la mesure du son a échoué'); process.exit(1); }
  const ff = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', silent, ...inputs, '-filter_complex', mix(1) + `,volume=${(LEVEL - level).toFixed(2)}dB,alimiter=limit=0.84:level=false[a]`,
    '-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-t', String(total), '-movflags', '+faststart', out], { stdio: 'inherit' });
  if (ff.status) process.exit(1);
  return `voix : ${lines.length} phrases, montées de ${(LEVEL - level).toFixed(1)} dB`;
}

(async () => {
  const started = Date.now();
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  if (process.env.PART) {                                   // une part du rendu, lancée par le script lui-même
    const [i, n] = process.env.PART.split('/').map(Number);
    return render(Math.round(N * i / n), Math.round(N * (i + 1) / n), null);
  }
  if (only) {                                               // quelques images, pour régler
    fs.rmSync(IMAGES, { recursive: true, force: true }); fs.mkdirSync(IMAGES, { recursive: true });
    await render(0, Math.max(...only) + 1, only);
    if (EVERY) {
      // La planche : toutes les images gardées, en petit, pour voir le déroulé d'un coup d'œil.
      const cols = Math.min(11, only.length);
      spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-pattern_type', 'glob', '-i', path.join(IMAGES, '*.png'), '-vf', `scale=360:-1,tile=${cols}x${Math.ceil(only.length / cols)}`, '-frames:v', '1', OUT.replace(/\.mp4$/, '-planche.png')], { stdio: 'inherit' });
    }
    return console.log(IMAGES);
  }
  if (process.env.MUX) return console.log(OUT, sound(SILENT, OUT));
  fs.rmSync(FRAMES, { recursive: true, force: true }); fs.mkdirSync(FRAMES, { recursive: true });
  const jobs = +process.env.JOBS || 4;
  const codes = await Promise.all(Array.from({ length: jobs }, (_, i) => new Promise(done => spawn(process.execPath, process.argv.slice(1), { env: { ...process.env, PART: `${i}/${jobs}` }, stdio: 'inherit' }).on('close', done))));
  const missing = Array.from({ length: N }, (_, n) => n).filter(n => !fs.existsSync(name(n)));
  if (codes.some(c => c) || missing.length) { console.error(`rendu incomplet : ${missing.length} images manquent`); process.exit(1); }
  // Un grain très léger (il évite les bandes dans les noirs une fois la vidéo compressée), les couleurs dites en clair.
  const ff = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(FRAMES, '%05d.jpg'),
    '-vf', 'scale=out_color_matrix=bt709:out_range=tv,noise=c0s=2:c0f=t+u,format=yuv420p', '-c:v', 'libx264', '-preset', 'slow', '-crf', '16',
    '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', SILENT], { stdio: 'inherit' });
  if (ff.status) process.exit(1);
  const voice = sound(SILENT, OUT);
  if (!process.env.KEEP) { fs.rmSync(FRAMES, { recursive: true, force: true }); fs.rmSync(SILENT, { force: true }); }
  console.log(`${OUT}  ${N} images, ${(N / FPS).toFixed(1)} s, ${voice}, en ${((Date.now() - started) / 1000).toFixed(0)} s`);
})();
