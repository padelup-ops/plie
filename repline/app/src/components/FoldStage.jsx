// The iPhone Duo on a bench, hinge across and folded half-way: the top half stands up like a little scoreboard and
// the half lying flat keeps the controls. While a workout is running this fills the standing half
// with what you want to see from a metre away: the exercise, the muscles it works, which set you
// are on and the clock (the rest counting down, or the session's time).
//
// The page below is pushed under the fold by raising --sat to half the screen (repline-adaptive.css):
// every pinned header and every sheet in the app already keeps clear of --sat, so they all stay
// on the flat half without knowing about the hinge.
import { useEffect } from 'react'
import { useStore } from '../store/useStore.js'
import { useUI } from '../store/useUI.js'
import { useDisplay } from '../lib/display.js'
import { exOr } from '../lib/exercises.js'
import { exerciseNameFor, t } from '../lib/i18n.js'
import Elapsed from './Elapsed.jsx'
import ExerciseFigure from './MoveClip.jsx'

const clock = sec => {
  const s = Math.max(0, Math.round(sec))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

export default function FoldStage() {
  const { tabletop } = useDisplay()
  const active = useStore(s => s.S.active)
  const timer = useUI(s => s.timer)
  const show = !!(tabletop && active && active.entries?.length)
  useEffect(() => {
    const de = document.documentElement
    if (show) de.dataset.stage = '1'; else delete de.dataset.stage
    return () => { delete de.dataset.stage }
  }, [show])
  if (!show) return null
  const entry = active.entries[Math.min(active.cur || 0, active.entries.length - 1)]
  const ex = exOr(entry.id)
  const sets = entry.sets || []
  const done = sets.filter(s => s.done).length
  const resting = timer && !timer.ready
  return (
    <aside id="foldstage" aria-label={t('Workout')}>
      <div className="fs-fig">{ex ? <ExerciseFigure ex={ex} bare mini /> : null}</div>
      <div className="fs-info">
        <div className="fs-k">{resting ? t('Rest') : t('Now')}</div>
        <div className={'fs-clock' + (resting ? ' rest' : '')} style={resting ? { '--rest-p': Math.max(0, Math.min(1, (timer.left ?? timer.total) / timer.total)) } : undefined}>
          {resting ? clock(timer.left ?? timer.total) : <Elapsed start={active.start} pausedAt={active.pausedAt} />}
        </div>
        <div className="fs-name">{ex ? exerciseNameFor(ex) : ''}</div>
        <div className="fs-sets" aria-label={t('Set {0} of {1}', Math.min(done + 1, sets.length), sets.length)}>
          {sets.map((s, i) => <i key={i} className={s.done ? 'on' : i === done ? 'cur' : ''} />)}
        </div>
        <div className="fs-sub">{sets.length ? t('Set {0} of {1}', Math.min(done + 1, sets.length), sets.length) : ''}</div>
      </div>
    </aside>
  )
}
