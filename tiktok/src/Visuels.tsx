import { Easing, Img, interpolate, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Carte } from "./Papier";
import { largeurTexte, MONO, TITRE } from "./police";
import { C, LARGEUR } from "./theme";
import type { Visuel } from "./types";

type V<T extends Visuel["type"]> = Extract<Visuel, { type: T }>;
/** Place disponible pour un visuel, sous le titre. */
export const HAUTEUR_VISUEL = 560;
const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const nombre = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+$)/g, "\u00a0");

const Coche: React.FC<{ p: number; taille: number; couleur?: string }> = ({ p, taille, couleur = C.vert }) => (
  <svg width={taille} height={taille} viewBox="0 0 48 48" style={{ flex: "none", overflow: "visible" }}>
    <circle cx={24} cy={24} r={20} fill="none" stroke={C.papierOmbre} strokeWidth={6} />
    <g transform={`translate(24 24) scale(${p}) translate(-24 -24)`}>
      <circle cx={24} cy={24} r={23} fill={couleur} />
      <path d="M13 25l8 8 14-17" fill="none" stroke="#fff" strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" />
    </g>
  </svg>
);

const Capture: React.FC<{ v: V<"capture">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const src = staticFile(`captures/${v.fichier}`);
  const z = v.zoom ?? { x: 50, y: 50, echelle: 1.04 };
  const e = interpolate(f, [4, Math.max(20, duree - 4)], [1, z.echelle], { ...fixe, easing: Easing.inOut(Easing.cubic) });
  const style = { transform: `scale(${e})`, transformOrigin: `${z.x}% ${z.y}%` } as const;
  if (v.cadre === "decoupe") {
    return <Img src={src} style={{ ...style, height: 860, marginTop: -10, filter: "drop-shadow(0 18px 0 rgba(58,92,150,.25))" }} />;
  }
  const plein = { ...style, display: "block", width: "100%", height: "100%", objectFit: "contain" } as const;
  return (
    <Carte style={{ width: LARGEUR, height: HAUTEUR_VISUEL, background: v.fond ?? C.papier, ...(v.fond && { boxShadow: "0 14px 0 rgba(58,92,150,.28)" }) }}>
      {/\.(mp4|webm|mov)$/i.test(v.fichier) ? (
        <OffthreadVideo src={src} muted startFrom={Math.round((v.debut ?? 0) * fps)} playbackRate={v.vitesse ?? 1} style={plein} />
      ) : (
        <Img src={src} style={plein} />
      )}
    </Carte>
  );
};

const Chiffre: React.FC<{ v: V<"chiffre"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const texte = (n: number) => `${v.prefixe ?? ""}${nombre(n)}${v.suffixe ?? ""}`;
  const taille = Math.min(280, (280 * (LARGEUR - 130)) / largeurTexte(texte(v.valeur), 280));
  const n = interpolate(f, [2, 26], [v.valeur * 0.35, v.valeur], { ...fixe, easing: Easing.out(Easing.cubic) });
  const coup = interpolate(f, [24, 28, 36], [1, 1.07, 1], fixe);
  return (
    <Carte style={{ width: LARGEUR, height: 470, display: "grid", alignContent: "center", justifyItems: "center" }}>
      <div style={{ fontSize: taille, lineHeight: 1.05, color: C.echarpe, fontVariantNumeric: "tabular-nums", transform: `scale(${coup})` }}>{texte(n)}</div>
      <div style={{ fontSize: 84, lineHeight: 1.1 }}>{v.libelle}</div>
    </Carte>
  );
};

