/** Les maquettes du format « studio » : des fenêtres sombres, un état clair par mot prononcé. */
import { createContext, type CSSProperties, type ReactNode, useContext } from "react";
import { Easing, Img, interpolate, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { GRAS, largeurTexte, MONO, TEXTE } from "./police";
import { LARGEUR } from "./theme";
import type { Picto, Visuel } from "./types";
import { VisuelVue } from "./Visuels";

type V<T extends Visuel["type"]> = Extract<Visuel, { type: T }>;
const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

export const S = {
  fond: "#070a14",
  carte: "#121829",
  carteHaut: "#1a2238",
  creux: "#0b101e",
  bord: "rgba(158,180,235,.17)",
  texte: "#f5f8ff",
  doux: "#93a1c4",
  papier: "#ffffff",
  encre: "#0a1022",
  rouge: "#ff5450",
  vert: "#2ed491",
  jaune: "#ffd02e",
  bleu: "#54a5ff",
} as const;

/** La hauteur disponible : plus grande dans le panneau que sous un grand titre. */
export const Hauteur = createContext(560);

/** La plus grande taille qui tient dans la largeur. */
export const tient = (t: string, max: number, largeur: number, police: string = GRAS) => Math.min(max, (max * largeur) / largeurTexte(t, max, police));

const useP = (depart: number, vif = false) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  return spring({ frame: f - Math.round(depart), fps, config: vif ? { damping: 12, stiffness: 210, mass: 0.7 } : { damping: 19, stiffness: 150, mass: 0.8 } });
};

const Fenetre: React.FC<{ children: ReactNode; style?: CSSProperties; bord?: string }> = ({ children, style, bord = S.bord }) => (
  <div style={{ background: `linear-gradient(${S.carteHaut}, ${S.carte} 45%)`, borderRadius: 34, boxShadow: `inset 0 0 0 3px ${bord}, 0 34px 70px rgba(0,0,0,.5)`, color: S.texte, fontFamily: GRAS, overflow: "hidden", ...style }}>{children}</div>
);

const Etiquette: React.FC<{ children: ReactNode; couleur?: string; style?: CSSProperties }> = ({ children, couleur = S.doux, style }) => (
  <div style={{ fontFamily: MONO, fontSize: 25, lineHeight: 1.2, letterSpacing: "0.13em", textTransform: "uppercase", whiteSpace: "nowrap", color: couleur, ...style }}>{children}</div>
);

const Etat: React.FC<{ p: number; faux?: boolean; taille?: number }> = ({ p, faux, taille = 58 }) => (
  <svg width={taille} height={taille} viewBox="0 0 48 48" style={{ flex: "none", overflow: "visible" }}>
    <circle cx={24} cy={24} r={21} fill="none" stroke={S.bord} strokeWidth={4} strokeDasharray="7 6" opacity={1 - Math.min(1, p)} />
    <g transform={`translate(24 24) scale(${p}) translate(-24 -24)`}>
      <circle cx={24} cy={24} r={23} fill={faux ? S.rouge : S.vert} />
      <path d={faux ? "M16 16L32 32M32 16L16 32" : "M13 25l8 8 14-17"} fill="none" stroke={S.encre} strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" />
    </g>
  </svg>
);

const TRACES: Record<Picto, ReactNode> = {
  bouclier: <path d="M48 12L80 24V46Q80 72 48 86 16 72 16 46V24ZM34 48L45 59 64 38" />,
  mail: <path d="M14 24H82Q86 24 86 28V68Q86 72 82 72H14Q10 72 10 68V28Q10 24 14 24ZM12 28L48 54 84 28" />,
  fiche: <path d="M24 10H60L76 26V82Q76 86 72 86H24Q20 86 20 82V14Q20 10 24 10ZM58 12V28H74M34 44H62M34 58H62M34 72H52" />,
  scan: <path d="M12 30V16Q12 12 16 12H30M66 12H80Q84 12 84 16V30M84 66V80Q84 84 80 84H66M30 84H16Q12 84 12 80V66M10 48H86" />,
  panier: <path d="M10 16H22L32 58H72L82 28H26M38 76A5 5 0 1 0 38 77M66 76A5 5 0 1 0 66 77" />,
  promesse: <path d="M14 38V58H28L62 76V20L28 38ZM74 36Q82 48 74 60M30 60L36 82H46L42 66" />,
  image: <path d="M16 16H80Q84 16 84 20V76Q84 80 80 80H16Q12 80 12 76V20Q12 16 16 16ZM14 70L36 46 52 62 64 52 82 70M62 36A6 6 0 1 0 62 37" />,
};
const Dessin: React.FC<{ nom: Picto; taille: number; couleur: string }> = ({ nom, taille, couleur }) => (
  <svg width={taille} height={taille} viewBox="0 0 96 96" fill="none" stroke={couleur} strokeWidth={6.5} strokeLinecap="round" strokeLinejoin="round" style={{ flex: "none" }}>{TRACES[nom]}</svg>
);

