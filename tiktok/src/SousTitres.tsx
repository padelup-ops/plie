import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { largeurTexte, TITRE } from "./police";
import type { Ligne } from "./texte";
import { C, CENTRE_X, LARGEUR, SOUS_TITRES } from "./theme";

/** Quelques mots à la fois sur une bande de papier ; le mot prononcé est surligné en jaune. */
export const SousTitres: React.FC<{ lignes: Ligne[] }> = ({ lignes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = f / fps;
  const ligne = lignes.find((l) => t >= l.debut && t < l.fin);
  if (!ligne) return null;
  const actif = ligne.mots.reduce((n, m, i) => (t >= m.debut - 0.02 ? i : n), 0);
  const phrase = ligne.mots.map((m) => m.texte).join(" ");
  const taille = Math.min(70, (70 * (LARGEUR - 90)) / (largeurTexte(phrase, 70) + ligne.mots.length * 22));
  const arrivee = interpolate(t - ligne.debut, [0, 0.1], [0, 1], { extrapolateRight: "clamp" });
  return (
    <AbsoluteFill>
      <div style={{ position: "absolute", left: CENTRE_X - LARGEUR / 2, width: LARGEUR, top: SOUS_TITRES.y, height: SOUS_TITRES.h, display: "grid", placeItems: "center" }}>
        <div
          style={{
            display: "flex", gap: taille * 0.02, padding: "16px 22px 20px", background: C.papier, border: `7px solid ${C.ardoise}`, borderRadius: 34,
            boxShadow: "0 10px 0 rgba(58,92,150,.28)", fontFamily: TITRE, fontSize: taille, lineHeight: 1.2, color: C.encre, whiteSpace: "nowrap",
            transform: `translateY(${(1 - arrivee) * 14}px) scale(${0.96 + 0.04 * arrivee})`,
          }}
        >
          {ligne.mots.map((m, i) => {
            const p = i === actif ? spring({ frame: f - Math.round(m.debut * fps) + 1, fps, config: { damping: 13, stiffness: 260 } }) : 0;
            return (
              <span key={i} style={{ position: "relative", padding: "2px 11px" }}>
                {i === actif && <span style={{ position: "absolute", inset: 0, borderRadius: 18, background: C.soleil, transform: `scale(${0.8 + 0.2 * p})` }} />}
                <span style={{ position: "relative" }}>{m.texte}</span>
              </span>
            );
          })}
        </div>
      </div>
    </AbsoluteFill>
  );
};