const Etapes: React.FC<{ v: V<"etapes">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const quand = (i: number) => 6 + (i * Math.max(12, duree * 0.62)) / v.etapes.length;
  const fini = spring({ frame: f - quand(v.etapes.length - 1) - 4, fps, config: { damping: 11 } });
  return (
    <Carte style={{ width: LARGEUR }}>
      <div style={{ background: C.encre, color: "#fff", padding: "24px 34px 22px", display: "flex", alignItems: "center", gap: 22 }}>
        <Coche p={fini} taille={66} />
        <div>
          <div style={{ fontSize: 48, lineHeight: 1.1 }}>{v.titre}</div>
          {v.sousTitre && <div style={{ fontFamily: MONO, fontSize: 28, lineHeight: 1.35, color: "#b9c9ec" }}>{v.sousTitre}</div>}
        </div>
      </div>
      <div style={{ padding: "14px 34px 22px" }}>
        {v.etapes.map((s, i) => {
          const p = spring({ frame: f - quand(i), fps, config: { damping: 11, stiffness: 180 } });
          return (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 20, height: 78, borderBottom: i < v.etapes.length - 1 ? `4px solid ${C.papierOmbre}` : 0 }}>
              <Coche p={p} taille={46} />
              <span style={{ fontSize: 38, flex: 1, whiteSpace: "nowrap", opacity: 0.45 + 0.55 * Math.min(1, p) }}>{s.nom}</span>
              {s.duree && <span style={{ fontFamily: MONO, fontSize: 27, color: C.encreDouce, whiteSpace: "nowrap", opacity: Math.min(1, p) }}>{s.duree}</span>}
            </div>
          );
        })}
      </div>
    </Carte>
  );
};

const SansMac: React.FC = () => {
  const f = useCurrentFrame();
  const barre = (d: number) => interpolate(f, [d, d + 7], [1, 0], { ...fixe, easing: Easing.out(Easing.quad) });
  const secousse = f > 9 && f < 24 ? Math.sin(f * 2.1) * (24 - f) * 0.35 : 0;
  return (
    <svg width={760} height={560} viewBox="0 0 760 560" style={{ overflow: "visible", transform: `rotate(${secousse}deg)`, filter: "drop-shadow(0 14px 0 rgba(58,92,150,.28))" }}>
      <g stroke={C.ardoise} strokeWidth={9} strokeLinejoin="round">
        <rect x={130} y={50} width={500} height={336} rx={30} fill={C.papier} />
        <rect x={160} y={80} width={440} height={276} rx={12} fill="#cfe0f7" stroke="none" />
        <path d="M160 356L420 80H600V344Q600 356 588 356Z" fill="#e4eefb" stroke="none" />
        <path d="M44 402H716L690 452Q684 464 668 464H92Q76 464 70 452Z" fill={C.papier} />
        <path d="M310 402H450L442 424H318Z" fill={C.papierOmbre} strokeWidth={6} />
      </g>
      {[["M150 70L610 450", 8], ["M610 70L150 450", 13]].map(([d, t], i) => (
        <g key={i} fill="none" strokeLinecap="round" opacity={f >= Number(t) ? 1 : 0}>
          {[[C.papier, 76], [C.echarpeSombre, 54], [C.echarpe, 40]].map(([c, w]) => (
            <path key={c} d={d as string} pathLength={1} strokeDasharray="1 1" strokeDashoffset={barre(Number(t))} stroke={c as string} strokeWidth={w as number} />
          ))}
        </g>
      ))}
    </svg>
  );
};

const MOTIF = /(\/\/.*$)|("[^"]*"?)|\b(guard|let|else|return|if|func|var|struct|import)\b/g;
const Colore: React.FC<{ t: string }> = ({ t }) => {
  const out: React.ReactNode[] = [];
  let i = 0;
  for (const m of t.matchAll(MOTIF)) {
    out.push(t.slice(i, m.index));
    out.push(<span key={m.index} style={{ color: m[1] ? "#8fa3cf" : m[2] ? C.soleil : "#ff9b8b" }}>{m[0]}</span>);
    i = m.index + m[0].length;
  }
  out.push(t.slice(i));
  return <>{out}</>;
};

const Code: React.FC<{ v: V<"code">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const total = v.lignes.reduce((n, l) => n + l.length, 0);
  let reste = Math.round(interpolate(f, [2, Math.max(16, Math.min(duree * 0.7, 45))], [total * 0.12, total], fixe));
  const taille = Math.min(40, (40 * (LARGEUR - 100)) / Math.max(...v.lignes.map((l) => largeurTexte(l, 40, MONO))), (HAUTEUR_VISUEL - 130) / v.lignes.length / 1.45);
  return (
    <Carte style={{ width: LARGEUR, background: C.encre }}>
      <div style={{ background: "#1a3260", color: "#d7e3fb", fontFamily: MONO, fontSize: 28, padding: "18px 34px", display: "flex", alignItems: "center", gap: 14 }}>
        {[C.echarpe, C.soleil, "#3ecf8e"].map((c) => <span key={c} style={{ width: 20, height: 20, borderRadius: 20, background: c }} />)}
        <span style={{ marginLeft: 12 }}>{v.fichier}</span>
      </div>
      <div style={{ fontFamily: MONO, fontSize: taille, lineHeight: 1.45, color: "#eef3ff", padding: "24px 38px 34px" }}>
        {v.lignes.map((l, i) => {
          const visible = l.slice(0, Math.max(0, reste));
          const curseur = reste > 0 && reste <= l.length;
          reste -= l.length;
          return (
            <div key={i} style={{ whiteSpace: "pre", height: `${taille * 1.45}px` }}>
              <Colore t={visible} />
              {curseur && <span style={{ display: "inline-block", width: taille * 0.5, height: taille * 1.05, background: C.soleil, verticalAlign: "text-bottom" }} />}
            </div>
          );
        })}
      </div>
    </Carte>
  );
};

