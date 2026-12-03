// @vitest-environment happy-dom
import { beforeEach, describe, expect, it } from 'vitest'
import { displayOf, foldOf, postureOf, resetDisplay, displayState, startDisplay } from './display.js'

const size = (w, h) => { window.innerWidth = w; window.innerHeight = h }

describe('which screen this is, from its size in points', () => {
  it('tells the iPhone Duo\'s two displays from an iPhone and an iPad, in either orientation', () => {
    expect(displayOf(393, 852)).toBe('phone')          // iPhone
    expect(displayOf(440, 956)).toBe('phone')          // the largest iPhone: long and thin
    expect(displayOf(466, 678)).toBe('outer')          // Duo closed
    expect(displayOf(678, 466)).toBe('outer')
    expect(displayOf(669, 871)).toBe('inner')          // Duo open
    expect(displayOf(871, 669)).toBe('inner')
    expect(displayOf(744, 1133)).toBe('pad')           // iPad mini
    expect(displayOf(1366, 1024)).toBe('pad')
    expect(displayOf(0, 0)).toBe('phone')              // before the window has a size
  })
  it('gives an iPad window in Slide Over the phone layout', () => {
    expect(displayOf(375, 1024)).toBe('phone')
  })
  it('puts the crease down the middle of a book and across a Duo standing on a table', () => {
    expect(foldOf('inner', 871, 669)).toBe('v')
    expect(foldOf('inner', 669, 871)).toBe('h')
    expect(foldOf('pad', 820, 1180)).toBe(null)
  })
})

describe('how the Duo is held, from its hinge', () => {
  it('is half-folded between closed and flat, and flat without a hinge', () => {
    expect(postureOf(null)).toBe('flat')
    expect(postureOf({ status: 'none' })).toBe('flat')
    expect(postureOf({ status: 'open', angle: 180 })).toBe('flat')
    expect(postureOf({ status: 'closed', angle: 0 })).toBe('flat')
    expect(postureOf({ status: 'partial', angle: 100 })).toBe('half')
    expect(postureOf({ status: 'partial', angle: 172 })).toBe('flat')
    expect(postureOf({ status: 'partial' })).toBe('half')
  })
})

describe('what the stylesheet is told', () => {
  beforeEach(() => { localStorage.clear(); startDisplay() })
  it('marks the tabletop only on the inner display, hinge across, half-folded', () => {
    size(669, 871); resetDisplay({ status: 'partial', angle: 95 })
    expect(displayState()).toMatchObject({ display: 'inner', fold: 'h', posture: 'half', tabletop: true })
    expect(document.documentElement.dataset.tabletop).toBe('1')
    size(871, 669); resetDisplay({ status: 'partial', angle: 95 })
    expect(displayState()).toMatchObject({ fold: 'v', posture: 'half', tabletop: false })
    expect(document.documentElement.dataset.tabletop).toBeUndefined()
    expect(document.documentElement.dataset.fold).toBe('v')
    size(393, 852); resetDisplay({ status: 'partial', angle: 95 })
    expect(displayState()).toMatchObject({ display: 'phone', posture: 'flat', tabletop: false })
    expect(document.documentElement.dataset.display).toBe('phone')
  })
})
