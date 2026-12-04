// Settings → About: the Repline Pass row (what you own, or what is left of the free workouts) and
// Restore purchase. Nothing shows where nothing is sold (a browser build).
import { t } from '../lib/i18n.js'
import { Section, Row } from './ui.jsx'
import { useUI } from '../store/useUI.js'
import { FREE_WORKOUTS, freeLeft, passSold, restorePass } from '../lib/pass.js'
import { openPaywall, usePass } from './Paywall.jsx'

export function PassSection() {
  const pass = usePass()
  if (!passSold()) return null
  const toast = useUI.getState().toast
  const restore = async () => {
    const r = await restorePass()
    toast(r === 'owned' ? t('Repline Pass restored.') : r === 'none' ? t('No Repline Pass found for this Apple Account.') : t('The App Store did not answer. Check your connection and try again.'))
  }
  return <Section title={t('Repline Pass')} footer={pass.owned ? undefined : t('Your first {0} workouts are free. The Pass is a one-time purchase: no subscription, no ads, no tracking.', FREE_WORKOUTS)}>
    <Row icon="starFill" iconTint="var(--orange)" title={pass.owned ? t('Repline Pass is yours') : t('Unlock Repline')}
      subtitle={pass.owned ? t('Unlimited workouts, forever.') : t('{0} of {1} free workouts left', freeLeft(), FREE_WORKOUTS)}
      accessory="chevron" onClick={() => openPaywall()} />
    {!pass.owned && <Row icon="refresh" iconTint="var(--blue)" title={t('Restore purchase')} accessory="chevron" onClick={restore} />}
  </Section>
}
