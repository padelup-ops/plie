import { AbsoluteFill, Easing, interpolate, random, useCurrentFrame } from "remotion";
import { TITRE } from "./police";
import { C, VIDEO } from "./theme";

export const NUAGE = "M40 150C10 150 0 118 26 104 20 66 70 48 96 72 112 22 190 14 212 66 252 44 300 70 290 108 326 112 326 150 290 150Z";
const NUAGES = Array.from({ length: 7 }, (_, i) => ({
  x: random(`nx${i}`) * 1700,
  y: 90 + i * 262 + random(`ny${i}`) * 90,
  e: 0.75 + random(`ne${i}`) * 1.05,
  v: 0.5 + random(`nv${i}`) * 0.7,
}));

/** Le ciel : il avance tout doucement, et d'un petit bond à chaque changement d'image. */
export const Ciel: React.FC<{ changements: number[] }> = ({ changements }) => {
  const f = useCurrentFrame();
  const bond = changements.reduce(
    (s, c) => s + interpolate(f, [c, c + 22], [0, 170], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: Easing.out(Easing.cubic) }),
    0,
  );
  return (
    <AbsoluteFill style={{ background: `linear-gradient(${C.cielHaut}, ${C.ciel} 45%, ${C.cielBas})` }}>
      <svg width={VIDEO.width} height={VIDEO.height}>
        {NUAGES.map((n, i) => {
          const tour = VIDEO.width + 700;
          const x = ((((n.x - (f * 0.9 + bond) * n.v) % tour) + tour) % tour) - 600;
          return <path key={i} d={NUAGE} fill="#fff" opacity={0.34 + 0.16 * n.v} transform={`translate(${x} ${n.y}) scale(${n.e})`} />;
        })}
      </svg>
    </AbsoluteFill>
  );
};

const PIECES = Array.from({ length: 34 }, (_, i) => ({
  x: random(`px${i}`) * VIDEO.width,
  y: -80 - random(`py${i}`) * 1500,
  r: 30 + random(`pr${i}`) * 26,
  v: 26 + random(`pv${i}`) * 14,
}));

/** Des pièces d'un euro en papier, qui tombent derrière la mascotte. */
export const Pieces: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <svg width={VIDEO.width} height={VIDEO.height} style={{ position: "absolute" }}>
      {PIECES.map((p, i) => (
        <g key={i} transform={`translate(${p.x + Math.sin(f / 10 + i) * 18} ${p.y + f * p.v}) rotate(${Math.sin(f / 8 + i) * 25}) scale(${0.35 + 0.65 * Math.abs(Math.cos(f / 7 + i * 1.7))} 1)`}>
          <circle r={p.r} fill={C.soleil} stroke={C.soleilSombre} strokeWidth={6} />
          <text textAnchor="middle" dominantBaseline="central" fontFamily={TITRE} fontSize={p.r * 1.25} fill={C.soleilSombre}>€</text>
        </g>
      ))}
    </svg>
  );
};

const TEINTES = [C.echarpe, C.soleil, C.pointille, C.papier, "#0f62d6"];
const CONFETTIS = Array.from({ length: 70 }, (_, i) => ({
  x: random(`cx${i}`) * VIDEO.width,
  y: random(`cy${i}`) * VIDEO.height,
  l: 16 + random(`cl${i}`) * 20,
  v: 5 + random(`cv${i}`) * 6,
  r: random(`cr${i}`) * 360,
  c: TEINTES[i % TEINTES.length],
  rond: i % 4 === 0,
}));

export const Confettis: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{ opacity: interpolate(f, [0, 5], [0, 1], { extrapolateRight: "clamp" }) }}>
      <svg width={VIDEO.width} height={VIDEO.height}>
        {CONFETTIS.map((c, i) => {
          const y = ((c.y + f * c.v) % (VIDEO.height + 80)) - 40;
          const x = c.x + Math.sin(f / 14 + i) * 26;
          return (
            <g key={i} transform={`translate(${x} ${y}) rotate(${c.r + f * (i % 2 ? 6 : -5)}) scale(1 ${0.35 + 0.65 * Math.abs(Math.cos(f / 9 + i))})`}>
              {c.rond ? <circle r={c.l * 0.42} fill={c.c} /> : <rect x={-c.l / 2} y={-c.l * 0.3} width={c.l} height={c.l * 0.6} rx={3} fill={c.c} />}
            </g>
          );
        })}
      </svg>
    </AbsoluteFill>
  );
};
