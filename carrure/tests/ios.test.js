// L'app iPhone et la page disent la même chose : même module natif, mêmes méthodes, même identifiant d'achat,
// et le dossier embarqué porte le repère CARRURE_APP. Le code Swift ne se compile que sur un Mac (workflow
// carrure-testflight) : ces vérifications attrapent ici les désaccords entre les deux côtés.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { PASS } from '../public/js/core/offer.js';

const at = p => fileURLToPath(new URL('../' + p, import.meta.url));
const read = p => readFileSync(at(p), 'utf8');
const count = (text, re) => (text.match(re) || []).length;

const native = read('public/js/native.js');
const swift = read('ios/App/App/CarrureStorePlugin.swift');
const project = read('ios/App/App.xcodeproj/project.pbxproj');
const plist = read('ios/App/App/Info.plist');
const config = JSON.parse(read('capacitor.config.json'));

test('achat : le même produit dans la page, dans l\'app et dans le projet Xcode', () => {
  const inSwift = /passId = "([^"]+)"/.exec(swift)?.[1];
  assert.equal(inSwift, PASS.productId, 'CarrureStorePlugin.swift et core/offer.js ne parlent pas du même produit');
  assert.equal(PASS.kind, 'one-time');
  assert.ok(PASS.productId.startsWith(config.appId + '.'), 'l\'identifiant du produit commence par celui de l\'app');
  const bundles = [...project.matchAll(/PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);/g)].map(m => m[1]);
  assert.ok(bundles.length >= 2 && bundles.every(b => b === config.appId), `identifiant de l'app dans le projet Xcode : ${bundles}`);
  assert.ok(!/subscription|abonnement renouvel/i.test(swift.replace(/\/\/.*$/gm, '')), 'aucun abonnement dans le module d\'achat');
});

