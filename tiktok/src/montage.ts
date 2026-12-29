/** De la voix au montage : quand commence chaque plan, quand s'allume chaque élément. Commun à tous les formats. */
import { aerer, calerPlans, chercher, declencheurs, lignes, masquer, type PlanCale } from "./texte";
import type { Video, Voix } from "./types";

export const monter = (video: Video, voix: Voix, fps: number, durationInFrames: number) => {
  const { scenes, morceaux } = aerer(voix.scenes);
  const { plans } = calerPlans(video.scenes, scenes);
  const cales = plans.map((p, i) => {
    const de = Math.round(p.debut * fps);
    const a = i + 1 < plans.length ? Math.round(plans[i + 1].debut * fps) : durationInFrames;
    const mots = scenes[p.scene];
    const reperes = declencheurs(p.visuel).map((des) => {
      const m = des ? chercher(mots.map((x) => x.texte), des) : -1;
      return m < 0 ? 0 : Math.max(0, mots[m].debut - 0.1 - p.debut);
    });
    const m = p.accent ? chercher(mots.map((x) => x.texte), p.accent) : -1;
    const accent = m < 0 ? null : Math.round(mots[m].debut * fps) - de;
    const e = p.eclair ? chercher(mots.map((x) => x.texte), p.eclair) : -1;
    const eclair = e < 0 ? null : Math.round(mots[e].debut * fps);
    return { p, de, duree: a - de, reperes, accent, eclair };
  });
  // La mascotte ne quitte pas l'écran tant que la pose et la place ne changent pas.
  const poses: { pose: NonNullable<PlanCale["mascotte"]>; vedette: boolean; bas: number; de: number; duree: number }[] = [];
  for (const { p, de, duree } of cales) {
    if (!p.mascotte) continue;
    const der = poses[poses.length - 1];
    if (der && der.pose === p.mascotte && der.vedette === !!p.vedette && der.de + der.duree === de) der.duree += duree;
    else poses.push({ pose: p.mascotte, vedette: !!p.vedette, bas: p.vedette && p.visuel ? 75 : 0, de, duree });
  }
  // Le bouton dit déjà « Abonne-toi » : pas de sous-titre en double.
  const bouton = plans.filter((p) => p.visuel?.type === "abonnement");
  return { cales, poses, morceaux, lignes: masquer(lignes(scenes), bouton) };
};

export type Montage = ReturnType<typeof monter>;
