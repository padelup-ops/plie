// Le coach : quelques conseils courts, tirés de ce que la personne a vraiment fait.
// Des règles lisibles, calculées sur l'appareil. Aucun conseil ne pousse à acheter quoi que ce soit.

import { readiness, sessionReadiness, dayScore, LIGHT_BELOW } from './recovery.js';
import { suggest, plateau, weeklyStats, performances } from './progression.js';

const DAY = 86400000;

// Renvoie des conseils triés du plus utile au moins utile : [{ id, tone, key, params }].
// tone : 'go' (bonne nouvelle), 'care' (à surveiller), 'info'.
export function advise({ history, program, nextIndex, checkin, byId, now = Date.now() }) {
  const tips = [];
  const last = history[history.length - 1];
  const session = program?.sessions?.[nextIndex];

  if (!history.length) {
    tips.push({ id: 'welcome', tone: 'info', key: 'coach.first', prio: 90 });
    return tips;
  }

  const away = Math.floor((now - new Date(last.end || last.start).getTime()) / DAY);
  if (away >= 14) tips.push({ id: 'comeback', tone: 'care', key: 'coach.comeback', params: { days: away }, prio: 100 });
  else if (away >= 6) tips.push({ id: 'gap', tone: 'info', key: 'coach.gap', params: { days: away }, prio: 60 });

  const score = dayScore(checkin);
  if (score !== null && score < LIGHT_BELOW) tips.push({ id: 'light', tone: 'care', key: 'coach.light', params: { score }, prio: 95 });

  if (session) {
    const state = readiness(history, byId, now);
    const ready = sessionReadiness(session.items, byId, state);
    if (ready.tired.length) {
      tips.push({ id: 'tired', tone: 'care', key: 'coach.tired', params: { muscles: ready.tired.slice(0, 3) }, prio: 85 });
    }
    // Les exercices de la prochaine séance où la charge doit monter.
    const ups = [];
    for (const it of session.items) {
      const ex = byId.get(it.exId);
      if (!ex) continue;
      const s = suggest(ex, it, history, { now });
      if (s.note === 'up') ups.push({ exId: ex.id, weight: s.weight });
    }
    if (ups.length) tips.push({ id: 'up', tone: 'go', key: 'coach.up', params: { exId: ups[0].exId, weight: ups[0].weight, more: ups.length - 1 }, prio: 80 });

    for (const it of session.items) {
      const ex = byId.get(it.exId);
      if (ex && plateau(history, ex)) {
        tips.push({ id: 'plateau', tone: 'info', key: 'coach.plateau', params: { exId: ex.id }, prio: 50 });
        break;
      }
    }
  }

  const goal = program?.profile?.days;
  if (goal) {
    const week = weeklyStats(history, 1, now)[0];
    if (week.sessions >= goal) tips.push({ id: 'week_done', tone: 'go', key: 'coach.week_done', params: { n: week.sessions }, prio: 70 });
    else if (week.sessions > 0) tips.push({ id: 'week', tone: 'info', key: 'coach.week', params: { n: week.sessions, goal }, prio: 40 });
  }

  // Un exercice du programme jamais fait depuis trois semaines alors que les séances s'enchaînent.
  if (program && history.length >= 6) {
    for (const s of program.sessions) {
      const stale = s.items.find(it => {
        const p = performances(history, it.exId, 1)[0];
        return p && now - new Date(p.date).getTime() > 21 * DAY;
      });
      if (stale) { tips.push({ id: 'stale', tone: 'info', key: 'coach.stale', params: { exId: stale.exId }, prio: 30 }); break; }
    }
  }

  return tips.sort((a, b) => b.prio - a.prio).slice(0, 3);
}
