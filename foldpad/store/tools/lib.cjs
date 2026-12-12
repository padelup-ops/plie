// Ce que partagent shots.cjs (les captures) et film.cjs (la vidéo) : le navigateur, et la page stage.html servie avec
// la démonstration du site, les polices, les bibliothèques 3D et le modèle acheté (passé en argument, jamais copié).
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), REPO = path.join(ROOT, '..');
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.woff2': 'font/woff2', '.png': 'image/png' };
const DIRS = [['/assets/', path.join(ROOT, 'site/public/assets/')], ['/lib/', path.join(REPO, 'clapet/tools/video/render/lib/')], ['/icon/', path.join(ROOT, 'web/appstore/')]];
const FONTS = fs.readFileSync(path.join(ROOT, 'site/public/en/index.html'), 'utf8').match(/@font-face[\s\S]*?(?=:root)/)[0].replace(/\.\.\/assets/g, '/assets');
// La mise en page du texte des captures (le titre, la légende), que la scène de l'iPad (ipad.html) reprend telle quelle.
const STAGE = fs.readFileSync(path.join(__dirname, 'stage.html'), 'utf8').match(/<style>\n(html,body[\s\S]*?)<\/style>/)[1];
const COPY = JSON.parse(fs.readFileSync(path.join(__dirname, 'copy.json'), 'utf8'));

const launch = () => chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });

/** Ouvre la scène dans une langue. L'horloge de la page est arrêtée : elle n'avance que par page.clock.runFor().
 *  `file` : stage.html (le Duo en 3D, avec le modèle), ipad.html (un iPad dessiné à plat, sans modèle) ou promo.html
 *  (la vidéo des réseaux) ; `query` : d'autres réglages à passer à la page (« &ss=2 »). */
async function open(browser, model, lang, width, height, file = 'stage.html', query = '') {
  const L = COPY.langs[lang], page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  page.on('pageerror', e => console.error('page :', e.message));
  await page.route('http://foldpad.test/**', r => {
    const u = new URL(r.request().url());
    if (u.pathname === '/' + file) return r.fulfill({ contentType: TYPES['.html'], body: fs.readFileSync(path.join(__dirname, file), 'utf8').replace('/*FONTS*/', FONTS).replace('/*STAGE*/', STAGE) });
    if (u.pathname === '/model/duo.glb') return r.fulfill({ contentType: 'model/gltf-binary', body: fs.readFileSync(model) });
    for (const [p, dir] of DIRS) if (u.pathname.startsWith(p)) { const f = path.join(dir, u.pathname.slice(p.length)); if (fs.existsSync(f)) return r.fulfill({ contentType: TYPES[path.extname(f)] || 'application/octet-stream', body: fs.readFileSync(f) }); }
    r.fulfill({ status: 404, body: '' });
  });
  await page.addInitScript(`window.LANG=${JSON.stringify(lang)};window.PAGE=${JSON.stringify(L.page)};window.HINTS=${JSON.stringify(L.hints)};`);
  await page.clock.install({ time: new Date('2026-01-01T10:00:00') });
  await page.goto(`http://foldpad.test/${file}?w=${width}&h=${height}${query}`);
  await page.waitForFunction(() => window.ready, null, { timeout: 180000 });
  await page.clock.pauseAt(new Date('2026-01-01T10:01:00'));
  await page.evaluate(() => window.stage.demo.look(0, 0.87));
  await page.clock.runFor(400);
  return { page, L };
}
module.exports = { launch, open, COPY, ROOT };
