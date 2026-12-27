// L'écran et la posture de l'iPhone Duo : reconnus à la forme de la fenêtre et à l'angle de la charnière.
// Les tailles viennent des mesures notées dans le dépôt (écran extérieur 466 × 678, intérieur 951 × 669 avec
// le SDK iOS 27.1, 871 × 669 quand la colonne du système est retirée).
import test from 'node:test';
import assert from 'node:assert/strict';
import { displayOf, foldOf, postureOf, layoutOf, railOf, describe, HALF_MIN, HALF_MAX, RAIL_MIN } from '../public/js/display.js';

test('écran : un iPhone classique reste un iPhone, quel que soit le modèle', () => {
  const phones = [[320, 568], [375, 667], [375, 812], [390, 844], [393, 852], [402, 874], [414, 736], [414, 896], [428, 926], [430, 932], [440, 956]];
  for (const [w, h] of phones) {
    assert.equal(displayOf(w, h), 'phone', `${w} × ${h}`);
    assert.equal(displayOf(h, w), 'phone', `${h} × ${w}`);
    assert.equal(describe({ w, h }).layout, 'one');
    assert.equal(describe({ w, h, insets: { l: 0, r: 0 } }).rail, null);
  }
});

test('écran : le Duo fermé et le Duo ouvert, dans les deux sens', () => {
  assert.equal(displayOf(466, 678), 'outer');
  assert.equal(displayOf(678, 466), 'outer');
  for (const [w, h] of [[951, 669], [871, 669], [890, 626]]) {
    assert.equal(displayOf(w, h), 'inner', `${w} × ${h}`);
    assert.equal(displayOf(h, w), 'inner', `${h} × ${w}`);
  }
  assert.equal(displayOf(744, 1133), 'pad');
  assert.equal(displayOf(1280, 800), 'pad');
  // Une fenêtre d'ordinateur très allongée n'est pas un Duo.
  assert.equal(displayOf(1400, 700), 'phone');
  assert.equal(displayOf(0, 0), 'phone');
});

test('pliure : verticale en largeur (livre), horizontale en hauteur (portable), absente ailleurs', () => {
  assert.equal(foldOf('inner', 951, 669), 'v');
  assert.equal(foldOf('inner', 669, 951), 'h');
  assert.equal(foldOf('outer', 678, 466), null);
  assert.equal(foldOf('phone', 390, 844), null);
});

test('posture : à moitié plié seulement quand la charnière le dit', () => {
  assert.equal(postureOf(null), 'flat');
  assert.equal(postureOf({ status: 'none' }), 'flat');
  assert.equal(postureOf({ status: 'open', angle: 180 }), 'flat');
  assert.equal(postureOf({ status: 'closed', angle: 0 }), 'flat');
  assert.equal(postureOf({ status: 'partial' }), 'half', 'entrouvert sans angle connu');
  assert.equal(postureOf({ status: 'partial', angle: 95 }), 'half');
  assert.equal(postureOf({ status: 'partial', angle: HALF_MIN }), 'half');
  assert.equal(postureOf({ status: 'partial', angle: HALF_MAX }), 'half');
  assert.equal(postureOf({ status: 'partial', angle: HALF_MIN - 1 }), 'flat', 'presque fermé');
  assert.equal(postureOf({ status: 'partial', angle: HALF_MAX + 1 }), 'flat', 'presque à plat');
});

test('mise en page : une colonne, livre, table ou écran bas', () => {
  assert.equal(describe({ w: 466, h: 678 }).layout, 'one');
  assert.equal(describe({ w: 678, h: 466 }).layout, 'low');
  assert.equal(describe({ w: 951, h: 669 }).layout, 'book');
  assert.equal(describe({ w: 951, h: 669, hinge: { status: 'partial', angle: 100 } }).layout, 'book', 'livre entrouvert : toujours deux pages');
  assert.equal(describe({ w: 669, h: 951 }).layout, 'one', 'ouvert à plat, tenu en hauteur : une colonne');
  assert.equal(describe({ w: 669, h: 951, hinge: { status: 'partial', angle: 100 } }).layout, 'table');
  assert.equal(describe({ w: 669, h: 951, hinge: { status: 'open', angle: 180 } }).layout, 'one');
  // La charnière ne change rien hors de l'écran intérieur.
  assert.equal(describe({ w: 466, h: 678, hinge: { status: 'partial', angle: 100 } }).layout, 'one');
  assert.equal(describe({ w: 466, h: 678, hinge: { status: 'partial', angle: 100 } }).posture, 'flat');
  assert.equal(describe({ w: 390, h: 844, hinge: { status: 'partial', angle: 100 } }).layout, 'one');
  assert.equal(layoutOf('pad', null, 'flat', 1280, 800), 'one');
});

test('colonne du système : seulement sur le Duo, du côté où la marge est large', () => {
  assert.equal(railOf('outer', { l: 0, r: 84 }), 'right');
  assert.equal(railOf('outer', { l: 84, r: 0 }), 'left');
  assert.equal(railOf('inner', { l: 0, r: 80 }), 'right');
  assert.equal(railOf('inner', { l: 0, r: 0 }), null);
  assert.equal(railOf('inner', { l: 0, r: RAIL_MIN - 1 }), null);
  assert.equal(railOf('inner', null), null);
  // Un iPhone couché a deux marges pour l'encoche : ce n'est pas une colonne.
  assert.equal(railOf('phone', { l: 59, r: 59 }), null);
  assert.equal(railOf('phone', { l: 0, r: 120 }), null);
  assert.equal(describe({ w: 951, h: 669, insets: { l: 0, r: 80 } }).rail, 'right');
});
