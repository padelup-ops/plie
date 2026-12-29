import { staticFile } from "remotion";

export const TITRE = "Paytone One";
export const MONO = "B612 Mono";
/** Les deux graisses du format « studio ». */
export const GRAS = "Bricolage Gras";
export const TEXTE = "Bricolage Texte";

const charger = async (nom: string, fichier: string) => {
  const f = await new FontFace(nom, `url(${staticFile(fichier)}) format("woff2")`).load();
  document.fonts.add(f);
};

/** La taille des textes est mesurée : rien ne se dessine avant que les polices soient là. */
export const policesPretes = () =>
  Promise.all([
    charger(TITRE, "polices/paytone-one-latin-400-normal.woff2"),
    charger(MONO, "polices/b612-mono-latin-400-normal.woff2"),
    charger(GRAS, "polices/bricolage-grotesque-latin-800-normal.woff2"),
    charger(TEXTE, "polices/bricolage-grotesque-latin-600-normal.woff2"),
  ]);

let toile: CanvasRenderingContext2D | null = null;
/** Espace ajouté entre les mots des titres, en part de la taille : la police les serre beaucoup. */
export const ESPACE = 0.1;

export const largeurTexte = (texte: string, taille: number, police = TITRE) => {
  toile ??= document.createElement("canvas").getContext("2d");
  if (!toile) throw new Error("Pas de canvas pour mesurer le texte.");
  toile.font = `${taille}px "${police}"`;
  return toile.measureText(texte).width;
};

export interface Bout {
  t: string;
  fort: boolean;
}

/** « *2 700 €* avec une app » : des bouts normaux et des bouts forts. */
export const bouts = (texte: string): Bout[] =>
  texte
    .replace(/ ([?!:;»%€])/g, "\u00a0$1")
    .split("*")
    .map((t, i) => ({ t: t.trim(), fort: i % 2 === 1 }))
    .filter((b) => b.t);

/** La plus grande taille qui fait tenir les mots sur maxLignes, et les lignes obtenues. */
export const ajuster = (b: Bout[], largeur: number, maxLignes: number, tailleMax: number) => {
  const mots = b.flatMap((x) => (x.fort ? [{ ...x, t: x.t.replace(/ /g, "\u00a0") }] : x.t.split(" ").map((t) => ({ t, fort: false }))));
  for (let taille = tailleMax; ; taille -= 4) {
    const lignes: Bout[][] = [];
    let cours: Bout[] = [];
    const large = (l: Bout[]) => {
      const t = l.map((m) => m.t).join(" ");
      return largeurTexte(t, taille) + (t.match(/[ \u00a0]/g)?.length ?? 0) * ESPACE * taille;
    };
    for (const m of mots) {
      if (cours.length && large([...cours, m]) > largeur) {
        lignes.push(cours);
        cours = [];
      }
      cours.push(m);
    }
    if (cours.length) lignes.push(cours);
    if ((lignes.length <= maxLignes && lignes.every((l) => large(l) <= largeur)) || taille <= 40) return { taille, lignes };
  }
};
