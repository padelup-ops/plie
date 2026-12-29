import { AbsoluteFill, Img, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { C, CENTRE_X, SOUS_TITRES } from "./theme";
import type { Pose } from "./types";

/** Taille des images détourées, et bout de l'aile gauche (en %) où s'accroche la traînée. */
export const IMAGES: Record<Pose, { l: number; h: number; queue: [number, number] }> = {
  salut: { l: 884, h: 783, queue: [14, 60] },
  etonnee: { l: 868, h: 703, queue: [20, 66] },
  clin: { l: 1055, h: 607, queue: [14, 66] },
  fiere: { l: 873, h: 731, queue: [18, 66] },
  reflexion: { l: 782, h: 685, queue: [20, 66] },
  celebration: { l: 955, h: 724, queue: [16, 66] },
};

const Trait: React.FC<{ x: number; y: number; a: number; p: number; couleur: string; e: number }> = ({ x, y, a, p, couleur, e }) => (
  <g transform={`translate(${x} ${y}) rotate(${a}) scale(${e})`}>
    <line x1={0} y1={-14 - 16 * p} x2={0} y2={-14 - 74 * p} stroke={couleur} strokeWidth={17} strokeLinecap="round" opacity={p} />
  </g>
);

/** L'image de la mascotte et ses petits traits de dessin. */
export const Figure: React.FC<{ pose: Pose; l: number; h: number; e: number; vedette: boolean }> = ({ pose, l, h, e, vedette }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const traits = spring({ frame: f - 5, fps, config: { damping: 12 } });
  return (
    <>
      <Img src={staticFile(`mascotte/${pose}.png`)} style={{ position: "absolute", width: l, height: h }} />
      <svg width={l} height={h} style={{ position: "absolute", overflow: "visible" }}>
        {pose === "etonnee" && vedette &&
          [[0.86, 0, -18], [0.98, 0, 22], [0.93, 0.3, 74], [0.9, 0.42, 104]].map(([a, b, r], i) => (
            <Trait key={i} x={a * l} y={b * h} a={r} p={traits} couleur={C.papier} e={e} />
          ))}
        {pose === "clin" && vedette &&
          [[0.93, 0, 4], [0.98, 0.03, 42], [1, 0.12, 80]].map(([a, b, r], i) => (
            <Trait key={i} x={a * l} y={b * h} a={r} p={traits} couleur={C.pointille} e={e * 0.8} />
          ))}
        {pose === "reflexion" &&
          [0, 1, 2].map((i) => {
            const p = spring({ frame: f - 6 - i * 5, fps, config: { damping: 12 } });
            return <circle key={i} cx={l * (0.98 + i * 0.05)} cy={h * (0.02 - i * 0.14) + Math.sin(f / 9 + i) * 5} r={p * (9 + i * 7) * e * 1.3} fill={C.papier} stroke={C.ardoise} strokeWidth={5} />;
          })}
      </svg>
    </>
  );
};

export const Mascotte: React.FC<{ pose: Pose; vedette: boolean; arrivee: "vol" | "saut" | "deja"; duree: number; bas?: number }> = ({
  pose,
  vedette,
  arrivee,
  duree,
  bas = 0,
}) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const im = IMAGES[pose];
  // Même surface à l'écran pour toutes les poses, quelle que soit la forme de l'image.
  const surface = vedette ? 610 * 490 : 285 * 228;
  const h = Math.sqrt((surface * im.h) / im.l);
  const l = (h * im.l) / im.h;
  const cx = vedette ? CENTRE_X + 25 : 40 + l / 2;
  const cy = vedette ? 1082 - bas : SOUS_TITRES.y - h / 2 + 58;

  const rebond = spring({ frame: f, fps, config: { damping: 9, stiffness: 130, mass: 0.8 } });
  const sortie = interpolate(f, [duree, duree + 7], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const vol = arrivee === "vol" ? 1 - rebond : 0;
  const x = cx - vol * (cx + l) + sortie * 90;
  const y = cy + vol * 420 + Math.sin(f / 13) * (vedette ? 13 : 7) - sortie * 60;
  const echelle = (arrivee === "saut" ? 0.55 + 0.45 * rebond : arrivee === "deja" ? 0.9 + 0.1 * rebond : 1) * (1 - 0.12 * sortie);
  const angle = -vol * 26 + Math.sin(f / 17) * 1.8;
  const e = vedette ? 1.15 : 0.6;
  const [qx, qy] = [(im.queue[0] / 100) * l, (im.queue[1] / 100) * h];
  const trace = interpolate(f, [arrivee === "deja" ? -20 : 2, 24], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const boucle = "M0 0C-60 90-190 150-290 110-400 60-380-60-290-50-190-40-210 130-330 210-440 280-620 260-780 200";
  const id = `trace-${pose}-${vedette}`;

  return (
    <AbsoluteFill style={{ opacity: 1 - sortie }}>
      <div style={{ position: "absolute", left: x - l / 2, top: y - h / 2, width: l, height: h, transform: `rotate(${angle}deg) scale(${echelle})` }}>
        <svg width={l} height={h} style={{ position: "absolute", overflow: "visible" }}>
          <g transform={`translate(${qx} ${qy}) scale(${vedette ? 1 : 0.5})`}>
            <mask id={id} maskUnits="userSpaceOnUse" x={-1000} y={-300} width={1200} height={900}>
              <path d={boucle} fill="none" stroke="#fff" strokeWidth={60} pathLength={100} strokeDasharray="100 100" strokeDashoffset={100 * (1 - trace)} />
            </mask>
            <path d={boucle} mask={`url(#${id})`} fill="none" stroke={C.pointille} strokeWidth={21} strokeLinecap="round" pathLength={100} strokeDasharray="0 3.1" strokeDashoffset={-f * 0.12} />
          </g>
        </svg>
        <Figure pose={pose} l={l} h={h} e={e} vedette={vedette} />
      </div>
    </AbsoluteFill>
  );
};
