import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import type { Video, Voix } from "../src/types";

export const RACINE = resolve(dirname(fileURLToPath(import.meta.url)), "..");
export const chemin = (...p: string[]) => join(RACINE, ...p);

/** « videos/01-la-preuve.json », « 01-la-preuve » : même vidéo. Sans argument : toutes. */
export const videosDemandees = (args: string[]): string[] => {
  const noms = args.filter((a) => !a.startsWith("--")).map((a) => a.replace(/^.*\//, "").replace(/\.json$/, ""));
  const toutes = readdirSync(chemin("videos")).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5)).sort();
  for (const n of noms) if (!toutes.includes(n)) throw new Error(`Vidéo inconnue : ${n}. Il y a : ${toutes.join(", ")}`);
  return noms.length ? noms : toutes;
};

const json = <T>(p: string): T => {
  try {
    return JSON.parse(readFileSync(p, "utf8")) as T;
  } catch (e) {
    throw new Error(`${p} : JSON illisible. ${(e as Error).message}`);
  }
};

export const lireVideo = (nom: string) => json<Video>(chemin("videos", `${nom}.json`));
export const fichierVoix = (nom: string) => ({ son: chemin("public/voix", `${nom}.mp3`), mots: chemin("public/voix", `${nom}.json`) });
export const lireVoix = (nom: string): Voix | null => {
  const f = fichierVoix(nom);
  return existsSync(f.son) && existsSync(f.mots) ? json<Voix>(f.mots) : null;
};

/** Le texte et les réglages d'une voix, en une empreinte : si elle ne change pas, la voix est bonne. */
export const empreinteVoix = (texte: string, reglages: unknown) => createHash("sha256").update(JSON.stringify([texte, reglages])).digest("hex").slice(0, 16);
