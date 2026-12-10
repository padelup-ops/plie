// An exercise shown as its movement: Everkinetic's two drawings of it, the start and the end,
// alternating at the pace of a rep, with the muscles it works named underneath. A tap lays the two
// frames side by side instead (so does the system's Reduce Motion), and another tap sets them
// moving again. Used wherever the muscle figure would stand, when the exercise has a drawing
// (lib/moves.js); the others keep the muscle figure.
import { useMemo, useState } from 'react'
import { reducedMotion } from '../lib/seasonal.js'
import { MUSCLE_NAME } from '../lib/muscles.js'
import { t, exerciseNameFor } from '../lib/i18n.js'
import { moveOf } from '../lib/moves.js'
import MuscleMotion, { motionOf } from './MuscleMotion.jsx'

function Frames({ move }) {
  return <>
    <img className="mv-f a" src={move.a} alt="" decoding="async" draggable={false} />
    <img className="mv-f b" src={move.b} alt="" decoding="async" draggable={false} />
  </>
}

export function MoveClip({ ex, move, id, compact, mini, bare }) {
  const [still, setStill] = useState(() => reducedMotion())
  const m = useMemo(() => motionOf(ex), [ex])
  const cls = 'mv' + (compact ? ' compact' : '') + (mini ? ' mini' : '') + (bare ? ' bare' : '') + (still ? ' still' : '')
  return (
    <div className={cls} id={id} onClick={bare ? undefined : () => setStill(s => !s)}>
      <div className="mv-stage" role="img" aria-label={exerciseNameFor(ex)}><Frames move={move} /></div>
      {!bare && <i className="mv-rep" aria-hidden="true" />}
      {!mini && !bare && m.worked.length > 0 && <div className="mm-cap">
        <span className="mm-k">{t('Works')}</span>
        {m.main.map(s => <span key={s} className="mm-chip main">{t(MUSCLE_NAME[s])}</span>)}
        {m.also.map(s => <span key={s} className="mm-chip">{t(MUSCLE_NAME[s])}</span>)}
      </div>}
    </div>
  )
}

/** The small square of a list row: the end of the movement, or nothing when there is no drawing. */
export function MoveThumb({ ex }) {
  const move = moveOf(ex)
  return move ? <div className="thumb thumb-mv"><img loading="lazy" decoding="async" draggable={false} src={move.b} alt="" /></div> : null
}

/** The picture Repline has for an exercise without licensed media: its movement, else its muscles. */
export default function ExerciseFigure(p) {
  const move = moveOf(p.ex)
  return move ? <MoveClip {...p} move={move} /> : <MuscleMotion {...p} />
}
