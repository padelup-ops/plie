/** Le passage du texte écrit au texte dit, puis des timestamps ElevenLabs aux mots affichés. */
import type { Mot, Plan, Scene, Video, Visuel } from "./types";

export interface Jeton {
  affiche: string;
  /** Position du mot dans le texte envoyé à la voix. */
  de: number;
  a: number;
}

const MARQUE = /\{([^{}|]+)\|([^{}|]+)\}([^\s{}]*)|\S+/g;

/** « {2 700|deux mille sept cents} euros. » : ce que la voix lit, et les mots à afficher. */
export const lireTexte = (dit: string, decalage = 0): { prononce: string; jetons: Jeton[] } => {
  let prononce = "";
  const jetons: Jeton[] = [];
  for (const m of dit.normalize("NFC").matchAll(MARQUE)) {
    if (prononce) prononce += " ";
    const de = prononce.length;
    const [affiche, son] = m[1] ? [m[1] + m[3], m[2] + m[3]] : [m[0], m[0]];
    prononce += son;
    // « ? », « ! » et « : » ne sont pas des mots : ils restent collés au mot d'avant.
    if (/^[?!:;»–-]+$/.test(affiche) && jetons.length) {
      const avant = jetons[jetons.length - 1];
      avant.affiche += "\u00a0" + affiche;
      continue;
    }
    jetons.push({ affiche: affiche.replace(/ /g, "\u00a0"), de: de + decalage, a: prononce.length + decalage });
  }
  return { prononce, jetons };
};

/** Tout le texte de la vidéo, en une seule lecture : la voix garde le même ton du début à la fin. */
export const narration = (video: Video) => {
  let texte = "";
  const scenes = video.scenes.map((s) => {
    if (texte) texte += "\n\n";
    const { prononce, jetons } = lireTexte(s.dit, texte.length);
    texte += prononce;
    return jetons;
  });
  return { texte, scenes };
};

export interface Alignement {
  characters: string[];
  characterStartTimesSeconds: number[];
  characterEndTimesSeconds: number[];
}

const arrondi = (n: number) => Math.round(n * 1000) / 1000;

export const caler = (texte: string, scenes: Jeton[][], al: Alignement): Mot[][] => {
  const recu = al.characters.join("");
  if (recu !== texte) {
    throw new Error(`Les timestamps ne correspondent pas au texte envoyé.\nEnvoyé : ${texte}\nReçu   : ${recu}`);
  }
  // Un « caractère » reçu peut contenir plusieurs unités : on repasse en positions dans le texte.
  const debut: number[] = [];
  const fin: number[] = [];
  al.characters.forEach((c, i) => {
    for (let k = 0; k < c.length; k++) {
      debut.push(al.characterStartTimesSeconds[i]);
      fin.push(al.characterEndTimesSeconds[i]);
    }
  });
  return scenes.map((jetons) =>
    jetons.map((j) => ({ texte: j.affiche, debut: arrondi(debut[j.de]), fin: arrondi(fin[j.a - 1]) })),
  );
};

