// Films the app's own screens for the promo video: each scene is a numbered run of JPEGs in
// promo/src/<scene>/, taken from the built web layer with its CSS animations scrubbed frame by
// frame (30 per second), so what the 3D devices show is the real app, moving.
//
//   node capture.js <url of the built app> <demo-state.json> [locale]
const { chromium } = require('playwright')
const fs = require('fs')
const path = require('path')
const [URL_, DEMO, LOCALE = 'en-US'] = process.argv.slice(2)
const OUT = path.join(__dirname, 'src' + (LOCALE.startsWith('en') ? '' : '-' + LOCALE.slice(0, 2)))
const demo = JSON.parse(fs.readFileSync(DEMO, 'utf8'))
const FPS = 30

async function open(browser, w, h, ls = {}) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, locale: LOCALE,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148' })
  const page = await ctx.newPage()
  await page.goto(URL_, { waitUntil: 'networkidle' })
  await page.locator('.ro .btn.primary').first().click()
  await page.waitForTimeout(700)
  await page.evaluate(({ demo, ls }) => {
    const cur = JSON.parse(localStorage.getItem('gym_state_v1') || '{}')
    localStorage.setItem('gym_state_v1', JSON.stringify({ ...cur, ...demo, accent: 'brand', streakRule: 'gentle', streakRuleAsk: false, langAuto: true }))
    for (const [k, v] of Object.entries(ls)) localStorage.setItem(k, v)
  }, { demo, ls })
  return { ctx, page }
}
const freeze = page => page.evaluate(() => { for (const a of document.getAnimations()) { try { a.pause(); a.currentTime = 0 } catch { /* gone */ } } })
const scrub = (page, ms) => page.evaluate(ms => { for (const a of document.getAnimations()) { try { a.pause(); a.currentTime = ms } catch { /* gone */ } } }, ms)
async function film(page, name, seconds, from = 0) {
  const dir = path.join(OUT, name)
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true })
  const n = Math.max(1, Math.round(seconds * FPS))
  for (let i = 0; i < n; i++) {
    await scrub(page, from + (i / FPS) * 1000)
    await page.screenshot({ path: path.join(dir, String(i).padStart(3, '0') + '.jpg'), type: 'jpeg', quality: 86 })
  }
  console.log(name, n, 'frames')
}
const reloadFrozen = async page => { await page.reload({ waitUntil: 'domcontentloaded' }); await page.waitForSelector('.rp-home .card'); await freeze(page); await page.waitForTimeout(900); await freeze(page) }

;(async () => {
  const browser = await chromium.launch()
  const only = process.env.ONLY ? process.env.ONLY.split(',') : null
  const want = n => !only || only.includes(n)

  if (want('phone')) {
    const { ctx, page } = await open(browser, 393, 852)
    await reloadFrozen(page)
    await film(page, 'phone-home', 2.2)
    // An exercise: the muscles it works, moving.
    await scrub(page, 60000)
    await page.evaluate(() => { location.hash = '#/library' }); await page.waitForTimeout(1200)
    await page.locator('.item', { hasText: /Squat|Bench Press|Jump Box/i }).first().click(); await page.waitForSelector('.mm .bm-m'); await page.waitForTimeout(500)
    await film(page, 'phone-muscles', 3.4, 600)
    await ctx.close()
  }
  if (want('goal')) {
    const { ctx, page } = await open(browser, 393, 852)
    await page.reload({ waitUntil: 'networkidle' }); await page.waitForTimeout(900)
    await page.locator('.ll-row').first().scrollIntoViewIfNeeded()
    await page.locator('.ll-row').first().click(); await page.waitForSelector('.ll-sheet'); await freeze(page); await page.waitForTimeout(400)
    await film(page, 'phone-goal', 1.2)
    // The goal is set: back on the card, the bar and the date it will be met.
    await scrub(page, 60000)
    await page.locator('.ll-sheet .btn.primary').click(); await page.waitForTimeout(900)
    await page.locator('.ll-card').evaluate(el => el.scrollIntoView({ block: 'center' })); await page.waitForTimeout(300)
    await film(page, 'phone-date', 1.8)
    await ctx.close()
  }
  if (want('duo')) {
    // The Duo's screens at the 3D model's own proportions (clapet/tools/video/render/duo.js).
    let s = await open(browser, 466, 676)
    await reloadFrozen(s.page); await film(s.page, 'duo-outer', 1.6); await s.ctx.close()
    s = await open(browser, 952, 669)
    await reloadFrozen(s.page); await film(s.page, 'duo-book', 2.2); await s.ctx.close()
    s = await open(browser, 669, 952, { 'repline.posture.demo': 'half' })
    await s.page.reload({ waitUntil: 'networkidle' }); await s.page.waitForTimeout(800)
    await s.page.locator('#tabbar button.start').click(); await s.page.waitForTimeout(1200)
    await s.page.locator('.sheet .btn:not(.primary)').first().click(); await s.page.waitForSelector('#foldstage'); await s.page.waitForTimeout(1500)
    await film(s.page, 'duo-table', 3.4, 2000); await s.ctx.close()
  }
  if (want('pad')) {
    const { ctx, page } = await open(browser, 1180, 820)
    await reloadFrozen(page); await film(page, 'pad-home', 2.2); await ctx.close()
  }
  await browser.close()
})().catch(e => { console.error(e); process.exit(1) })
