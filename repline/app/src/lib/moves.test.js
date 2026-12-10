// The drawings of the movements: every name in the table is an exercise of the catalogue, every
// drawing it names is in the app, and nothing else gets one.
import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import MOVES from './moves.json'
import { moveOf, MOVE_COUNT } from './moves.js'
import { EXDB } from './exercises-data.js'

const dir = fileURLToPath(new URL('../../public/moves', import.meta.url))

describe('moves', () => {
  it('names only exercises of the catalogue', () => {
    const names = new Set(EXDB.map(e => e.n))
    expect(Object.keys(MOVES).filter(n => !names.has(n))).toEqual([])
    expect(MOVE_COUNT).toBeGreaterThan(200)
  })
  it('ships both frames of every drawing, and no frame the table does not use', () => {
    const want = new Set(Object.values(MOVES).flatMap(id => [id + 'a.svg', id + 'b.svg']))
    const have = new Set(fs.readdirSync(dir))
    expect([...want].filter(f => !have.has(f))).toEqual([])
    expect([...have].filter(f => !want.has(f))).toEqual([])
  })
  it('keeps the lines and drops the white backdrop', () => {
    for (const f of fs.readdirSync(dir)) {
      const svg = fs.readFileSync(path.join(dir, f), 'utf8')
      expect(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg" viewBox="'), f).toBe(true)
      expect(/fill="#fff"/i.test(svg), f).toBe(false)
    }
  })
  it('finds a drawing by the exact name, and by the same exercise filmed another way', () => {
    expect(moveOf({ n: 'barbell bench press' })).toMatchObject({ id: '0042' })
    expect(moveOf({ n: 'barbell bench press (side pov)' })?.id).toBe('0042')
    expect(moveOf({ n: 'barbell bench press' }).a.endsWith('moves/0042a.svg')).toBe(true)
  })
  it('never guesses: a variant of the movement, a custom exercise and no exercise get none', () => {
    expect(moveOf({ n: 'barbell incline bench press with bands' })).toBe(null)
    expect(moveOf({ n: 'barbell bench press v. 2' })).toBe(null)
    expect(moveOf({ n: 'barbell bench press', custom: true })).toBe(null)
    expect(moveOf(null)).toBe(null)
  })
})
