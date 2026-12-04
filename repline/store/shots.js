// The App Store screenshots: the real app, from its built web layer, under one line of text.
//
//   node shots.js <url of the built app> <demo-state.json> [en fr …]
//   ONLY=lib node shots.js …   redoes only the pictures under that line of text
//
// Writes into this folder the names clapet/tools/asc_release.py looks for:
//   <lang>-N.png        iPhone 6.7"   1290 x 2796
//   duo-<lang>-N.png    iPhone Duo    2007 x 2853
//   ipad-<lang>-N.png   iPad 13"      2064 x 2752
// No price appears on any of them (App Review Guideline 2.3.7): the Pass is named, never priced.
const { chromium } = require('playwright')
const fs = require('fs')
const os = require('os')
const path = require('path')

const [URL_, DEMO, ...LANGS] = process.argv.slice(2)
const demo = JSON.parse(fs.readFileSync(DEMO, 'utf8'))
const ONLY = process.env.ONLY
const TMP = fs.mkdtempSync(path.join(os.tmpdir(), 'repline-shots-'))
const FONT = path.join(__dirname, '..', 'app', 'public', 'fonts', 'outfit-latin-wght-normal.woff2')
const FONT_EXT = path.join(__dirname, '..', 'app', 'public', 'fonts', 'outfit-latin-ext-wght-normal.woff2')

const TEXT = {
  en: {
    locale: 'en-US', find: 'barbell bench press',
    home: ['Every rep', 'draws the line.'], move: ['See the movement.', 'Know the muscles.'], set: ['One tap', 'per set.'],
    goal: ['Set a goal.', 'Get the date.'], lib: ['5,600+ exercises.', 'Yours in seconds.'], once: ['No subscription.', 'Pay once. Keep it.'],
    book: ['Open it.', 'Two pages.'], table: ['Fold it.', 'A scoreboard.'], pad: ['Your whole week', 'on one screen.'],
  },
  fr: {
    locale: 'fr-FR', find: 'développé couché',
    home: ['Chaque répétition', 'trace la ligne.'], move: ['Voyez le geste.', 'Voyez les muscles.'], set: ['Une touche', 'par série.'],
    goal: ['Fixez un objectif.', 'Obtenez la date.'], lib: ['5 600 exercices.', 'Trouvez le vôtre.'], once: ['Sans abonnement.', 'Un seul paiement.'],
    book: ['Ouvrez-le.', 'Deux pages.'], table: ['Pliez-le.', 'Un tableau de marque.'], pad: ['Toute votre semaine', 'sur un seul écran.'],
  },
}

async function open(browser, lang, w, h, scale, ls = {}) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: scale, isMobile: true, hasTouch: true, locale: TEXT[lang].locale,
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
  await page.reload({ waitUntil: 'networkidle' })
  await page.waitForTimeout(1500)
  return { ctx, page }
}
// Every entrance animation at its end, so nothing is caught half-way in.
const settle = page => page.evaluate(() => { for (const a of document.getAnimations()) { try { if (a.effect?.getComputedTiming().iterations !== Infinity) a.finish() } catch { /* gone */ } } })
const go = async (page, hash) => { await page.evaluate(h => { location.hash = h }, hash); await page.waitForTimeout(1300) }

// What each screen is, by name: brings the page there.
const SCREEN = {
  home: async () => {},
  lib: async page => { await go(page, '#/library') },
  stats: async page => { await go(page, '#/stats') },
  move: async (page, lang) => {
    await go(page, '#/library')
    await page.locator('input[type=search], input[placeholder]').first().fill(TEXT[lang].find)
    await page.waitForTimeout(1300)
    await page.locator('.item:has(.thumb-mv)').first().click()
    await page.waitForSelector('.mv .mv-f'); await page.waitForTimeout(900)
    // The end of the movement: the bar up, the accent line full.
    await page.evaluate(() => { for (const a of document.getAnimations()) { if (/^mv-/.test(a.animationName || '')) { a.pause(); a.currentTime = 1700 } } })
  },
  set: async page => {
    await page.locator('#tabbar button.start').click(); await page.waitForTimeout(1200)
    await page.locator('.sheet .btn:not(.primary)').first().click(); await page.waitForTimeout(2200)
  },
  goal: async page => {
    await page.locator('.ll-row').first().scrollIntoViewIfNeeded()
    await page.locator('.ll-row').first().click(); await page.waitForSelector('.ll-sheet'); await page.waitForTimeout(600)
    await page.locator('.ll-sheet .btn.primary').click(); await page.waitForTimeout(1000)
    await page.locator('.ll-card').evaluate(el => el.scrollIntoView({ block: 'center' })); await page.waitForTimeout(500)
  },
}

async function raw(browser, lang, name, screen, w, h, scale, ls) {
  const { ctx, page } = await open(browser, lang, w, h, scale, ls)
  await SCREEN[screen](page, lang)
  await settle(page); await page.waitForTimeout(250)
  const file = path.join(TMP, `${lang}-${name}.png`)
  await page.screenshot({ path: file })
  await ctx.close()
  return file
}

