// Le film de l'en-tête de la fiche App Store : le téléphone 3D seul, sur fond transparent, une image par instant.
//   node film.js <dossier des captures> <dossier de sortie> [essai] [une image sur N]
// Le spectateur passe lentement de droite à gauche du téléphone et revient. À chaque instant l'écran montre la
// capture que l'app a dessinée pour cet endroit précis (captures « film-<objet>-<rang> », voir film.json et
// l'automatisme holofold-shots) : l'objet reste fixé sur le pli, le décor défile derrière lui.
// « essai » : les captures du film n'existent pas encore, la capture ordinaire de chaque objet les remplace.
const { chromium } = require('playwright')
const fs = require('fs')
const path = require('path')

const HERE = __dirname
const ROOT = path.join(HERE, '..', '..', '..')
const RAW = path.resolve(process.argv[2] || '.')
const OUT = path.resolve(process.argv[3] || 'out')
const TRIAL = process.argv[4] === 'essai'
const EVERY = Number(process.argv[5] || 1)
const F = JSON.parse(fs.readFileSync(path.join(HERE, 'film.json'), 'utf8'))
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.glb': 'model/gltf-binary', '.woff2': 'font/woff2' }
const MOUNTS = [
  ['/lib/', path.join(ROOT, 'clapet', 'tools', 'video', 'render', 'lib')],
  ['/models/', path.join(HERE, 'models')],
  ['/fonts/', path.join(HERE, '..', 'site-src', 'fonts')],
  ['/captures/', RAW],
  ['/', HERE],
]
const SIZE = { w: 1700, h: 1560, fov: 24.5, aim: [0, 0.02, 0.026] }

/** Les points de vue d'un objet : le premier objet se regarde de la droite, le second de la gauche. */
function views(index) {
  const n = Math.round((F.amplitude + F.marge) / F.pas) + 1
  const first = index === 0 ? -F.marge : -F.amplitude
  return Array.from({ length: n }, (_, k) => {
    const turn = first + k * F.pas
    return { turn, rise: F.hauteur - F.creux * (turn / F.amplitude) ** 2 }
  })
}

const files = fs.readdirSync(RAW)
function capture(name) {
  const found = files.filter(f => new RegExp(`^duo-\\d+-${name}-primary-1\\.png$`).test(f)).sort()
  return found.length ? '/captures/' + found[0] : null
}
const STAND = { terre: 'coin-terre', trex: 'coin-trex' }
function shot(index, k) {
  const o = F.objets[index]
  const file = TRIAL ? capture(STAND[o.nom]) : capture(`film-${o.nom}-${String(k).padStart(2, '0')}`)
  if (!file) throw new Error(`capture absente : film-${o.nom}-${k}`)
  return file
}
/** La couche d'un objet pour ce tour : les deux captures voisines et leur dosage. */
function layer(index, turn) {
  const list = views(index)
  const u = Math.max(0, Math.min(list.length - 1, (turn - list[0].turn) / F.pas))
  const a = Math.min(list.length - 2, Math.floor(u))
  return { a: shot(index, a), b: shot(index, a + 1), mix: u - a }
}
const smooth = x => { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x) }

;(async () => {
  fs.mkdirSync(OUT, { recursive: true })
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] })
  const page = await browser.newPage({ viewport: { width: SIZE.w, height: SIZE.h }, deviceScaleFactor: 1 })
  page.on('pageerror', e => console.log('ERREUR DE PAGE', String(e).slice(0, 400)))
  await page.route('http://fiche.local/**', route => {
    const p = decodeURIComponent(new URL(route.request().url()).pathname)
    for (const [prefix, dir] of MOUNTS) {
      if (!p.startsWith(prefix)) continue
      const file = path.normalize(path.join(dir, p.slice(prefix.length)))
      if (!file.startsWith(dir) || !fs.existsSync(file) || !fs.statSync(file).isFile()) continue
      return route.fulfill({ status: 200, contentType: TYPES[path.extname(file)] || 'application/octet-stream', body: fs.readFileSync(file) })
    }
    return route.fulfill({ status: 404, body: 'absent' })
  })
  await page.goto('http://fiche.local/fiche.html')
  await page.evaluate(() => window.ready)
  await page.evaluate(a => window.filmSetup(a), { ...SIZE, image: shot(0, 0) })
  const total = F.duree * F.images_par_seconde, half = F.duree / 2
  for (let i = 0; i < total; i += EVERY) {
    const t = i / F.images_par_seconde
    const turn = F.amplitude * Math.sin(2 * Math.PI * t / F.duree)
    const rise = F.hauteur - F.creux * (turn / F.amplitude) ** 2
    // Le premier objet pendant la première moitié, le second ensuite ; un fondu de 0,8 s à chaque passage.
    let layers, over = 0
    const late = t < 0.4 ? t + F.duree : t
    if (Math.abs(t - half) <= 0.4) { layers = [layer(0, turn), layer(1, turn)]; over = smooth((t - (half - 0.4)) / 0.8) }
    else if (late >= F.duree - 0.4) { layers = [layer(1, turn), layer(0, turn)]; over = smooth((late - (F.duree - 0.4)) / 0.8) }
    else layers = [layer(t < half ? 0 : 1, turn)]
    await page.evaluate(a => window.filmFrame(a), { layers, over, view: [turn, rise, F.distance], fov: SIZE.fov, aim: SIZE.aim })
    await page.screenshot({ path: path.join(OUT, `tel-${String(i).padStart(4, '0')}.png`), type: 'png', omitBackground: true })
    if (i % 30 === 0) console.log(`${i}/${total}`)
  }
  await browser.close()
})().catch(e => { console.error(e); process.exit(1) })
