/**
 * Le MP4 d'une vidéo.
 *   npm run rendre -- 01-la-preuve            sortie/01-la-preuve.mp4, et la description à coller dans TikTok
 *   npm run rendre -- 01-la-preuve --images 0,60,200 [--zones]   des images seules, pour vérifier la mise en page
 */
import { bundle } from "@remotion/bundler";
import { renderMedia, renderStill, selectComposition } from "@remotion/renderer";
import { spawnSync } from "node:child_process";
import { mkdirSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { cpus } from "node:os";
import { chemin, lireVideo, lireVoix, videosDemandees } from "./commun";
import { controler } from "./verifier";

const args = process.argv.slice(2);
const i = args.indexOf("--images");
const images = i >= 0 ? args.splice(i, 2)[1].split(",").map(Number) : null;
const zones = args.includes("--zones");
mkdirSync(chemin("sortie"), { recursive: true });
// En ligne, Remotion télécharge son navigateur. Sans accès au téléchargement : CHROME=/usr/bin/google-chrome.
const chrome = process.env.CHROME ? ({ browserExecutable: process.env.CHROME, chromeMode: "chrome-for-testing" } as const) : {};

const noms = videosDemandees(args);
const { erreurs } = controler(noms, true);
if (erreurs) process.exit(1);

const serveUrl = await bundle({ entryPoint: chemin("src/index.tsx"), publicDir: chemin("public") });
for (const nom of noms) {
  const video = lireVideo(nom);
  const inputProps = { nom, video, voix: lireVoix(nom), zones };
  const composition = await selectComposition({ serveUrl, id: "Film", inputProps, ...chrome });
  if (images) {
    // Quatre à la fois : au-delà, chaque image ouvre son navigateur et la mémoire déborde.
    for (let k = 0; k < images.length; k += 4)
      await Promise.all(
        images.slice(k, k + 4).map((frame) =>
          renderStill({ ...chrome, serveUrl, composition, inputProps, frame, output: chemin("sortie", `${nom}-${String(frame).padStart(4, "0")}.jpg`), imageFormat: "jpeg" }),
        ),
      );
    continue;
  }
  const brut = chemin("sortie", `${nom}.brut.mp4`);
  const final = chemin("sortie", `${nom}.mp4`);
  let palier = 0;
  await renderMedia({
    ...chrome, serveUrl, composition, inputProps, codec: "h264", crf: 17, imageFormat: "jpeg", jpegQuality: 92, audioBitrate: "192k", outputLocation: brut,
    concurrency: cpus().length,
    onProgress: ({ progress }) => {
      if (progress * 100 >= palier) {
        console.log(`${nom} : ${Math.round(progress * 100)} %`);
        palier += 20;
      }
    },
  });
  // ElevenLabs livre une voix assez basse : on la monte au niveau des autres vidéos TikTok (-14 LUFS), sans saturer.
  const r = spawnSync("ffmpeg", ["-v", "error", "-y", "-i", brut, "-c:v", "copy", "-af", "loudnorm=I=-14:TP=-1.5:LRA=9", "-ar", "48000", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", final], { stdio: "inherit" });
  if (r.status === 0) rmSync(brut);
  else {
    console.warn("ffmpeg absent ou en échec : le volume de la voix n'a pas été remonté.");
    renameSync(brut, final);
  }
  writeFileSync(
    chemin("sortie", `${nom}.txt`),
    `${video.description}\n${video.hashtags.join(" ")}\n\n---\n${(video.avantDePublier ?? []).map((l) => `AVANT DE PUBLIER : ${l}\n`).join("")}À la publication : cocher « Contenu généré par IA » (Plus d'options).\n`,
  );
  console.log(`${nom} : ${final} (${(composition.durationInFrames / composition.fps).toFixed(1)} s)`);
}
