import { Easing, Img, interpolate, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Carte } from "./Papier";
import { largeurTexte, MONO, TITRE } from "./police";
import { C, LARGEUR } from "./theme";
import type { Icone, Visuel } from "./types";

type V<T extends Visuel["type"]> = Extract<Visuel, { type: T }>;
/** Place disponible pour un visuel, sous le titre. */
export const HAUTEUR_VISUEL = 430;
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
    return <Img src={src} style={{ ...style, height: 760, marginTop: -20, filter: "drop-shadow(0 18px 0 rgba(58,92,150,.25))" }} />;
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
  const taille = Math.min(225, (225 * (LARGEUR - 130)) / largeurTexte(texte(v.valeur), 225));
  const n = interpolate(f, [2, 26], [v.valeur * 0.35, v.valeur], { ...fixe, easing: Easing.out(Easing.cubic) });
  const coup = interpolate(f, [24, 28, 36], [1, 1.07, 1], fixe);
  return (
    <Carte style={{ width: LARGEUR, height: 380, display: "grid", alignContent: "center", justifyItems: "center" }}>
      <div style={{ fontSize: taille, lineHeight: 1.05, color: C.echarpe, fontVariantNumeric: "tabular-nums", transform: `scale(${coup})` }}>{texte(n)}</div>
      <div style={{ fontSize: 76, lineHeight: 1.1 }}>{v.libelle}</div>
    </Carte>
  );
};

const Etapes: React.FC<{ v: V<"etapes">; duree: number; reperes: number[] }> = ({ v, duree, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const quand = (i: number) => v.etapes[i].des ? Math.round(reperes[i] * fps) : 6 + (i * Math.max(12, duree * 0.62)) / v.etapes.length;
  const fini = spring({ frame: f - quand(v.etapes.length - 1) - 4, fps, config: { damping: 11 } });
  return (
    <Carte style={{ width: LARGEUR }}>
      <div style={{ background: C.encre, color: "#fff", padding: "14px 34px 12px", display: "flex", alignItems: "center", gap: 22 }}>
        <Coche p={fini} taille={60} />
        <div>
          <div style={{ fontSize: 48, lineHeight: 1.1 }}>{v.titre}</div>
          {v.sousTitre && <div style={{ fontFamily: MONO, fontSize: 28, lineHeight: 1.35, color: "#b9c9ec" }}>{v.sousTitre}</div>}
        </div>
      </div>
      <div style={{ padding: "8px 34px 12px" }}>
        {v.etapes.map((s, i) => {
          const p = spring({ frame: f - quand(i), fps, config: { damping: 11, stiffness: 180 } });
          return (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 20, height: 57, borderBottom: i < v.etapes.length - 1 ? `4px solid ${C.papierOmbre}` : 0 }}>
              <Coche p={p} taille={42} />
              <span style={{ fontSize: 36, flex: 1, whiteSpace: "nowrap", opacity: 0.45 + 0.55 * Math.min(1, p) }}>{s.nom}</span>
              {s.duree && <span style={{ fontFamily: MONO, fontSize: 27, color: C.encreDouce, whiteSpace: "nowrap", opacity: Math.min(1, p) }}>{s.duree}</span>}
            </div>
          );
        })}
      </div>
    </Carte>
  );
};

