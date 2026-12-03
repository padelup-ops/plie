// Photographs promo.html frame by frame and hands the pictures to ffmpeg.
//   node render.js <base url of the repository> <lang> <out.mp4> [frames to preview, e.g. 45,150,255]
const { chromium } = require('playwright')
const { spawn } = require('child_process')
const path = require('path')
const [BASE, LANG = 'en', OUT, PREVIEW] = process.argv.slice(2)
;(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] })
  const [VW, VH] = (process.env.SIZE || '1200x1200').split('x').map(Number)      // promo.html is square; promo-dark.html is 1080x1920
  const page = await browser.newPage({ viewport: { width: VW, height: VH }, deviceScaleFactor: 1 })
  page.on('pageerror', e => console.log('PAGE ERROR', String(e).slice(0, 300)))
  page.on('console', m => { if (m.type() === 'error') console.log('console:', m.text().slice(0, 200)) })
  await page.goto(`${BASE}/repline/promo/${process.env.PAGE || 'promo.html'}?lang=${LANG}`)
  await page.evaluate(() => window.ready)
  const total = await page.evaluate(() => window.FRAMES)
  if (PREVIEW) {
    for (const i of PREVIEW.split(',').map(Number)) { await page.evaluate(i => window.frame(i), i); await page.screenshot({ path: path.join(path.dirname(OUT), `preview-${String(i).padStart(3, '0')}.jpg`), type: 'jpeg', quality: 80 }) }
    await browser.close(); return
  }
  const ff = spawn('ffmpeg', ['-y', '-v', 'error', '-f', 'image2pipe', '-framerate', '30', '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT], { stdio: ['pipe', 'inherit', 'inherit'] })
  for (let i = 0; i < total; i++) {
    await page.evaluate(i => window.frame(i), i)
    const buf = await page.screenshot({ type: 'jpeg', quality: 95 })
    if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r))
    if (i % 90 === 0) console.log('frame', i, '/', total)
  }
  ff.stdin.end(); await new Promise(r => ff.on('close', r)); await browser.close(); console.log('wrote', OUT)
})().catch(e => { console.error(e); process.exit(1) })
