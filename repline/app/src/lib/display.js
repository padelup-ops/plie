// Which screen Repline is on, and how the iPhone Duo is held.
//
// The web layer cannot ask iOS for a device name, so the screen is read from the window's size in
// points, the way the Duo games in this repository do it: the Duo's outer display is small and
// nearly square (about 466 x 678 pt, ratio 1.45), its inner display about 669 x 871 pt, and an
// ordinary iPhone is long and thin (ratio about 2.2). The window is measured, not the screen, so
// an iPad in Split View or Slide Over gets the phone layout when its window is phone-sized.
//
//   phone   an ordinary iPhone, or any narrow window
//   outer   iPhone Duo closed: short and wide, everything a little tighter
//   inner   iPhone Duo open: two panes; held like a book, the gutter is on the crease
//   pad     iPad: two or three panes and a side rail
//
// The hinge comes from the native Hinge plugin (ios/HingePlugin.swift): `posture` is 'flat', or
// 'half' while the Duo is folded part-way. Half-folded with the hinge across is the tabletop: the top
// half stands up and shows the exercise and the clock, the half lying flat keeps the controls.
//
// Everything lands on <html> as data-display, data-fold and data-posture, and the stylesheet does
// the rest (repline.css), so no view re-renders when the phone is opened.
import { Capacitor, registerPlugin } from '@capacitor/core'
import { useSyncExternalStore } from 'react'
import { MOBILE } from './mobile.js'

const DEMO = 'repline.posture.demo'            // 'half' | 'flat' — a browser, a screenshot, a test
export const HALF_MIN = 60, HALF_MAX = 150     // degrees: between closed and flat

export function displayOf(w, h) {
  const short = Math.min(w, h), long = Math.max(w, h)
  if (!(short > 0)) return 'phone'
  if (short >= 744) return 'pad'                // the iPad mini is 744 pt on its short side
  if (short >= 600) return 'inner'
  if (short >= 430 && long / short < 1.75) return 'outer'
  return 'phone'
}

/**
 * Where the Duo's crease runs on the inner display. The hinge is parallel to the display's short
 * side (the closed phone is about 466 pt wide and opens to about 871): wider than tall, it is held
 * like a book and the crease is vertical ('v'); taller than wide, the crease runs across ('h'),
 * which is how the Duo stands on a table.
 */
export const foldOf = (display, w, h) => (display !== 'inner' ? null : w > h ? 'v' : 'h')

export function postureOf(hinge) {
  if (!hinge || hinge.status === 'closed' || hinge.status === 'open') return 'flat'
  const a = Number(hinge.angle)
  if (hinge.status === 'partial' && !Number.isFinite(a)) return 'half'
  return Number.isFinite(a) && a >= HALF_MIN && a <= HALF_MAX ? 'half' : 'flat'
}

let hinge = null                                // { status, angle } from the plugin, or null
let state = { display: 'phone', fold: null, posture: 'flat', tabletop: false }
const subs = new Set()

function demoPosture() {
  try { return localStorage.getItem(DEMO) } catch { return null }
}

function compute() {
  const w = window.innerWidth, h = window.innerHeight
  const display = displayOf(w, h)
  const fold = foldOf(display, w, h)
  const demo = demoPosture()
  const posture = display === 'inner' ? (demo || postureOf(hinge)) : 'flat'
  return { display, fold, posture, tabletop: posture === 'half' && fold === 'h' }
}

function apply() {
  const next = compute()
  const same = Object.keys(next).every(k => next[k] === state[k])
  const de = document.documentElement
  de.dataset.display = next.display
  if (next.fold) de.dataset.fold = next.fold; else delete de.dataset.fold
  de.dataset.posture = next.posture
  if (next.tabletop) de.dataset.tabletop = '1'; else delete de.dataset.tabletop
  if (same) return
  state = next
  subs.forEach(fn => fn())
}

let started = false
/** Called once from the shell. Safe to call again. */
export function startDisplay() {
  if (started || typeof window === 'undefined') return
  started = true
  apply()
  window.addEventListener('resize', apply)
  window.addEventListener('orientationchange', apply)
  if (!MOBILE || !Capacitor.isNativePlatform()) return
  try {
    const Hinge = registerPlugin('Hinge')
    const take = h => { hinge = h && h.status ? h : null; apply() }
    Hinge.status().then(take).catch(() => {})
    Promise.resolve(Hinge.addListener('change', take)).catch(() => {})
  } catch { /* no hinge on this build: the size alone decides */ }
}

export const displayState = () => state
export function useDisplay() {
  return useSyncExternalStore(fn => { subs.add(fn); return () => subs.delete(fn) }, displayState, displayState)
}

/** Tests and the demo: forget everything and read the window again. */
export function resetDisplay(nextHinge = null) { hinge = nextHinge; apply() }
