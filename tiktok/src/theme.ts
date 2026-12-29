export const VIDEO = { width: 1080, height: 1920, fps: 30 } as const;

/**
 * Zones sûres TikTok. En haut : les onglets et la recherche. En bas : le pseudo, la description et la musique.
 * Mesuré sur un iPhone Duo en écran partagé, le cas le plus serré : TikTok remplit la largeur et rogne 267 px en
 * haut et en bas. La barre de recherche descend alors à 396, et le pseudo commence à 1439.
 * À droite : les boutons J'aime, Commenter, Partager. Aucun texte n'en sort ; le décor et la mascotte, oui.
 */
export const SUR = { haut: 395, bas: 540, gauche: 70, droite: 150 } as const;
export const LARGEUR = VIDEO.width - SUR.gauche - SUR.droite;
/** Milieu de la zone sûre : c'est là qu'on centre, pas au milieu de l'écran. */
export const CENTRE_X = SUR.gauche + LARGEUR / 2;
/** Bande des sous-titres, posée sur le bas de la zone sûre. */
export const SOUS_TITRES = { y: VIDEO.height - SUR.bas - 160, h: 160 } as const;

/** Les couleurs viennent de la mascotte (papier, contour ardoise, écharpe) et du site (encre, soleil). */
export const C = {
  ciel: "#8ac7ff",
  cielHaut: "#62b0fb",
  cielBas: "#c6e5ff",
  papier: "#ffffff",
  papierOmbre: "#e4ecf8",
  ardoise: "#7a93c6",
  encre: "#0d2145",
  encreDouce: "#47587a",
  echarpe: "#e0322f",
  echarpeSombre: "#9c1620",
  soleil: "#ffd02e",
  soleilSombre: "#c99a00",
  pointille: "#1f87e5",
  vert: "#149a74",
} as const;
