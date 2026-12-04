#!/usr/bin/env node
// Turns a checkout of openGym (the commit in ../upstream.env, without catalogue/media) into
// Repline. Two stages, so the upstream test suite can run between them:
//
//   node apply.mjs features <checkout>   the Pass, no bundled exercise media, Repline's own screens
//   node apply.mjs brand <checkout>      the name, the identifiers, the colours and the icons
//
// Every edit names the exact upstream text it replaces and stops the build when that text is no
// longer there: a new upstream commit is a decision, not something that slips in.
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = path.dirname(fileURLToPath(import.meta.url))
const APP = path.resolve(HERE, '../app')
const [stage, rootArg] = process.argv.slice(2)
if (!['features', 'brand'].includes(stage) || !rootArg) {
  console.error('usage: node apply.mjs features|brand <openGym checkout>')
  process.exit(2)
}
const ROOT = path.resolve(rootArg)
// REPLINE_MEDIA=1 keeps Gym visual's stills and animations in the build. Only for a build whose
// publisher holds their own licence from gymvisual.com (see README): the default ships none.
const MEDIA = process.env.REPLINE_MEDIA === '1'
const FE = path.join(ROOT, 'frontend')
const at = rel => path.join(FE, rel)
const read = rel => fs.readFileSync(at(rel), 'utf8')
const write = (rel, text) => fs.writeFileSync(at(rel), text)

/** Replaces `find` (a string, or a RegExp) in a file, exactly `count` times, or stops. */
function edit(rel, find, replace, count = 1) {
  const text = read(rel)
  let n = 0
  let next
  if (typeof find === 'string') {
    const parts = text.split(find)
    n = parts.length - 1
    next = parts.join(replace)
  } else {
    next = text.replace(find, (...m) => { n++; return replace.replace(/\$(\d)/g, (_, d) => m[+d] ?? '') })
  }
  if (n !== count) throw new Error(`${rel}: expected ${count} × ${String(find).slice(0, 70)}, found ${n}`)
  write(rel, next)
}
function copy(from, rel) {
  fs.mkdirSync(path.dirname(at(rel)), { recursive: true })
  fs.copyFileSync(path.join(APP, from), at(rel))
}
function copyDir(from, rel) {
  const src = path.join(APP, from)
  if (!fs.existsSync(src)) return
  for (const f of fs.readdirSync(src, { withFileTypes: true })) {
    if (f.isDirectory()) copyDir(path.join(from, f.name), path.join(rel, f.name))
    else copy(path.join(from, f.name), path.join(rel, f.name))
  }
}
/** Takes `<key>NAME</key>` and its value (string, bool or flat array) out of a plist. */
function plistRemove(rel, key) {
  edit(rel, new RegExp(`[ \\t]*<key>${key}</key>\\s*(?:<string>[^<]*</string>|<true/>|<false/>|<array>[\\s\\S]*?</array>|<array/>)\\n`), '')
}

// The upstream project's own name, where Repline says what it is built on. Written as a token so
// the brand stage's rename leaves those lines alone; put back at the very end.
const UP = '@@UPSTREAM@@'

