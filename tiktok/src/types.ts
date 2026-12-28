export type Pose = "salut" | "etonnee" | "clin" | "fiere" | "reflexion" | "celebration";

export type Visuel =
  /** Une image ou une petite vidéo rangée dans public/captures. */
  | {
      type: "capture";
      fichier: string;
      /** "decoupe" : l'image est déjà détourée. "carte" (par défaut) : cadre blanc aux coins ronds. */
      cadre?: "carte" | "decoupe";
      /** Couleur derrière une image plus petite que le cadre. */
      fond?: string;
      /** Zoom lent vers un point : x et y en % de l'image, echelle à l'arrivée. */
      zoom?: { x: number; y: number; echelle: number };
      /** Vidéo seulement : début de l'extrait, en secondes, et vitesse. */
      debut?: number;
      vitesse?: number;
    }
  /** Un gros chiffre qui monte. */
  | { type: "chiffre"; valeur: number; prefixe?: string; suffixe?: string; libelle: string }
  /** Des étapes qui se cochent, comme un run GitHub Actions. */
  | { type: "etapes"; titre: string; sousTitre?: string; etapes: { nom: string; duree?: string }[] }
  /** Un MacBook barré. */
  | { type: "sansmac" }
  /** Des lignes de code qui s'écrivent. */
  | { type: "code"; fichier: string; lignes: string[] }
  /** Des cartes qui arrivent quand le mot « des » est prononcé. */
  | { type: "liste"; items: { texte: string; signe: "plus" | "moins" | "point"; des?: string }[] }
  /** Le bouton d'abonnement. */
  | { type: "abonnement"; bouton: string };

export interface Plan {
  /** Les premiers mots prononcés de ce plan. Inutile pour le premier plan d'une scène. */
  des?: string;
  /** Le gros texte. *Entre étoiles* : en rouge. */
  texte?: string;
  visuel?: Visuel;
  mascotte?: Pose;
  /** true : la mascotte est la vedette du plan, au centre. Sinon elle reste en coin. */
  vedette?: boolean;
  /** Le mot prononcé qui fait rebondir le texte fort, sous une pluie de pièces. Pour un montant réel. */
  accent?: string;
}

export interface Scene {
  /** Le texte dit par la voix. {2 700|deux mille sept cents} : affiché | prononcé. */
  dit: string;
  plans: Plan[];
}

export interface Video {
  titre: string;
  description: string;
  hashtags: string[];
  scenes: Scene[];
}

export interface Mot {
  texte: string;
  debut: number;
  fin: number;
}

/** public/voix/<video>.json : les mots de chaque scène, calés sur la voix. */
export interface Voix {
  /** Empreinte du texte et des réglages : si elle ne change pas, la voix n'est pas refaite. */
  empreinte: string;
  duree: number;
  scenes: Mot[][];
}
