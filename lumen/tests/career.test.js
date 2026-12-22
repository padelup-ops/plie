// Carrière : rangs, contrat du jour, série, records.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createCareer, contractFor, rankInfo, RANK_XP, MAX_RANK, TRAILS } from '../public/js/career.js';
import { WEAPONS, weaponUnlocked } from '../shared/config.js';

function mk(day = '2026-12-21') {
  let saved = null; const clock = { day };
  const c = createCareer({ get: () => saved, set: (v) => { saved = JSON.parse(JSON.stringify(v)); } }, () => clock.day);
  return { c, clock, reload: () => createCareer({ get: () => saved, set: (v) => { saved = v; } }, () => clock.day) };
}
const solo = (o = {}) => ({ kind: 'solo', score: 1200, wave: 4, kills: 30, crits: 6, chain: 7, shots: 120, hits: 70, weapon: 'pulse', ...o });

test('rangs : seuils croissants, bornes exactes', () => {
  for (let i = 1; i < RANK_XP.length; i++) assert.ok(RANK_XP[i] > RANK_XP[i - 1]);
  assert.deepEqual(rankInfo(0), { rank: 1, into: 0, need: 150, frac: 0, left: 150, max: false });
  assert.equal(rankInfo(149).rank, 1);
  assert.equal(rankInfo(150).rank, 2);
  assert.equal(rankInfo(400).rank, 3);
  assert.equal(rankInfo(999999).rank, MAX_RANK);
  assert.equal(rankInfo(999999).max, true);
});

test('contrat du jour : stable sur la journée, change le lendemain, toujours faisable sans rien payer', () => {
  const a = contractFor('2026-12-21'), b = contractFor('2026-12-21');
  assert.deepEqual(a, b);
  assert.equal(a.goals.length, 3);
  assert.equal(new Set(a.goals.map((g) => g.k)).size, 3, 'trois objectifs différents');
  let differs = 0;
  for (let d = 1; d <= 60; d++) {
    const day = `2027-01-${String((d % 28) + 1).padStart(2, '0')}`, c = contractFor(day);
    if (JSON.stringify(c.goals) !== JSON.stringify(a.goals)) differs++;
    for (const g of c.goals) if (g.k === 'with') assert.equal(WEAPONS[g.w].tier, 'free', 'jamais un blaster payant dans un objectif');
  }
  assert.ok(differs > 50, 'les contrats varient');
});

test('partie solo : expérience, records, objectifs', () => {
  const { c } = mk();
  const r = c.addGame(solo());
  const game = r.parts.find((p) => p.k === 'game').xp;
  assert.equal(game, 30 * 2 + 3 * 12 + 6 + 7);
  assert.equal(c.xp, r.gained);
  assert.equal(r.before.rank, 1);
  assert.deepEqual(r.records, [], 'un premier score n’est pas annoncé comme « record battu »');
  assert.equal(c.records.score, 1200);
  const r2 = c.addGame(solo({ score: 2000, wave: 6, chain: 12 }));
  assert.deepEqual(r2.records.sort(), ['chain', 'score', 'wave']);
  assert.equal(c.records.kills, 60);
  assert.equal(c.state.games, 2);
});

test('objectifs : cumul sur la journée ou meilleur sur une partie, bonus quand les trois sont faits', () => {
  const { c } = mk();
  const goals = c.contract().goals;
  let total = 0, last;
  for (let i = 0; i < 12 && !c.contract().bonus; i++) {
    last = c.addGame(solo({ kills: 50, crits: 30, wave: 8, chain: 20, score: 6000, shots: 100, hits: 80, weapon: goals.find((g) => g.k === 'with')?.w ?? 'pulse' }));
    total += last.gained;
  }
  assert.ok(c.contract().bonus, 'contrat terminé');
  assert.ok(c.contract().goals.every((g) => g.done));
  assert.ok(last.parts.some((p) => p.k === 'bonus') || total > 0);
  const again = c.addGame(solo());
  assert.ok(!again.parts.some((p) => p.k === 'goal' || p.k === 'bonus'), 'un objectif ne paie qu’une fois');
});

