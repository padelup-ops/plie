/** Le papier découpé : le même bord blanc et le même contour ardoise que la mascotte. */
import type { CSSProperties, ReactNode } from "react";
import { type Bout, ESPACE, TITRE } from "./police";
import { C } from "./theme";

export const TexteDecoupe: React.FC<{ lignes: Bout[][]; taille: number; interligne?: number }> = ({ lignes, taille, interligne = 1.08 }) => {
  const bord = Math.max(16, taille * 0.17);
  const couche = (z: number, style: CSSProperties, couleurs: boolean) => (
    <div style={{ gridArea: "1/1", position: "relative", zIndex: z, ...style }}>
      {lignes.map((l, i) => (
        <div key={i} style={{ whiteSpace: "pre" }}>
          {l.map((m, k) => (
            <span key={k} style={couleurs ? { color: m.fort ? C.echarpe : C.encre } : undefined}>
              {m.t + (k < l.length - 1 ? " " : "")}
            </span>
          ))}
        </div>
      ))}
    </div>
  );
  const trait = (couleur: string, w: number): CSSProperties => ({
    color: couleur,
    WebkitTextStroke: `${w}px ${couleur}`,
    strokeLinejoin: "round",
  });
  return (
    <div style={{ display: "grid", fontFamily: TITRE, fontSize: taille, lineHeight: interligne, textAlign: "center", letterSpacing: "-0.01em", wordSpacing: `${ESPACE}em` }}>
      {couche(0, { ...trait(C.ardoise, bord + 12), transform: `translateY(${taille * 0.045}px)` }, false)}
      {couche(1, trait(C.papier, bord), false)}
      {couche(2, {}, true)}
    </div>
  );
};

export const Carte: React.FC<{ children: ReactNode; style?: CSSProperties }> = ({ children, style }) => (
  <div
    style={{
      background: C.papier,
      border: `7px solid ${C.ardoise}`,
      borderRadius: 44,
      boxShadow: `inset 0 0 0 8px ${C.papier}, 0 14px 0 rgba(58,92,150,.28)`,
      color: C.encre,
      fontFamily: TITRE,
      overflow: "hidden",
      ...style,
    }}
  >
    {children}
  </div>
);