/** Une secousse courte, quand quelque chose tombe ou bloque. */
const secousse = (f: number, t: number, force = 1) => (f >= t && f < t + 12 ? Math.sin((f - t) * 2.3) * (t + 12 - f) * 0.9 * force : 0);

const Verdict: React.FC<{ p: number; children: ReactNode }> = ({ p, children }) => (
  <div style={{ display: "inline-flex", alignItems: "center", gap: 18, height: 74, padding: "0 34px 0 14px", borderRadius: 74, background: "#2a1220", boxShadow: `inset 0 0 0 4px ${S.rouge}`, color: S.texte, fontFamily: GRAS, fontSize: 38, whiteSpace: "nowrap", transform: `scale(${0.7 + 0.3 * p})`, opacity: Math.min(1, p * 1.6) }}>
    <Etat p={1} faux taille={48} />
    {children}
  </div>
);

const Examen: React.FC<{ v: V<"examen">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const h = useContext(Hauteur);
  const { fps } = useVideoConfig();
  const t = Math.round(r[r.length - 1] * fps);
  const coup = interpolate(f, [t - 4, t + 1], [0, 1], { ...fixe, easing: Easing.in(Easing.quad) });
  const refuse = f >= t + 1;
  const gauche = 330;
  const rang = (h - 44) / v.lignes.length;
  const taille = tient(v.tampon, 76, 258);
  return (
    <div style={{ transform: `translateX(${secousse(f, t + 1, 1.6)}px)` }}>
      <Fenetre bord={refuse ? S.rouge : S.bord} style={{ width: LARGEUR, height: h, display: "flex", position: "relative" }}>
        <div style={{ width: gauche, flex: "none", display: "grid", alignContent: "center", justifyItems: "center", gap: 14, borderRight: `3px solid ${S.bord}`, background: refuse ? "rgba(255,84,80,.08)" : undefined }}>
          <div style={{ width: 176, height: 176, borderRadius: 42, background: "linear-gradient(160deg, #6db4ff, #2667e0)", display: "grid", placeItems: "center", filter: refuse ? "saturate(.25) brightness(.7)" : undefined }}>
            <svg width={104} height={104} viewBox="0 0 96 96" fill="none" stroke="#fff" strokeWidth={9} strokeLinejoin="round" strokeLinecap="round"><path d="M20 20H42V42H20ZM54 20H76V42H54ZM20 54H42V76H20ZM65 54V76M54 65H76" /></svg>
          </div>
          <div style={{ fontSize: 48, lineHeight: 1.1 }}>{v.nom}</div>
          <Etiquette couleur={refuse ? S.rouge : S.jaune} style={{ fontSize: 23 }}>{refuse ? "● refusée" : "● en examen"}</Etiquette>
        </div>
        <div style={{ flex: 1, padding: "22px 40px" }}>{v.lignes.map((l, i) => <LigneExamen key={i} l={l} h={rang} t={r[i] * fps} derniere={i === v.lignes.length - 1} />)}</div>
        {coup > 0 && (
          <div style={{ position: "absolute", left: gauche / 2 + 4, top: h * 0.4, transform: `translate(-50%, -50%) rotate(-10deg) scale(${2.6 - 1.6 * coup})`, opacity: coup, fontFamily: GRAS, fontSize: taille, lineHeight: 1, color: S.rouge, background: S.papier, boxShadow: `inset 0 0 0 9px ${S.rouge}, 0 0 0 7px ${S.papier}, 0 24px 50px rgba(0,0,0,.6)`, borderRadius: 18, padding: "20px 26px 26px", whiteSpace: "nowrap" }}>{v.tampon}</div>
        )}
      </Fenetre>
    </div>
  );
};

const LigneExamen: React.FC<{ l: V<"examen">["lignes"][number]; h: number; t: number; derniere: boolean }> = ({ l, h, t, derniere }) => {
  const f = useCurrentFrame();
  const p = useP(t, true);
  const cercle = interpolate(f - t, [4, 16], [1, 0], fixe);
  return (
    <div style={{ position: "relative", height: h, display: "flex", alignItems: "center", justifyContent: "space-between", borderBottom: derniere ? 0 : `3px solid ${S.bord}` }}>
      <span style={{ fontSize: 48, whiteSpace: "nowrap", color: l.faux && p > 0.5 ? S.rouge : S.texte, opacity: 0.4 + 0.6 * Math.min(1, p) }}>{l.nom}</span>
      <Etat p={p} faux={l.faux} />
      {l.faux && f >= t && (
        <svg width="100%" height={h} viewBox="0 0 450 100" preserveAspectRatio="none" style={{ position: "absolute", left: -22, width: "calc(100% + 44px)", overflow: "visible" }} fill="none">
          <path d="M60 14C180-4 420-2 440 44 452 96 250 102 120 96 10 90-14 50 40 22 60 12 96 8 130 8" stroke={S.rouge} strokeWidth={7} strokeLinecap="round" pathLength={1} strokeDasharray="1 1" strokeDashoffset={cercle} />
        </svg>
      )}
    </div>
  );
};

