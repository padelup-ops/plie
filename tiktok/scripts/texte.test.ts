import assert from "node:assert/strict";
import { test } from "node:test";
import { monter } from "../src/montage";
import { aerer, caler, calerPlans, chercher, lignes, lireTexte, masquer, narration } from "../src/texte";
import type { Mot, Video, Voix } from "../src/types";
import { controlerVideo } from "./verifier";

const mot = (texte: string, debut: number, fin = debut + 0.2): Mot => ({ texte, debut, fin });
/** Un alignement régulier : un caractère toutes les 0,1 s. */
const regulier = (t: string) => ({
  characters: [...t],
  characterStartTimesSeconds: [...t].map((_, i) => i / 10),
  characterEndTimesSeconds: [...t].map((_, i) => (i + 1) / 10),
});

test("affiche un nombre, prononce ses mots", () => {
  const { prononce, jetons } = lireTexte("rapporté {2 700|deux mille sept cents} euros.");
  assert.equal(prononce, "rapporté deux mille sept cents euros.");
  assert.deepEqual(jetons.map((j) => j.affiche), ["rapporté", "2\u00a0700", "euros."]);
  assert.equal(prononce.slice(jetons[1].de, jetons[1].a), "deux mille sept cents");
});

test("garde la ponctuation collée après une marque, et le ? avec son mot", () => {
  assert.deepEqual(lireTexte("{99|quatre-vingt-dix-neuf}, fou ?").jetons.map((j) => j.affiche), ["99,", "fou\u00a0?"]);
});

test("cale les mots de chaque scène sur les caractères", () => {
  const v = { scenes: [{ dit: "Un {2|deux}." }, { dit: "Trois." }] } as Video;
  const { texte, scenes } = narration(v);
  const m = caler(texte, scenes, regulier(texte));
  assert.equal(texte, "Un deux.\n\nTrois.");
  assert.deepEqual(m, [[mot("Un", 0, 0.2), mot("2.", 0.3, 0.8)], [mot("Trois.", 1, 1.6)]]);
});

test("refuse un alignement qui ne correspond pas au texte", () => {
  const v = { scenes: [{ dit: "Bonjour." }] } as Video;
  const { texte, scenes } = narration(v);
  assert.throws(() => caler(texte, scenes, regulier("Bonsoir.")), /ne correspondent pas/);
});

test("trouve une phrase sans se soucier de la casse ni de l'apostrophe", () => {
  const mots = ["Le", "plus", "fou\u00a0?", "Je", "n’ai", "pas"];
  assert.equal(chercher(mots, "je n'ai"), 3);
  assert.equal(chercher(mots, "MacBook"), -1);
});

test("les plans se suivent sans trou et la durée vient de la voix", () => {
  const voix = [[mot("Un", 0), mot("deux", 1)], [mot("Trois", 2)]];
  const { plans, duree } = calerPlans([{ dit: "Un deux", plans: [{}, { des: "deux" }] }, { dit: "Trois", plans: [{}] }], voix);
  assert.deepEqual(plans.map((p) => [p.debut, p.fin]), [[0, 0.88], [0.88, 1.88], [1.88, duree]]);
  assert.ok(Math.abs(duree - 3.3) < 1e-9);
});

test("la pause décale les mots et la voix du même temps, sans couper un mot", () => {
  const { scenes, morceaux } = aerer([[mot("Un", 0.1)], [mot("Deux", 1)], [mot("Trois", 2)]], 0.3);
  assert.equal(scenes[2][0].debut, 2.6);
  assert.equal(morceaux[2].decalage, 0.6);
  for (const [i, m] of morceaux.entries()) assert.ok(m.de <= [0.1, 1, 2][i]);
  assert.equal(morceaux[0].a, morceaux[1].de);
});

test("les sous-titres tiennent sur une ligne et ne laissent pas de mot seul", () => {
  const phrase = "Elle compte combien de fois tu plies ton iPhone. C'est tout.".split(" ").map((t, i) => mot(t, i / 4));
  const l = lignes([phrase]).map((x) => x.mots.map((m) => m.texte).join(" "));
  assert.equal(l.join(" "), "Elle compte combien de fois tu plies ton iPhone. C'est tout.");
  assert.ok(l.every((x) => x.length <= 23));
  assert.ok(!l.includes("iPhone."));
});

test("les sous-titres s'effacent pendant le bouton d'abonnement, et seulement là", () => {
  const l = (debut: number, fin: number) => ({ mots: [], debut, fin });
  assert.deepEqual(masquer([l(0, 1), l(1, 2.2), l(2.1, 3)], [{ debut: 2, fin: 4 }]), [l(0, 1), l(1, 2)]);
});

