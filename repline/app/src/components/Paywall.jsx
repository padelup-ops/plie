// The Repline Pass card: what it unlocks, what it costs here, Buy and Restore. Opened by
// passGate() when the free workouts are used up, and from Settings → About.
import { useEffect, useState } from 'react'
import { t } from '../lib/i18n.js'
import { Button } from './ui.jsx'
import Icon from './Icon.jsx'
import { useUI } from '../store/useUI.js'
import { FREE_WORKOUTS, buyPass, freeLeft, onPassChange, passAllows, passOffer, passSold, passState, refreshPass, restorePass } from '../lib/pass.js'
import './Paywall.css'

export const PRIVACY_URL = 'https://repline-app.netlify.app/privacy.html'
export const TERMS_URL = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/'

// "1 January", in the app's language (the page's lang follows it).
const offerDay = d => { try { return new Intl.DateTimeFormat(document.documentElement.lang || undefined, { day: 'numeric', month: 'long' }).format(d) } catch { return d.toLocaleDateString() } }

export function usePass() {
  const [s, setS] = useState(passState())
  useEffect(() => onPassChange(setS), [])
  return s
}

const POINTS = () => [
  ['dumbbell', t('Unlimited workouts'), t('Log every session, on the phone and on the wrist.')],
  ['chart', t('All your progress'), t('Records, estimated 1RM, the muscle map and every chart.')],
  ['lock', t('Yours on this phone'), t('No account, no ads, no tracking. Your log stays on your device.')],
  ['checkCircle', t('Pay once'), t('One purchase. No subscription, nothing to cancel.')],
]

export default function Paywall({ close, onOwned, limit = false }) {
  const pass = usePass()
  const [busy, setBusy] = useState(null)
  const [note, setNote] = useState('')
  useEffect(() => { refreshPass() }, [])
  useEffect(() => { if (pass.owned && busy === 'done') { close?.(); onOwned?.() } }, [pass.owned, busy])
  const buy = async () => {
    setBusy('buy'); setNote('')
    const r = await buyPass()
    if (r === 'owned') { setBusy('done'); return }
    setBusy(null)
    if (r === 'pending') setNote(t('Waiting for approval. The Pass unlocks by itself once the purchase goes through.'))
    else if (r === 'failed') setNote(t('The App Store did not answer. Check your connection and try again.'))
  }
  const restore = async () => {
    setBusy('restore'); setNote('')
    const r = await restorePass()
    if (r === 'owned') { setBusy('done'); return }
    setBusy(null)
    setNote(r === 'none' ? t('No Repline Pass found for this Apple Account.') : t('The App Store did not answer. Check your connection and try again.'))
  }
  if (pass.owned && busy !== 'done') {
    return <div className="rp-pass">
      <div className="rp-pass-badge"><Icon name="checkCircle" /></div>
      <h3>{t('Repline Pass is yours')}</h3>
      <div className="muted small rp-pass-sub">{t('Unlimited workouts on this Apple Account, forever. Thank you.')}</div>
      <Button variant="primary" onClick={close}>{t('Done')}</Button>
    </div>
  }
  const left = freeLeft()
  const offer = passOffer()
  return <div className="rp-pass">
    <h3>{t('Repline Pass')}</h3>
    {offer && <div className="rp-pass-offer">
      <b>−{offer.percent}%</b>
      <div><div className="rp-pass-pt">{t(offer.name)}</div><div className="small">{t('Half price until {0}', offerDay(offer.until))}</div></div>
    </div>}
    <div className="muted small rp-pass-sub">
      {limit
        ? t('You have used your {0} free workouts. Unlock Repline to keep logging. Everything you logged stays yours either way.', FREE_WORKOUTS)
        : left > 0
          ? t('{0} of your {1} free workouts left. Unlock Repline once and keep going for good.', left, FREE_WORKOUTS)
          : t('Unlock Repline once and keep logging for good.')}
    </div>
    <ul className="rp-pass-points">
      {POINTS().map(([icon, title, sub]) => <li key={title}>
        <Icon name={icon} />
        <div><div className="rp-pass-pt">{title}</div><div className="muted small">{sub}</div></div>
      </li>)}
    </ul>
    <Button variant="primary" disabled={!!busy} onClick={buy}>
      {busy === 'buy' ? t('Opening the App Store…') : pass.price ? t('Unlock for {0}', pass.price) : t('Unlock Repline')}
    </Button>
    <div className="rp-pass-once small dim">{t('One-time purchase')}</div>
    <div className="rp-pass-vs small">{t('Most training apps bill you every month. Repline is paid once, and it is yours.')}</div>
    {note && <div className="rp-pass-note small" role="status">{note}</div>}
    <Button variant="ghost" disabled={!!busy} onClick={restore}>{busy === 'restore' ? t('Looking…') : t('Restore purchase')}</Button>
    <Button variant="ghost" className="dim" onClick={close}>{t('Not now')}</Button>
    <div className="rp-pass-legal small dim">
      <a href={TERMS_URL} target="_blank" rel="noopener"><span>{t('Terms of Use')}</span></a>
      {' · '}
      <a href={PRIVACY_URL} target="_blank" rel="noopener"><span>{t('Privacy Policy')}</span></a>
    </div>
  </div>
}

export function openPaywall(opts = {}) {
  useUI.getState().openSheet(close => <Paywall close={close} {...opts} />)
}

/**
 * Before a workout starts or is logged: true when it may go ahead, false when the Pass card was
 * shown instead. `then` runs after a purchase made from that card, so the workout the person was
 * about to start starts. The workout itself is counted where it is created (countFreeWorkout).
 */
export function passGate(then) {
  if (!passSold() || passAllows()) return true
  openPaywall({ limit: true, onOwned: then })
  return false
}
