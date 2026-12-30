/**
 * La voix d'une vidéo et l'heure de chaque mot, par ElevenLabs.
 *   npm run voix                      toutes les vidéos dont la voix manque ou dont le texte a changé
 *   npm run voix -- 01-la-preuve      une seule vidéo
 *   npm run voix -- 01-la-preuve --refaire   une nouvelle prise, même texte
 *
 * Résultat dans public/voix : <video>.mp3 et <video>.json. Tant que le texte et voix.config.json ne changent pas,
 * rien n'est redemandé à ElevenLabs : aucun crédit dépensé.
 * La clé vient de ELEVENLABS_API_KEY : secret GitHub en ligne, fichier .env en local. Jamais dans le code.
 */
import { ElevenLabsClient } from "@elevenlabs/elevenlabs-js";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { caler, narration } from "../src/texte";
import type { Voix } from "../src/types";
import { chemin, empreinteVoix, fichierVoix, lireVideo, lireVoix, videosDemandees } from "./commun";

for (const env of [chemin(".env"), chemin("../.env")]) if (existsSync(env)) process.loadEnvFile(env);

const args = process.argv.slice(2);
const reglages = JSON.parse(readFileSync(chemin("voix.config.json"), "utf8"));

for (const nom of videosDemandees(args)) {
  const { texte, scenes } = narration(lireVideo(nom));
  const empreinte = empreinteVoix(texte, reglages);
  // Une voix faite ailleurs (npm run importer-voix) : seul le son reste à prendre.
  const rangee = existsSync(fichierVoix(nom).mots) ? (JSON.parse(readFileSync(fichierVoix(nom).mots, "utf8")) as Voix) : null;
  if (rangee?.source && rangee.empreinte === empreinte && !existsSync(fichierVoix(nom).son)) {
    const r = await fetch(rangee.source);
    if (!r.ok) throw new Error(`${nom} : le son n'est plus à son adresse (${r.status}).`);
    writeFileSync(fichierVoix(nom).son, Buffer.from(await r.arrayBuffer()));
    console.log(`${nom} : son récupéré.`);
  }
  if (!args.includes("--refaire") && lireVoix(nom)?.empreinte === empreinte) {
    console.log(`${nom} : voix déjà prête, rien à refaire.`);
    continue;
  }
  if (!process.env.ELEVENLABS_API_KEY) {
    console.error(
      `${nom} : il faut la clé ElevenLabs. Sur GitHub : Settings > Secrets and variables > Actions > ELEVENLABS_API_KEY.`,
    );
    process.exit(1);
  }
  console.log(`${nom} : ${texte.length} caractères, voix ${reglages.nom}, modèle ${reglages.modele}…`);
  const client = new ElevenLabsClient();
  const r = await client.textToSpeech.convertWithTimestamps(reglages.voice_id, {
    text: texte,
    modelId: reglages.modele,
    languageCode: reglages.langue,
    outputFormat: "mp3_44100_128",
    voiceSettings: { stability: reglages.stability, similarityBoost: reglages.similarity_boost },
  });
  if (!r.alignment) throw new Error("ElevenLabs n'a pas renvoyé les timestamps.");
  const mots = caler(texte, scenes, r.alignment);
  const derniers = mots[mots.length - 1];
  const voix: Voix = { empreinte, duree: derniers[derniers.length - 1].fin, scenes: mots };
  const f = fichierVoix(nom);
  writeFileSync(f.son, Buffer.from(r.audioBase64, "base64"));
  writeFileSync(f.mots, JSON.stringify(voix, null, 1) + "\n");
  console.log(`${nom} : ${voix.duree.toFixed(1)} s de voix.`);
}