const Tuile: React.FC<{ i: number; nom: string; picto: Picto; l: number; h: number }> = ({ i, nom, picto, l, h }) => {
  const p = useP(1 + i * 7, true);
  return (
    <div style={{ transform: `translateY(${(1 - p) * 120}px) rotate(${(1 - p) * (i - 1) * 9}deg)`, opacity: Math.min(1, p * 1.7) }}>
      <Fenetre style={{ width: l, height: h, padding: "24px 26px", display: "grid", gridTemplateRows: "auto 1fr auto", boxSizing: "border-box" }}>
        <div style={{ width: 58, height: 58, borderRadius: 58, background: S.papier, color: S.encre, fontSize: 38, lineHeight: "56px", textAlign: "center" }}>{i + 1}</div>
        <div style={{ display: "grid", placeItems: "center" }}><Dessin nom={picto} taille={132} couleur={S.rouge} /></div>
        <div style={{ fontSize: tient(nom, 46, l - 56), lineHeight: 1.1, textAlign: "center", whiteSpace: "nowrap" }}>{nom}</div>
      </Fenetre>
    </div>
  );
};

const Trio: React.FC<{ v: V<"trio"> }> = ({ v }) => {
  const h = useContext(Hauteur);
  const l = (LARGEUR - 24 * (v.items.length - 1)) / v.items.length;
  return <div style={{ display: "flex", gap: 24 }}>{v.items.map((x, i) => <Tuile key={i} i={i} {...x} l={l} h={Math.min(h, 400)} />)}</div>;
};

const Volet: React.FC<{ titre: string; texte: string; picto: Picto; faux?: boolean; p: number; l: number }> = ({ titre, texte, picto, faux, p, l }) => {
  const visible = Math.min(1, p);
  const teinte = faux ? S.rouge : S.vert;
  return (
    <Fenetre bord={faux ? (visible > 0.4 ? S.rouge : S.bord) : S.bord} style={{ width: l, height: 372, display: "grid", gridTemplateRows: "auto 1fr auto", justifyItems: "center", padding: "26px 18px 30px", boxSizing: "border-box", background: faux && visible > 0.4 ? "linear-gradient(#35141f, #1c1424 60%)" : undefined }}>
      <Etiquette style={{ fontSize: tient(titre.toUpperCase(), 24, l - 90, MONO) }}>{titre}</Etiquette>
      <div style={{ position: "relative", display: "grid", placeItems: "center" }}>
        <div style={{ width: 164, height: 164, borderRadius: 164, background: S.creux, display: "grid", placeItems: "center", opacity: 0.35 + 0.65 * visible }}><Dessin nom={picto} taille={92} couleur={visible > 0.4 ? S.texte : S.doux} /></div>
        <div style={{ position: "absolute", right: 34, bottom: 22 }}><Etat p={p} faux={faux} taille={62} /></div>
      </div>
      <div style={{ position: "relative", height: 56, display: "grid", placeItems: "center", fontSize: tient(texte, 50, l - 50), lineHeight: 1.1, whiteSpace: "nowrap", color: teinte }}>
        <span style={{ gridArea: "1/1", opacity: visible }}>{texte}</span>
        <span style={{ gridArea: "1/1", width: 170, height: 20, borderRadius: 20, background: S.bord, opacity: 1 - visible }} />
      </div>
    </Fenetre>
  );
};

const Decalage: React.FC<{ v: V<"decalage">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = Math.round((v.vrai.des ? r[0] : 0.8) * fps);
  const [a, b, signe, verdict] = [useP(4, true), useP(t, true), useP(t + 3, true), useP(t + 11, true)];
  const l = 366;
  return (
    <div style={{ display: "grid", justifyItems: "center", gap: 30, transform: `translateX(${secousse(f, t + 3)}px)` }}>
      <div style={{ position: "relative", display: "flex", gap: 40 }}>
        <Volet {...v.dit} picto={v.dit.picto ?? "fiche"} p={a} l={l} />
        <Volet {...v.vrai} picto={v.vrai.picto ?? "fiche"} faux p={b} l={l} />
        <div style={{ position: "absolute", left: "50%", top: 168, width: 96, height: 96, marginLeft: -48, borderRadius: 96, background: S.papier, transform: `scale(${signe}) rotate(${(1 - signe) * -90}deg)`, display: "grid", placeItems: "center", boxShadow: "0 14px 34px rgba(0,0,0,.6)" }}>
          <svg width={56} height={56} viewBox="0 0 48 48" stroke={S.encre} strokeWidth={7} strokeLinecap="round"><path d="M8 17H40M8 31H40M32 5L16 43" /></svg>
        </div>
      </div>
      <Verdict p={verdict}>Motif de rejet</Verdict>
    </div>
  );
};

