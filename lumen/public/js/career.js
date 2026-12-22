// Carrière : ce qui donne envie de relancer une partie.
//  - de l'expérience à chaque partie, 12 rangs, des récompenses de rang (un blaster, des couleurs de tir) ;
//  - un contrat du jour : trois objectifs faisables seul, du plus simple au plus corsé ;
//  - une série de jours joués, avec un jour de battement (rater une journée ne remet pas tout à zéro) ;
//  - des records personnels.
// Tout reste sur l'appareil. Rien ne s'achète ici : pas de monnaie, pas de coffre, pas de minuteur,
// pas de notification. Le Pass Arène n'accélère rien et aucun objectif ne demande un blaster payant.
// chemin relatif : lisible aussi par les tests hors navigateur (dans la page, il mène à /shared/config.js)
import { WEAPONS } from '../../shared/config.js';

const KEY = 'lumen.career.v1';
export const RANK_XP = [0, 150, 400, 800, 1400, 2200, 3200, 4500, 6200, 8500, 11500, 15000];
export const MAX_RANK = RANK_XP.length;
// Couleurs de tir gagnées au fil des rangs (purement décoratif).
export const TRAILS = [
  { id: 'amber', color: '#ffd23f', rank: 1 },
  { id: 'cyan', color: '#4cc9ff', rank: 5 },
  { id: 'lime', color: '#6dff9a', rank: 7 },
  { id: 'rose', color: '#ff4fd8', rank: 9 },
  { id: 'white', color: '#ffffff', rank: 11 },
];
const STREAK_STEP = 0.05, STREAK_MAX = 0.25; // +5 % d'XP par jour de série, plafonné à +25 %
const ALL_DONE_BONUS = 120;

// Objectifs possibles. best = se joue sur une seule partie (on garde la meilleure) ; sinon on cumule sur la journée.
// Trois paliers : [facile, moyen, corsé].
const POOL = [
  { k: 'kills', n: [20, 30, 45], xp: [50, 70, 90] },
  { k: 'wave', n: [3, 5, 7], xp: [50, 80, 110], best: true },
  { k: 'crit', n: [8, 15, 25], xp: [50, 70, 90] },
  { k: 'chain', n: [6, 10, 15], xp: [50, 80, 110], best: true },
  { k: 'acc', n: [45, 55, 65], xp: [60, 80, 100], best: true },
  { k: 'games', n: [2, 3, 4], xp: [40, 60, 80] },
  { k: 'score', n: [1500, 3000, 5000], xp: [50, 80, 110], best: true },
  { k: 'with', n: [12, 20, 30], xp: [60, 80, 100] },
];
const FREE_WEAPONS = Object.values(WEAPONS).filter((w) => w.tier === 'free').map((w) => w.id);