/** Pour comparer deux mots sans tenir compte des majuscules ni de la ponctuation. */
export const nu = (s: string) =>
  s.normalize("NFC").toLowerCase().replace(/[’]/g, "'").replace(/[^\p{L}\p{N}']+/gu, " ").trim();

/** Le rang du premier mot de la phrase dans la scène, ou -1. */
export const chercher = (mots: string[], phrase: string) => {
  const cible = nu(phrase).split(" ");
  const src = mots.flatMap((m, i) => nu(m).split(" ").filter(Boolean).map((t) => ({ t, i })));
  for (let i = 0; i + cible.length <= src.length; i++) {
    if (cible.every((c, k) => src[i + k].t === c)) return src[i].i;
  }
  return -1;
};

/** Les mots qui déclenchent un changement à l'intérieur d'un visuel, dans l'ordre de ses éléments. */
export const declencheurs = (v?: Visuel): (string | undefined)[] => {
  switch (v?.type) {
    case "liste":
    case "tarifs": return v.items.map((x) => x.des);
    case "trajet":
    case "etapes": return v.etapes.map((x) => x.des);
    case "bulle": return [v.ecrit];
    case "decalage": return [v.vrai.des];
    case "formulaire": return v.champs.map((x) => x.des);
    case "profil": return [v.ecrit, v.clic];
    case "examen": return [...v.lignes.map((x) => x.des), v.coup];
    case "achat": return [v.des, v.clic, v.fin];
    case "trio":
    case "regles":
    case "bilan": return v.items.map((x) => x.des);
    case "compteur": return [v.des];
    case "interrupteur": return [...v.lignes.map((x) => x.des), v.des];
    case "chaine": return v.maillons.map((x) => x.des);
    case "calendrier": return [v.couleurs];
    case "grille": return [...v.items.map((x) => x.des), v.choix];
    default: return [];
  }
};

export interface PlanCale extends Plan {
  scene: number;
  debut: number;
  fin: number;
}

/** Le changement d'image arrive un souffle avant le mot : l'œil est prêt quand l'oreille entend. */
const AVANCE = 0.12;
/** Ce qui reste à l'écran après le dernier mot. */
export const QUEUE = 1.1;

export const calerPlans = (scenes: Scene[], voix: Mot[][]): { plans: PlanCale[]; duree: number } => {
  const plans: PlanCale[] = [];
  scenes.forEach((s, i) => {
    s.plans.forEach((p, k) => {
      let mot = 0;
      if (k > 0) {
        if (!p.des) throw new Error(`Scène ${i + 1}, plan ${k + 1} : il manque « des », les premiers mots du plan.`);
        mot = chercher(voix[i].map((m) => m.texte), p.des);
        if (mot < 0) throw new Error(`Scène ${i + 1}, plan ${k + 1} : « ${p.des} » n'est pas dans le texte dit.`);
      }
      const debut = i === 0 && k === 0 ? 0 : Math.max(0, voix[i][mot].debut - AVANCE);
      plans.push({ ...p, scene: i, debut, fin: 0 });
    });
  });
  const dernier = voix[voix.length - 1];
  const duree = dernier[dernier.length - 1].fin + QUEUE;
  plans.forEach((p, i) => {
    p.fin = i + 1 < plans.length ? plans[i + 1].debut : duree;
    if (p.fin <= p.debut) throw new Error(`Scène ${p.scene + 1} : les plans ne sont pas dans l'ordre du texte (« ${p.des} »).`);
  });
  return { plans, duree };
};

export interface Ligne {
  mots: Mot[];
  debut: number;
  fin: number;
}

/** Respiration ajoutée entre deux scènes, en secondes. */
const PAUSE = 0.3;
const IMAGE = 1 / 30;

/** Écarte les scènes. morceaux : quel extrait de la voix jouer, et de combien le décaler. */
export const aerer = (voix: Mot[][], pause = PAUSE) => {
  // On coupe la voix dans le silence, une image avant le premier mot de la scène.
  const coupes = voix.map((mots, i) => (i === 0 ? 0 : (Math.floor(mots[0].debut / IMAGE) - 1) * IMAGE));
  return {
    scenes: voix.map((mots, i) => mots.map((m) => ({ ...m, debut: m.debut + i * pause, fin: m.fin + i * pause }))),
    morceaux: coupes.map((de, i) => ({ de, a: coupes[i + 1] as number | undefined, decalage: i * pause })),
  };
};

/** Coupe une phrase en lignes de longueurs proches : pas de mot seul sur la dernière. */
const equilibrer = (mots: Mot[], maxCar: number): Mot[][] => {
  const long = (l: Mot[]) => l.reduce((n, m) => n + m.texte.length + 1, -1);
  const n = mots.length;
  // couts[i] : la meilleure coupe des mots à partir de i. Peu de lignes d'abord, puis des lignes égales.
  const couts = Array<number>(n + 1).fill(Infinity);
  const suite = Array<number>(n + 1).fill(n);
  couts[n] = 0;
  for (let i = n - 1; i >= 0; i--)
    for (let j = i + 1; j <= n; j++) {
      const l = long(mots.slice(i, j));
      if (l > maxCar && j > i + 1) break;
      // Une ligne ne finit pas sur « et », « tu », « les »… : ces mots vont avec la suite.
      const pendu = j < n && mots[j - 1].texte.length <= 3 ? 150 : 0;
      const c = 1000 + (maxCar - l) ** 2 + pendu + couts[j];
      if (c < couts[i]) [couts[i], suite[i]] = [c, j];
    }
  const out: Mot[][] = [];
  for (let i = 0; i < n; i = suite[i]) out.push(mots.slice(i, suite[i]));
  return out;
};

/** Les sous-titres : quelques mots à la fois, coupés à la ponctuation et aux changements de scène. */
export const lignes = (scenes: Mot[][], maxCar = 23): Ligne[] => {
  const out: Ligne[] = [];
  for (const mots of scenes) {
    let phrase: Mot[] = [];
    mots.forEach((m, i) => {
      phrase.push(m);
      if (/[.!?…,;:]$/.test(m.texte) || i === mots.length - 1) {
        for (const l of equilibrer(phrase, maxCar)) out.push({ mots: l, debut: l[0].debut, fin: l[l.length - 1].fin });
        phrase = [];
      }
    });
  }
  out.forEach((l, i) => {
    const suivante = out[i + 1];
    l.fin = suivante ? Math.min(suivante.debut, l.fin + 0.5) : l.fin + 0.5;
  });
  return out;
};

/** Retire les sous-titres pendant certains passages. */
export const masquer = (l: Ligne[], passages: { debut: number; fin: number }[]): Ligne[] =>
  passages.reduce(
    (reste, p) =>
      reste
        .filter((x) => x.debut < p.debut || x.debut >= p.fin)
        .map((x) => (x.debut < p.debut && x.fin > p.debut ? { ...x, fin: p.debut } : x)),
    l,
  );