const Champ: React.FC<{ c: V<"formulaire">["champs"][number]; t: number; h: number }> = ({ c, t, h }) => {
  const p = useP(t, true);
  const manque = c.manque && p > 0.4;
  return (
    <div style={{ height: h, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 30 }}>
      <span style={{ fontSize: 50, whiteSpace: "nowrap", color: manque ? S.rouge : S.texte }}>{c.nom}</span>
      {c.manque ? (
        <div style={{ width: 396, height: h - 26, borderRadius: 24, display: "flex", alignItems: "center", justifyContent: "center", gap: 20, border: `4px dashed ${manque ? S.rouge : S.doux}`, background: manque ? "rgba(255,84,80,.14)" : S.creux, transform: `scale(${1 + 0.07 * Math.sin(Math.min(1, p) * Math.PI)})`, boxSizing: "border-box" }}>
          <Dessin nom="image" taille={62} couleur={manque ? S.rouge : S.doux} />
          <span style={{ fontSize: 46, whiteSpace: "nowrap", color: S.rouge, display: manque ? undefined : "none" }}>{c.manque}</span>
        </div>
      ) : (
        <Etat p={p} taille={64} />
      )}
    </div>
  );
};

const Formulaire: React.FC<{ v: V<"formulaire">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const quand = (i: number) => (v.champs[i].des ? Math.round(r[i] * fps) : 6 + i * 8);
  const trou = v.champs.findIndex((c) => c.manque);
  const verdict = useP(trou < 0 ? 1e6 : quand(trou) + 12, true);
  return (
    <div style={{ display: "grid", justifyItems: "center", gap: 28, transform: `translateX(${trou < 0 ? 0 : secousse(f, quand(trou) + 3)}px)` }}>
      <Fenetre style={{ width: 780 }}>
        <div style={{ height: 92, padding: "0 38px", display: "flex", alignItems: "center", justifyContent: "space-between", background: S.creux }}>
          <span style={{ fontSize: 42 }}>{v.titre}</span>
          {v.titre !== "App Store Connect" && <Etiquette style={{ fontSize: 21 }}>App Store Connect</Etiquette>}
        </div>
        <div style={{ padding: "6px 38px 10px" }}>
          {v.champs.map((c, i) => <div key={i} style={{ borderTop: i ? `3px solid ${S.bord}` : 0 }}><Champ c={c} t={quand(i)} h={trou < 0 ? 122 : c.manque ? 118 : 90} /></div>)}
        </div>
      </Fenetre>
      {trou >= 0 && <Verdict p={verdict}>Motif de rejet</Verdict>}
    </div>
  );
};

const Code: React.FC<{ v: V<"code">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const total = v.lignes.reduce((n, l) => n + l.length, 0);
  let reste = Math.round(interpolate(f, [4, Math.max(16, Math.min(duree * 0.72, 62))], [0, total], fixe));
  const taille = Math.min(44, ...v.lignes.map((l) => tient(l, 44, 690, MONO)));
  return (
    <Fenetre style={{ width: 790 }}>
      <div style={{ height: 80, padding: "0 34px", display: "flex", alignItems: "center", gap: 13, background: S.creux }}>
        {[S.rouge, S.jaune, S.vert].map((c) => <span key={c} style={{ width: 20, height: 20, borderRadius: 20, background: c }} />)}
        <Etiquette style={{ marginLeft: 16, letterSpacing: "0.04em", textTransform: "none", fontSize: 27 }}>{v.fichier}</Etiquette>
      </div>
      <div style={{ fontFamily: MONO, fontSize: taille, lineHeight: 1.62, padding: "26px 44px 34px" }}>
        {v.lignes.map((l, i) => {
          const vu = l.slice(0, Math.max(0, reste));
          const curseur = reste > 0 && reste <= l.length;
          reste -= l.length;
          const [cle, ...suite] = vu.split(" : ");
          return (
            <div key={i} style={{ whiteSpace: "pre", height: taille * 1.62, color: l.startsWith("#") ? S.doux : S.texte }}>
              {suite.length ? <><span style={{ color: S.bleu }}>{cle}</span> : {suite.join(" : ")}</> : vu}
              {curseur && <span style={{ display: "inline-block", width: taille * 0.55, height: taille * 1.1, background: S.jaune, verticalAlign: "text-bottom" }} />}
            </div>
          );
        })}
      </div>
    </Fenetre>
  );
};

