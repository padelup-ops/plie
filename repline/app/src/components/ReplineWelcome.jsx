// The first screen of the iPhone app: what Repline is in one line, drawn as the line itself, and
// one button in. Connecting to a self-hosted server stays possible, one quiet link below.
import { t } from '../lib/i18n.js'
import { Button } from './ui.jsx'
import BrandLogo from './BrandLogo.jsx'

function Art() {
  // A wall of past sessions in the back, and the line that climbs over them to today's dot.
  const bars = [38, 52, 44, 66, 58, 80, 72, 96, 88, 112, 104, 128]
  return <svg viewBox="0 0 390 260" role="img" aria-label={t('A line climbing from your first workout to today')}>
    <defs>
      <linearGradient id="ro-ink" x1="0" x2="1" y1="1" y2="0">
        <stop offset="0" stopColor="var(--ember-hi)" stopOpacity=".2" /><stop offset=".5" stopColor="var(--ember)" /><stop offset="1" stopColor="var(--ember-2)" />
      </linearGradient>
      <linearGradient id="ro-bar" x1="0" x2="0" y1="0" y2="1">
        <stop offset="0" stopColor="var(--label)" stopOpacity=".10" /><stop offset="1" stopColor="var(--label)" stopOpacity="0" />
      </linearGradient>
    </defs>
    <g className="ro-bars">
      {bars.map((h, i) => <rect key={i} x={22 + i * 30} y={236 - h} width="16" height={h} rx="8" fill="url(#ro-bar)" style={{ animationDelay: (i * 45) + 'ms' }} />)}
    </g>
    <path className="ro-line" d="M26 214 C70 204 84 170 118 168 S160 190 190 150 S236 132 262 112 S312 96 344 52"
      fill="none" stroke="url(#ro-ink)" strokeWidth="9" strokeLinecap="round" strokeLinejoin="round" />
    <circle className="ro-halo" cx="344" cy="52" r="15" fill="var(--ember)" />
    <circle className="ro-dot" cx="344" cy="52" r="13" fill="var(--ember)" />
    <circle className="ro-dot" cx="344" cy="52" r="5" fill="#fff" />
  </svg>
}

export default function ReplineWelcome({ language, onStart, onConnect, onSettings }) {
  return <div className="ro">
    <div className="ro-glow" aria-hidden="true" />
    <div className="ro-top"><BrandLogo size={26} />{language}</div>
    <div className="ro-art"><Art /></div>
    <div className="ro-body">
    <h1 className="ro-title">{t('Every rep')}<br />{t('draws')} <em>{t('the line.')}</em></h1>
    <div className="ro-sub">{t('Plan your week, log each set in a tap and watch your strength climb. No account. Your log stays on your phone.')}</div>
    <div className="ro-points">
      <div className="ro-point"><b>5,600+</b><span>{t('exercises, searchable by muscle')}</span></div>
      <div className="ro-point"><b>{t('Goals')}</b><span>{t('with the date you will hit them')}</span></div>
      <div className="ro-point"><b>{t('Wrist')}</b><span>{t('log sets from Apple Watch')}</span></div>
    </div>
    <Button variant="primary" onClick={onStart}>{t('Start training')}</Button>
    <div className="ro-more">
      <Button onClick={onConnect}>{t('Use my own server')}</Button>
      <Button onClick={onSettings}>{t('Connection settings')}</Button>
    </div>
    </div>
  </div>
}