test("le contrôle signale une capture absente, un « des » introuvable et des hashtags en trop", () => {
  const v: Video = {
    titre: "t", description: "d", hashtags: ["#a", "#b", "#c", "#d", "#e", "#f"],
    scenes: [{ dit: "Bonjour, abonne-toi.", plans: [{ texte: "x", visuel: { type: "capture", fichier: "rien.png" } }, { des: "demain" }] }],
  };
  assert.equal(controlerVideo(v, null, () => false).e.length, 3);
});

test("un mot qui allume un élément du visuel compte comme un changement d'image", () => {
  const mots = ["Un", "deux", "trois,", "abonne-toi."].map((texte, i) => ({ texte, debut: i * 2.5, fin: i * 2.5 + 0.4 }));
  const film = (des?: string): Video => ({
    titre: "t", description: "d", hashtags: ["#a", "#b", "#c"],
    scenes: [{ dit: "Un deux trois, abonne-toi.", plans: [{ texte: "x", visuel: { type: "trajet", etapes: ["Un", "deux", "trois", "abonne-toi"].map((nom) => ({ nom, icone: "mac", des: des && nom })) } }] }],
  });
  const fige = (v: Video) => controlerVideo(v, [mots]).a.filter((m) => m.includes("sans changement")).length;
  assert.equal(fige(film()), 1);
  assert.equal(fige(film("oui")), 0);
  const faux = film("oui");
  faux.scenes[0].plans[0].visuel = { type: "profil", compte: "c", adresse: "a", clic: "jamais dit" };
  assert.equal(controlerVideo(faux, null).e.length, 1);
});

test("le format « vol » : l'éclair tombe sur le mot dit, et un mot jamais dit est signalé", () => {
  const video = (eclair: string): Video => ({
    titre: "t", description: "d", hashtags: ["#a", "#b", "#c"], format: "vol",
    scenes: [{ dit: "Un deux, abonne-toi.", plans: [{ texte: "x", ciel: "orage", eclair }] }],
  });
  const mots = ["Un", "deux,", "abonne-toi."].map((texte, i) => ({ texte, debut: i, fin: i + 0.4 }));
  assert.equal(monter(video("deux"), { empreinte: "", duree: 3, scenes: [mots] } satisfies Voix, 30, 90).cales[0].eclair, 30);
  assert.equal(controlerVideo(video("trois"), null).e.length, 1);
});

test("le format « studio » : un visuel réservé est refusé ailleurs, et « suite » demande un visuel avant lui", () => {
  const film = (format: Video["format"], suite: boolean): Video => ({
    titre: "t", description: "d", hashtags: ["#a", "#b", "#c"], format,
    scenes: [{ dit: "Un deux, abonne-toi.", plans: [{ texte: "x", suite, visuel: { type: "examen", nom: "n", lignes: [{ nom: "a", des: "un" }], tampon: "NON", coup: "deux" } }, { des: "abonne-toi", suite: true }] }],
  });
  assert.equal(controlerVideo(film("studio", false), null).e.length, 0);
  assert.equal(controlerVideo(film(undefined, false), null).e.length, 1);
  assert.equal(controlerVideo(film("studio", true), null).e.length, 1);
});

test("un [CROCHET] pas encore remplacé bloque la vidéo, où qu'il soit", () => {
  const film = (dit: string, description = "d"): Video => ({ titre: "t", description, hashtags: ["#a", "#b", "#c"], scenes: [{ dit, plans: [{ texte: "x" }] }] });
  assert.equal(controlerVideo(film("On est [NOMBRE] abonnés, abonne-toi."), null).e.length, 1);
  assert.equal(controlerVideo(film("TikTok m'a payé [MONTANT RÉEL]. Abonne-toi.", "[IDÉE 1]"), null).e.length, 2);
  assert.equal(controlerVideo(film("On est {14|quatorze}, abonne-toi."), null).e.length, 0);
});

test("« duree » bloque une vidéo trop courte pour être payée ; sans ce réglage, c'est une simple remarque", () => {
  const film = (duree?: [number, number]): Video => ({ titre: "t", description: "d", hashtags: ["#a", "#b", "#c"], duree, scenes: [{ dit: "Abonne-toi.", plans: [{ texte: "x" }] }] });
  const mots = [[{ texte: "Abonne-toi.", debut: 0, fin: 50 }]];
  assert.equal(controlerVideo(film([70, 90]), mots).e.length, 1);
  assert.equal(controlerVideo(film(), mots).e.length, 0);
});