function features() {
  // --- Repline's own files -------------------------------------------------------------------
  copyDir('src', 'src')
  copy('ios/PassPlugin.swift', 'ios/App/App/PassPlugin.swift')
  copy('ios/HingePlugin.swift', 'ios/App/App/HingePlugin.swift')
  copy('ios/add-repline.rb', 'ios/ci/add-repline.rb')

  // --- The Pass: asked before a workout starts or is logged, counted where it is created -----
  edit('src/sheets.jsx', "import { tempoSheet } from './components/Tempo.jsx'\n",
    "import { tempoSheet } from './components/Tempo.jsx'\nimport { passGate } from './components/Paywall.jsx'\nimport { countFreeWorkout } from './lib/pass.js'\n")
  edit('src/sheets.jsx', 'export function startFlow(routineIds, opts = {}) {\n',
    'export function startFlow(routineIds, opts = {}) {\n  if (!opts.checked && !passGate(() => startFlow(routineIds, opts))) return\n')
  edit('src/sheets.jsx', 'export function repeatWorkout(w, close) {\n',
    'export function repeatWorkout(w, close) {\n  if (!passGate(() => repeatWorkout(w, close))) return\n')
  edit('src/sheets.jsx', 'export function startBuiltSession(cfgs, name, close) {\n',
    'export function startBuiltSession(cfgs, name, close) {\n  if (!passGate(() => startBuiltSession(cfgs, name, close))) return\n')
  edit('src/sheets.jsx', "export function typedWorkoutSheet(initial) {\n  if (S().active) { toast(t('Finish the current workout first.')); return }\n",
    "export function typedWorkoutSheet(initial) {\n  if (S().active) { toast(t('Finish the current workout first.')); return }\n  if (!passGate(() => typedWorkoutSheet(initial))) return\n  countFreeWorkout()\n")
  edit('src/sheets.jsx', 'function beginBackfill({ iso, time, durationMin, routineIds, replaceId }) {\n',
    'function beginBackfill({ iso, time, durationMin, routineIds, replaceId }) {\n  if (!passGate()) return\n')
  edit('src/sheets.jsx', /update\(s => \{\n(\s+)s\.active = \{/g, 'countFreeWorkout(); update(s => {\n$1s.active = {', 4)

  // --- Settings → About: the Pass instead of the donation links, and what Repline is built on -
  edit('src/views/Settings.jsx', "import AppIconRow from '../components/AppIconRow.jsx'\n",
    "import AppIconRow from '../components/AppIconRow.jsx'\nimport { PassSection } from '../components/PassSection.jsx'\n")
  {
    const rel = 'src/views/Settings.jsx'
    const text = read(rel)
    const a = text.indexOf("      <Section title={t('Support openGym')}")
    const b = text.indexOf('      </Section>\n', a)
    if (a < 0 || b < 0) throw new Error(rel + ': the Support section moved')
    write(rel, text.slice(0, a) + '      <PassSection />\n' + text.slice(b + '      </Section>\n'.length))
    const t2 = read(rel)
    const c = t2.indexOf('      <div className="dim small sp-version">')
    const d = t2.indexOf('      </div>\n', c)
    if (c < 0 || d < 0) throw new Error(rel + ': the version footer moved')
    write(rel, t2.slice(0, c) + `      <div className="dim small sp-version">
        Repline 1.0 · {t('built on')} ${UP} v{__APP_VERSION__}<br />
        Repline is a modified version of <a href="https://github.com/DuarteSantos8/openGym" target="_blank" rel="noopener"><span>${UP}</span></a>, © Duarte Santos and contributors, free software under the GNU AGPL v3.<br />
        <a href="https://github.com/padelup-ops/plie/tree/main/repline" target="_blank" rel="noopener"><span>{t('Source code')}</span></a>
        {' · '}
        <a href="https://github.com/padelup-ops/plie/blob/main/repline/LICENSE" target="_blank" rel="noopener"><span>{t('License')}</span></a>
        {' · '}
        <a href="https://github.com/padelup-ops/plie/blob/main/repline/NOTICE.md" target="_blank" rel="noopener"><span>{t('Notices')}</span></a><br />
        Exercise drawings: <a href="https://github.com/everkinetic/data" target="_blank" rel="noopener"><span>Everkinetic</span></a>, created by Greg Priday, <a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noopener"><span>CC BY-SA 4.0</span></a> (white backdrop removed).
      </div>
` + t2.slice(d + '      </div>\n'.length))
  }
  // The alternate home-screen icons are the upstream logo in other colours: not offered.
  edit('src/views/Settings.jsx', '        {MOBILE && platformNow() && <AppIconRow prizes={S.prizes} />}\n', '')

  // --- Repline's look and its own screens -------------------------------------------------------
  edit('src/main.jsx', "import './index.css'\n",
    "import './index.css'\nimport './repline.css'\nimport './repline-motion.css'\nimport './repline-adaptive.css'\nimport { startDisplay } from './lib/display.js'\nstartDisplay()\n")
  // Home: the lockup instead of the bare name, and the Lift lines card under today's plan.
  edit('src/views/Home.jsx', "import { Arranged, CustomizeLink } from '../components/PageLayout.jsx'\n",
    "import { Arranged, CustomizeLink } from '../components/PageLayout.jsx'\nimport LiftLinesCard from '../components/LiftLines.jsx'\nimport BrandLogo from '../components/BrandLogo.jsx'\n")
  edit('src/views/Home.jsx', "<h1>{user ? t('Hi {0}', user.name) : 'openGym'}</h1>", "<h1>{user ? t('Hi {0}', user.name) : <BrandLogo size={30} />}</h1>")
  // Home is two pages (repline-adaptive.css): today's plan and the lines on the first, the cards
  // you arrange on the second. On a phone the two wrappers are display:contents, so nothing moves.
  edit('src/views/Home.jsx', '  return <div className="narrow">\n    <div className="hdr">', '  return <div className="narrow rp-home">\n    <div className="hdr">')
  edit('src/views/Home.jsx', '    <TrainerNotice />\n', '    <TrainerNotice />\n    <div className="rp-pages"><div className="rp-page">\n')
  edit('src/views/Home.jsx', "    <Arranged page=\"home\" S={S} items={[\n", "    <LiftLinesCard S={S} />\n    </div><div className=\"rp-page\">\n\n    <Arranged page=\"home\" S={S} items={[\n")
  edit('src/views/Home.jsx', '    <CustomizeLink page="home" />\n', '    </div></div>\n    <CustomizeLink page="home" />\n')
  // The iPhone Duo on the table: the standing half shows the exercise and the clock.
  edit('src/App.jsx', "import TabBar from './components/TabBar.jsx'\n", "import TabBar from './components/TabBar.jsx'\nimport FoldStage from './components/FoldStage.jsx'\n")
  edit('src/App.jsx', '      <div id="app">\n        <Page key={loc.pathname}', '      <FoldStage />\n      <div id="app">\n        <Page key={loc.pathname}')
  // An exercise with no animation of its own gets Repline's: the movement in two drawings when
  // there is one (components/MoveClip.jsx), else the muscles it works, lit and moving.
  edit('src/components/Media.jsx', "import { reducedMotion } from '../lib/seasonal.js'\n",
    "import { reducedMotion } from '../lib/seasonal.js'\nimport ExerciseFigure, { MoveThumb } from './MoveClip.jsx'\nimport { moveOf } from '../lib/moves.js'\n")
  edit('src/components/Media.jsx', '  if (hidden) return null\n',
    "  if (hidden) return ex.gif || (minimizable && gifSize === 'off') ? null : <ExerciseFigure ex={ex} id={id} compact={compact} mini={mini} />\n")
  edit('src/components/Media.jsx', 'if (!src || broken === src) return <div className="thumb thumb-x">',
    'if (!src || broken === src) return moveOf(ex) ? <MoveThumb ex={ex} /> : <div className="thumb thumb-x" data-bp={ex.bp || undefined}>')
  // The first screen.
  edit('src/views/MobileOnboarding.jsx', "import BrandLogo from '../components/BrandLogo.jsx'\n",
    "import BrandLogo from '../components/BrandLogo.jsx'\nimport ReplineWelcome from '../components/ReplineWelcome.jsx'\n")
  edit('src/views/MobileOnboarding.jsx', "  const wrap = { display: 'flex', flexDirection: 'column', justifyContent: 'center', minHeight: '78vh', textAlign: 'center' }\n",
    `  if (!offline) return <ReplineWelcome language={<LanguageChip />} onStart={() => chooseLocalMode()}
    onConnect={() => useUI.getState().openSheet(close => <ConnectSheet close={close} />)} onSettings={() => openCfAccess()} />
  const wrap = { display: 'flex', flexDirection: 'column', justifyContent: 'center', minHeight: '78vh', textAlign: 'center' }
`)
  // The seasonal decorations (Halloween, Christmas lights, the advent calendar) are off until
  // someone switches them on in Settings → Modules.
  edit('src/lib/modules.js', "  if (id === 'checkin') return S?.checkIn !== false\n  return true\n",
    "  if (id === 'checkin') return S?.checkIn !== false\n  if (id === 'seasonal') return false\n  return true\n")
  copyDir('public', 'public')

  // --- No bundled exercise media -------------------------------------------------------------
  // The stills and animations are Gym visual's, licensed to openGym alone (upstream NOTICE.md).
  // Repline ships none of them: the catalogue keeps every exercise's words and muscles and loses
  // only the file names, so the app draws its neutral tile and asks for no picture.
  if (MEDIA) console.log('features: REPLINE_MEDIA=1, the licensed stills and animations stay in')
  else {
    const rel = 'src/lib/exercises-data.js'
    const before = read(rel)
    const after = before.replace(/,"(?:img|gif|fv|mv)":"[^"]*"/g, '')
    if (after === before || /"(?:img|gif)":"/.test(after)) throw new Error(rel + ': the media fields changed shape')
    write(rel, after)
    fs.rmSync(path.join(ROOT, 'catalogue/media'), { recursive: true, force: true })
    // ... and the library stops promising them.
    edit('src/views/Library.jsx', "t('{0} exercises with animations', EXDB.length)", "t('{0} exercises', EXDB.length)")
  }

  // --- The iPhone shell ----------------------------------------------------------------------
  edit('ios/App/App/MainViewController.swift', '        bridge?.registerPluginInstance(VoiceBridgePlugin())\n',
    '        bridge?.registerPluginInstance(VoiceBridgePlugin())\n        bridge?.registerPluginInstance(PassPlugin())\n        bridge?.registerPluginInstance(HingePlugin())\n')
  // No animation packs (no media), no Garmin SDK (closed source, its own developer agreement), no
  // NFC stickers and no universal links (both go through the upstream project's website).
  const plist = 'ios/App/App/Info.plist'
  for (const key of ['BAAppGroupID', 'BAHasManagedAssetPacks', 'BAUsesAppleHosting', 'LSApplicationQueriesSchemes',
    'NSBluetoothAlwaysUsageDescription', 'NSBluetoothPeripheralUsageDescription']) plistRemove(plist, key)
  edit(plist, '\t\t<string>bluetooth-central</string>\n', '')
  edit(plist, /\t\t<!-- Garmin Connect Mobile comes back here[\s\S]*?<\/dict>\n/, '')
  const ent = 'ios/App/App/App.entitlements'
  plistRemove(ent, 'com.apple.developer.associated-domains')
  plistRemove(ent, 'com.apple.developer.nfc.readersession.formats')
  edit('ios/App/App/NfcTagsPlugin.swift', 'let ok = NFCNDEFReaderSession.readingAvailable', 'let ok = false')
  edit('ios/App/App.xcodeproj/project.pbxproj', /\t+ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "[^"]*";\n/g, '', 2)

  // --- Words Repline adds, in every language the app speaks ---------------------------------------
  // The language of the phone, from the first screen on. Upstream waits for its server's settings
  // before it follows the device's language; Repline usually has no server, so a French or Japanese
  // iPhone stayed in English until someone found the picker.
  edit('src/lib/default-lang.js', 'if (seen === null) return own', 'if (seen === null) return autoLang(S, {}, navLangs) || own')

  // app/locales/<code>.json holds Repline's own phrases (the Pass, Lift lines, the first screen),
  // keyed by the English like upstream's packs. A phrase upstream already translates keeps
  // upstream's translation: one key, one line.
  for (const file of fs.readdirSync(path.join(APP, 'locales')).filter(f => f.endsWith('.json')).sort()) {
    const rel = `src/locales/${file.replace(/\.json$/, '.js')}`
    if (!fs.existsSync(at(rel))) throw new Error(rel + ': no such language pack upstream')
    const words = JSON.parse(fs.readFileSync(path.join(APP, 'locales', file), 'utf8'))
    const have = read(rel)
    const known = k => have.includes(`\n  ${JSON.stringify(k)}:`) || have.includes(`\n  '${k.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}':`)
    const lines = Object.entries(words).filter(([k]) => !known(k)).map(([k, v]) => `  ${JSON.stringify(k)}: ${JSON.stringify(v)},\n`).join('')
    // The pack ends with the object's closing brace, with or without a semicolon. Not through edit():
    // a translation may hold a "$" followed by a digit.
    const end = have.match(/\}(;?)\s*$/)
    if (!end) throw new Error(rel + ': the pack does not end with a closing brace')
    // Some packs are one line (`export default { ...pt, ...OVERRIDES }`): the last entry then has no comma.
    const head = have.slice(0, end.index).replace(/\s+$/, '')
    write(rel, head + (/[,{]$/.test(head) ? '' : ',') + '\n  // --- Repline ---\n' + lines + '}' + end[1] + '\n')
  }
}

// Text files the rename goes through. Anything else (pictures, fonts, archives) is left alone.
const TEXT = /\.(js|jsx|mjs|ts|json|css|html|swift|plist|strings|stringsdict|entitlements|pbxproj|rb|storyboard|xcprivacy|xcscheme|md|txt|webmanifest)$/
function walk(dir, out = []) {
  for (const f of fs.readdirSync(dir, { withFileTypes: true })) {
    if (f.name === 'node_modules' || f.name === 'dist' || f.name === 'Pods' || f.name === 'build') continue
    const p = path.join(dir, f.name)
    if (f.isDirectory()) walk(p, out)
    else if (TEXT.test(f.name)) out.push(p)
  }
  return out
}

function brand() {
  const files = [
    ...walk(at('src')), ...walk(at('ios')), ...walk(at('public')), ...walk(at('scripts')),
    at('index.html'), at('capacitor.config.json'),
  ]
  // The name as people read it. Left alone: addresses and paths (…/openGym), code identifiers
  // (openGymSheet) and e-mail-like or dotted names.
  const NAME = /(?<![\w/.@-])openGym(?![A-Z_])/g
  let touched = 0
  for (const file of files) {
    const before = fs.readFileSync(file, 'utf8')
    const after = before
      .replaceAll('ch.opengym.app', 'com.padelup.repline')
      .replaceAll('ch.duartesantos.opengym', 'com.padelup.repline')
      .replaceAll('opengym://', 'repline://')
      .replaceAll('<string>opengym</string>', '<string>repline</string>')
      .replace(NAME, 'Repline')
      // Brand colours: openGym green and its darker twin for light backgrounds.
      .replace(/a3e635/gi, 'ff6a1a')
      .replace(/4d7c0f/gi, 'c2410c')
      .replaceAll(UP, 'openGym')
    if (after !== before) { fs.writeFileSync(file, after); touched++ }
  }
  // The scheme the app answers to, where the page builds or reads it without the slashes.
  edit('capacitor.config.json', '"appName": "Repline"', '"appName": "Repline"')

  // Icons and the launch screen, drawn by tools/icon.mjs.
  copy('art/AppIcon-1024.png', 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png')
  copy('art/AppIcon-1024.png', 'ios/App/Watch/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png')
  copy('art/icon-512.png', 'public/icon-512.png')
  copy('art/icon-180.png', 'public/icon-180.png')
  const splash = 'ios/App/App/Assets.xcassets/Splash.imageset'
  for (const f of fs.readdirSync(at(splash))) {
    if (!f.endsWith('.png')) continue
    copy(f.includes('dark') ? 'art/splash-dark.png' : 'art/splash-light.png', path.join(splash, f))
  }
  console.log(`brand: ${touched} files renamed`)
}

if (stage === 'features') features()
else brand()
console.log(stage + ': done')
