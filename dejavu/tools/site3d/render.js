// Rewind Mirror : fabrique les rendus 3D du site à partir du modèle articulé de l'iPhone Duo et d'une vraie vidéo.
//
//   git show origin/ci-foldboard-video-src:duo.glb > /chemin/duo.glb     (le modèle n'est pas dans cette branche : trop lourd)
//   curl -o /chemin/danseuse.mp4 https://assets.mixkit.co/videos/43472/43472-720.mp4
//   node dejavu/tools/site3d/render.js /chemin/duo.glb /chemin/danseuse.mp4 [dossier de travail]
//
// La vidéo (« Ballerina Performing Graceful Movements », banque Mixkit, licence gratuite Mixkit) joue le rôle de ce que
// filme la caméra. Elle est tournée au ralenti : on l'accélère de moitié pour retrouver un geste à vitesse normale.
//
// Sorties dans dejavu/site/assets/3d : la couverture (hero-fr/en.mp4), le Duo vu de dos avec son écran extérieur
// (outer.mp4), le Duo qu'on plie image par image (fold-fr/en-00.webp …), le Duo fermé, écran découpé, pour y poser le
// miroir de la page (closed.webp, closed.json), la boucle que ce miroir rejoue (demo.mp4) et les deux postures
// (posture-closed/open-fr/en.webp). Ni le modèle ni la vidéo d'origine ne sont copiés sur le site.
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs'), path = require('path');

const HERE = __dirname, REPO = path.resolve(HERE, '../../..');
const MODEL = path.resolve(process.argv[2] || 'duo.glb');
const CLIP = path.resolve(process.argv[3] || 'danseuse.mp4');
const WORK = path.resolve(process.argv[4] || path.join(require('os').tmpdir(), 'rewindmirror-3d'));
const OUT = path.join(REPO, 'dejavu/site/assets/3d');
const LIB = path.join(REPO, 'clapet/tools/video/render/lib');
const ONLY = (process.env.ONLY || 'feed,hero,outer,fold,closed,postures').split(',');
const BG = '#0d0d0c', FPS = 24, LOOP = 10;
// La vidéo : accélérée 1,5 fois, éclaircie (la salle est sombre, et l'écran du Duo est petit dans l'image).
const LOOK = `setpts=PTS/1.5,fps=${FPS},eq=gamma=1.5:saturation=1.25:contrast=1.15`;
const LOOP_START = 4;   // la boucle : de 4 s à 14 s de la vidéo accélérée
const FROZEN = 15.6;    // l'instant où la molette arrête l'image

