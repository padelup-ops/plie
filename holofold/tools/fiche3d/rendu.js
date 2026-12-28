// Photographie fiche.html : une image de la fiche App Store par appel de window.shot(...).
//   node rendu.js <dossier des captures> [inspect | site | all | fr-1,duo-en-2…] [dossier de sortie]
// Sans dossier de sortie, les images vont dans holofold/store, d'où la mise en production les envoie.
// Un sous-dossier « en » des captures remplace, pour l'anglais, celles où l'app montre du texte.
// Rien n'est servi sur le réseau : chaque adresse http://fiche.local/... est lue sur le disque.
const { chromium } = require('playwright')
const fs = require('fs')
const path = require('path')

const HERE = __dirname
const ROOT = path.join(HERE, '..', '..', '..')
const RAW = path.resolve(process.argv[2] || '.')
const MODE = process.argv[3] || 'all'
const OUT = process.argv[4] && MODE !== 'site' ? path.resolve(process.argv[4]) : path.join(HERE, '..', '..', 'store')
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.glb': 'model/gltf-binary',
  '.woff2': 'font/woff2', '.json': 'application/json', '.jpg': 'image/jpeg' }
const MOUNTS = [
  ['/lib/', path.join(ROOT, 'clapet', 'tools', 'video', 'render', 'lib')],
  ['/models/', path.join(HERE, 'models')],
  ['/fonts/', path.join(HERE, '..', 'site-src', 'fonts')],
  ['/captures/', RAW],
  ['/', HERE],
]

function capture(name, lang) {
  // D'abord la capture faite dans cette langue (« coin-galerie-en »), puis celle qui sert à toutes.
  if (lang && !name.endsWith('-' + lang)) {
    const own = capture(`${name}-${lang}`)
    if (own) return own
  }
  for (const sub of lang ? [lang, ''] : ['']) {
    const dir = path.join(RAW, sub)
    if (!fs.existsSync(dir)) continue
    const found = fs.readdirSync(dir).filter(f => new RegExp(`^duo-\\d\\d-${name}-primary-1\\.png$`).test(f)).sort()
    if (found.length) return sub ? sub + '/' + found[0] : found[0]
  }
  return null
}

;(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] })
  const page = await browser.newPage({ viewport: { width: 1290, height: 2796 }, deviceScaleFactor: 1 })
  page.on('pageerror', e => console.log('ERREUR DE PAGE', String(e).slice(0, 400)))
  page.on('console', m => { if (m.type() === 'error' || m.text().startsWith('#')) console.log(m.text().slice(0, 2000)) })
  await page.route('http://fiche.local/**', route => {
    const url = new URL(route.request().url())
    const p = decodeURIComponent(url.pathname)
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
  if (MODE === 'inspect') {
    console.log(JSON.stringify(await page.evaluate(() => window.inspect()), null, 1))
    await browser.close(); return
  }
  if (MODE === 'site') {
    // Deux images pour le site : le téléphone seul (fond transparent) et l'image de partage.
    const dir = path.join(HERE, '..', 'site-src', 'img')
    fs.mkdirSync(dir, { recursive: true })
    const image = '/captures/' + capture('coin-terre')
    await page.setViewportSize({ width: 1600, height: 1500 })
    await page.evaluate(a => window.still(a), { w: 1600, h: 1500, plain: true, image, fill: 0.97 })
    await page.screenshot({ path: path.join(dir, 'duo-terre.png'), type: 'png', omitBackground: true })
    await page.setViewportSize({ width: 1200, height: 630 })
    await page.evaluate(a => window.still(a), { w: 1200, h: 630, image, fill: 0.9, lines: ['Fold Holo', process.argv[4] || 'Comme un hologramme, dans le pli de votre écran'] })
    await page.screenshot({ path: path.join(dir, 'partage.jpg'), type: 'jpeg', quality: 90 })
    console.log('images du site :', dir)
    await browser.close(); return
  }
  const plan = JSON.parse(fs.readFileSync(path.join(HERE, 'plan.json'), 'utf8'))
  const only = MODE === 'all' ? null : MODE.split(',')
  fs.mkdirSync(OUT, { recursive: true })
  let made = 0
  for (const [prefix, [w, h]] of Object.entries(plan.sizes)) {
    await page.setViewportSize({ width: w, height: h })
    for (const lang of plan.langs) {
      for (const [i, s] of plan.screens.entries()) {
        const id = `${prefix}${lang}-${i + 1}`
        if (only && !only.includes(id)) continue
        const file = capture(s.capture, lang)
        if (!file) { console.log('manque', s.capture); continue }
        await page.evaluate(a => window.shot(a), { ...s, w, h, lang, image: '/captures/' + file, note: plan.note[lang], badge: plan.badge[lang], lines: s.text[lang] })
        await page.screenshot({ path: path.join(OUT, id + '.png'), type: 'png' })
        made++
        console.log('image', id)
      }
    }
  }
  console.log(made, 'images')
  await browser.close()
})().catch(e => { console.error(e); process.exit(1) })