const Mac: React.FC<{ prix?: string; barre: boolean }> = ({ prix, barre: barrer }) => {
  const f = useCurrentFrame();
  const barre = (d: number) => interpolate(f, [d, d + 7], [1, 0], { ...fixe, easing: Easing.out(Easing.quad) });
  const secousse = barrer && f > 9 && f < 24 ? Math.sin(f * 2.1) * (24 - f) * 0.35 : 0;
  return (
    <svg width={570} height={420} viewBox="0 0 760 560" style={{ overflow: "visible", transform: `rotate(${secousse}deg)`, filter: "drop-shadow(0 14px 0 rgba(58,92,150,.28))" }}>
      <g stroke={C.ardoise} strokeWidth={9} strokeLinejoin="round">
        <rect x={130} y={50} width={500} height={336} rx={30} fill={C.papier} />
        <rect x={160} y={80} width={440} height={276} rx={12} fill="#cfe0f7" stroke="none" />
        <path d="M160 356L420 80H600V344Q600 356 588 356Z" fill="#e4eefb" stroke="none" />
        <path d="M44 402H716L690 452Q684 464 668 464H92Q76 464 70 452Z" fill={C.papier} />
        <path d="M310 402H450L442 424H318Z" fill={C.papierOmbre} strokeWidth={6} />
      </g>
      {prix && <Etiquette prix={prix} balance={barrer ? 0 : Math.sin(f / 4.5) * 9 * Math.exp(-f / 38)} />}
      {barrer && [["M150 70L610 450", 8], ["M610 70L150 450", 13]].map(([d, t], i) => (
        <g key={i} fill="none" strokeLinecap="round" opacity={f >= Number(t) ? 1 : 0}>
          {[[C.papier, 76], [C.echarpeSombre, 54], [C.echarpe, 40]].map(([c, w]) => (
            <path key={c} d={d as string} pathLength={1} strokeDasharray="1 1" strokeDashoffset={barre(Number(t))} stroke={c as string} strokeWidth={w as number} />
          ))}
        </g>
      ))}
    </svg>
  );
};

const Etiquette: React.FC<{ prix: string; balance: number }> = ({ prix, balance }) => {
  const l = largeurTexte(prix, 96) + 130;
  return (
    <g transform={`translate(560 70) rotate(${8 + balance})`}>
      <path d="M0 0V74" stroke={C.ardoise} strokeWidth={8} strokeLinecap="round" />
      <path d={`M${-l / 2 + 34} 62H${l / 2 - 34}Q${l / 2} 62 ${l / 2} 96V172Q${l / 2} 206 ${l / 2 - 34} 206H${-l / 2 + 34}Q${-l / 2} 206 ${-l / 2} 172V96Q${-l / 2} 62 ${-l / 2 + 34} 62Z`} fill={C.soleil} stroke={C.papier} strokeWidth={12} />
      <circle cy={82} r={11} fill={C.papier} stroke={C.ardoise} strokeWidth={6} />
      <text y={174} textAnchor="middle" fontFamily={TITRE} fontSize={96} fill={C.encre}>{prix}</text>
    </g>
  );
};

