// The Repline logo: the mark (a rising line and the rep it ends on, brand orange) and the lockup
// (mark, then "Rep" plus "line" in brand orange). Brand colours, not the accent: the accent is the
// user's, the logo is not. Never mirrored in RTL. Same exports as the file it replaces.

export const BRAND = '#ff6a1a'

function Mark() {
  return <>
    <polyline points="12,74 36,48 54,62 76,34" fill="none" strokeWidth="13" strokeLinecap="round" strokeLinejoin="round" />
    <circle cx="86" cy="20" r="9" stroke="none" />
  </>
}

/** The mark alone, `height` px high (square). `color` only for a one-colour use. */
export function BrandMark({ height = 24, color = BRAND, className, style }) {
  return (
    <svg className={className} viewBox="0 0 100 100" width={height} height={height}
      fill={color} stroke={color} aria-hidden="true" focusable="false" style={{ flex: 'none', ...style }}>
      <Mark />
    </svg>
  )
}

/** The lockup at `size` px type. "Rep" follows the theme (index.css .brand-lockup). */
export default function BrandLogo({ size = 34, as: Tag = 'span', className = '', style }) {
  return (
    <Tag className={('brand-lockup ' + className).trim()} dir="ltr" style={{ fontSize: size, ...style }}>
      <svg className="brand-lockup-mark" viewBox="0 0 100 100" aria-hidden="true" focusable="false"
        style={{ width: '1.07em', fill: BRAND, stroke: BRAND }}>
        <Mark />
      </svg>
      <span className="brand-lockup-open">Rep</span><span className="brand-lockup-gym">line</span>
    </Tag>
  )
}
