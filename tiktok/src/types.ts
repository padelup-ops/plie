export type Pose = "salut" | "etonnee" | "clin" | "fiere" | "reflexion" | "celebration";

export type Icone = "code" | "branche" | "mac" | "nuage" | "telephone";

export type Picto =
  | "bouclier" | "mail" | "fiche" | "scan" | "panier" | "promesse" | "image"
  | "app" | "piece" | "courbe" | "code" | "branche" | "voix" | "outil" | "ampoule" | "boutique";

/** L'éclairage du format « studio ». */
export type Teinte = "bleu" | "vert" | "or" | "rouge" | "violet";

export type Visuel =
  /** Une image ou une petite vidéo rangée dans public/captures. */
  | {
      type: "capture";
      fichier: string;
      /** "decoupe" : l'image est déjà détourée. "carte" (par défaut) : cadre blanc aux coins ronds. "noir" (studio) : tout le panneau, pour une vidéo sur fond noir. */
      cadre?: "carte" | "decoupe" | "noir";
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
  /** Des cartes qui arrivent quand le mot « des » est prononcé. */
  | { type: "liste"; items: { texte: string; signe: "plus" | "moins" | "point"; des?: string }[] }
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
  /** Format « studio » seulement. Trois tuiles numérotées au plus. Avec « des », la tuile se retourne quand on la dit. */
  | { type: "trio"; items: { nom: string; picto: Picto; des?: string }[] }
  /** Format « studio » seulement. Un achat intégré : le prix claque sur « des », le bouton s'enfonce sur « clic », le résultat s'affiche sur « fin ». */
  | { type: "achat"; icone: string; nom: string; detail: string; prix: string; resultat: string; des: string; clic: string; fin: string }
  /**
   * Format « studio » seulement. Un compteur à rouleaux qui s'arrête sur « valeur » au mot « des ».
   * mystere : il tourne sans qu'on puisse lire, jusqu'au mot « des ». note : la petite ligne du bas.
   */
  | { type: "compteur"; valeur: number; prefixe?: string; suffixe?: string; libelle: string; note?: string; des?: string; mystere?: boolean }
  /** Format « studio » seulement. Un interrupteur qui bascule sur « des », sous des conditions qui se cochent. */
  | { type: "interrupteur"; titre: string; sousTitre?: string; lignes: { nom: string; des?: string }[]; des: string }
  /** Format « studio » seulement. Des lignes barrées une à une, puis la seule qui reste (« vrai »). */
  | { type: "regles"; items: { texte: string; vrai?: boolean; des: string }[] }
  /** Format « studio » seulement. Les vrais chiffres d'une app : le premier en grand, les autres dessous. Chacun monte quand on le dit. */
  | { type: "bilan"; icone: string; nom: string; detail: string; items: { valeur: number; prefixe?: string; suffixe?: string; libelle: string; des: string }[] }
  /** Format « studio » seulement. Des maillons reliés, trois au plus, qui s'allument quand on les dit. */
  | { type: "chaine"; maillons: { nom: string; role: string; picto: Picto; des: string }[] }
  /** Format « studio » seulement. Les jours du défi se remplissent, puis prennent la couleur de leur format sur « couleurs ». */
  | { type: "calendrier"; jours: number; formats: string[]; couleurs?: string }
  /** Format « studio » seulement. Quatre tuiles aux couleurs des formats. choix : le mot où la lumière passe de l'une à l'autre. */
  | { type: "grille"; items: { nom: string; picto: Picto; des?: string }[]; choix?: string };

/** Les visuels dessinés seulement pour le format « studio ». */
export const STUDIO_SEULEMENT: Visuel["type"][] = ["examen", "trio", "achat", "compteur", "interrupteur", "regles", "bilan", "chaine", "calendrier", "grille"];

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
  /** Format « studio » : l'éclairage à partir de ce plan. Sans ce réglage, il ne change pas. */
  teinte?: Teinte;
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
  /** Durée visée, en secondes : [mini, maxi]. Hors de ces bornes, pas de rendu. Sans ce réglage : 30 à 45 s, à titre indicatif. */
  duree?: [number, number];
  /** Ce qu'il faut vérifier avant de publier. Écrit en tête du fichier de description. */
  avantDePublier?: string[];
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
  /** D'où vient le son quand il n'a pas été fait ici : le script de voix le télécharge s'il manque. */
  source?: string;
  scenes: Mot[][];
}
