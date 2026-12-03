// Repline Pass: the app's one purchase (a non-consumable, bought once, kept forever).
//
// The first FREE_WORKOUTS workouts are free. After that, starting or logging another one asks for
// the Pass; everything already logged stays readable and exportable without it. The purchase
// itself is StoreKit 2's business, in ios/App/App/PassPlugin.swift: this file only asks it what
// the phone owns, and keeps the last answer so the app does not wait on the App Store at launch.
//
// Outside the iPhone app (a browser, the tests) there is no store and nothing is locked, unless
// localStorage['repline.pass.demo'] is '1': then a stand-in store runs so the screens can be
// looked at without a phone.
import { MOBILE } from './mobile.js'
import OFFER from './offer.json'

export const PASS_PRODUCT = 'com.padelup.repline.pass'
export const FREE_WORKOUTS = 5
const KEY = 'repline.pass.v1'

const read = () => {
  try { return JSON.parse(localStorage.getItem(KEY) || '{}') || {} } catch { return {} }
}
const write = patch => {
  const next = { ...read(), ...patch }
  try { localStorage.setItem(KEY, JSON.stringify(next)) } catch { /* private mode: the session keeps its answer below */ }
  return next
}

/**
 * The launch offer, or null once it is over. offer.json is the one place it is written: tools/iap.py
 * reads the same file to set the price in the store and to schedule the regular price for the day
 * after `until`, so what the card says and what the App Store charges change on the same day.
 */
export function passOffer(now = new Date()) {
  const [y, m, d] = String(OFFER.until || '').split('-').map(Number)
  if (!y) return null
  const end = new Date(y, m - 1, d, 23, 59, 59)          // through that day, on this phone's clock
  return now <= end ? { name: OFFER.name, percent: OFFER.percent, until: new Date(y, m - 1, d) } : null
}

const demo = () => { try { return localStorage.getItem('repline.pass.demo') === '1' } catch { return false } }
/** Whether anything is for sale here at all: the iPhone app, or the stand-in store. */
export const passSold = () => MOBILE || demo()

let state = { owned: !!read().owned, price: read().price || null, ready: false }
const listeners = new Set()
const emit = () => listeners.forEach(fn => { try { fn(state) } catch { /* one listener must not stop the others */ } })
const set = patch => {
  state = { ...state, ...patch }
  write({ owned: state.owned, price: state.price })
  emit()
}
export const passState = () => state
export function onPassChange(fn) { listeners.add(fn); return () => listeners.delete(fn) }

// Registered once and handed out inside an object: a Capacitor plugin proxy answers `then` with a
// native call that never settles, so a promise resolved with the bare proxy would hang.
let pluginP = null
const plugin = () => pluginP || (pluginP = (async () => {
  if (demo()) return { Pass: demoStore() }
  if (!MOBILE) return null
  const { registerPlugin } = await import('@capacitor/core')
  const Pass = registerPlugin('Pass')
  Pass.addListener?.('change', r => set({ owned: !!r?.owned }))
  return { Pass }
})().catch(() => null))

function demoStore() {
  const owned = () => read().demoOwned === true
  return {
    status: async () => ({ owned: owned(), price: '$' + (passOffer() ? OFFER.price : OFFER.regular), available: true }),
    purchase: async () => { write({ demoOwned: true }); return { owned: true } },
    restore: async () => ({ owned: owned() }),
  }
}

/** Asks the store what this phone owns and what the Pass costs here. Safe to call often. */
export async function refreshPass() {
  const p = await plugin()
  if (!p) { set({ ready: true }); return state }
  try {
    const r = await p.Pass.status()
    set({ owned: !!r?.owned, price: r?.price || state.price, ready: true })
  } catch {
    // No answer (offline, the store is down): the last known answer stands.
    set({ ready: true })
  }
  return state
}

/** 'owned', 'cancelled', 'pending' (Ask to Buy, a bank check) or 'failed'. */
export async function buyPass() {
  const p = await plugin()
  if (!p) return 'failed'
  try {
    const r = await p.Pass.purchase()
    if (r?.owned) { set({ owned: true }); return 'owned' }
    return r?.pending ? 'pending' : 'cancelled'
  } catch (e) {
    return e?.code === 'cancelled' ? 'cancelled' : 'failed'
  }
}

/** 'owned', 'none' (this Apple Account never bought it) or 'failed'. */
export async function restorePass() {
  const p = await plugin()
  if (!p) return 'failed'
  try {
    const r = await p.Pass.restore()
    set({ owned: !!r?.owned })
    return r?.owned ? 'owned' : 'none'
  } catch {
    return 'failed'
  }
}

/** Workouts started so far on the free allowance. */
export const freeUsed = () => Math.max(0, Number(read().starts) || 0)
export const freeLeft = () => Math.max(0, FREE_WORKOUTS - freeUsed())
/** Whether one more workout may start without the Pass. */
export const passAllows = () => !passSold() || state.owned || freeUsed() < FREE_WORKOUTS
/** Counts a workout against the free allowance (nothing to count once the Pass is owned). */
export function countFreeWorkout() {
  if (!passSold() || state.owned) return
  write({ starts: freeUsed() + 1 })
  emit()
}
