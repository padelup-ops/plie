export type Pose = "salut" | "etonnee" | "clin" | "fiere" | "reflexion" | "celebration";

export type Icone = "code" | "branche" | "mac" | "nuage" | "telephone";

export type Picto =
  | "bouclier" | "mail" | "fiche" | "scan" | "panier" | "promesse" | "image"
  | "app" | "piece" | "courbe" | "code" | "branche" | "voix" | "outil" | "ampoule" | "boutique";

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
  /** Des étapes qui se cochent, comme un run GitHub Actions. Avec « des » partout, chacune se coche sur son mot. */
  | { type: "etapes"; titre: string; sousTitre?: string; etapes: { nom: string; duree?: string; des?: string }[] }
  /** Un MacBook, avec son étiquette de prix. */
  | { type: "mac"; prix?: string }
  /** Le même, barré. */
  | { type: "sansmac"; prix?: string }
  /** Des lignes de code qui s'écrivent. flou : à partir de cette ligne, on devine sans pouvoir lire. */
  | { type: "code"; fichier: string; lignes: string[]; flou?: number }
  /** Quatre étapes au plus, reliées en pointillés. Chacune s'allume sur son « des » ; sans « des », elle l'est déjà. « plus tard » : éteinte. */
  | { type: "trajet"; etapes: { nom: string; icone: Icone; des?: string; plusTard?: boolean }[] }
  /** Un tableau de prix. La ligne qui a un « des » passe en jaune quand on la dit. */
  | { type: "tarifs"; items: { nom: string; note?: string; prix: string; des?: string }[] }
  /** La bio du compte. ecrit : le mot où l'adresse s'écrit. clic : le mot où elle devient un lien. */
  | { type: "profil"; compte: string; adresse: string; ecrit?: string; clic?: string }
  /** Des cartes qui arrivent quand le mot « des » est prononcé. icone (studio) : une image à la place du signe. */
  | { type: "liste"; items: { texte: string; signe: "plus" | "moins" | "point"; icone?: string; des?: string }[] }
  /** Un message qui s'écrit, comme dans une conversation. ecrit : le mot où il commence. */
  | { type: "bulle"; auteur: string; texte: string; ecrit?: string }
  /** Trois écrans détourés au plus, côte à côte. */
  | { type: "ecrans"; fichiers: string[] }
  /** Une liste numérotée, quatre lignes au plus. */
  | { type: "brief"; lignes: string[] }
  /** Une app qui prend un coup de tampon. */
  | { type: "refus"; nom: string; tampon: string }
  /** Deux cartes : ce qui est annoncé, puis la réalité qui le contredit, sur le mot « des ». */
  | { type: "decalage"; dit: { titre: string; texte: string; picto?: Picto }; vrai: { titre: string; texte: string; des?: string; picto?: Picto } }
  /** Un formulaire, quatre champs au plus. Un champ avec « manque » vire au rouge sur le mot « des ». */
  | { type: "formulaire"; titre: string; champs: { nom: string; manque?: string; des?: string }[] }
  /** Le bouton d'abonnement. */
  | { type: "abonnement"; bouton: string }
  /** Format « studio » seulement. Une app en examen : ses points se cochent, puis le tampon tombe sur le mot « coup ». */
  | { type: "examen"; nom: string; lignes: { nom: string; des?: string; faux?: boolean }[]; tampon: string; coup: string }
  /** Format « studio » seulement. Trois tuiles numérotées au plus. */
  | { type: "trio"; items: { nom: string; picto: Picto }[] }
  /** Format « studio » seulement. Un achat intégré : le prix claque sur « des », le bouton s'enfonce sur « clic », le résultat s'affiche sur « fin ». */
  | { type: "achat"; icone: string; nom: string; detail: string; prix: string; resultat: string; des: string; clic: string; fin: string }
  /** Format « studio » seulement. Un envoi qui bloque sur « des » ; l'étape oubliée s'allume sur « fin ». */
  | { type: "blocage"; titre: string; faits: string[]; des: string; fin: string }
  /** Format « studio » seulement. Une fiche App Store qui se remplit : le nom sur « des », les mots-clés sur « desMots », puis les prix. */
  | { type: "fiche"; icone: string; nom: string; sousTitre: string; mots: string[]; prix: { nom: string; prix: string; des: string }[]; des: string; desMots: string }
  /** Format « studio » seulement. Le build arrive, s'attache à la fiche sur « des », puis le bouton s'enfonce sur « clic ». */
  | { type: "envoi"; icone: string; nom: string; faits: string[]; build: string; bouton: string; resultat: string; arrive: string; des: string; clic: string }
  /** Format « studio » seulement. Quatre lignes au plus : la dernière passe en tête sur « des ». */
  | { type: "ordre"; items: string[]; des: string };

/** Les visuels dessinés seulement pour le format « studio ». */
export const STUDIO_SEULEMENT: Visuel["type"][] = ["examen", "trio", "achat", "blocage", "fiche", "envoi", "ordre"];

/** L'ambiance du ciel, pour le format « vol ». */
export type Ambiance = "jour" | "orage" | "eclaircie" | "couchant" | "nuit" | "aube";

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
  /** Format « studio » : la petite ligne au-dessus du titre. */
  surtitre?: string;
  /** Format « studio » : le numéro de l'étape. Les plans numérotés affichent la barre de progression. */
  etape?: number;
  /** Format « studio » : garde à l'écran le visuel du plan d'avant, qui continue de s'animer. */
  suite?: boolean;
  /** Format « vol » : le ciel à partir de ce plan. Sans ce réglage, il ne change pas. */
  ciel?: Ambiance;
  /** Format « vol » : le mot prononcé où l'éclair tombe. */
  eclair?: string;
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
  /**
   * "studio" : fond sombre, étapes numérotées, grandes maquettes, l'avion sur sa piste.
   * "vol" : un seul plan-séquence, la caméra suit l'avion d'un panneau à l'autre.
   * Sans ce réglage : plans séparés sur fond bleu ciel.
   */
  format?: "studio" | "vol";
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