test('module natif : ce que la page appelle existe côté Swift', () => {
  const name = /nativePromise\('(\w+)', method/.exec(native)?.[1];
  assert.equal(name, 'CarrureStore', 'nom du module appelé par js/native.js');
  assert.equal(/jsName = "(\w+)"/.exec(swift)?.[1], name, 'jsName du module Swift');
  const called = [...new Set([...native.matchAll(/\bcall\('(\w+)'/g)].map(m => m[1]))].sort();
  assert.deepEqual(called, ['entitlement', 'product', 'purchase', 'restore'], 'méthodes appelées par js/native.js');
  for (const method of called) {
    assert.ok(swift.includes(`CAPPluginMethod(name: "${method}", returnType: CAPPluginReturnPromise)`), `${method} : déclarée à Capacitor`);
    assert.ok(swift.includes(`@objc func ${method}(_ call: CAPPluginCall)`), `${method} : écrite en Swift`);
  }
  assert.ok(native.includes("addListener?.('pass'") && swift.includes('notifyListeners("pass"'), 'évènement « pass » des deux côtés');
  assert.ok(read('ios/App/App/MainViewController.swift').includes('registerPluginInstance(CarrureStorePlugin())'), 'module présenté à Capacitor');
  assert.ok(read('ios/App/App/SceneDelegate.swift').includes('rootViewController = MainViewController()'), 'MainViewController à la racine');
});

test('projet Xcode : chaque fichier Swift est référencé et compilé une seule fois', () => {
  const files = readdirSync(at('ios/App/App')).filter(f => f.endsWith('.swift')).sort();
  assert.deepEqual(files, ['AppDelegate.swift', 'CarrureStorePlugin.swift', 'HingePlugin.swift', 'MainViewController.swift', 'SceneDelegate.swift']);
  const sources = /\/\* Begin PBXSourcesBuildPhase section \*\/([\s\S]*?)\/\* End PBXSourcesBuildPhase section \*\//.exec(project)[1];
  for (const f of files) {
    assert.equal(count(project, new RegExp(`isa = PBXFileReference;[^\\n]*path = ${f.replace('.', '\\.')};`, 'g')), 1, `${f} : une référence`);
    assert.equal(count(sources, new RegExp(`/\\* ${f.replace('.', '\\.')} in Sources \\*/`, 'g')), 1, `${f} : compilé une fois`);
  }
  const defined = [...project.matchAll(/^\t\t([0-9A-F]{24}) (?:\/\* .*? \*\/ )?= \{/gm)].map(m => m[1]);
  assert.equal(new Set(defined).size, defined.length, 'identifiants d\'objets en double');
  const cited = new Set(project.match(/\b[0-9A-F]{24}\b/g));
  assert.deepEqual([...cited].filter(id => !defined.includes(id)), [], 'identifiants cités mais jamais définis');
});

test('Info.plist : aucune autorisation demandée, chiffrement déclaré, un iPhone classique reste droit', () => {
  assert.ok(!/UsageDescription/.test(plist), 'l\'app n\'utilise ni caméra, ni photos, ni position : aucune demande d\'autorisation');
  assert.match(plist, /<key>ITSAppUsesNonExemptEncryption<\/key>\s*<false\/>/);
  assert.match(plist, /<key>CFBundleDisplayName<\/key>\s*<string>Carrure<\/string>/);
  const iphone = /<key>UISupportedInterfaceOrientations<\/key>\s*<array>([\s\S]*?)<\/array>/.exec(plist)[1];
  // La largeur est déclarée pour l'iPhone Duo (fermé, posé en tente). Un iPhone classique est retenu en hauteur
  // par MainViewController : sans cette retenue, l'app tournerait sur tous les iPhone.
  assert.deepEqual(iphone.match(/UIInterfaceOrientation\w+/g),
    ['UIInterfaceOrientationPortrait', 'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight']);
  const controller = read('ios/App/App/MainViewController.swift');
  assert.match(controller, /override open var supportedInterfaceOrientations: UIInterfaceOrientationMask \{\s*return MainViewController\.isDuoScreen\([^\n]*\) \? \.allButUpsideDown : \.portrait\s*\}/,
    'un écran qui n\'est pas celui du Duo reste en hauteur');
  assert.equal(JSON.parse(read('public/manifest.webmanifest')).orientation, 'portrait');
});

test('iPhone Duo : la même règle de taille côté Swift et côté page', () => {
  const controller = read('ios/App/App/MainViewController.swift');
  const rule = /return short >= (\d+) && long \/ short < ([\d.]+)/.exec(controller);
  assert.ok(rule, 'règle de taille introuvable dans MainViewController.swift');
  const page = /if \(short >= (\d+) && ratio < ([\d.]+)\) return 'outer';/.exec(read('public/js/display.js'));
  assert.ok(page, 'règle de taille introuvable dans js/display.js');
  assert.deepEqual([rule[1], rule[2]], [page[1], page[2]], 'MainViewController.swift et js/display.js ne reconnaissent pas le même écran');
  // Ce que la règle doit donner : les deux écrans du Duo oui, aucun iPhone classique.
  const isDuo = (w, h) => Math.min(w, h) >= Number(rule[1]) && Math.max(w, h) / Math.min(w, h) < Number(rule[2]);
  for (const [w, h] of [[466, 678], [678, 466], [669, 951], [951, 669], [669, 871]]) assert.ok(isDuo(w, h), `${w} × ${h}`);
  for (const [w, h] of [[375, 667], [390, 844], [414, 736], [430, 932], [440, 956]]) assert.ok(!isDuo(w, h), `${w} × ${h}`);
});

test('iPhone Duo : la charnière, de Swift jusqu\'à la page', () => {
  const hinge = read('ios/App/App/HingePlugin.swift');
  assert.equal(/jsName = "(\w+)"/.exec(hinge)?.[1], 'Hinge');
  assert.ok(native.includes("nativePromise('Hinge', 'status'"), 'js/native.js demande l\'état de la charnière');
  assert.ok(hinge.includes('CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise)') && hinge.includes('@objc func status(_ call: CAPPluginCall)'));
  assert.ok(native.includes("Hinge?.addListener?.('change'") && hinge.includes('notifyListeners("change"'), 'évènement « change » des deux côtés');
  assert.ok(read('ios/App/App/MainViewController.swift').includes('registerPluginInstance(HingePlugin())'), 'module présenté à Capacitor');
  // Les quatre états envoyés par Swift sont ceux que js/display.js sait lire.
  const sent = [...new Set([...hinge.matchAll(/action\("(\w+)"/g)].map(m => m[1]))].sort();
  assert.deepEqual(sent, ['closed', 'none', 'open', 'partial']);
  assert.ok(read('public/js/display.js').includes("hinge.status !== 'partial'"), 'js/display.js lit l\'état « partial »');
  // Le code de la charnière n'existe que derrière DUO_SDK : la condition doit être posée sur la cible App,
  // en Debug comme en Release, sinon l'app compile mais ne voit jamais la charnière.
  assert.ok(hinge.includes('#if DUO_SDK') && hinge.includes('#available(iOS 27.1, *)'));
  const flags = [...project.matchAll(/SWIFT_ACTIVE_COMPILATION_CONDITIONS = ([^;]+);/g)].map(m => m[1].replace(/"/g, ''));
  assert.equal(flags.filter(f => f.split(' ').includes('DUO_SDK')).length, 2, `DUO_SDK sur la cible App, Debug et Release : ${flags.join(' | ')}`);
});

test('projet Xcode : iPhone seulement (la fiche n\'a que des captures iPhone)', () => {
  const families = [...project.matchAll(/TARGETED_DEVICE_FAMILY = ([^;]+);/g)].map(m => m[1]);
  assert.ok(families.length > 0);
  for (const family of families) assert.equal(family, '1');
});

test('dossier embarqué : repère posé une fois avant le script de l\'app, pas de service worker', () => {
  assert.ok(!/CARRURE_APP\s*=/.test(read('public/index.html')), 'le repère n\'est jamais écrit dans public/ : le site ne doit pas se croire dans l\'app');
  execFileSync(process.execPath, [at('scripts/build-app.mjs')], { stdio: 'pipe' });
  const html = read('app-build/index.html');
  assert.equal(count(html, /window\.CARRURE_APP=true/g), 1);
  const flag = html.indexOf('<script>window.CARRURE_APP=true;</script>');
  const module = html.indexOf('<script type="module"');
  assert.ok(flag > 0 && module > flag, 'le repère précède le script de l\'app');
  assert.ok(existsSync(at('app-build/js/main.js')) && existsSync(at('app-build/js/native.js')));
  assert.ok(existsSync(at('public/sw.js')) && !existsSync(at('app-build/sw.js')), 'sw.js reste sur le site, pas dans l\'app');
  assert.equal(config.webDir, 'app-build');
});

test('dossier embarqué : l\'app ne se zoome pas, ni d\'un double appui ni en touchant un champ', () => {
  const html = read('app-build/index.html'), site = read('public/index.html');
  assert.match(html, /<meta name="viewport" content="[^"]*maximum-scale=1, user-scalable=no"/);
  assert.match(html, /<html data-app\b/);
  assert.ok(!/user-scalable|maximum-scale|data-app/.test(site), 'sur le site, le zoom à deux doigts reste possible');
  assert.match(read('public/css/app.css'), /\n\* \{[^}]*touch-action: manipulation/);
});

test('version : le projet Xcode, la page des réglages et package.json disent la même', () => {
  const versions = [...read('ios/App/App.xcodeproj/project.pbxproj').matchAll(/MARKETING_VERSION = ([\d.]+);/g)].map(m => m[1]);
  assert.equal(versions.length, 2);
  assert.equal(new Set(versions).size, 1, 'Debug et Release');
  assert.match(read('public/js/ui/settings.js'), new RegExp(`settings\\.about', \\{ v: '${versions[0].replaceAll('.', '\\.')}' \\}`));
  assert.equal(JSON.parse(read('package.json')).version, versions[0].split('.').length === 3 ? versions[0] : versions[0] + '.0');
});

test('langues : un dossier par langue de l\'app, embarqué par le projet (c\'est ce que lit l\'App Store)', () => {
  const project = read('ios/App/App.xcodeproj/project.pbxproj');
  const langs = readdirSync(at('public/js/lang')).filter(f => /^[a-z]{2}\.js$/.test(f)).map(f => f.slice(0, 2)).sort();
  assert.deepEqual(langs, ['en', 'fr']);
  for (const lang of langs) {
    assert.match(read(`ios/App/App/${lang}.lproj/InfoPlist.strings`), /^CFBundleDisplayName = "Carrure";$/m);
    assert.match(project, new RegExp(`path = ${lang}\\.lproj/InfoPlist\\.strings`));
    assert.match(project, new RegExp(`knownRegions = \\([^)]*\\b${lang},`));
    assert.match(read('ios/App/App/Info.plist'), new RegExp(`<string>${lang}</string>`));
  }
  assert.match(project, /InfoPlist\.strings in Resources \*\/,/);
});