const Signe: React.FC<{ s: "plus" | "moins" | "point" }> = ({ s }) => (
  <svg width={110} height={110} viewBox="0 0 110 110" style={{ flex: "none" }}>
    <circle cx={55} cy={55} r={54} fill={s === "plus" ? C.vert : s === "moins" ? C.echarpe : C.pointille} />
    {s === "point" ? (
      <circle cx={55} cy={55} r={16} fill="#fff" />
    ) : (
      <path d={s === "plus" ? "M26 72L46 50 60 62 84 34M62 34H84V56" : "M26 36L46 58 60 46 84 74M62 74H84V52"} fill="none" stroke="#fff" strokeWidth={11} strokeLinecap="round" strokeLinejoin="round" />
    )}
  </svg>
);

const Liste: React.FC<{ v: V<"liste">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (
    <div style={{ display: "grid", gap: 30 }}>
      {v.items.map((it, i) => {
        const p = spring({ frame: f - Math.round(reperes[i] * fps), fps, config: { damping: 11, stiffness: 150 } });
        return (
          <div key={i} style={{ transform: `translateX(${(1 - p) * 260}px) rotate(${(1 - p) * 5}deg)`, opacity: Math.min(1, p * 1.6) }}>
            <Carte style={{ width: LARGEUR, height: 188, display: "flex", alignItems: "center", gap: 34, padding: "0 40px" }}>
              <Signe s={it.signe} />
              <span style={{ fontSize: Math.min(92, (92 * (LARGEUR - 250)) / largeurTexte(it.texte, 92)), whiteSpace: "nowrap" }}>{it.texte}</span>
            </Carte>
          </div>
        );
      })}
    </div>
  );
};

const Abonnement: React.FC<{ v: V<"abonnement"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const appui = interpolate(f, [16, 19, 24], [0, 1, 0], fixe);
  const pouls = f > 24 ? 1 + 0.025 * Math.sin((f - 24) / 3.4) : 1;
  return (
    <div
      style={{
        fontFamily: TITRE, fontSize: 104, lineHeight: 1, color: C.encre, background: C.soleil, borderRadius: 60, padding: "40px 66px 46px 48px",
        display: "flex", alignItems: "center", gap: 32, border: `8px solid ${C.papier}`, whiteSpace: "nowrap",
        boxShadow: `0 ${18 - 14 * appui}px 0 ${C.soleilSombre}, 0 ${26 - 14 * appui}px 0 6px rgba(58,92,150,.25)`,
        transform: `translateY(${appui * 14}px) scale(${pouls})`,
      }}
    >
      <svg width={104} height={104} viewBox="0 0 104 104">
        <circle cx={52} cy={52} r={52} fill={C.echarpe} />
        <path d="M52 26V78M26 52H78" stroke="#fff" strokeWidth={15} strokeLinecap="round" />
      </svg>
      {v.bouton}
    </div>
  );
};

export const VisuelVue: React.FC<{ v: Visuel; duree: number; reperes: number[] }> = ({ v, duree, reperes }) => {
  switch (v.type) {
    case "capture": return <Capture v={v} duree={duree} />;
    case "chiffre": return <Chiffre v={v} />;
    case "etapes": return <Etapes v={v} duree={duree} />;
    case "sansmac": return <SansMac />;
    case "code": return <Code v={v} duree={duree} />;
    case "liste": return <Liste v={v} reperes={reperes} />;
    case "abonnement": return <Abonnement v={v} />;
  }
};