const Etapes: React.FC<{ v: V<"etapes">; duree: number; r: number[] }> = ({ v, duree, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const quand = (i: number) => (v.etapes[i].des ? Math.round(r[i] * fps) : 6 + (i * Math.max(12, duree * 0.62)) / v.etapes.length);
  const n = v.etapes.length;
  const faits = v.etapes.filter((_, i) => f >= quand(i) + 2).length;
  const tour = v.etapes.reduce((s, _, i) => s + interpolate(f, [quand(i), quand(i) + 9], [0, 1 / n], { ...fixe, easing: Easing.out(Easing.quad) }), 0);
  const fini = faits === n;
  return (
    <Fenetre bord={fini ? S.vert : S.bord} style={{ width: 790 }}>
      <div style={{ height: 134, padding: "0 38px", display: "flex", alignItems: "center", justifyContent: "space-between", background: S.creux }}>
        <div>
          <div style={{ fontSize: 48, lineHeight: 1.15 }}>{v.titre}</div>
          {v.sousTitre && <Etiquette style={{ fontSize: 23, letterSpacing: "0.06em", textTransform: "none", marginTop: 4 }}>{v.sousTitre}</Etiquette>}
        </div>
        <div style={{ position: "relative", width: 98, height: 98 }}>
          <svg width={98} height={98} viewBox="0 0 98 98" fill="none" strokeWidth={11} strokeLinecap="round" transform="rotate(-90)">
            <circle cx={49} cy={49} r={42} stroke={S.bord} />
            {tour > 0.01 && <circle cx={49} cy={49} r={42} stroke={S.vert} pathLength={1} strokeDasharray={`${tour} 1`} />}
          </svg>
          <div style={{ position: "absolute", inset: 0, display: "grid", placeItems: "center", fontSize: 34, color: fini ? S.vert : S.texte }}>{faits}/{n}</div>
        </div>
      </div>
      <div style={{ padding: "4px 38px 8px" }}>{v.etapes.map((e, i) => <LigneEtape key={i} nom={e.nom} t={quand(i)} premiere={!i} h={Math.min(100, 392 / n)} />)}</div>
    </Fenetre>
  );
};
const LigneEtape: React.FC<{ nom: string; t: number; premiere: boolean; h: number }> = ({ nom, t, premiere, h }) => {
  const p = useP(t, true);
  return (
    <div style={{ height: h, display: "flex", alignItems: "center", justifyContent: "space-between", borderTop: premiere ? 0 : `3px solid ${S.bord}` }}>
      <span style={{ fontSize: 46, whiteSpace: "nowrap", opacity: 0.4 + 0.6 * Math.min(1, p) }}>{nom}</span>
      <Etat p={p} taille={60} />
    </div>
  );
};

const Capture: React.FC<{ v: V<"capture">; duree: number }> = ({ v, duree }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const h = useContext(Hauteur);
  const p = useP(1);
  const z = v.zoom ?? { x: 50, y: 50, echelle: 1.05 };
  const e = interpolate(f, [6, Math.max(20, duree)], [1, z.echelle], { ...fixe, easing: Easing.inOut(Easing.quad) });
  const src = staticFile(`captures/${v.fichier}`);
  if (v.cadre === "decoupe") {
    return <Img src={src} style={{ height: h * 1.42, alignSelf: "start", marginTop: 26, transform: `translateY(${(1 - p) * 260}px) rotate(${(1 - p) * 5}deg) scale(${e})`, transformOrigin: `${z.x}% ${z.y}%`, filter: "drop-shadow(0 30px 50px rgba(0,0,0,.6))" }} />;
  }
  const plein = { display: "block", width: "100%", transform: `scale(${e})`, transformOrigin: `${z.x}% ${z.y}%` } as const;
  return (
    <div style={{ transform: `translateY(${(1 - p) * 70}px)` }}>
      <Fenetre style={{ width: 800, background: v.fond ?? "#fff" }}>
        <div style={{ position: "relative", zIndex: 1, height: 64, padding: "0 28px", display: "flex", alignItems: "center", gap: 12, background: S.creux }}>
          {[S.rouge, S.jaune, S.vert].map((c) => <span key={c} style={{ width: 17, height: 17, borderRadius: 17, background: c }} />)}
          <span style={{ marginLeft: 14, flex: 1, height: 38, borderRadius: 38, background: S.carteHaut, display: "grid", placeItems: "center", fontFamily: TEXTE, fontSize: 25, color: S.doux }}>{v.fond ? "App Store" : "decolle-cours.netlify.app"}</span>
          <span style={{ width: 75 }} />
        </div>
        {/\.(mp4|webm|mov)$/i.test(v.fichier) ? (
          <OffthreadVideo src={src} muted startFrom={Math.round((v.debut ?? 0) * fps)} playbackRate={v.vitesse ?? 1} style={plein} />
        ) : (
          <Img src={src} style={plein} />
        )}
      </Fenetre>
    </div>
  );
};

const Profil: React.FC<{ v: V<"profil">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = useP(1);
  const t = v.ecrit ? r[0] * fps : 8;
  const ecrit = interpolate(f - t, [0, 16], [0, 1], fixe);
  const halo = useP(t + 16, true);
  const l = 640;
  return (
    <div style={{ alignSelf: "end", transform: `translateY(${(1 - p) * 200}px)` }}>
      <div style={{ width: l, height: 536, borderRadius: "70px 70px 0 0", background: S.creux, boxShadow: `inset 0 0 0 4px #3a4766, inset 0 0 0 14px #05070e, 0 -20px 80px rgba(0,0,0,.45)`, padding: "40px 46px 0", boxSizing: "border-box", display: "grid", justifyItems: "center", alignContent: "start", gap: 18, fontFamily: GRAS, color: S.texte }}>
        <div style={{ width: 150, height: 34, borderRadius: 34, background: "#000" }} />
        <div style={{ width: 146, height: 146, borderRadius: 146, background: "linear-gradient(#8ac7ff, #4c96ee)", display: "grid", placeItems: "center", marginTop: 4 }}><Img src={staticFile("mascotte/salut.png")} style={{ width: 126 }} /></div>
        <div style={{ fontSize: 48, lineHeight: 1 }}>@{v.compte}</div>
        <div style={{ fontFamily: TEXTE, fontSize: 34, color: S.doux, lineHeight: 1.1 }}>Cours gratuit :</div>
        <div style={{ position: "relative", height: 82, minWidth: 500, padding: "0 26px", display: "grid", placeItems: "center", borderRadius: 24, background: S.jaune, color: S.encre, fontSize: tient(v.adresse, 42, l - 160), whiteSpace: "nowrap", transform: `scale(${1 + 0.07 * Math.sin(Math.min(1, halo) * Math.PI)})` }}>
          <span>{v.adresse.slice(0, Math.round(v.adresse.length * ecrit))}<span style={{ opacity: 0 }}>{v.adresse.slice(Math.round(v.adresse.length * ecrit))}</span></span>
        </div>
      </div>
    </div>
  );
};

const Carte: React.FC<{ texte: string; signe: "plus" | "moins" | "point"; t: number; i: number; l: number; h: number }> = ({ texte, signe, t, i, l, h }) => {
  const entree = useP(1 + i * 5, true);
  const p = useP(t);
  const angle = 180 * (1 - p);
  const teinte = signe === "plus" ? S.vert : signe === "moins" ? S.rouge : S.jaune;
  const face: CSSProperties = { position: "absolute", inset: 0, backfaceVisibility: "hidden", borderRadius: 34, display: "grid", placeItems: "center", alignContent: "center", gap: 26, fontFamily: GRAS };
  return (
    <div style={{ width: l, height: h, perspective: 1400, transform: `translateY(${(1 - entree) * 110}px)`, opacity: Math.min(1, entree * 1.7) }}>
      <div style={{ position: "relative", width: l, height: h, transformStyle: "preserve-3d", transform: `rotateY(${angle}deg)` }}>
        <div style={{ ...face, background: `linear-gradient(${S.carteHaut}, ${S.carte})`, boxShadow: `inset 0 0 0 5px ${teinte}, 0 30px 60px rgba(0,0,0,.5)`, color: S.texte }}>
          {signe === "point" ? <span style={{ fontSize: 150, lineHeight: 0.9, color: teinte }}>?</span> : <Etat p={1} faux={signe === "moins"} taille={150} />}
          <span style={{ fontSize: tient(texte.replace(/\s*\?$/, ""), 62, l - 60), lineHeight: 1.1, whiteSpace: "nowrap" }}>{signe === "point" ? texte.replace(/\s*\?$/, "") : texte}</span>
        </div>
        <div style={{ ...face, transform: "rotateY(180deg)", background: `repeating-linear-gradient(45deg, ${S.carte} 0 22px, ${S.carteHaut} 22px 44px)`, boxShadow: `inset 0 0 0 4px ${S.bord}` }}>
          <Img src={staticFile("mascotte/salut.png")} style={{ width: l * 0.5, opacity: 0.35, filter: "grayscale(1)" }} />
        </div>
      </div>
    </div>
  );
};
const Liste: React.FC<{ v: V<"liste">; r: number[] }> = ({ v, r }) => {
  const { fps } = useVideoConfig();
  const place = useContext(Hauteur);
  // Dans le panneau, les cartes gardent la même marge que les fenêtres.
  const l = ((place > 500 ? 780 : LARGEUR) - 28) / 2;
  return <div style={{ display: "flex", gap: 28 }}>{v.items.map((x, i) => <Carte key={i} {...x} i={i} l={l} h={Math.min(place, 440)} t={x.des ? r[i] * fps : 6 + i * 6} />)}</div>;
};

const Choix: React.FC<{ x: V<"tarifs">["items"][number]; t: number; i: number }> = ({ x, t, i }) => {
  const f = useCurrentFrame();
  const entree = useP(2 + i * 6, true);
  const p = interpolate(f - t, [0, 10], [0, 1], { ...fixe, easing: Easing.out(Easing.quad) });
  const saut = useP(t + 5, true);
  const actif = p > 0.5;
  return (
    <div style={{ transform: `translateX(${(1 - entree) * 160}px)`, opacity: Math.min(1, entree * 1.6) }}>
      <Fenetre bord={actif ? S.jaune : S.bord} style={{ width: 790, height: 216, position: "relative", display: "flex", alignItems: "center", padding: "0 30px 0 40px", boxSizing: "border-box" }}>
        <div style={{ width: 268, flex: "none" }}>
          <div style={{ fontSize: 58, lineHeight: 1.1, whiteSpace: "nowrap" }}>{x.nom}</div>
          {x.note && <Etiquette style={{ fontSize: 23, letterSpacing: "0.02em", textTransform: "none", marginTop: 6 }}>{x.note}</Etiquette>}
        </div>
        <svg width={104} height={50} viewBox="0 0 104 50" fill="none" strokeWidth={9} strokeLinecap="round" strokeLinejoin="round" style={{ flex: "none" }}>
          <path d="M6 25H92M72 7L94 25 72 43" stroke={S.bord} />
          <path d="M6 25H92" stroke={S.jaune} pathLength={1} strokeDasharray="1 1" strokeDashoffset={1 - p} opacity={p > 0 ? 1 : 0} />
          <path d="M72 7L94 25 72 43" stroke={S.jaune} opacity={p > 0.85 ? 1 : 0} />
        </svg>
        <div style={{ flex: 1, marginLeft: 24, height: 126, borderRadius: 26, display: "grid", placeItems: "center", background: actif ? S.jaune : S.creux, color: actif ? S.encre : S.doux, transform: `scale(${actif ? 0.9 + 0.1 * saut : 0.94})`, fontSize: tient(x.prix, 50, 300), whiteSpace: "nowrap" }}>{actif ? x.prix : "?"}</div>
      </Fenetre>
    </div>
  );
};
const Tarifs: React.FC<{ v: V<"tarifs">; r: number[] }> = ({ v, r }) => {
  const { fps } = useVideoConfig();
  return <div style={{ display: "grid", gap: 26 }}>{v.items.map((x, i) => <Choix key={i} x={x} i={i} t={x.des ? r[i] * fps : 10 + i * 10} />)}</div>;
};

/** Le doigt qui appuie : p va de 0 (loin) à 1 (posé). */
const Doigt: React.FC<{ x: number; y: number; p: number; appui: number }> = ({ x, y, p, appui }) => (
  <svg width={130} height={150} viewBox="0 0 96 110" style={{ position: "absolute", left: x + (1 - p) * 190, top: y + (1 - p) * 230, opacity: Math.min(1, p * 2), transform: `scale(${1 - 0.12 * appui})`, transformOrigin: "30% 0", filter: "drop-shadow(0 12px 16px rgba(0,0,0,.55))" }}>
    <path d="M24 10Q34 2 42 12V44Q50 38 57 45 66 41 71 50 82 48 84 60V78Q82 104 56 104H46Q32 104 24 90L8 64Q6 52 18 54L24 60Z" fill="#fff" stroke={S.encre} strokeWidth={5} strokeLinejoin="round" />
  </svg>
);

const Achat: React.FC<{ v: V<"achat">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const h = useContext(Hauteur);
  const { fps } = useVideoConfig();
  const [des, clic, fin] = r.map((x) => Math.round(x * fps));
  const coup = interpolate(f - des, [0, 4, 9, 15], [0, 1, -0.3, 0], fixe);
  const doigt = interpolate(f, [clic - 14, clic], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
  const appui = interpolate(f, [clic, clic + 3, clic + 8], [0, 1, 0], fixe);
  const ok = useP(fin, true);
  const paye = f >= fin;
  return (
    <Fenetre bord={paye ? S.vert : S.bord} style={{ width: LARGEUR, height: h, position: "relative", padding: "0 44px", boxSizing: "border-box", display: "grid", alignContent: "center", gap: 34 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 32 }}>
        <Img src={staticFile(`captures/${v.icone}`)} style={{ width: 158, height: 158, borderRadius: 36, boxShadow: `0 0 0 3px ${S.bord}` }} />
        <div>
          <div style={{ fontSize: 70, lineHeight: 1.05 }}>{v.nom}</div>
          <div style={{ fontFamily: TEXTE, fontSize: 38, color: S.doux, marginTop: 6 }}>{v.detail}</div>
        </div>
      </div>
      <div style={{ height: 150, borderRadius: 38, background: paye ? S.vert : S.jaune, color: S.encre, display: "flex", alignItems: "center", justifyContent: "center", gap: 24, fontSize: 88, lineHeight: 1, transform: `scale(${1 + 0.06 * coup - 0.05 * appui + (paye ? 0.05 * Math.sin(Math.min(1, ok) * Math.PI) : 0)})` }}>
        {paye && <svg width={82} height={82} viewBox="0 0 48 48" fill="none" stroke={S.encre} strokeWidth={7} strokeLinecap="round" strokeLinejoin="round" style={{ transform: `scale(${ok})` }}><path d="M9 26l10 10 20-24" /></svg>}
        {paye ? v.resultat : v.prix}
      </div>
      {!paye && f > clic - 14 && <Doigt x={650} y={h - 108} p={doigt} appui={appui} />}
    </Fenetre>
  );
};

const Abonnement: React.FC<{ v: V<"abonnement"> }> = ({ v }) => {
  const f = useCurrentFrame();
  const h = useContext(Hauteur);
  const p = useP(0, true);
  const doigt = interpolate(f, [6, 20], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
  const appui = interpolate(f, [20, 23, 28], [0, 1, 0], fixe);
  const pouls = f > 28 ? 1 + 0.022 * Math.sin((f - 28) / 3.4) : 1;
  const onde = interpolate(f, [22, 40], [0, 1], fixe);
  return (
    <Fenetre style={{ width: LARGEUR, height: Math.min(h, 430), position: "relative", padding: "0 44px", boxSizing: "border-box", display: "grid", alignContent: "center", gap: 36, transform: `translateY(${(1 - p) * 90}px)` }}>
      <div style={{ display: "flex", alignItems: "center", gap: 30 }}>
        <div style={{ width: 138, height: 138, borderRadius: 138, background: "linear-gradient(#8ac7ff, #4c96ee)", display: "grid", placeItems: "center" }}><Img src={staticFile("mascotte/salut.png")} style={{ width: 118 }} /></div>
        <div>
          <div style={{ fontSize: 58, lineHeight: 1.05 }}>@usine.apps.ia</div>
          <div style={{ fontFamily: TEXTE, fontSize: 36, color: S.doux, marginTop: 6 }}>Une vidéo par jour</div>
        </div>
      </div>
      <div style={{ position: "relative", transform: `scale(${pouls - 0.05 * appui})` }}>
        <div style={{ position: "absolute", inset: -40 * onde, borderRadius: 38 + 40 * onde, border: `7px solid ${S.rouge}`, opacity: onde > 0 ? 1 - onde : 0 }} />
        <div style={{ height: 150, borderRadius: 38, background: S.rouge, color: "#fff", display: "grid", placeItems: "center", fontSize: 84, lineHeight: 1 }}>{v.bouton}</div>
      </div>
      <Doigt x={668} y={Math.min(h, 430) - 104} p={doigt} appui={appui} />
    </Fenetre>
  );
};

export const VisuelStudio: React.FC<{ v: Visuel; duree: number; reperes: number[] }> = ({ v, duree, reperes }) => {
  switch (v.type) {
    case "examen": return <Examen v={v} r={reperes} />;
    case "trio": return <Trio v={v} />;
    case "achat": return <Achat v={v} r={reperes} />;
    case "decalage": return <Decalage v={v} r={reperes} />;
    case "formulaire": return <Formulaire v={v} r={reperes} />;
    case "code": return <Code v={v} duree={duree} />;
    case "etapes": return <Etapes v={v} duree={duree} r={reperes} />;
    case "capture": return <Capture v={v} duree={duree} />;
    case "profil": return <Profil v={v} r={reperes} />;
    case "liste": return <Liste v={v} r={reperes} />;
    case "tarifs": return <Tarifs v={v} r={reperes} />;
    case "abonnement": return <Abonnement v={v} />;
    // Les autres visuels gardent leur dessin en papier.
    default: return <VisuelVue v={v} duree={duree} reperes={reperes} />;
  }
};