// One screenshot: the line of text, then the app in a rounded pane that runs off the bottom
// (a tall screen), or two wide screens one over the other, stepped (the open iPhone Duo).
async function compose(browser, out, W, H, scale, lines, shots, wide) {
  shots = [].concat(shots)
  const ctx = await browser.newContext({ viewport: { width: W / scale, height: H / scale }, deviceScaleFactor: scale })
  const page = await ctx.newPage()
  const big = Math.round((W / scale) * (wide ? 0.092 : 0.098))
  const html = `<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:Outfit;src:url('file://${FONT}') format('woff2');font-weight:100 900}
@font-face{font-family:Outfit;src:url('file://${FONT_EXT}') format('woff2');font-weight:100 900;unicode-range:U+0100-02BA,U+1E00-1EFF,U+2020,U+20A0-20AB}
html,body{margin:0;height:100%}
body{background:radial-gradient(90% 46% at 50% 2%,rgba(255,106,26,.34),transparent 70%),radial-gradient(70% 40% at 100% 100%,rgba(255,61,46,.16),transparent 70%),#07080b;
  font-family:Outfit,system-ui,sans-serif;color:#fff;overflow:hidden;display:flex;flex-direction:column;align-items:center}
h1{margin:${Math.round(big * 0.95)}px 6% 0;font-size:${big}px;line-height:1.04;font-weight:800;letter-spacing:-.035em;text-align:center}
h1 em{font-style:normal;background:linear-gradient(100deg,#ffb86b,#ff6a1a 55%,#ff3d2e);-webkit-background-clip:text;background-clip:text;color:transparent}
.pane{margin-top:${Math.round(big * 0.8)}px;width:${wide ? 92 : 80}%;border-radius:${wide ? 3.2 : 7}vw;overflow:hidden;flex:none;
  box-shadow:0 0 0 ${wide ? .5 : .9}vw #1d2027,0 0 0 ${wide ? .62 : 1.1}vw #343946,0 6vw 14vw rgba(0,0,0,.6)}
.pane img{display:block;width:100%}
.two .pane{width:80%;align-self:flex-start;margin-left:4%}
.two .pane+.pane{align-self:flex-end;margin:-9% 4% 0 0;position:relative}
</style><body class="${shots.length > 1 ? 'two' : ''}"><h1>${lines[0]}<br><em>${lines[1]}</em></h1>${shots.map(f => `<div class="pane"><img src="file://${f}"></div>`).join('')}`
  const file = path.join(TMP, 'compose.html')
  fs.writeFileSync(file, html)
  await page.goto('file://' + file); await page.waitForTimeout(500)
  await page.screenshot({ path: out })
  await ctx.close()
  console.log(path.basename(out))
}

;(async () => {
  const browser = await chromium.launch()
  for (const lang of LANGS.length ? LANGS : ['en']) {
    const T = TEXT[lang]
    const here = n => path.join(__dirname, n)
    // iPhone
    const phone = [['home', 'home'], ['move', 'move'], ['set', 'set'], ['goal', 'goal'], ['lib', 'lib'], ['once', 'stats']]
    for (const [i, [text, screen]] of phone.entries()) {
      if (ONLY && ONLY !== text) continue
      const shot = await raw(browser, lang, 'phone-' + text, screen, 393, 852, 3)
      await compose(browser, here(`${lang}-${i + 1}.png`), 1290, 2796, 3, T[text], shot, false)
    }
    // iPhone Duo: open like a book (two screens per picture), half-folded on the bench, and upright.
    if (!ONLY) {
    const book = async (name, screen) => raw(browser, lang, 'duo-' + name, screen, 952, 669, 3)
    await compose(browser, here(`duo-${lang}-1.png`), 2007, 2853, 3, T.book, [await book('home', 'home'), await book('move', 'move')], true)
    await compose(browser, here(`duo-${lang}-2.png`), 2007, 2853, 3, T.table, await raw(browser, lang, 'duo-table', 'set', 669, 871, 3, { 'repline.posture.demo': 'half' }), false)
    await compose(browser, here(`duo-${lang}-3.png`), 2007, 2853, 3, T.goal, [await book('goal', 'goal'), await book('lib', 'lib')], true)
    await compose(browser, here(`duo-${lang}-4.png`), 2007, 2853, 3, T.once, [await book('stats', 'stats'), await book('set', 'set')], true)
    }
    // iPad, upright.
    const pad = [['pad', 'home'], ['move', 'move'], ['lib', 'lib'], ['once', 'stats']]
    for (const [i, [text, screen]] of pad.entries()) {
      if (ONLY && ONLY !== text) continue
      const shot = await raw(browser, lang, 'pad-' + text, screen, 820, 1180, 2)
      await compose(browser, here(`ipad-${lang}-${i + 1}.png`), 2064, 2752, 2, T[text], shot, false)
    }
  }
  await browser.close()
  fs.rmSync(TMP, { recursive: true, force: true })
})().catch(e => { console.error(e); process.exit(1) })
