// @vitest-environment happy-dom
import { beforeEach, describe, expect, it, vi } from 'vitest'

beforeEach(() => { localStorage.clear(); vi.resetModules() })
const load = () => import('./pass.js')

describe('Repline Pass', () => {
  it('locks nothing where nothing is sold', async () => {
    const pass = await load()
    expect(pass.passSold()).toBe(false)
    expect(pass.passAllows()).toBe(true)
    pass.countFreeWorkout()
    expect(pass.freeUsed()).toBe(0)
  })

  it('counts the free workouts, then asks for the Pass', async () => {
    localStorage.setItem('repline.pass.demo', '1')
    const pass = await load()
    expect(pass.freeLeft()).toBe(pass.FREE_WORKOUTS)
    for (let i = 0; i < pass.FREE_WORKOUTS; i++) { expect(pass.passAllows()).toBe(true); pass.countFreeWorkout() }
    expect(pass.freeLeft()).toBe(0)
    expect(pass.passAllows()).toBe(false)
  })

  it('unlocks for good once bought, and stops counting', async () => {
    localStorage.setItem('repline.pass.demo', '1')
    localStorage.setItem('repline.pass.v1', JSON.stringify({ starts: 5 }))
    const pass = await load()
    const seen = []
    pass.onPassChange(s => seen.push(s.owned))
    expect(await pass.restorePass()).toBe('none')
    expect(await pass.buyPass()).toBe('owned')
    expect(pass.passAllows()).toBe(true)
    expect(seen.at(-1)).toBe(true)
    pass.countFreeWorkout()
    expect(pass.freeUsed()).toBe(5)
    // The answer is kept for a launch without a network.
    vi.resetModules()
    const again = await load()
    expect(again.passState().owned).toBe(true)
    expect(await again.restorePass()).toBe('owned')
  })

  it('reads the price from the store', async () => {
    localStorage.setItem('repline.pass.demo', '1')
    vi.useFakeTimers({ toFake: ['Date'] })
    try {
      vi.setSystemTime(new Date(2026, 11, 20))
      expect(await (await load()).refreshPass()).toMatchObject({ owned: false, price: '$14.99', ready: true })
      vi.resetModules(); localStorage.removeItem('repline.pass.v1')
      vi.setSystemTime(new Date(2027, 1, 1))
      expect(await (await load()).refreshPass()).toMatchObject({ owned: false, price: '$29.99', ready: true })
    } finally { vi.useRealTimers() }
  })

  it('holds the launch offer through its last day, and not a day more', async () => {
    const pass = await load()
    expect(pass.passOffer(new Date(2026, 11, 25))).toMatchObject({ percent: 50, name: 'Holiday offer' })
    expect(pass.passOffer(new Date(2027, 0, 1, 23, 30))).not.toBeNull()
    expect(pass.passOffer(new Date(2027, 0, 2, 0, 0, 1))).toBeNull()
  })
})
