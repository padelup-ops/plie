/** Relit les JSON avant de dépenser des crédits ou du temps de rendu. npm run verifier [-- 01-la-preuve] */
import { existsSync } from "node:fs";
import { aerer, calerPlans, chercher, declencheurs, lireTexte } from "../src/texte";
import { STUDIO_SEULEMENT, type Mot, type Video } from "../src/types";
import { chemin, lireVideo, lireVoix, videosDemandees } from "./commun";

/** Au-delà, l'image paraît figée. */
const LONG = 3.3;
/** Des formules qui promettent un revenu au spectateur : interdites par le brief. */
const PROMESSES = /\b(tu vas gagner|gagne(z|r)? \d|deviens riche|revenus? garantis?|argent facile|sans effort)\b/i;

export const controlerVideo = (v: Video, voix: Mot[][] | null, existe = (f: string) => existsSync(chemin("public/captures", f))) => {
  const e: string[] = [];
  const a: string[] = [];
  if (!v.titre || !v.description) e.push("il faut un titre et une description.");
  if (!v.hashtags || v.hashtags.length < 3 || v.hashtags.length > 5) e.push("il faut 3 à 5 hashtags.");
  if (!v.scenes?.length) return { e: [...e, "aucune scène."], a };
  if (v.format !== "studio" && v.scenes.some((s) => s.plans?.some((p) => p.visuel && STUDIO_SEULEMENT.includes(p.visuel.type))))
    e.push(`les visuels ${STUDIO_SEULEMENT.join(", ")} demandent "format": "studio".`);
  // Un [CROCHET] attend un vrai chiffre de Hamza : tant qu'il est là, ni voix ni rendu.
  for (const c of new Set(JSON.stringify([v.titre, v.description, v.scenes]).match(/\[[^\[\]{}"]*\p{Lu}{3}[^\[\]{}"]*\]/gu) ?? [])) e.push(`${c} : à remplacer par le vrai chiffre, ou à supprimer.`);
  v.scenes.forEach((s, i) => {
    const ou = `scène ${i + 1}`;
    if (!s.dit) return void e.push(`${ou} : il manque le texte dit.`);
    if (!s.plans?.length) return void e.push(`${ou} : il faut au moins un plan.`);
    if (PROMESSES.test(s.dit)) a.push(`${ou} : cette phrase ressemble à une promesse de revenu.`);
    const mots = lireTexte(s.dit).jetons.map((j) => j.affiche);
    s.plans.forEach((p, k) => {
      if (k > 0 && !p.des) e.push(`${ou}, plan ${k + 1} : il manque « des ».`);
      if (p.des && chercher(mots, p.des) < 0) e.push(`${ou}, plan ${k + 1} : « ${p.des} » n'est pas dans le texte dit.`);
      if (p.accent && chercher(mots, p.accent) < 0) e.push(`${ou}, plan ${k + 1} : « ${p.accent} » n'est pas dans le texte dit.`);
      if (p.eclair && chercher(mots, p.eclair) < 0) e.push(`${ou}, plan ${k + 1} : « ${p.eclair} » n'est pas dans le texte dit.`);
      const fichiers = p.visuel?.type === "capture" ? [p.visuel.fichier] : p.visuel?.type === "ecrans" ? p.visuel.fichiers : p.visuel?.type === "achat" || p.visuel?.type === "bilan" ? [p.visuel.icone] : [];
      if (p.suite && (p.visuel || !s.plans[k - 1])) e.push(`${ou}, plan ${k + 1} : « suite » garde le visuel du plan d'avant, dans la même scène.`);
      for (const f of fichiers) if (!existe(f)) e.push(`${ou}, plan ${k + 1} : public/captures/${f} n'existe pas.`);
      for (const des of declencheurs(p.visuel)) if (des && chercher(mots, des) < 0) e.push(`${ou}, plan ${k + 1} : « ${des} » n'est pas dans le texte dit.`);
    });
  });
  if (!v.scenes[0].plans?.[0]?.texte) e.push("scène 1 : il manque le crochet en gros texte.");
  if (!/abonne/i.test(v.scenes[v.scenes.length - 1].dit ?? "")) a.push("la dernière scène ne dit pas de s'abonner.");
  if (!e.length && voix) {
    const { scenes } = aerer(voix);
    const { plans, duree } = calerPlans(v.scenes, scenes);
    let visuel = plans[0].visuel;
    for (const p of plans) {
      visuel = p.suite ? visuel : p.visuel;
      // Un mot qui allume un élément du visuel compte comme un changement d'image.
      const mots = scenes[p.scene];
      const temps = [p.accent, ...declencheurs(visuel)]
        .map((des) => (des ? (mots[chercher(mots.map((m) => m.texte), des)]?.debut ?? p.debut) : p.debut))
        .filter((t) => t > p.debut && t < p.fin)
        .sort((x, y) => x - y);
      const fixe = Math.max(...[...temps, p.fin].map((t, i) => t - (i ? temps[i - 1] : p.debut)));
      if (fixe > LONG) a.push(`scène ${p.scene + 1} : ${fixe.toFixed(1)} s sans changement d'image (« ${p.texte ?? "…"} »).`);
    }
    const [mini, maxi] = v.duree ?? [30, 45];
    if (duree < mini || duree > maxi) (v.duree ? e : a).push(`durée ${duree.toFixed(1)} s, hors des ${mini} à ${maxi} s visées.`);
  }
  return { e, a };
};

export const controler = (noms: string[], avecVoix: boolean) => {
  let erreurs = 0;
  for (const nom of noms) {
    const v = lireVideo(nom);
    const voix = lireVoix(nom);
    const { e, a } = controlerVideo(v, voix?.scenes ?? null);
    if (avecVoix && !voix) e.push("la voix n'existe pas encore : npm run voix.");
    if (avecVoix && voix && voix.scenes.map((s) => s.map((m) => m.texte).join(" ")).join("|") !== v.scenes.map((s) => lireTexte(s.dit).jetons.map((j) => j.affiche).join(" ")).join("|"))
      e.push("le texte a changé depuis la voix : npm run voix.");
    erreurs += e.length;
    for (const m of e) console.error(`ERREUR ${nom} : ${m}`);
    for (const m of a) console.warn(`À noter ${nom} : ${m}`);
    if (!e.length) console.log(`${nom} : prête.`);
  }
  return { erreurs };
};

if (process.argv[1]?.endsWith("verifier.ts")) process.exit(controler(videosDemandees(process.argv.slice(2)), false).erreurs ? 1 : 0);