test('série : +1 par jour joué, un jour de battement, puis elle repart à 1', () => {
  const { c, clock } = mk('2026-12-21');
  assert.equal(c.streak, 0);
  assert.equal(c.addGame(solo()).streak, 1);
  assert.equal(c.addGame(solo()).streak, 1, 'deux parties le même jour : une seule fois');
  clock.day = '2026-12-22';
  const d2 = c.addGame(solo());
  assert.equal(d2.streak, 2); assert.ok(d2.streakUp);
  assert.ok(d2.parts.some((p) => p.k === 'streak' && p.xp > 0), 'bonus de série');
  clock.day = '2026-12-24'; // un jour sauté
  assert.equal(c.streak, 2, 'encore affichée');
  assert.equal(c.addGame(solo()).streak, 3);
  clock.day = '2026-12-27'; // deux jours sautés
  assert.equal(c.streak, 0);
  assert.equal(c.addGame(solo()).streak, 1);
  // plafond du bonus
  for (let d = 1; d <= 20; d++) { clock.day = `2027-01-${String(d).padStart(2, '0')}`; c.addGame(solo()); }
  const r = c.addGame(solo()), base = r.parts.find((p) => p.k === 'game').xp;
  assert.equal(r.parts.find((p) => p.k === 'streak').xp, Math.round(base * 0.25));
});

test('rang 3 : le blaster Aiguille se débloque en jouant, sans Pass', () => {
  const { c, reload } = mk();
  assert.equal(weaponUnlocked('needle', { pass: false, rank: c.rank.rank }), false);
  let unlocked = [], games = 0;
  while (c.rank.rank < 3 && games < 30) { unlocked.push(...c.addGame(solo()).unlocked); games++; }
  assert.ok(games <= 4, `atteint en ${games} parties moyennes`);
  assert.deepEqual(unlocked.filter((u) => u.type === 'weapon').map((u) => u.id), ['needle']);
  assert.equal(weaponUnlocked('needle', { pass: false, rank: c.rank.rank }), true);
  assert.equal(weaponUnlocked('lance', { pass: false, rank: 12 }), false, 'les blasters du Pass ne se gagnent pas au rang');
  assert.equal(reload().xp, c.xp, 'sauvegardé');
});

test('couleurs de tir : seulement celles du rang atteint', () => {
  const { c } = mk();
  c.setTrail('cyan');
  assert.equal(c.trail.id, 'amber');
  while (c.rank.rank < 5) c.addGame(solo({ kills: 200, wave: 12 }));
  c.setTrail('cyan');
  assert.equal(c.trail.id, 'cyan');
  assert.equal(TRAILS[0].rank, 1);
});

test('duel : la victoire et les éliminations comptent, partie minimale = 10 XP', () => {
  const { c } = mk();
  const w = c.addGame({ kind: 'versus', kills: 3, won: true, shots: 40, hits: 20, weapon: 'scatter' });
  assert.equal(w.parts.find((p) => p.k === 'game').xp, 40 + 45 + 60);
  assert.equal(c.records.wins, 1);
  const { c: c2 } = mk();
  assert.equal(c2.addGame({ kind: 'solo', kills: 0, wave: 1 }).parts[0].xp, 10);
});

test('contre la montre : son propre record, sans toucher à ceux de l’Invasion', () => {
  const { c } = mk();
  c.addGame(solo({ score: 1200, wave: 4 }));
  const first = c.addGame({ kind: 'rush', score: 5000, wave: 0, kills: 20, crits: 4, chain: 9, shots: 80, hits: 50, weapon: 'pulse' });
  assert.equal(c.records.rush, 5000);
  assert.equal(c.records.score, 1200);
  assert.equal(c.records.wave, 4);
  assert.deepEqual(first.records.filter((k) => k === 'rush'), [], 'un premier score n’est pas un record battu');
  assert.ok(first.gained >= 20 * 2 + 4 + 9 + 20, 'expérience : éliminations, critiques, série et prime de fin');
  const second = c.addGame({ kind: 'rush', score: 6200, wave: 0, kills: 22, crits: 2, chain: 5, shots: 90, hits: 60, weapon: 'pulse' });
  assert.ok(second.records.includes('rush'));
  assert.equal(c.records.rush, 6200);
  assert.equal(c.addGame({ kind: 'rush', score: 100, wave: 0, kills: 1 }).records.includes('rush'), false);
  assert.equal(c.records.rush, 6200);
});
