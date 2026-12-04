// The picture Repline draws itself for an exercise: the body, with the muscles the movement works
// lit and breathing, the main ones brighter and pulsing, the helpers dimmer. It stands wherever
// an exercise has no licensed animation, so every one of the catalogue's exercises moves on
// screen from the first launch. The geometry and the muscle weights are the catalogue's own
// (BodyMap.jsx, lib/muscles.js); nothing here comes from a third-party media library.
import { useMemo } from 'react'
import BodyMap from './BodyMap.jsx'
import { useStore } from '../store/useStore.js'
import { figureOf } from '../lib/exercises.js'
import { musclesOf, rankOf, MUSCLE_NAME } from '../lib/muscles.js'
import { t } from '../lib/i18n.js'

/** What an exercise works: `main` (the movers, at most two) and `also` (the helpers, at most three). */
export function motionOf(ex) {
  const load = musclesOf(ex)
  const { worked } = rankOf(load)
  if (!worked.length) return { load, worked, main: [], also: [] }
  const top = load[worked[0]]
  const main = worked.filter(m => load[m] >= top * 0.75).slice(0, 2)
  const also = worked.filter(m => !main.includes(m)).slice(0, 3)
  return { load, worked, main, also }
}

export default function MuscleMotion({ ex, id, compact, mini, bare }) {
  const body = useStore(s => figureOf(s.S))
  const m = useMemo(() => motionOf(ex), [ex])
  if (!m.worked.length) return null
  return (
    <div className={'mm' + (compact ? ' compact' : '') + (mini ? ' mini' : '') + (bare ? ' bare' : '')} id={id}>
      <div className="mm-stage">
        <span className="mm-ring" aria-hidden="true" /><span className="mm-ring r2" aria-hidden="true" />
        <BodyMap className="mm-map" load={m.load} body={body} hits={m.worked} />
      </div>
      {!mini && <div className="mm-cap">
        <span className="mm-k">{t('Works')}</span>
        {m.main.map(s => <span key={s} className="mm-chip main">{t(MUSCLE_NAME[s])}</span>)}
        {m.also.map(s => <span key={s} className="mm-chip">{t(MUSCLE_NAME[s])}</span>)}
      </div>}
    </div>
  )
}
