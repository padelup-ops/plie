/** Ce que toutes les maquettes du format « studio » partagent : les couleurs, la fenêtre, les pictos, les ressorts. */
import { createContext, type CSSProperties, type ReactNode } from "react";
import { spring, useCurrentFrame, useVideoConfig } from "remotion";
import { GRAS, largeurTexte, MONO } from "./police";
import type { Picto } from "./types";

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

export const useP = (depart: number, vif = false) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  return spring({ frame: f - Math.round(depart), fps, config: vif ? { damping: 12, stiffness: 210, mass: 0.7 } : { damping: 19, stiffness: 150, mass: 0.8 } });
};

export const Fenetre: React.FC<{ children: ReactNode; style?: CSSProperties; bord?: string }> = ({ children, style, bord = S.bord }) => (
  <div style={{ background: `linear-gradient(${S.carteHaut}, ${S.carte} 45%)`, borderRadius: 34, boxShadow: `inset 0 0 0 3px ${bord}, 0 34px 70px rgba(0,0,0,.5)`, color: S.texte, fontFamily: GRAS, overflow: "hidden", ...style }}>{children}</div>
);

export const Etiquette: React.FC<{ children: ReactNode; couleur?: string; style?: CSSProperties }> = ({ children, couleur = S.doux, style }) => (
  <div style={{ fontFamily: MONO, fontSize: 25, lineHeight: 1.2, letterSpacing: "0.13em", textTransform: "uppercase", whiteSpace: "nowrap", color: couleur, ...style }}>{children}</div>
);

export const Etat: React.FC<{ p: number; faux?: boolean; taille?: number }> = ({ p, faux, taille = 58 }) => (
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
  app: <path d="M30 12H66Q84 12 84 30V66Q84 84 66 84H30Q12 84 12 66V30Q12 12 30 12ZM32 62L48 32 64 62M38 52H58" />,
  piece: <path d="M48 12A36 36 0 1 0 48.1 12M61 35Q42 24 37 48 42 72 61 61M29 43H52M29 53H52" />,
  courbe: <path d="M12 12V84H84M26 66L44 46 56 56 80 26M62 26H80V44" />,
  code: <path d="M32 26L10 48 32 70M64 26L86 48 64 70M56 16L40 80" />,
  branche: <path d="M28 20A8 8 0 1 0 28.1 20M28 60A8 8 0 1 0 28.1 60M68 20A8 8 0 1 0 68.1 20M28 36V60M68 36Q68 52 44 54 28 56 28 60" />,
  voix: <path d="M48 10Q60 10 60 24V46Q60 60 48 60 36 60 36 46V24Q36 10 48 10ZM22 44Q22 72 48 72 74 72 74 44M48 72V88M34 88H62" />,
  outil: <path d="M60 14Q44 18 46 36L14 68Q12 82 28 82L60 50Q78 52 82 36L70 44 56 40 52 26Z" />,
  ampoule: <path d="M36 66Q20 54 20 38 22 12 48 12 74 12 76 38 76 54 60 66V74H36ZM38 86H58" />,
  boutique: <path d="M16 36H80V80Q80 84 76 84H20Q16 84 16 80ZM16 36L24 14H72L80 36M32 36Q32 50 48 50 64 50 64 36" />,
  image: <path d="M16 16H80Q84 16 84 20V76Q84 80 80 80H16Q12 80 12 76V20Q12 16 16 16ZM14 70L36 46 52 62 64 52 82 70M62 36A6 6 0 1 0 62 37" />,
};
export const Dessin: React.FC<{ nom: Picto; taille: number; couleur: string }> = ({ nom, taille, couleur }) => (
  <svg width={taille} height={taille} viewBox="0 0 96 96" fill="none" stroke={couleur} strokeWidth={6.5} strokeLinecap="round" strokeLinejoin="round" style={{ flex: "none" }}>{TRACES[nom]}</svg>
);

/** Une secousse courte, quand quelque chose tombe ou bloque. */
export const secousse = (f: number, t: number, force = 1) => (f >= t && f < t + 12 ? Math.sin((f - t) * 2.3) * (t + 12 - f) * 0.9 * force : 0);
