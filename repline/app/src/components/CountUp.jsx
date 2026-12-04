// A figure that counts up to its value the first time it shows and whenever it changes, so a
// number you earned arrives instead of just being there. Reduced motion: the value, at once.
import { useEffect, useRef, useState } from 'react'
import { reducedMotion } from '../lib/seasonal.js'

export default function CountUp({ value, format = v => String(Math.round(v)), ms = 700 }) {
  const [shown, setShown] = useState(() => (reducedMotion() ? value : 0))
  const from = useRef(reducedMotion() ? value : 0)
  useEffect(() => {
    if (reducedMotion() || typeof requestAnimationFrame === 'undefined' || !Number.isFinite(value)) { setShown(value); from.current = value; return }
    const a = from.current, start = performance.now()
    let raf = 0
    const step = now => {
      const p = Math.min(1, (now - start) / ms)
      const e = 1 - Math.pow(1 - p, 3)
      setShown(a + (value - a) * e)
      if (p < 1) raf = requestAnimationFrame(step); else from.current = value
    }
    raf = requestAnimationFrame(step)
    return () => { cancelAnimationFrame(raf); from.current = value }
  }, [value, ms])
  return <>{format(Number.isFinite(shown) ? shown : value)}</>
}
