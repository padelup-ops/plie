import { useEffect, useMemo, useState } from "react";
import { AbsoluteFill, Audio, cancelRender, continueRender, delayRender, Easing, interpolate, Sequence, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Ciel, Confettis, Pieces } from "./Ciel";
import { Mascotte } from "./Mascotte";
import { TexteDecoupe } from "./Papier";
import { ajuster, bouts, policesPretes } from "./police";
import { SousTitres } from "./SousTitres";
import { aerer, calerPlans, chercher, lignes, masquer, type PlanCale } from "./texte";
import { C, CENTRE_X, LARGEUR, SOUS_TITRES, SUR, VIDEO } from "./theme";
import type { Video, Voix } from "./types";
import { HAUTEUR_VISUEL, VisuelVue } from "./Visuels";

export type FilmProps = { nom: string; video: Video | null; voix: Voix | null };

/** Images pendant lesquelles l'ancien plan s'efface sous le nouveau. */
const FONDU = 4;
const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

const Titre: React.FC<{ texte: string; vedette: boolean; premier: boolean; accent: number | null }> = ({ texte, vedette, premier, accent }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const b = useMemo(() => bouts(texte), [texte]);
  // Plan vedette : la partie forte prend toute la largeur. Sinon : tout le titre sur deux lignes au plus.
  const blocs = useMemo(
    () => (vedette ? b.map((x) => ajuster([x], LARGEUR - (x.fort ? 40 : 60), x.fort ? 1 : 2, x.fort ? 270 : 104)) : [ajuster(b, LARGEUR - 40, 2, 104)]),
    [b, vedette],
  );
  const coup = accent === null ? 0 : interpolate(f - accent, [0, 4, 9, 14, 19], [0, 1, -0.25, 0.35, 0], fixe);
  return (
    <div style={{ position: "absolute", left: SUR.gauche, width: LARGEUR, top: SUR.haut + (vedette ? 10 : 20), display: "grid", justifyItems: "center", gap: vedette ? 14 : 0 }}>
      {blocs.map((x, i) => {
        // Le crochet est lisible dès la première image : c'est aussi la vignette.
        const fort = x.lignes.some((l) => l.some((m) => m.fort)) ? coup : 0;
        const p = spring({ frame: f - i * 3 + (premier ? 7 : -2), fps, config: { damping: 11, stiffness: 170, mass: 0.7 } });
        return (
          <div key={i} style={{ transform: `translateY(${(1 - p) * -50}px) scale(${0.7 + 0.3 * p + 0.09 * fort}) rotate(${(1 - p) * -4 - 3 * fort}deg)`, position: "relative", zIndex: fort ? 1 : 0, opacity: Math.min(1, p * 2) }}>
            <TexteDecoupe lignes={x.lignes} taille={x.taille} interligne={vedette ? 1.04 : 1.1} />
          </div>
        );
      })}
    </div>
  );
};

const Vue: React.FC<{ plan: PlanCale; duree: number; premier: boolean; dernier: boolean; reperes: number[]; accent: number | null }> = ({ plan, duree, premier, dernier, reperes, accent }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const entree = spring({ frame: f - 1, fps, config: { damping: 14, stiffness: 150, mass: 0.8 } });
  const sortie = dernier ? 0 : interpolate(f, [duree - 4, duree + FONDU], [0, 1], { ...fixe, easing: Easing.inOut(Easing.quad) });
  const vedette = !!plan.vedette;
  return (
    <AbsoluteFill style={{ opacity: 1 - sortie, transform: `translateX(${-120 * sortie}px)` }}>
      {plan.visuel && (
        <div
          style={{
            position: "absolute", left: CENTRE_X - 540, width: 1080, top: vedette ? SOUS_TITRES.y - 10 : SUR.haut + 262, height: vedette ? 180 : HAUTEUR_VISUEL,
            display: "grid", justifyItems: "center", alignItems: plan.visuel.type === "capture" && plan.visuel.cadre === "decoupe" ? "start" : "center",
            transform: `translateX(${(1 - entree) * 240}px) scale(${0.88 + 0.12 * entree}) rotate(${(1 - entree) * 3}deg)`, opacity: Math.min(1, entree * 1.8),
          }}
        >
          <VisuelVue v={plan.visuel} duree={duree} reperes={reperes} />
        </div>
      )}
      {plan.texte && <Titre texte={plan.texte} vedette={vedette} premier={premier} accent={accent} />}
    </AbsoluteFill>
  );
};

