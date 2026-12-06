// Rewind Mirror : fabrique les rendus 3D du site à partir du modèle articulé de l'iPhone Duo.
//
//   git show origin/ci-foldboard-video-src:duo.glb > /chemin/duo.glb     (le modèle n'est pas dans cette branche : trop lourd)
//   node dejavu/tools/site3d/render.js /chemin/duo.glb [dossier de travail]
//
// Sorties dans clapet/tools/site/rewindmirror/assets/3d : la couverture (hero-fr/en.mp4), le Duo vu de dos avec son écran
// extérieur (outer.mp4), le Duo qu'on plie image par image (fold-fr/en-00.webp …) et le Duo fermé, écran découpé, pour y
// poser le miroir de la page (closed.webp, closed.json). Le modèle lui-même n'est jamais copié sur le site.
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs'), path = require('path');

const HERE = __dirname, REPO = path.resolve(HERE, '../../..');
const MODEL = path.resolve(process.argv[2] || 'duo.glb');
const WORK = path.resolve(process.argv[3] || path.join(require('os').tmpdir(), 'rewindmirror-3d'));
const OUT = path.join(REPO, 'clapet/tools/site/rewindmirror/assets/3d');
const LIB = path.join(REPO, 'clapet/tools/video/render/lib');
const ONLY = (process.env.ONLY || 'hero,outer,fold,closed').split(',');
const BG = '#0d0d0c', FPS = 24, LOOP = 6;

const ffmpeg = (...args) => execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...args], { stdio: 'inherit' });
const ease = x => x < 0 ? 0 : x > 1 ? 1 : x * x * (3 - 2 * x);

(async () => {
  fs.mkdirSync(WORK, { recursive: true }); fs.mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage();
  page.on('pageerror', e => console.log('erreur :', e.message));
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.glb': 'model/gltf-binary' };
  await page.route('http://local/**', route => {
    const p = new URL(route.request().url()).pathname;
    const file = p === '/model/duo.glb' ? MODEL : p.startsWith('/lib/') ? path.join(LIB, p.slice(5)) : path.join(HERE, p.slice(1));
    if (!fs.existsSync(file)) return route.fulfill({ status: 404, body: 'absent' });
    route.fulfill({ body: fs.readFileSync(file), contentType: types[path.extname(file)] || 'application/octet-stream' });
  });
  await page.goto('http://local/stage.html');
  await page.evaluate(() => window.ready);
  const shot = async (file, options) => {
    const r = await page.evaluate(o => window.draw(o), options);
    fs.writeFileSync(file, Buffer.from(r.png.split(',')[1], 'base64'));
    return r;
  };
  const clean = prefix => fs.readdirSync(WORK).filter(f => f.startsWith(prefix)).forEach(f => fs.unlinkSync(path.join(WORK, f)));
  const video = (prefix, out, poster) => {
    ffmpeg('-framerate', String(FPS), '-i', path.join(WORK, prefix + '%03d.png'), '-c:v', 'libx264', '-preset', 'slow', '-crf', '24',
      '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', path.join(OUT, out + '.mp4'));
    ffmpeg('-i', path.join(WORK, prefix + String(poster).padStart(3, '0') + '.png'), '-c:v', 'libwebp', '-quality', '84', path.join(OUT, out + '.webp'));
  };

  // 1. La couverture : le Duo ouvert comme un livre, le direct à gauche, trois secondes plus tôt à droite. Boucle de 6 s.
  if (ONLY.includes('hero')) for (const lang of ['fr', 'en']) {
    clean('hero-');
    for (let i = 0; i < FPS * LOOP; i++) {
      const t = i / FPS, turn = 2 * Math.PI * t / LOOP;
      await shot(path.join(WORK, `hero-${String(i).padStart(3, '0')}.png`), {
        width: 1000, height: 800, background: BG, dist: 0.48, x: -0.008, y: 0.004,
        fold: 0.42 + 0.06 * Math.sin(turn), spin: -0.36 + 0.07 * Math.sin(turn), tilt: -0.2 + 0.03 * Math.cos(turn),
        screen: { lang, delay: 3, time: 6 + t },
      });
    }
    video('hero-', 'hero-' + lang, 30);
    console.log('couverture', lang);
  }

  // 2. Duo ouvert vu de dos : les caméras, et l'écran extérieur qui montre le reflet à la personne filmée. Boucle de 6 s.
  if (ONLY.includes('outer')) {
    clean('outer-');
    for (let i = 0; i < FPS * LOOP; i++) {
      const t = i / FPS, turn = 2 * Math.PI * t / LOOP;
      await shot(path.join(WORK, `outer-${String(i).padStart(3, '0')}.png`), {
        width: 880, height: 660, background: BG, dist: 0.52,
        fold: 0.12, spin: Math.PI - 0.42 + 0.08 * Math.sin(turn), tilt: 0.1 + 0.03 * Math.cos(turn),
        screen: { delay: 3, time: 6 + t },
      });
    }
    video('outer-', 'outer', 30);
    console.log('écran extérieur');
  }

  // 3. La molette : 41 images, du téléphone à plat au téléphone plié de 58°. L'écran recule de 10 secondes.
  if (ONLY.includes('fold')) for (const lang of ['fr', 'en']) {
    for (let i = 0; i <= 40; i++) {
      const bend = i / 40, name = `fold-${lang}-${String(i).padStart(2, '0')}`;
      await shot(path.join(WORK, name + '.png'), {
        width: 960, height: 720, background: BG, dist: 0.5, x: -0.01, y: -0.002,
        fold: 0.725 * bend, spin: 0.42, tilt: -0.62,
        screen: { lang, delay: 3, time: 21.6, frozen: 21.6, back: 10 * bend },
      });
      ffmpeg('-i', path.join(WORK, name + '.png'), '-c:v', 'libwebp', '-quality', '80', path.join(OUT, name + '.webp'));
    }
    console.log('molette', lang);
  }

  // 4. Le Duo fermé, de face : l'écran extérieur est découpé (transparent) pour que la page y montre son propre miroir.
  if (ONLY.includes('closed')) {
    const W = 760, H = 1040;
    const r = await shot(path.join(WORK, 'closed.png'), { width: W, height: H, fov: 9, dist: 0.9, fold: 2.25, spin: Math.PI / 2, tilt: 0, cut: 'outer', rectOf: 'outer' });
    ffmpeg('-i', path.join(WORK, 'closed.png'), '-c:v', 'libwebp', '-quality', '90', path.join(OUT, 'closed.webp'));
    const rect = { left: r.rect[0] / W, top: r.rect[1] / H, right: r.rect[2] / W, bottom: r.rect[3] / H };
    fs.writeFileSync(path.join(OUT, 'closed.json'), JSON.stringify({ width: W, height: H, screen: rect }));
    console.log('fermé', JSON.stringify(rect));
  }
  await browser.close();
})();