const ffmpeg = (...args) => execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...args], { stdio: 'inherit' });
const count = dir => fs.readdirSync(dir).filter(f => f.endsWith('.jpg')).length;

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const FEED = path.join(WORK, 'feed');
  for (const set of ['loop', 'line']) fs.mkdirSync(path.join(FEED, set), { recursive: true });

  // 0. La vidéo, image par image : d'un bout à l'autre (« line »), et dix secondes qui se rebouclent (« loop » : la
  //    dernière demi-seconde se fond dans celle qui précède le début, la boucle n'a donc pas de couture).
  if (ONLY.includes('feed')) {
    ffmpeg('-i', CLIP, '-vf', LOOK, '-q:v', '3', path.join(FEED, 'line', '%04d.jpg'));
    ffmpeg('-i', CLIP, '-filter_complex',
      `[0:v]${LOOK},split[a][b];[a]trim=${LOOP_START}:${LOOP_START + LOOP},setpts=PTS-STARTPTS[A];` +
      `[b]trim=${LOOP_START - 0.5}:${LOOP_START},setpts=PTS-STARTPTS[B];[A][B]xfade=transition=fade:duration=0.5:offset=${LOOP - 0.5}[v]`,
      '-map', '[v]', '-frames:v', String(FPS * LOOP), '-q:v', '3', path.join(FEED, 'loop', '%04d.jpg'));
    // La même boucle, en petit, pour le miroir à essayer de la page.
    ffmpeg('-framerate', String(FPS), '-i', path.join(FEED, 'loop', '%04d.jpg'), '-vf', 'crop=720:1040:0:60,scale=360:520', '-c:v', 'libx264',
      '-preset', 'slow', '-crf', '27', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', path.join(OUT, 'demo.mp4'));
    ffmpeg('-i', path.join(FEED, 'loop', '0001.jpg'), '-vf', 'crop=720:1040:0:60,scale=360:520', '-c:v', 'libwebp', '-quality', '80', path.join(OUT, 'demo.webp'));
    console.log('vidéo', count(path.join(FEED, 'line')), 'images,', count(path.join(FEED, 'loop')), 'en boucle');
  }

  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage();
  page.on('pageerror', e => console.log('erreur :', e.message));
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.glb': 'model/gltf-binary', '.jpg': 'image/jpeg' };
  await page.route('http://local/**', route => {
    const p = new URL(route.request().url()).pathname;
    const file = p === '/model/duo.glb' ? MODEL : p.startsWith('/lib/') ? path.join(LIB, p.slice(5))
      : p.startsWith('/feed/') ? path.join(FEED, p.slice(6)) : path.join(HERE, p.slice(1));
    if (!fs.existsSync(file)) return route.fulfill({ status: 404, body: 'absent' });
    route.fulfill({ body: fs.readFileSync(file), contentType: types[path.extname(file)] || 'application/octet-stream' });
  });
  await page.goto('http://local/stage.html');
  await page.evaluate(() => window.ready);
  await page.evaluate(sizes => window.setFeed(sizes), { loop: count(path.join(FEED, 'loop')), line: count(path.join(FEED, 'line')) });
  const shot = async (file, options) => {
    const r = await page.evaluate(o => window.draw(o), options);
    fs.writeFileSync(file, Buffer.from(r.png.split(',')[1], 'base64'));
    return r;
  };
  const webp = (name, quality = 82) => ffmpeg('-i', path.join(WORK, name + '.png'), '-c:v', 'libwebp', '-quality', String(quality), path.join(OUT, name + '.webp'));
  const video = (prefix, out, poster) => {
    ffmpeg('-framerate', String(FPS), '-i', path.join(WORK, prefix + '%03d.png'), '-c:v', 'libx264', '-preset', 'slow', '-crf', '25',
      '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', path.join(OUT, out + '.mp4'));
    ffmpeg('-i', path.join(WORK, prefix + String(poster).padStart(3, '0') + '.png'), '-c:v', 'libwebp', '-quality', '84', path.join(OUT, out + '.webp'));
  };

  // 1. La couverture : le Duo ouvert comme un livre, le direct à gauche, trois secondes plus tôt à droite. Boucle de 10 s.
  if (ONLY.includes('hero')) for (const lang of ['fr', 'en']) {
    for (let i = 0; i < FPS * LOOP; i++) {
      const t = i / FPS, turn = 2 * Math.PI * t / LOOP;
      await shot(path.join(WORK, `hero-${String(i).padStart(3, '0')}.png`), {
        width: 1000, height: 800, background: BG, dist: 0.48, x: -0.008, y: 0.004,
        fold: 0.42 + 0.06 * Math.sin(turn), spin: -0.36 + 0.07 * Math.sin(turn), tilt: -0.2 + 0.03 * Math.cos(turn),
        screen: { lang, delay: 3, time: t },
      });
    }
    video('hero-', 'hero-' + lang, 150);
    console.log('couverture', lang);
  }

  // 2. Duo ouvert vu de dos : les caméras, et l'écran extérieur qui montre le reflet à la personne filmée. Boucle de 10 s.
  if (ONLY.includes('outer')) {
    for (let i = 0; i < FPS * LOOP; i++) {
      const t = i / FPS, turn = 2 * Math.PI * t / LOOP;
      await shot(path.join(WORK, `outer-${String(i).padStart(3, '0')}.png`), {
        width: 880, height: 660, background: BG, dist: 0.52,
        fold: 0.12, spin: Math.PI - 0.42 + 0.08 * Math.sin(turn), tilt: 0.1 + 0.03 * Math.cos(turn),
        screen: { delay: 3, time: t },
      });
    }
    video('outer-', 'outer', 150);
    console.log('écran extérieur');
  }

  // 3. La molette : 41 images, du téléphone à plat au téléphone plié de 58°. L'écran recule de 10 secondes.
  if (ONLY.includes('fold')) for (const lang of ['fr', 'en']) {
    for (let i = 0; i <= 40; i++) {
      const bend = i / 40, name = `fold-${lang}-${String(i).padStart(2, '0')}`;
      await shot(path.join(WORK, name + '.png'), {
        width: 960, height: 720, background: BG, dist: 0.5, x: -0.01, y: -0.002,
        fold: 0.725 * bend, spin: 0.42, tilt: -0.62,
        screen: { lang, feed: 'line', delay: 3, time: FROZEN, frozen: FROZEN, back: 10 * bend },
      });
      webp(name, 80);
    }
    console.log('molette', lang);
  }

  // 4. Le Duo fermé, de face : l'écran extérieur est découpé (transparent) pour que la page y montre son propre miroir.
  if (ONLY.includes('closed')) {
    const W = 760, H = 1040;
    const r = await shot(path.join(WORK, 'closed.png'), { width: W, height: H, fov: 9, dist: 0.9, fold: 2.25, spin: Math.PI / 2, tilt: 0, cut: 'outer', rectOf: 'outer' });
    webp('closed', 90);
    const rect = { left: r.rect[0] / W, top: r.rect[1] / H, right: r.rect[2] / W, bottom: r.rect[3] / H };
    fs.writeFileSync(path.join(OUT, 'closed.json'), JSON.stringify({ width: W, height: H, screen: rect }));
    console.log('fermé', JSON.stringify(rect));
  }

  // 5. Deux postures en image fixe : fermé (le miroir plein écran) et ouvert (la console).
  if (ONLY.includes('postures')) for (const lang of ['fr', 'en']) {
    await shot(path.join(WORK, `posture-closed-${lang}.png`), {
      width: 700, height: 900, background: BG, fov: 14, dist: 0.62, fold: 2.25, spin: Math.PI / 2 - 0.34, tilt: -0.08,
      screen: { lang, delay: 3, time: 8.6, cover: true },
    });
    webp(`posture-closed-${lang}`, 86);
    await shot(path.join(WORK, `posture-open-${lang}.png`), {
      width: 1400, height: 900, background: BG, dist: 0.39, fold: 0.1, spin: -0.2, tilt: -0.16,
      screen: { lang, delay: 3, time: 8.6 },
    });
    webp(`posture-open-${lang}`, 86);
    console.log('postures', lang);
  }
  await browser.close();
})();