/** Pour régler la mise en page : montre les zones que l'interface TikTok recouvre. */
const Zones: React.FC = () => (
  <svg width={VIDEO.width} height={VIDEO.height} style={{ position: "absolute" }} fill="rgba(255,0,80,.28)">
    <rect width={VIDEO.width} height={SUR.haut} />
    <rect y={VIDEO.height - SUR.bas} width={VIDEO.width} height={SUR.bas} />
    <path d={`M0 267H${VIDEO.width}M0 ${VIDEO.height - 267}H${VIDEO.width}`} stroke="#ff0050" strokeWidth={6} strokeDasharray="24 16" />
    <rect x={VIDEO.width - SUR.droite} y={SUR.haut} width={SUR.droite} height={VIDEO.height - SUR.haut - SUR.bas} />
  </svg>
);

export const Film: React.FC<FilmProps & { zones?: boolean }> = ({ nom, video, voix, zones }) => {
  const { fps, durationInFrames } = useVideoConfig();
  const [pret, setPret] = useState(false);
  const [attente] = useState(() => delayRender("polices"));
  useEffect(() => {
    policesPretes().then(() => setPret(true)).catch(cancelRender);
  }, []);
  useEffect(() => {
    if (pret) continueRender(attente);
  }, [pret, attente]);

  const montage = useMemo(() => {
    if (!video || !voix) return null;
    const { scenes, morceaux } = aerer(voix.scenes);
    const { plans } = calerPlans(video.scenes, scenes);
    const cales = plans.map((p, i) => {
      const de = Math.round(p.debut * fps);
      const a = i + 1 < plans.length ? Math.round(plans[i + 1].debut * fps) : durationInFrames;
      const mots = scenes[p.scene];
      const reperes =
        p.visuel?.type === "liste"
          ? p.visuel.items.map((it) => {
              const m = it.des ? chercher(mots.map((x) => x.texte), it.des) : -1;
              return m < 0 ? 0 : Math.max(0, mots[m].debut - 0.1 - p.debut);
            })
          : [];
      const m = p.accent ? chercher(mots.map((x) => x.texte), p.accent) : -1;
      const accent = m < 0 ? null : Math.round(mots[m].debut * fps) - de;
      return { p, de, duree: a - de, reperes, accent };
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
  }, [video, voix, fps, durationInFrames]);

  if (!montage) return <AbsoluteFill style={{ background: C.ciel }} />;
  if (!pret) return null;
  const { cales, poses } = montage;
  return (
    <AbsoluteFill style={{ background: C.ciel, overflow: "hidden" }}>
      <Ciel changements={cales.slice(1).map((c) => c.de)} />
      {poses.filter((p) => p.pose === "celebration" && p.vedette).map((p) => (
        <Sequence key={p.de} from={p.de} durationInFrames={p.duree} name="confettis">
          <Confettis />
        </Sequence>
      ))}
      {cales.filter((c) => c.accent !== null).map((c) => (
        <Sequence key={c.de} from={c.de + c.accent! - 3} name="pièces">
          <Pieces />
        </Sequence>
      ))}
      {[true, false].map((vedette) => (
        <AbsoluteFill key={String(vedette)} style={{ zIndex: vedette ? 1 : 3 }}>
          {poses.map((p, i) =>
            p.vedette !== vedette ? null : (
              <Sequence key={p.de} from={p.de} durationInFrames={p.duree + FONDU} name={`mascotte ${p.pose}`}>
                <Mascotte pose={p.pose} vedette={p.vedette} bas={p.bas} duree={i + 1 < poses.length ? p.duree : 1e6} arrivee={i === 0 ? "deja" : !p.vedette && !poses[i - 1].vedette ? "saut" : "vol"} />
              </Sequence>
            ),
          )}
        </AbsoluteFill>
      ))}
      <AbsoluteFill style={{ zIndex: 2 }}>
        {cales.map((c, i) => (
          <Sequence key={c.de} from={c.de} durationInFrames={c.duree + FONDU} name={`plan ${i + 1}`}>
            <Vue plan={c.p} duree={c.duree} premier={i === 0} dernier={i === cales.length - 1} reperes={c.reperes} accent={c.accent} />
          </Sequence>
        ))}
      </AbsoluteFill>
      <AbsoluteFill style={{ zIndex: 4 }}>
        <SousTitres lignes={montage.lignes} />
      </AbsoluteFill>
      {zones && <AbsoluteFill style={{ zIndex: 5 }}><Zones /></AbsoluteFill>}
      {montage.morceaux.map((m, i) => (
        <Sequence key={i} from={Math.round((m.de + m.decalage) * fps)} durationInFrames={m.a ? Math.round((m.a - m.de) * fps) : undefined} name={`voix ${i + 1}`}>
          <Audio src={staticFile(`voix/${nom}.mp3`)} startFrom={Math.round(m.de * fps)} />
        </Sequence>
      ))}
    </AbsoluteFill>
  );
};
