// @vitest-environment happy-dom
import { beforeEach, describe, expect, it } from 'vitest'
import { followedLifts, liftLine, mostTrained, pinLift, readLifts, setLiftGoal, suggestedGoal, unpinLift, MAX_PINS } from './lift-goals.js'

const DAY = 86400000
const T0 = Date.UTC(2026, 0, 5, 18)
// One workout a week on the same lift, `kg` for 5 reps.
const workouts = kgs => kgs.map((kg, i) => {
  const start = T0 + i * 7 * DAY
  return { id: 'w' + i, d: new Date(start).toISOString().slice(0, 10), start, end: start + 3600000,
    entries: [{ id: '0025', sets: [{ w: kg, r: 5, done: true }] }, ...(i % 2 ? [{ id: '0043', sets: [{ w: 100, r: 5, done: true }] }] : [])] }
})
const S = kgs => ({ unit: 'kg', workouts: workouts(kgs), dbLoad: {}, exDbLoad: {} })

beforeEach(() => localStorage.clear())

describe('lift lines', () => {
  it('follows the most trained lifts until one is pinned', () => {
    const s = S([60, 62.5, 65, 67.5, 70, 72.5])
    expect(mostTrained(s)).toEqual(['0025', '0043'])
    expect(followedLifts(s)).toEqual(['0025', '0043'])
    pinLift(s, '0099')
    expect(readLifts().pins).toEqual(['0025', '0043', '0099'])
  })

  it('keeps at most MAX_PINS, dropping the oldest', () => {
    const s = S([60, 60])
    for (const id of ['a', 'b', 'c', 'd', 'e']) pinLift(s, id)
    expect(readLifts().pins).toHaveLength(MAX_PINS)
    expect(readLifts().pins.at(-1)).toBe('e')
  })

  it('reads a rising line and dates the goal on its trend', () => {
    const s = S([60, 62.5, 65, 67.5, 70, 72.5])
    setLiftGoal(s, '0025', 100)
    const line = liftLine(s, '0025', T0 + 36 * DAY)
    expect(line.points).toHaveLength(6)
    expect(line.now).toBeGreaterThan(line.points[0].y)
    expect(line.change).toBeGreaterThan(0)
    expect(line.perWeek).toBeGreaterThan(2)
    expect(line.perWeek).toBeLessThan(4)
    expect(line.reached).toBe(false)
    expect(line.pct).toBeGreaterThan(0)
    expect(line.pct).toBeLessThan(1)
    // About 15.4 kg to go at about 2.9 kg a week: five to six weeks after the last workout.
    const weeks = (line.eta - (T0 + 35 * DAY)) / (7 * DAY)
    expect(weeks).toBeGreaterThan(4)
    expect(weeks).toBeLessThan(7)
  })

  it('gives no date on a flat or falling line, and none once the goal is reached', () => {
    const flat = S([70, 70, 70, 70])
    setLiftGoal(flat, '0025', 100)
    expect(liftLine(flat, '0025').eta).toBeNull()
    const falling = S([80, 77.5, 75, 72.5])
    expect(liftLine(falling, '0025').eta).toBeNull()
    const done = S([60, 70, 80, 90])
    setLiftGoal(done, '0025', 90)
    const line = liftLine(done, '0025')
    expect(line.reached).toBe(true)
    expect(line.pct).toBe(1)
    expect(line.eta).toBeNull()
  })

  it('survives a lift with no history and junk in storage', () => {
    expect(liftLine(S([]), '0025')).toMatchObject({ now: null, best: null, eta: null, points: [] })
    localStorage.setItem('repline.lifts.v1', '{"pins":"x","goals":{"a":-4,"b":"9","c":120}}')
    expect(readLifts()).toEqual({ pins: null, goals: { c: 120 } })
    localStorage.setItem('repline.lifts.v1', 'not json')
    expect(readLifts()).toEqual({ pins: null, goals: {} })
  })

  it('unpinning a lift forgets its goal', () => {
    const s = S([60, 62.5, 65])
    setLiftGoal(s, '0025', 100)
    unpinLift(s, '0025')
    expect(readLifts()).toEqual({ pins: [], goals: {} })
    expect(followedLifts(s)).toEqual([])
  })

  it('suggests a round goal a little above the best', () => {
    expect(suggestedGoal(76, 'kg')).toBe(80)
    expect(suggestedGoal(100, 'kg')).toBe(105)
    expect(suggestedGoal(225, 'lb')).toBe(240)
    expect(suggestedGoal(0)).toBeNull()
  })
})
