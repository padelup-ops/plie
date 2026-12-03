// Home's "Lift lines" card (lib/lift-goals.js): the lifts you follow, each as one line of its
// estimated 1RM ending on today's dot, how it moved in a month, and the goal you set with the
// date the trend gets there. Tap a lift for its goal; the plus pins another.
import { useEffect, useMemo, useState } from 'react'
import { useStore } from '../store/useStore.js'
import { useUI } from '../store/useUI.js'
import { t, dateLocale } from '../lib/i18n.js'
import { fmtNum, exerciseNameText } from '../lib/format.js'
import { EXIDX } from '../lib/exercises.js'
import { exercisePicker } from '../sheets.jsx'
import { Button } from './ui.jsx'
import Icon from './Icon.jsx'
import CountUp from './CountUp.jsx'
import { followedLifts, hasOwnPins, liftLine, onLiftsChange, pinLift, setLiftGoal, suggestedGoal, unpinLift, MAX_PINS } from '../lib/lift-goals.js'
import './LiftLines.css'

const round = v => Math.round(v * 2) / 2
const num = v => fmtNum(round(v))

function useLiftsVersion() {
  const [v, setV] = useState(0)
  useEffect(() => onLiftsChange(() => setV(x => x + 1)), [])
  return v
}

/** The line itself: the last `max` estimates, the goal as a dashed rule, today's point as a dot. */
export function Spark({ points, goal, w = 132, h = 44, max = 24 }) {
  const pts = points.slice(-max)
  if (pts.length < 2) return <svg className="ll-spark" viewBox={`0 0 ${w} ${h}`} width={w} height={h} aria-hidden="true">
    <line x1="4" x2={w - 10} y1={h / 2} y2={h / 2} className="ll-flat" />
    <circle cx={w - 8} cy={h / 2} r="4" className="ll-dot" />
  </svg>
  const ys = pts.map(p => p.y)
  const lo = Math.min(...ys, goal || Infinity), hi = Math.max(...ys, goal || -Infinity)
  const span = hi - lo || 1
  const x = i => 4 + (i / (pts.length - 1)) * (w - 14)
  const y = v => h - 6 - ((v - lo) / span) * (h - 12)
  const d = pts.map((p, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(p.y).toFixed(1)}`).join(' ')
  const end = [x(pts.length - 1), y(pts.at(-1).y)]
  const id = 'llg' + Math.round(end[1] * 10) + pts.length
  return <svg className="ll-spark" viewBox={`0 0 ${w} ${h}`} width={w} height={h} aria-hidden="true">
    <defs>
      <linearGradient id={id} x1="0" x2="1" y1="0" y2="0">
        <stop offset="0" stopColor="var(--acc)" stopOpacity=".15" /><stop offset="1" stopColor="var(--acc)" />
      </linearGradient>
      <linearGradient id={id + 'f'} x1="0" x2="0" y1="0" y2="1">
        <stop offset="0" stopColor="var(--acc)" stopOpacity=".22" /><stop offset="1" stopColor="var(--acc)" stopOpacity="0" />
      </linearGradient>
    </defs>
    {goal ? <line x1="4" x2={w - 4} y1={y(goal)} y2={y(goal)} className="ll-goal" /> : null}
    <path className="ll-area" d={`${d} L${end[0].toFixed(1)} ${h} L4 ${h} Z`} fill={`url(#${id}f)`} />
    <path d={d} className="ll-line" pathLength="1" fill="none" stroke={`url(#${id})`} strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" />
    <circle cx={end[0]} cy={end[1]} r="6.5" className="ll-halo" />
    <circle cx={end[0]} cy={end[1]} r="3.6" className="ll-dot" />
  </svg>
}

const fmtEta = d => d.toLocaleDateString(dateLocale(), { day: 'numeric', month: 'short', ...(d.getFullYear() !== new Date().getFullYear() ? { year: 'numeric' } : {}) })

function GoalSheet({ id, close }) {
  const S = useStore(s => s.S)
  useLiftsVersion()
  const line = liftLine(S, id)
  const [text, setText] = useState(line.goal ? String(line.goal) : String(suggestedGoal(line.best, S.unit) || ''))
  const value = Number(String(text).replace(',', '.'))
  const ok = Number.isFinite(value) && value > 0 && value < 2000
  const save = () => { if (ok) { setLiftGoal(S, id, value); close(); useUI.getState().toast(t('Goal set. Go get it.')) } }
  return <div className="ll-sheet kb-lift">
    <div className="lbl2">{t('Lift goal')}</div>
    <h3>{exerciseNameText(EXIDX[id]) || t('Exercise')}</h3>
    <div className="ll-sheet-chart"><Spark points={line.points} goal={ok ? value : line.goal} w={320} h={96} max={40} /></div>
    <div className="ll-sheet-facts">
      <div><b>{line.now != null ? <CountUp value={line.now} format={num} /> : '–'}</b><span>{t('Now')} · {S.unit}</span></div>
      <div><b>{line.best != null ? num(line.best) : '–'}</b><span>{t('Best')} · {S.unit}</span></div>
      <div><b>{line.perWeek != null ? (line.perWeek >= 0 ? '+' : '−') + fmtNum(Math.abs(Math.round(line.perWeek * 10) / 10)) : '–'}</b><span>{t('Per week')}</span></div>
    </div>
    <label className="ll-field">
      <span>{t('Estimated 1RM to reach')}</span>
      <div className="ll-input"><input className="input" inputMode="decimal" value={text} onChange={e => setText(e.target.value)} aria-label={t('Estimated 1RM to reach')} /><i>{S.unit}</i></div>
    </label>
    <div className="muted small ll-sheet-note">
      {t('Repline reads your log, draws the trend of your last 12 weeks and tells you when it meets this number.')}
    </div>
    <Button variant="primary" icon="target" disabled={!ok} onClick={save}>{line.goal ? t('Update goal') : t('Set goal')}</Button>
    {line.goal ? <Button variant="ghost" onClick={() => { setLiftGoal(S, id, null); close() }}>{t('Remove goal')}</Button> : null}
    <Button variant="ghost" className="dim" onClick={() => { unpinLift(S, id); close() }}>{t('Stop following this lift')}</Button>
  </div>
}
export const liftGoalSheet = id => useUI.getState().openSheet(close => <GoalSheet id={id} close={close} />)

function addLift() {
  const picker = exercisePicker(ex => {
    picker.close()
    pinLift(useStore.getState().S, ex.id)
    liftGoalSheet(ex.id)
  }, { title: t('Follow a lift') })
}

function Lift({ line, unit }) {
  const ex = EXIDX[line.id]
  const up = line.change != null && line.change > 0.24, down = line.change != null && line.change < -0.24
  return <button type="button" className={'ll-row' + (line.reached ? ' reached' : '')} onClick={() => liftGoalSheet(line.id)}>
    <div className="ll-main">
      <div className="ll-name">{exerciseNameText(ex) || t('Exercise')}</div>
      <div className="ll-figure">
        <b>{line.now != null ? <CountUp value={line.now} format={num} /> : '–'}</b><span className="ll-unit">{unit}</span>
        {(up || down) && <span className={'ll-delta ' + (up ? 'up' : 'down')}><Icon name={up ? 'arrowUp' : 'arrowDown'} />{num(Math.abs(line.change))}</span>}
      </div>
      {line.goal ? <>
        <div className="ll-bar" role="img" aria-label={t('{0}% of the way to {1} {2}', Math.round(line.pct * 100), num(line.goal), unit)}><i style={{ '--p': line.pct, transform: `scaleX(${line.pct})` }} /></div>
        <div className="ll-meta">
          {line.reached ? <><Icon name="trophy" /> {t('Goal reached: {0} {1}', num(line.goal), unit)}</>
            : line.eta ? t('{0} {1} by {2}', num(line.goal), unit, fmtEta(line.eta))
              : t('Goal {0} {1}', num(line.goal), unit)}
        </div>
      </> : <div className="ll-meta ll-set"><Icon name="target" /> {t('Set a goal')}</div>}
    </div>
    <Spark points={line.points} goal={line.goal} />
  </button>
}

export default function LiftLinesCard({ S }) {
  const v = useLiftsVersion()
  const ids = useMemo(() => followedLifts(S).filter(id => EXIDX[id]), [S.workouts, v]) // eslint-disable-line react-hooks/exhaustive-deps
  const lines = useMemo(() => ids.map(id => liftLine(S, id)), [ids, S.workouts, S.unit, v]) // eslint-disable-line react-hooks/exhaustive-deps
  if (!ids.length) {
    // Nothing logged yet and nothing pinned: say what this will be, and let a lift be picked now.
    return <div className="card ll-card ll-empty">
      <div className="ll-head"><div><div className="lbl2">{t('Lift lines')}</div><h3>{t('Pick a lift. Set a number. Watch the line.')}</h3></div></div>
      <Spark points={[{ y: 1 }, { y: 1.6 }, { y: 1.4 }, { y: 2.2 }, { y: 2.1 }, { y: 3 }]} w={320} h={64} />
      <div className="muted small">{t('Follow up to {0} lifts. Repline draws each one from your log and tells you when you will hit your goal.', MAX_PINS)}</div>
      <Button variant="tinted" icon="plus" onClick={addLift}>{t('Follow a lift')}</Button>
    </div>
  }
  return <div className="card ll-card">
    <div className="ll-head">
      <div><div className="lbl2">{hasOwnPins() ? t('Your lifts') : t('Your most trained lifts')}</div><h3>{t('Lift lines')}</h3></div>
      {ids.length < MAX_PINS && <button type="button" className="iconbtn" onClick={addLift} aria-label={t('Follow a lift')}><Icon name="plus" /></button>}
    </div>
    {lines.map(line => <Lift key={line.id} line={line} unit={S.unit} />)}
  </div>
}
