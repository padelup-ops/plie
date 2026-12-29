// La fiche App Store : les affiches ont la taille que demande chaque jeu de captures, et l'iPhone Duo n'est
// annoncé (texte, notes pour Apple, captures) que si store/release.json le dit.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = p => fileURLToPath(new URL(p, import.meta.url));
const read = p => readFileSync(here(p), 'utf8');
// Largeur et hauteur d'un PNG : les deux entiers qui ouvrent son bloc IHDR.
const size = file => { const b = readFileSync(file); return [b.readUInt32BE(16), b.readUInt32BE(20)]; };
const posters = dir => readdirSync(here(dir)).filter(f => /^\d\d-[a-z0-9-]+\.png$/.test(f)).sort();

test('affiches : entre six et dix par langue et par écran (le maximum chez Apple), à la taille du jeu de captures', () => {
  for (const lang of ['fr', 'en']) {
    const phone = posters(`../store/${lang}/`);
    const duo = posters(`../store/${lang}/duo/`);
    assert.ok(phone.length >= 6 && phone.length <= 10, `${lang} : ${phone.length} affiches iPhone`);
    assert.ok(duo.length >= 6 && duo.length <= 10, `${lang} : ${duo.length} affiches iPhone Duo`);
    // Une affiche renommée ne laisse pas son double derrière elle : chaque numéro et chaque sujet une seule fois.
    for (const set of [phone, duo]) for (const part of [f => f.slice(0, 2), f => f.slice(3)]) assert.equal(new Set(set.map(part)).size, set.length, `${lang} : affiche en double`);
    for (const f of phone) assert.deepEqual(size(here(`../store/${lang}/${f}`)), [1290, 2796], `${lang}/${f}`);
    for (const f of duo) assert.deepEqual(size(here(`../store/${lang}/duo/${f}`)), [2007, 2853], `${lang}/duo/${f}`);
  }
  assert.deepEqual(posters('../store/fr/'), posters('../store/en/'), 'les mêmes affiches iPhone dans les deux langues');
  assert.deepEqual(posters('../store/fr/duo/'), posters('../store/en/duo/'), 'les mêmes affiches Duo dans les deux langues');
});

test('iPhone Duo : annoncé sur la fiche seulement quand release.json le dit', () => {
  const plan = JSON.parse(read('../store/release.json'));
  assert.equal(typeof plan.duo, 'boolean');
  const captures = read('../tools/captures.py');
  const listing = read('../tools/listing.py');
  assert.match(captures, /\("APP_IPHONE_67", "", [^)]*\), \("APP_IPHONE_DUO", "duo", /, 'deux jeux : 6,7 pouces et Duo');
  assert.match(captures, /if sub == "duo" and not DUO:/, 'les captures Duo attendent le feu vert');
  assert.match(listing, /if DUO else "iPhone\."/, 'les notes pour Apple ne parlent du Duo que sur feu vert');
  assert.match(listing, /^if DUO:\n    for _code, _text in DUO_TEXT\.items\(\):/m, 'la description aussi');
  // Le nom et le sous-titre ne citent jamais l'appareil : Apple l'a refusé pour une autre app.
  for (const [, value] of listing.matchAll(/"(?:name|subtitle)": "([^"]*)"/g)) assert.doesNotMatch(value, /duo/i);
});

test('fiche : les outils ne préparent que la version de release.json', () => {
  const plan = JSON.parse(read('../store/release.json'));
  assert.match(plan.version, /^\d+\.\d+(\.[1-9]\d*)?$/);   // 1.2, ou 1.2.1 pour un correctif
  // Le numéro visé est celui que porte l'app : un build d'une autre version ne serait pas choisi.
  const [, built] = read('../ios/App/App.xcodeproj/project.pbxproj').match(/MARKETING_VERSION = ([\d.]+);/);
  assert.equal(plan.version, built, 'release.json et le projet Xcode visent la même version');
  const release = read('../tools/release.py');
  const captures = read('../tools/captures.py');
  // Une autre version modifiable (une 1.0 refusée, par exemple) n'est jamais touchée d'office.
  const other = release.slice(release.indexOf('if version and TARGET and version["attributes"].get("versionString") != TARGET:'), release.indexOf('if not version:'));
  assert.match(other, /else:\n(?:        #.*\n)*        print\(.*rien n'est fait.*\n        sys\.exit\(0\)/);
  // Seule exception, demandée noir sur blanc par "replaces" : une première version jamais mise en vente, que
  // nous avons nous-mêmes retirée ou pas encore envoyée, prend le nouveau numéro. Un refus d'Apple n'en fait pas partie.
  assert.match(other, /ours = version\["attributes"\]\.get\("appStoreState"\) in \("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED"\)/);
  assert.match(other, /if \(REPLACES and version\["attributes"\]\.get\("versionString"\) == REPLACES and ours and never_sold/);
  assert.ok(!('replaces' in plan) || /^\d+\.\d+$/.test(plan.replaces));
  assert.match(captures, /if TARGET and version\["attributes"\]\.get\("versionString"\) != TARGET:\n    print\(.*\n    sys\.exit\(0\)/);
  // Une mise à jour ne se crée que si rien n'est en cours chez Apple et qu'une version est en vente.
  const create = release.slice(release.indexOf('if not version:'), release.indexOf('vid = version["id"]'));
  assert.ok(create.indexOf('elif busy:') < create.indexOf('"POST", "/v1/appStoreVersions"'), 'une version en cours passe avant la création');
  assert.match(create, /elif live and TARGET and version_key\(TARGET\) > max\(/);
  // Chaque mise à jour a son texte « Nouveautés », dans les deux langues.
  const listing = read('../tools/listing.py');
  if (plan.version !== '1.0') assert.match(listing, new RegExp(`"${plan.version.replaceAll('.', '\\.')}": \\{\\s+"fr-FR": """[^"]+""",\\s+"en-US": """`));
  // Le flux s'assure de la version avant d'y déposer des captures.
  const flow = read('../../.github/workflows/carrure-release.yml');
  assert.ok(flow.indexOf('ENSURE=1 python3 carrure/tools/release.py') < flow.indexOf('python3 carrure/tools/captures.py'));
  assert.ok(flow.indexOf('ENSURE=1 python3 carrure/tools/release.py') > 0);
});

test('captures : une version déjà chez Apple est laissée telle quelle, sans erreur', () => {
  const captures = read('../tools/captures.py');
  const idle = captures.slice(captures.indexOf('if not version:'), captures.indexOf('print("VERSION", version["attributes"]'));
  assert.match(idle, /captures inchangées/);
  assert.match(idle, /sys\.exit\(0\)/);
  assert.doesNotMatch(idle.slice(idle.indexOf('captures inchangées')), /"POST"|"PATCH"|"DELETE"/);
});