const MOTIF = /(\/\/.*$|^\s*#.*$|^\s*(?:- )?[a-z-]+:(?= |$))|("[^"]*"?)|\b(guard|let|else|return|if|func|var|struct|import)\b/g;
const Colore: React.FC<{ t: string }> = ({ t }) => {
  const out: React.ReactNode[] = [];
  let i = 0;
  for (const m of t.matchAll(MOTIF)) {
    out.push(t.slice(i, m.index));
    out.push(<span key={m.index} style={{ color: m[1] ? (m[1].endsWith(":") ? "#7fd6ff" : "#8fa3cf") : m[2] ? C.soleil : "#ff9b8b" }}>{m[0]}</span>);
    i = m.index + m[0].length;
  }
  out.push(t.slice(i));
  return <>{out}</>;
};

const Code: React.FC<{ v: V<"code">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const total = v.lignes.reduce((n, l) => n + l.length, 0);
  let reste = Math.round(interpolate(f, [2, Math.max(16, Math.min(duree * 0.7, 45))], [total * 0.12, total], fixe));
  const taille = Math.min(40, (40 * (LARGEUR - 100)) / Math.max(...v.lignes.map((l) => largeurTexte(l, 40, MONO))), (HAUTEUR_VISUEL - 130) / v.lignes.length / 1.3);
  return (
    <Carte style={{ width: LARGEUR, background: C.encre }}>
      <div style={{ background: "#1a3260", color: "#d7e3fb", fontFamily: MONO, fontSize: 28, padding: "18px 34px", display: "flex", alignItems: "center", gap: 14 }}>
        {[C.echarpe, C.soleil, "#3ecf8e"].map((c) => <span key={c} style={{ width: 20, height: 20, borderRadius: 20, background: c }} />)}
        <span style={{ marginLeft: 12 }}>{v.fichier}</span>
      </div>
      <div style={{ fontFamily: MONO, fontSize: taille, lineHeight: 1.3, color: "#eef3ff", padding: "24px 38px 34px" }}>
        {v.lignes.map((l, i) => {
          const visible = l.slice(0, Math.max(0, reste));
          const curseur = reste > 0 && reste <= l.length;
          reste -= l.length;
          return (
            <div key={i} style={{ whiteSpace: "pre", height: `${taille * 1.3}px`, filter: v.flou !== undefined && i >= v.flou ? "blur(11px)" : undefined }}>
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
            <Carte style={{ width: LARGEUR, height: 180, display: "flex", alignItems: "center", gap: 34, padding: "0 40px" }}>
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

const DESSINS: Record<Icone, React.ReactNode> = {
  code: <path d="M34 30L16 48 34 66M62 30L80 48 62 66M54 22L42 74" />,
  branche: <path d="M30 34V62M30 62A8 8 0 1 0 30 78A8 8 0 1 0 30 62M30 18A8 8 0 1 0 30 34A8 8 0 1 0 30 18M66 26A8 8 0 1 0 66 42A8 8 0 1 0 66 26M66 42Q66 56 30 58" />,
  mac: <path d="M22 26H74V60H22ZM10 72H86" />,
  nuage: <path d="M30 68H24A15 15 0 0 1 26 38A23 23 0 0 1 70 36A16 16 0 0 1 72 68H66M48 80V50M36 61L48 49 60 61" />,
  telephone: <path d="M30 12H66Q70 12 70 16V80Q70 84 66 84H30Q26 84 26 80V16Q26 12 30 12ZM38 48L46 56 59 40" />,
};

const Trajet: React.FC<{ v: V<"trajet">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  // Le cadre de la carte prend 7 px de chaque côté.
  const large = LARGEUR - 14;
  const pas = large / v.etapes.length;
  const allume = v.etapes.map((e, i) => (e.plusTard ? 0 : e.des ? spring({ frame: f - Math.round(reperes[i] * fps), fps, config: { damping: 10, stiffness: 170 } }) : 1));
  return (
    <Carte style={{ width: LARGEUR, height: 370, position: "relative" }}>
      <svg width={large} height={370} style={{ position: "absolute", inset: 0 }}>
        {v.etapes.slice(1).map((_, i) =>
          Array.from({ length: 5 }, (_, k) => {
            const p = Math.min(1, allume[i + 1]) * 6;
            return <circle key={`${i}-${k}`} cx={pas * (i + 0.5) + 84 + ((pas - 168) * (k + 0.5)) / 5} cy={150} r={6} fill={p > k ? C.pointille : "#c9d6ee"} />;
          }),
        )}
      </svg>
      {v.etapes.map((e, i) => {
        const a = Math.min(1, Math.max(0, allume[i]));
        return (
          <div key={i} style={{ position: "absolute", left: pas * i, width: pas, top: 72, display: "grid", justifyItems: "center", gap: 22 }}>
            <div style={{ width: 156, height: 156, borderRadius: 156, position: "relative", background: C.papierOmbre, transform: `scale(${e.des ? 0.9 + 0.1 * allume[i] : e.plusTard ? 0.9 : 1})` }}>
              <div style={{ position: "absolute", inset: 0, borderRadius: 156, background: C.pointille, opacity: a, boxShadow: "0 9px 0 #1463b0" }} />
              <svg viewBox="0 0 96 96" width={156} height={156} style={{ position: "absolute", inset: 0, transform: "scale(.68)" }} fill="none" stroke={a > 0.5 ? "#fff" : "#9db0d4"} strokeWidth={8.5} strokeLinecap="round" strokeLinejoin="round">
                {DESSINS[e.icone]}
              </svg>
            </div>
            <div style={{ fontSize: Math.min(46, (46 * (pas - 24)) / largeurTexte(e.nom, 46)), lineHeight: 1.1, whiteSpace: "nowrap", color: a > 0.5 ? C.encre : "#9db0d4" }}>{e.nom}</div>
          </div>
        );
      })}
    </Carte>
  );
};

const Tarifs: React.FC<{ v: V<"tarifs">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (
    <Carte style={{ width: LARGEUR, padding: 8 }}>
      {v.items.map((t, i) => {
        const p = spring({ frame: f - 3 - i * 5, fps, config: { damping: 14, stiffness: 150 } });
        const dit = t.des ? interpolate(f - reperes[i] * fps, [0, 7], [0, 1], { ...fixe, easing: Easing.out(Easing.quad) }) : 0;
        const coup = t.des ? interpolate(f - reperes[i] * fps, [2, 7, 14], [1, 1.12, 1], fixe) : 1;
        return (
          <div key={i} style={{ position: "relative", height: 126, display: "flex", alignItems: "center", justifyContent: "space-between", padding: "0 34px", borderBottom: i < v.items.length - 1 ? `4px solid ${C.papierOmbre}` : 0, opacity: Math.min(1, p * 1.5), transform: `translateX(${(1 - p) * 160}px)` }}>
            <div style={{ position: "absolute", inset: 0, borderRadius: 28, background: C.soleil, transform: `scaleX(${dit})`, transformOrigin: "0 50%" }} />
            <div style={{ position: "relative" }}>
              <div style={{ fontSize: 58, lineHeight: 1.05 }}>{t.nom}</div>
              {t.note && <div style={{ fontSize: 34, lineHeight: 1.15, color: C.echarpeSombre }}>{t.note}</div>}
            </div>
            <div style={{ position: "relative", fontSize: 58, whiteSpace: "nowrap", transform: `scale(${coup})`, transformOrigin: "100% 50%" }}>{t.prix}</div>
          </div>
        );
      })}
    </Carte>
  );
};

const Profil: React.FC<{ v: V<"profil">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const ecrit = v.ecrit ? interpolate(f - reperes[0] * fps, [0, 16], [0, 1], fixe) : 1;
  const clic = v.clic ? spring({ frame: f - Math.round(reperes[1] * fps), fps, config: { damping: 11, stiffness: 170 } }) : 0;
  const lien = clic > 0.5;
  const taille = Math.min(60, (60 * (LARGEUR - 230)) / largeurTexte(v.adresse, 60));
  return (
    <Carte style={{ width: LARGEUR, height: 390, display: "grid", alignContent: "center", gap: 30, padding: "0 40px" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 30 }}>
        <div style={{ width: 150, height: 150, borderRadius: 150, background: C.ciel, border: `6px solid ${C.ardoise}`, display: "grid", placeItems: "center", overflow: "hidden", flex: "none" }}>
          <Img src={staticFile("mascotte/salut.png")} style={{ width: 128 }} />
        </div>
        <div>
          <div style={{ fontSize: 62, lineHeight: 1.1 }}>{v.compte}</div>
          <div style={{ fontSize: 38, lineHeight: 1.2, color: C.encreDouce }}>Ma bio TikTok</div>
        </div>
      </div>
      <div style={{ height: 124, borderRadius: 34, position: "relative", display: "flex", alignItems: "center", gap: 20, padding: "0 28px", background: C.papierOmbre, transform: `scale(${1 + 0.05 * Math.sin(Math.min(1, clic) * Math.PI)})` }}>
        <div style={{ position: "absolute", inset: 0, borderRadius: 34, background: C.pointille, opacity: Math.min(1, clic), boxShadow: "0 10px 0 #1463b0" }} />
        <svg viewBox="0 0 48 48" width={62} height={62} style={{ position: "relative", flex: "none" }} fill="none" stroke={lien ? "#fff" : C.encreDouce} strokeWidth={5.5} strokeLinecap="round">
          <path d="M20 28A9 9 0 0 0 33 29L40 22A9 9 0 0 0 27 9L24 12M28 20A9 9 0 0 0 15 19L8 26A9 9 0 0 0 21 39L24 36" />
        </svg>
        <span style={{ position: "relative", fontSize: taille, whiteSpace: "nowrap", color: lien ? "#fff" : C.encre, textDecoration: lien ? "underline" : "none", textDecorationThickness: 6, textUnderlineOffset: 10 }}>
          {v.adresse.slice(0, Math.round(v.adresse.length * ecrit))}
        </span>
      </div>
    </Carte>
  );
};

const Bulle: React.FC<{ v: V<"bulle">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t0 = v.ecrit ? reperes[0] * fps : 6;
  const n = Math.round(interpolate(f - t0, [0, Math.max(12, v.texte.length * 0.65)], [0, v.texte.length], fixe));
  const court = v.texte.length < 24;
  // Un message court tient sur une seule ligne.
  const taille = court ? Math.min(96, (96 * (LARGEUR - 140)) / largeurTexte(v.texte, 96)) : 66;
  const points = n === 0;
  return (
    <div style={{ width: LARGEUR, display: "grid", gap: 14, justifyItems: "end", fontFamily: TITRE }}>
      <div style={{ fontSize: 38, color: C.encre, background: C.papier, borderRadius: 24, padding: "6px 24px 8px", marginRight: 10 }}>{v.auteur}</div>
      <div style={{ position: "relative", maxWidth: LARGEUR, background: C.pointille, border: `8px solid ${C.papier}`, borderRadius: "56px 56px 12px 56px", boxShadow: "0 14px 0 rgba(58,92,150,.28)", padding: court ? "44px 52px 50px" : "32px 46px 38px", color: "#fff", fontSize: taille, lineHeight: 1.14, whiteSpace: court ? "nowrap" : undefined }}>
        {v.texte.slice(0, n)}
        <span style={{ opacity: 0 }}>{v.texte.slice(n)}</span>
        {points && (
          <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", justifyContent: "center", gap: 26 }}>
            {[0, 1, 2].map((i) => <span key={i} style={{ width: 30, height: 30, borderRadius: 30, background: "#fff", opacity: 0.45 + 0.55 * Math.max(0, Math.sin(f / 4 - i)) }} />)}
          </div>
        )}
      </div>
    </div>
  );
};

const Ecrans: React.FC<{ v: V<"ecrans"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const pas = LARGEUR / v.fichiers.length;
  return (
    <div style={{ position: "relative", width: LARGEUR, height: HAUTEUR_VISUEL }}>
      {v.fichiers.map((x, i) => {
        const p = spring({ frame: f - 2 - i * 6, fps, config: { damping: 11, stiffness: 160 } });
        return (
          <Img key={x} src={staticFile(`captures/${x}`)} style={{ position: "absolute", height: HAUTEUR_VISUEL, left: pas * (i + 0.5), top: 0, transform: `translate(-50%, ${(1 - p) * 180}px) scale(${0.8 + 0.2 * p})`, opacity: Math.min(1, p * 1.6), filter: "drop-shadow(0 14px 0 rgba(58,92,150,.25))" }} />
        );
      })}
    </div>
  );
};

const Brief: React.FC<{ v: V<"brief"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const taille = Math.min(58, ...v.lignes.map((l) => (58 * (LARGEUR - 200)) / largeurTexte(l, 58)));
  return (
    <Carte style={{ width: LARGEUR, padding: "14px 34px" }}>
      {v.lignes.map((l, i) => {
        const p = spring({ frame: f - 5 - i * 9, fps, config: { damping: 12, stiffness: 170 } });
        return (
          <div key={i} style={{ height: 96, display: "flex", alignItems: "center", gap: 26, borderBottom: i < v.lignes.length - 1 ? `4px solid ${C.papierOmbre}` : 0 }}>
            <div style={{ width: 68, height: 68, borderRadius: 68, background: C.echarpe, color: "#fff", fontSize: 44, lineHeight: "64px", textAlign: "center", flex: "none", transform: `scale(${p})` }}>{i + 1}</div>
            <span style={{ fontSize: taille, whiteSpace: "nowrap", opacity: Math.min(1, p * 1.4), transform: `translateX(${(1 - p) * 90}px)` }}>{l}</span>
          </div>
        );
      })}
    </Carte>
  );
};

const Refus: React.FC<{ v: V<"refus"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const coup = interpolate(f, [9, 14], [0, 1], { ...fixe, easing: Easing.in(Easing.quad) });
  const choc = f >= 14 && f < 24 ? Math.sin(f * 2.3) * (24 - f) * 0.9 : 0;
  const taille = Math.min(120, (120 * (LARGEUR - 160)) / largeurTexte(v.tampon, 120));
  return (
    <div style={{ position: "relative", width: LARGEUR, height: HAUTEUR_VISUEL, display: "grid", placeItems: "center", transform: `translateX(${choc}px)` }}>
      <div style={{ display: "grid", justifyItems: "center", gap: 18 }}>
        <div style={{ width: 290, height: 290, borderRadius: 68, border: `10px solid ${C.papier}`, background: `linear-gradient(${C.cielHaut}, ${C.pointille})`, boxShadow: "0 14px 0 rgba(58,92,150,.28)", display: "grid", placeItems: "center" }}>
          <svg width={170} height={170} viewBox="0 0 96 96" fill="none" stroke="#fff" strokeWidth={9} strokeLinecap="round" strokeLinejoin="round">
            <path d="M20 20H42V42H20ZM54 20H76V42H54ZM20 54H42V76H20ZM65 54V76M54 65H76" />
          </svg>
        </div>
        <div style={{ fontFamily: TITRE, fontSize: 56, lineHeight: 1.1, color: C.papier, WebkitTextStroke: `16px ${C.encre}`, paintOrder: "stroke fill", strokeLinejoin: "round" }}>{v.nom}</div>
      </div>
      <div style={{ position: "absolute", top: 130, left: "50%", transform: `translate(-50%, -50%) translateY(78px) rotate(-11deg) scale(${2.4 - 1.4 * coup})`, opacity: coup, fontFamily: TITRE, fontSize: taille, lineHeight: 1, color: C.echarpe, background: C.papier, border: `14px solid ${C.echarpe}`, borderRadius: 34, padding: "18px 34px 26px", whiteSpace: "nowrap", boxShadow: `0 0 0 10px ${C.papier}, 0 18px 0 6px rgba(58,92,150,.28)` }}>
        {v.tampon}
      </div>
    </div>
  );
};

const Croix: React.FC<{ taille: number; fond: string; trait: string }> = ({ taille, fond, trait }) => (
  <svg width={taille} height={taille} viewBox="0 0 48 48" style={{ flex: "none" }}>
    <circle cx={24} cy={24} r={23} fill={fond} />
    <path d="M16 16L32 32M32 16L16 32" stroke={trait} strokeWidth={6} strokeLinecap="round" />
  </svg>
);

const secousse = (f: number, t: number) => (f >= t && f < t + 12 ? Math.sin((f - t) * 2.3) * (t + 12 - f) * 0.9 : 0);

const Decalage: React.FC<{ v: V<"decalage">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = Math.round((v.vrai.des ? reperes[0] : 0.8) * fps);
  const cartes = [
    { ...v.dit, p: spring({ frame: f - 2, fps, config: { damping: 12, stiffness: 160 } }), rouge: false },
    { ...v.vrai, p: spring({ frame: f - t, fps, config: { damping: 11, stiffness: 190 } }), rouge: true },
  ];
  return (
    <div style={{ display: "grid", gap: 26, height: HAUTEUR_VISUEL, alignContent: "start", transform: `translateX(${secousse(f, t + 4)}px)` }}>
      {cartes.map((c) => (
        <div key={c.titre} style={{ transform: `translateX(${(1 - c.p) * (c.rouge ? 260 : -260)}px)`, opacity: Math.min(1, c.p * 1.6) }}>
          <Carte style={{ width: LARGEUR, height: 190, display: "flex", alignItems: "center", gap: 34, padding: "0 40px", background: c.rouge ? C.echarpe : C.papier, color: c.rouge ? "#fff" : C.encre }}>
            {c.rouge ? <Croix taille={100} fond="#fff" trait={C.echarpe} /> : <Coche p={Math.min(1, c.p)} taille={100} />}
            <div>
              <div style={{ fontSize: 36, lineHeight: 1.2, opacity: 0.8 }}>{c.titre}</div>
              <div style={{ fontSize: Math.min(74, (74 * (LARGEUR - 250)) / largeurTexte(c.texte, 74)), lineHeight: 1.15, whiteSpace: "nowrap" }}>{c.texte}</div>
            </div>
          </Carte>
        </div>
      ))}
    </div>
  );
};

const Formulaire: React.FC<{ v: V<"formulaire">; reperes: number[] }> = ({ v, reperes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const quand = (i: number) => (v.champs[i].des ? Math.round(reperes[i] * fps) : 5 + i * 7);
  const trou = v.champs.findIndex((c) => c.manque);
  return (
    <Carte style={{ width: LARGEUR, transform: `translateX(${trou < 0 ? 0 : secousse(f, quand(trou) + 3)}px)` }}>
      <div style={{ background: C.encre, color: "#fff", fontSize: 46, lineHeight: 1.1, padding: "18px 38px 20px" }}>{v.titre}</div>
      <div style={{ padding: "8px 38px 14px" }}>
        {v.champs.map((c, i) => {
          const p = spring({ frame: f - quand(i), fps, config: { damping: 11, stiffness: 190 } });
          return (
            <div key={i} style={{ height: 98, display: "flex", alignItems: "center", justifyContent: "space-between", borderBottom: i < v.champs.length - 1 ? `4px solid ${C.papierOmbre}` : 0 }}>
              <span style={{ fontSize: 48, whiteSpace: "nowrap", color: c.manque && p > 0.4 ? C.echarpe : C.encre }}>{c.nom}</span>
              {c.manque ? (
                <div style={{ position: "relative", width: 300, height: 72 }}>
                  <div style={{ position: "absolute", inset: 0, borderRadius: 20, border: `5px dashed ${C.ardoise}`, opacity: 1 - Math.min(1, p) }} />
                  <div style={{ position: "absolute", inset: 0, borderRadius: 20, background: C.echarpe, color: "#fff", fontSize: 44, lineHeight: "66px", textAlign: "center", transform: `scale(${p})` }}>{c.manque}</div>
                </div>
              ) : (
                <Coche p={p} taille={60} />
              )}
            </div>
          );
        })}
      </div>
    </Carte>
  );
};

export const VisuelVue: React.FC<{ v: Visuel; duree: number; reperes: number[] }> = ({ v, duree, reperes }) => {
  switch (v.type) {
    case "capture": return <Capture v={v} duree={duree} />;
    case "chiffre": return <Chiffre v={v} />;
    case "etapes": return <Etapes v={v} duree={duree} reperes={reperes} />;
    case "bulle": return <Bulle v={v} reperes={reperes} />;
    case "ecrans": return <Ecrans v={v} />;
    case "brief": return <Brief v={v} />;
    case "refus": return <Refus v={v} />;
    case "decalage": return <Decalage v={v} reperes={reperes} />;
    case "formulaire": return <Formulaire v={v} reperes={reperes} />;
    case "mac": return <Mac prix={v.prix} barre={false} />;
    case "sansmac": return <Mac prix={v.prix} barre />;
    case "trajet": return <Trajet v={v} reperes={reperes} />;
    case "tarifs": return <Tarifs v={v} reperes={reperes} />;
    case "profil": return <Profil v={v} reperes={reperes} />;
    case "code": return <Code v={v} duree={duree} />;
    case "liste": return <Liste v={v} reperes={reperes} />;
    case "abonnement": return <Abonnement v={v} />;
    // Dessinés seulement par le format « studio » : le contrôle refuse ces types ailleurs.
    case "examen":
    case "trio":
    case "achat":
    case "blocage":
    case "fiche":
    case "envoi":
    case "ordre": return null;
  }
};
