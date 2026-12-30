/**
 * Range une voix ElevenLabs faite ailleurs que par « npm run voix » (même voix, mêmes réglages que voix.config.json).
 *   npm run importer-voix -- 01-la-preuve mots.json https://…/son.mp3
 *
 * mots.json : [{ "text": "On", "start": 0.1, "end": 0.24 }, …], chaque mot prononcé avec son heure, dans l'ordre du texte.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { caler, narration } from "../src/texte";
import type { Voix } from "../src/types";
import { chemin, empreinteVoix, fichierVoix, lireVideo } from "./commun";

const [nom, fichier, source] = process.argv.slice(2);
if (!source) throw new Error("Il faut le nom de la vidéo, le fichier des mots et l'adresse du son.");
const { texte, scenes } = narration(lireVideo(nom));
const mots: { text: string; start: number; end: number }[] = JSON.parse(readFileSync(fichier, "utf8"));

const heures = { characters: [] as string[], characterStartTimesSeconds: [] as number[], characterEndTimesSeconds: [] as number[] };
const ajouter = (c: string, debut: number, fin: number) => {
  heures.characters.push(c);
  heures.characterStartTimesSeconds.push(debut);
  heures.characterEndTimesSeconds.push(fin);
};
let ou = 0;
for (const m of mots.filter((x) => x.text.trim())) {
  const ici = texte.indexOf(m.text.trim(), ou);
  // Entre deux mots, il ne peut y avoir que des espaces et de la ponctuation isolée.
  if (ici < 0 || /[\p{L}\p{N}]/u.test(texte.slice(ou, ici))) throw new Error(`« ${m.text} » n'est pas à sa place dans le texte, après « ${texte.slice(Math.max(0, ou - 30), ou)} ».`);
  for (const c of texte.slice(ou, ici)) ajouter(c, m.start, m.start);
  for (const c of m.text.trim()) ajouter(c, m.start, m.end);
  ou = ici + m.text.trim().length;
}
if (/[\p{L}\p{N}]/u.test(texte.slice(ou))) throw new Error(`Il manque la fin : « ${texte.slice(ou)} ».`);
for (const c of texte.slice(ou)) ajouter(c, mots[mots.length - 1].end, mots[mots.length - 1].end);

const cales = caler(texte, scenes, heures);
const derniere = cales[cales.length - 1];
const voix: Voix = {
  empreinte: empreinteVoix(texte, JSON.parse(readFileSync(chemin("voix.config.json"), "utf8"))),
  duree: derniere[derniere.length - 1].fin,
  source,
  scenes: cales,
};
writeFileSync(fichierVoix(nom).mots, JSON.stringify(voix, null, 1) + "\n");
console.log(`${nom} : ${cales.flat().length} mots, ${voix.duree.toFixed(1)} s.`);