function hash(str) { let h = 2166136261; for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
function rngFrom(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

export const dayKey = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const dayNumber = (key) => { const [y, m, d] = key.split('-').map(Number); return Math.round(Date.UTC(y, m - 1, d) / 86400000); };

// Le contrat d'une journée : le même pour tout le monde ce jour-là, un objectif par palier.
export function contractFor(day) {
  const rng = rngFrom(hash('lumen-contrat-' + day)), kinds = POOL.slice();
  for (let i = kinds.length - 1; i > 0; i--) { const j = Math.floor(rng() * (i + 1)); [kinds[i], kinds[j]] = [kinds[j], kinds[i]]; }
  return {
    day,
    goals: kinds.slice(0, 3).map((o, tier) => ({
      k: o.k, n: o.n[tier], xp: o.xp[tier], best: !!o.best, v: 0, done: false,
      ...(o.k === 'with' ? { w: FREE_WEAPONS[Math.floor(rng() * FREE_WEAPONS.length)] } : {}),
    })),
    bonus: false,
  };
}

export function rankInfo(xp) {
  let rank = 1;
  while (rank < MAX_RANK && xp >= RANK_XP[rank]) rank++;
  if (rank >= MAX_RANK) return { rank: MAX_RANK, into: 0, need: 0, frac: 1, left: 0, max: true };
  const lo = RANK_XP[rank - 1], hi = RANK_XP[rank];
  return { rank, into: xp - lo, need: hi - lo, frac: (xp - lo) / (hi - lo), left: hi - xp, max: false };
}
// Nom de rang : quatre grades de trois échelons (clé de traduction + chiffre romain).
export const rankLabel = (rank, t) => `${t(`rank.g${Math.floor((rank - 1) / 3)}`)} ${['I', 'II', 'III'][(rank - 1) % 3]}`;

const blank = () => ({ xp: 0, games: 0, streak: 0, lastDay: '', contract: null, trail: 'amber', rec: { score: 0, wave: 0, rush: 0, chain: 0, kills: 0, walked: 0, wins: 0 } });

// store : { get(), set(obj) } ; today : () => 'AAAA-MM-JJ'. Séparés pour pouvoir tester sans navigateur.
export function createCareer(store, today = () => dayKey()) {
  let s = { ...blank(), ...(store.get() ?? {}) };
  s.rec = { ...blank().rec, ...s.rec };
  const persist = () => store.set(s);
  const contract = () => {
    if (s.contract?.day !== today()) { s.contract = contractFor(today()); persist(); }
    return s.contract;
  };
  const streakBonus = (n) => Math.min(STREAK_MAX, Math.max(0, n - 1) * STREAK_STEP);

  return {
    get state() { return s; },
    get xp() { return s.xp; },
    get rank() { return rankInfo(s.xp); },
    // La série affichée : celle en cours si on a joué aujourd'hui, hier ou avant-hier ; sinon elle est finie.
    get streak() { return s.lastDay && dayNumber(today()) - dayNumber(s.lastDay) <= 2 ? s.streak : 0; },
    get playedToday() { return s.lastDay === today(); },
    get records() { return s.rec; },
    get trail() { return TRAILS.find((x) => x.id === s.trail && x.rank <= rankInfo(s.xp).rank) ?? TRAILS[0]; },
    setTrail(id) { const tr = TRAILS.find((x) => x.id === id); if (tr && tr.rank <= rankInfo(s.xp).rank) { s.trail = id; persist(); } },
    contract,

    // Fin de partie. g : { kind: 'solo'|'rush' (solo contre la montre)|'coop'|'versus', score, wave, kills, crits, chain, shots, hits, weapon, won, walked }
    // Retourne tout ce que l'écran de résultats affiche.
    addGame(g) {
      const before = rankInfo(s.xp), day = today(), c = contract();
      const kills = g.kills | 0, crits = g.crits | 0, chain = g.chain | 0;
      // série de jours
      let streakUp = false;
      if (s.lastDay !== day) {
        const gap = s.lastDay ? dayNumber(day) - dayNumber(s.lastDay) : 99;
        s.streak = gap <= 2 ? s.streak + 1 : 1; s.lastDay = day; streakUp = s.streak > 1;
      }
      // expérience de la partie
      const base = Math.max(10, g.kind === 'versus'
        ? 40 + kills * 15 + (g.won ? 60 : 0)
        : kills * 2 + Math.max(0, (g.wave | 0) - 1) * 12 + crits + Math.min(chain, 30) + (g.kind === 'rush' ? 20 : 0));
      const parts = [{ k: 'game', xp: base }];
      const sb = Math.round(base * streakBonus(s.streak));
      if (sb > 0) parts.push({ k: 'streak', xp: sb, days: s.streak });
      // contrat du jour
      const acc = g.shots >= 30 ? Math.round((g.hits / g.shots) * 100) : 0;
      const value = { kills, wave: g.wave | 0, crit: crits, chain, acc, games: 1, score: g.kind === 'versus' ? 0 : g.score | 0 };
      for (const goal of c.goals) {
        if (goal.done) continue;
        const v = goal.k === 'with' ? (g.weapon === goal.w ? kills : 0) : value[goal.k] ?? 0;
        goal.v = goal.best ? Math.max(goal.v, v) : goal.v + v;
        if (goal.v >= goal.n) { goal.done = true; goal.fresh = true; parts.push({ k: 'goal', xp: goal.xp, goal }); } else goal.fresh = false;
      }
      if (!c.bonus && c.goals.every((x) => x.done)) { c.bonus = true; parts.push({ k: 'bonus', xp: ALL_DONE_BONUS }); }
      // records
      const fresh = [];
      const rec = (k, v) => { if (v > (s.rec[k] ?? 0)) { if (s.rec[k] > 0) fresh.push(k); s.rec[k] = v; } };
      if (g.kind === 'rush') { rec('rush', g.score | 0); rec('chain', chain); }
      else if (g.kind !== 'versus') { rec('score', g.score | 0); rec('wave', g.wave | 0); rec('chain', chain); }
      s.rec.kills += kills; s.rec.walked = +(s.rec.walked + (g.walked || 0)).toFixed(1); if (g.won) s.rec.wins++;
      s.games++;
      const gained = parts.reduce((n, p) => n + p.xp, 0);
      s.xp += gained;
      const after = rankInfo(s.xp);
      // ce que les rangs franchis débloquent
      const unlocked = [];
      for (let r = before.rank + 1; r <= after.rank; r++) {
        for (const w of Object.values(WEAPONS)) if (w.tier === 'rank' && w.rank === r) unlocked.push({ type: 'weapon', id: w.id, rank: r });
        for (const tr of TRAILS) if (tr.rank === r) unlocked.push({ type: 'trail', id: tr.id, color: tr.color, rank: r });
      }
      persist();
      return { gained, parts, before, after, rankUp: after.rank > before.rank, unlocked, contract: c, records: fresh, streak: s.streak, streakUp };
    },
  };
}

const browserStore = {
  get() { try { return JSON.parse(localStorage.getItem(KEY) || 'null'); } catch { return null; } },
  set(v) { try { localStorage.setItem(KEY, JSON.stringify(v)); } catch { /* stockage plein ou interdit */ } },
};
// window.__LUMEN_DAY : date imposée par les tests.
export const career = typeof localStorage === 'undefined' ? null : createCareer(browserStore, () => globalThis.__LUMEN_DAY || dayKey());
