// Lift lines: the lifts you follow on Home, each with its estimated-1RM line and, if you set one,
// a goal and the date you are on course to reach it. Repline's own (openGym has neither a goal per
// exercise nor lifts on Home).
//
// Kept on this phone, beside the profile and not inside it: openGym's profile format stays exactly
// as it is, so a backup still opens in openGym and the other way round.
//   localStorage['repline.lifts.v1'] = { pins: [exerciseId], goals: { [exerciseId]: number } }
// A goal is an estimated 1RM in the profile's unit.
import { e1rmSeries } from './onerm.js'

const KEY = 'repline.lifts.v1'
export const MAX_PINS = 4
const DAY = 86400000

const listeners = new Set()
export function onLiftsChange(fn) { listeners.add(fn); return () => listeners.delete(fn) }

export function readLifts() {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) || '{}') || {}
    const pins = Array.isArray(v.pins) ? v.pins.filter(x => typeof x === 'string').slice(0, MAX_PINS) : null
    const goals = {}
    if (v.goals && typeof v.goals === 'object') {
      for (const [id, g] of Object.entries(v.goals)) if (Number.isFinite(g) && g > 0 && g < 2000) goals[id] = g
    }
    return { pins, goals }
  } catch { return { pins: null, goals: {} } }
}
function writeLifts(next) {
  try { localStorage.setItem(KEY, JSON.stringify(next)) } catch { /* private mode: this session only */ }
  listeners.forEach(fn => { try { fn() } catch { /* one listener must not stop the others */ } })
}

/** The lifts trained in the most workouts, most first: what Home follows until you pick your own. */
export function mostTrained(S, n = 3) {
  const count = {}
  for (const w of S?.workouts || []) {
    const seen = new Set()
    for (const e of w.entries || []) {
      if (!e?.id || seen.has(e.id)) continue
      seen.add(e.id)
      if ((e.sets || []).some(s => s.done && Number(s.w) > 0 && Number(s.r) > 0)) count[e.id] = (count[e.id] || 0) + 1
    }
  }
  return Object.keys(count).filter(id => count[id] >= 2).sort((a, b) => count[b] - count[a] || (a < b ? -1 : 1)).slice(0, n)
}

/** The ids Home shows: your pins, or the most trained lifts while you have pinned nothing. */
export function followedLifts(S) {
  const { pins } = readLifts()
  return pins ? pins : mostTrained(S)
}
export const hasOwnPins = () => readLifts().pins !== null

export function pinLift(S, id) {
  const cur = readLifts()
  const pins = (cur.pins || mostTrained(S)).filter(x => x !== id)
  writeLifts({ ...cur, pins: [...pins, id].slice(-MAX_PINS) })
}
export function unpinLift(S, id) {
  const cur = readLifts()
  const goals = { ...cur.goals }
  delete goals[id]
  writeLifts({ pins: (cur.pins || mostTrained(S)).filter(x => x !== id), goals })
}
export function setLiftGoal(S, id, goal) {
  const cur = readLifts()
  const goals = { ...cur.goals }
  if (Number.isFinite(goal) && goal > 0) goals[id] = goal
  else delete goals[id]
  const pins = cur.pins || mostTrained(S)
  writeLifts({ pins: pins.includes(id) ? pins : [...pins, id].slice(-MAX_PINS), goals })
}

/** Least-squares slope of y over t (per millisecond), or null with fewer than three points. */
function slopeOf(points) {
  if (points.length < 3) return null
  const n = points.length
  const mt = points.reduce((a, p) => a + p.t, 0) / n
  const my = points.reduce((a, p) => a + p.y, 0) / n
  let num = 0, den = 0
  for (const p of points) { num += (p.t - mt) * (p.y - my); den += (p.t - mt) ** 2 }
  return den > 0 ? num / den : null
}

/**
 * Everything the card says about one lift, from the log:
 *   points   the estimated-1RM line, one point per workout
 *   now      the latest estimate, `best` the highest ever
 *   change   how far `now` is from the estimate about 30 days before it (null without one)
 *   perWeek  the trend of the last 12 weeks, per week (null with too little to go on)
 *   goal     the goal, `pct` 0..1 towards it from where the line started, `reached`
 *   eta      the day the trend reaches the goal (a Date), or null when it is flat, falling,
 *            reached, or more than two years away
 */
export function liftLine(S, id, now = Date.now()) {
  const points = e1rmSeries(S, id).filter(p => Number.isFinite(p.t) && Number.isFinite(p.y))
  const goal = readLifts().goals[id] || null
  if (!points.length) return { id, points, now: null, best: null, change: null, perWeek: null, goal, pct: 0, reached: false, eta: null }
  const last = points.at(-1)
  const best = points.reduce((a, p) => Math.max(a, p.y), 0)
  const before = [...points].reverse().find(p => p.t <= last.t - 30 * DAY)
  const recent = points.filter(p => p.t >= last.t - 84 * DAY)
  const slope = slopeOf(recent)
  const perWeek = slope == null ? null : slope * 7 * DAY
  const reached = !!goal && best >= goal
  const start = points[0].y
  const pct = !goal ? 0 : reached ? 1 : goal > start ? Math.max(0, Math.min(1, (last.y - start) / (goal - start))) : 0
  let eta = null
  if (goal && !reached && slope > 0) {
    const ms = (goal - last.y) / slope
    if (ms > 0 && ms < 730 * DAY) eta = new Date(Math.max(now, last.t) + ms)
  }
  return { id, points, now: last.y, best, change: before ? last.y - before.y : null, perWeek, goal, pct, reached, eta }
}

/** A round goal a little above the best estimate: the next multiple of `step` at least 5% up. */
export function suggestedGoal(best, unit = 'kg') {
  if (!(best > 0)) return null
  const step = unit === 'lb' ? 10 : 5
  return Math.ceil((best * 1.05) / step) * step
}
