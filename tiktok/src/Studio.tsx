/**
 * Le format « studio » : fond sombre, un titre avec une bande de papier, une grande maquette, et l'avion sur sa piste de
 * décollage. Le cadre ne bouge pas ; seul son contenu change, au mot près. Tout le texte tient dans la zone sûre.
 */
import { useMemo } from "react";
import { AbsoluteFill, Audio, Easing, interpolate, random, Sequence, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Confettis, Pieces } from "./Ciel";
import { Figure, IMAGES } from "./Mascotte";
import type { Montage } from "./montage";
import { type Bout, bouts, GRAS, largeurTexte, MONO } from "./police";
import { Hauteur, S, tient } from "./StudioBase";
import { VisuelStudio } from "./StudioVisuels";
import { declencheurs, type Ligne } from "./texte";
import { CENTRE_X, LARGEUR, SUR, VIDEO } from "./theme";
import type { Pose, Teinte, Visuel } from "./types";

const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
/** De haut en bas : la progression, le titre, le panneau, les sous-titres, puis la piste. */
const PANNEAU = { haut: 588, bas: 1176 };
const SCENE_HAUT = 738;
const PAROLES = { y: 1190, h: 106 };
const HORIZON = 1318;
/** Le contenu d'avant s'efface pendant ces images. */
const SORTIE = 5;

type Cale = Montage["cales"][number];

/** La bande de papier : elle se déroule de gauche à droite, et le texte passe en sombre dessous. */
const Ruban: React.FC<{ t: string; taille: number; p: number; couleur?: string; angle?: number; base?: string }> = ({ t, taille, p, couleur = S.papier, angle = -1.3, base = S.texte }) => {
  const [mx, my] = [taille * 0.15, taille * 0.03];
  return (
    <span style={{ position: "relative", display: "inline-block", whiteSpace: "pre" }}>
      <span style={{ color: base, clipPath: `inset(-20% -20% -20% ${p * 100}%)`, opacity: p >= 1 ? 0 : 1 }}>{t}</span>
      {p > 0 && (
        <span style={{ position: "absolute", left: -mx, right: -mx, top: -my, bottom: -my, transform: `rotate(${angle}deg)`, clipPath: `inset(-40% ${(1 - p) * 100}% -40% -10%)`, filter: "drop-shadow(0 8px 14px rgba(0,0,0,.4))" }}>
          <span style={{ position: "absolute", inset: 0, background: `linear-gradient(100deg, ${couleur} 62%, color-mix(in srgb, ${couleur} 82%, #6b7aa5))`, clipPath: "polygon(0.6% 6%, 30% 2%, 62% 5%, 99.2% 0, 100% 52%, 99% 97%, 66% 100%, 35% 96%, 0 99%, 0.9% 48%)" }} />
          <span style={{ position: "absolute", left: mx, top: my, color: S.encre }}>{t}</span>
        </span>
      )}
    </span>
  );
};

const Surtitre: React.FC<{ children: string }> = ({ children }) => (
  <div style={{ fontFamily: MONO, fontSize: 29, lineHeight: 1, letterSpacing: "0.2em", textTransform: "uppercase", whiteSpace: "nowrap", color: S.doux }}>{children}</div>
);

const deroule = (f: number, de: number, duree = 9) => interpolate(f, [de, de + duree], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });

/** Le titre d'un plan ordinaire : une ligne, à droite du numéro quand il y en a un. */
const TitreLigne: React.FC<{ b: Bout[]; surtitre?: string; decale: number }> = ({ b, surtitre, decale }) => {
  const f = useCurrentFrame();
  const place = LARGEUR - decale - 16;
  // Chaque bande de papier déborde un peu de son mot : on compte la marge.
  const large = (t: number) => b.reduce((n, x) => n + largeurTexte(x.t, t, GRAS) + (x.fort ? 0.36 * t : 0), 0) + (b.length - 1) * 0.12 * t;
  const taille = Math.min(88, (88 * place) / large(88));
  const p = deroule(f, 0, 7);
  return (
    <div style={{ position: "absolute", left: SUR.gauche + decale, top: 418, width: place, transform: `translateX(${(1 - p) * 60}px)`, opacity: p }}>
      {surtitre && <Surtitre>{surtitre}</Surtitre>}
      <div style={{ display: "flex", alignItems: "center", gap: 0.12 * taille, height: 104, marginTop: 14, fontFamily: GRAS, fontSize: taille, lineHeight: 1.12, letterSpacing: "-0.015em", whiteSpace: "nowrap" }}>
        {b.map((x, i) => (x.fort ? <span key={i} style={{ margin: `0 ${0.18 * taille}px` }}><Ruban t={x.t} taille={taille} p={deroule(f, 4)} /></span> : <span key={i} style={{ color: S.texte }}>{x.t}</span>))}
      </div>
    </div>
  );
};

/** Le grand titre d'un plan vedette : une ligne par bout, aussi grande que possible. */
const TitreGrand: React.FC<{ b: Bout[]; surtitre?: string; premier: boolean }> = ({ b, surtitre, premier }) => {
  const f = useCurrentFrame();
  // La toute première image sert de vignette : le titre y est déjà complet.
  const p = premier ? 1 : deroule(f, 0, 7);
  const claque = premier ? interpolate(f, [0, 4, 10], [1.07, 0.985, 1], fixe) : 1;
  return (
    <div style={{ position: "absolute", left: SUR.gauche, top: 402, width: LARGEUR, height: SCENE_HAUT - 402 - 20, display: "flex", flexDirection: "column", justifyContent: "space-between", transform: `translateX(${(1 - p) * 70}px) scale(${claque})`, transformOrigin: "0 50%", opacity: p }}>
      {surtitre && <Surtitre>{surtitre}</Surtitre>}
      <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "center", gap: 6, paddingTop: 16, fontFamily: GRAS, lineHeight: 1.06, letterSpacing: "-0.02em" }}>
        {b.map((x, i) => {
          const taille = tient(x.t, x.fort ? 160 : 98, LARGEUR - (x.fort ? 80 : 20));
          return <div key={i} style={{ fontSize: taille, color: S.texte, whiteSpace: "nowrap", marginLeft: x.fort ? taille * 0.15 : 0, marginTop: b[i - 1]?.fort ? 22 : 0 }}>{x.fort ? <Ruban t={x.t} taille={taille} p={premier ? 1 : deroule(f, 4)} angle={-1.6} /> : x.t}</div>;
        })}
      </div>
    </div>
  );
};

/** La barre de progression : une ligne de vol par étape, avec l'avion à la pointe. */
const Progression: React.FC<{ etapes: { n: number; de: number; a: number }[]; total: number }> = ({ etapes, total }) => {
  const f = useCurrentFrame();
  const i = etapes.findIndex((e) => f >= e.de && f < e.a);
  const [debut, fin] = [etapes[0].de, etapes[etapes.length - 1].a];
  const o = interpolate(f, [debut, debut + 6, fin - 4, fin], [0, 1, 1, 0], fixe);
  if (o <= 0) return null;
  const pas = (LARGEUR + 14) / total;
  const e = etapes[Math.max(0, i)];
  const part = interpolate(f, [e.de, e.a], [0, 1], fixe);
  const change = spring({ frame: f - e.de, fps: 30, config: { damping: 12, stiffness: 200, mass: 0.7 } });
  const tete = SUR.gauche + pas * (e.n - 1) + (pas - 14) * part;
  return (
    <div style={{ opacity: o }}>
      {Array.from({ length: total }, (_, k) => (
        <div key={k} style={{ position: "absolute", left: SUR.gauche + pas * k, top: 398, width: pas - 14, height: 8, borderRadius: 8, background: S.bord, overflow: "hidden" }}>
          <div style={{ width: `${k + 1 < e.n ? 100 : k + 1 === e.n ? part * 100 : 0}%`, height: 8, borderRadius: 8, background: S.papier }} />
        </div>
      ))}
      <svg width={44} height={44} viewBox="0 0 48 48" style={{ position: "absolute", left: tete - 16, top: 380, overflow: "visible" }}>
        <path d="M4 26L46 6 32 42 22 31Z" fill="#fff" stroke={S.fond} strokeWidth={5} strokeLinejoin="round" paintOrder="stroke" />
        <path d="M22 31L46 6 26 34 24 42Z" fill={S.rouge} />
      </svg>
      <div style={{ position: "absolute", left: SUR.gauche, top: 430, width: 118, height: 118, borderRadius: 34, background: "linear-gradient(160deg, #fff, #cfd9ef)", boxShadow: "0 16px 34px rgba(0,0,0,.5)", display: "grid", placeItems: "center", fontFamily: GRAS, fontSize: 82, lineHeight: 1, color: S.encre, transform: `scale(${0.6 + 0.4 * change}) rotate(${(1 - change) * -14}deg)` }}>
        {e.n}
      </div>
    </div>
  );
};

const POUSSIERES = Array.from({ length: 34 }, (_, i) => ({ x: random(`sx${i}`) * 1080, y: random(`sy${i}`) * 1500, r: 1.5 + random(`sr${i}`) * 3.5, v: 0.25 + random(`sv${i}`) * 0.7, o: 0.12 + random(`so${i}`) * 0.4 }));

/** Une lumière dans le ciel et sur l'horizon : elle change d'une partie à l'autre, le décor ne reste jamais le même 70 secondes. */
const TEINTES: Record<Teinte, [ciel: string, horizon: string]> = {
  bleu: ["#2f5dff", "#7fb2ff"],
  vert: ["#0fa97a", "#5ff0b8"],
  or: ["#b77a08", "#ffd878"],
  rouge: ["#c22a3c", "#ff8f86"],
  violet: ["#6a3df0", "#b79bff"],
};
const Lumiere: React.FC<{ teinte: Teinte; o: number }> = ({ teinte, o }) => {
  const f = useCurrentFrame();
  const [ciel, horizon] = TEINTES[teinte];
  const x = (v: number, d: number) => Math.sin(f / v + d) * 70;
  return (
    <AbsoluteFill style={{ opacity: o }}>
      <div style={{ position: "absolute", left: -260 + x(70, 0), top: -330, width: 1100, height: 760, background: `radial-gradient(closest-side, ${ciel}, transparent)`, opacity: 0.5, transform: "rotate(-16deg)" }} />
      <div style={{ position: "absolute", left: 420 + x(90, 2), top: -250, width: 940, height: 640, background: `radial-gradient(closest-side, ${horizon}, transparent)`, opacity: 0.2, transform: "rotate(12deg)" }} />
      <div style={{ position: "absolute", left: CENTRE_X - 800, top: HORIZON - 190, width: 1600, height: 380, background: `radial-gradient(closest-side, ${horizon}, transparent)`, opacity: 0.3 }} />
    </AbsoluteFill>
  );
};

/** Une piste de décollage la nuit. z : la distance parcourue ; elle file à chaque changement de plan. */
const Piste: React.FC<{ z: number }> = ({ z }) => {
  const f = useCurrentFrame();
  const pt = (x: number, d: number) => [CENTRE_X + (x * 760) / d, HORIZON + 610 / d];
  const quad = (x0: number, x1: number, d0: number, d1: number) => `M${pt(x0, d0)}L${pt(x1, d0)}L${pt(x1, d1)}L${pt(x0, d1)}Z`;
  return (
    <AbsoluteFill style={{ background: `radial-gradient(900px 760px at ${CENTRE_X}px 700px, #16203a, transparent 72%), linear-gradient(${S.fond}, #0a1020 ${HORIZON}px, #05070f)` }}>
      <svg width={VIDEO.width} height={VIDEO.height}>
        <defs>
          <linearGradient id="sol" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#2a3a63" /><stop offset=".25" stopColor="#151e38" /><stop offset="1" stopColor="#0b1020" /></linearGradient>
          <radialGradient id="lueur">{[[0, 0.42], [0.25, 0.26], [0.5, 0.11], [0.75, 0.03], [1, 0]].map(([o, a]) => <stop key={o} offset={o} stopColor="#7fb2ff" stopOpacity={a} />)}</radialGradient>
        </defs>
        {POUSSIERES.map((p, i) => <circle key={i} cx={p.x + Math.sin(f / 40 + i) * 14} cy={(((p.y - f * p.v) % 1500) + 1500) % 1500} r={p.r} fill="#cfe0ff" opacity={p.o * (0.7 + 0.3 * Math.sin(f / 18 + i * 2))} />)}
        <ellipse cx={CENTRE_X} cy={HORIZON} rx={760} ry={170} fill="url(#lueur)" />
        <path d={quad(-1, 1, 0.9, 40)} fill="url(#sol)" />
        <path d={`M0 ${HORIZON}H1080`} stroke="#8fb4ff" strokeWidth={2} opacity={0.32} />
        {Array.from({ length: 22 }, (_, k) => {
          const d = 0.85 + (k + 1 - (z % 1)) * 0.62;
          const o = interpolate(d, [0.85, 1.4, 5, 13], [0.2, 0.9, 0.65, 0], fixe);
          return (
            <g key={k} opacity={o}>
              <path d={quad(-0.022, 0.022, d, d + 0.3)} fill="#e9f0ff" />
              {[-1.06, 1.06].map((x) => {
                const [cx, cy] = pt(x, d);
                return <g key={x}><circle cx={cx} cy={cy} r={26 / d} fill={S.jaune} opacity={0.2} /><circle cx={cx} cy={cy} r={10 / d} fill={S.jaune} /></g>;
              })}
            </g>
          );
        })}
      </svg>
    </AbsoluteFill>
  );
};

const Avion: React.FC<{ cales: Cale[] }> = ({ cales }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const i = cales.reduce((n, c, k) => (f >= c.de ? k : n), 0);
  const poseDe = (k: number): Pose => (k < 0 ? "salut" : (cales[k].p.mascotte ?? poseDe(k - 1)));
  const pose = poseDe(i);
  const change = i > 0 && poseDe(i - 1) !== pose;
  const t = f - cales[i].de;
  const saut = i ? Math.sin(Math.PI * interpolate(t, [0, 13], [0, 1], fixe)) : 0;
  const pousse = change ? spring({ frame: t, fps, config: { damping: 11, stiffness: 190, mass: 0.7 } }) : 1;
  const grand = spring({ frame: t, fps, config: { damping: 18, stiffness: 120 } });
  const taille = (k: number) => (k >= 0 && cales[k].p.vedette ? 1 : 0.86);
  const e = taille(i - 1) + (taille(i) - taille(i - 1)) * (i ? grand : 1);
  const im = IMAGES[pose];
  const h = Math.sqrt((300 * 232 * im.h) / im.l);
  const l = (h * im.l) / im.h;
  const y = 1438 - 34 * saut + Math.sin(f / 14) * 7;
  return (
    <>
      <div style={{ position: "absolute", left: CENTRE_X - 260, top: 1424 - 210, width: 520, height: 420, background: "radial-gradient(closest-side, rgba(255,84,80,.26), transparent)" }} />
      <div style={{ position: "absolute", left: CENTRE_X - 105 + 12 * saut, top: 1530, width: 210 - 24 * saut, height: 26, borderRadius: "50%", background: "#000", opacity: 0.5 - 0.2 * saut, filter: "blur(9px)" }} />
      <div style={{ position: "absolute", left: CENTRE_X - l / 2, top: y - h / 2, width: l, height: h, transform: `scale(${e * (0.75 + 0.25 * pousse)}) rotate(${Math.sin(f / 19) * 2.2 - 9 * saut}deg)` }}>
        <Figure pose={pose} l={l} h={h} e={0.6} vedette={false} />
      </div>
    </>
  );
};

/** Les sous-titres : le mot dit reçoit sa bande jaune, les suivants attendent en gris. */
const Paroles: React.FC<{ lignes: Ligne[] }> = ({ lignes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = f / fps;
  const ligne = lignes.find((l) => t >= l.debut && t < l.fin);
  if (!ligne) return null;
  const actif = ligne.mots.reduce((n, m, i) => (t >= m.debut - 0.02 ? i : n), 0);
  const taille = tient(ligne.mots.map((m) => m.texte).join(" "), 76, LARGEUR - 40 - ligne.mots.length * 10);
  return (
    <div style={{ position: "absolute", left: SUR.gauche, width: LARGEUR, top: PAROLES.y, height: PAROLES.h, display: "flex", justifyContent: "center", alignItems: "center", gap: taille * 0.3, fontFamily: GRAS, fontSize: taille, lineHeight: 1.12, letterSpacing: "-0.01em", whiteSpace: "nowrap" }}>
      {ligne.mots.map((m, i) => {
        const p = i === actif ? interpolate(t - m.debut, [-0.02, Math.min(0.16, (m.fin - m.debut) * 0.6)], [0.25, 1], fixe) : 0;
        return <span key={i} style={{ position: "relative", zIndex: i === actif ? 1 : 0 }}><Ruban t={m.texte} taille={taille} p={p} couleur={S.jaune} angle={i % 2 ? 1.2 : -1.2} base={i > actif ? "rgba(200,214,248,.42)" : S.texte} /></span>;
      })}
    </div>
  );
};

/** Un visuel et la zone qu'il occupe. Il entre vite, et s'efface sous le suivant. */
const Bloc: React.FC<{ v: Visuel; duree: number; reperes: number[]; vedette: boolean; premier: boolean; dernier: boolean }> = ({ v, duree, reperes, vedette, premier, dernier }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const entree = premier ? 1 : spring({ frame: f, fps, config: { damping: 20, stiffness: 170, mass: 0.7 } });
  const sortie = dernier ? 0 : interpolate(f, [duree - 2, duree + SORTIE], [0, 1], fixe);
  const haut = vedette ? SCENE_HAUT : PANNEAU.haut;
  const h = PANNEAU.bas - haut;
  return (
    <div style={{ position: "absolute", left: SUR.gauche, top: haut, width: LARGEUR, height: h, borderRadius: 44, overflow: vedette ? "visible" : "hidden", display: "grid", placeItems: "center", opacity: Math.min(1, entree * 1.3) * (1 - sortie), transform: `scale(${(0.94 + 0.06 * entree) * (1 + 0.04 * sortie)})`, filter: sortie > 0 ? `blur(${sortie * 14}px)` : undefined }}>
      <Hauteur.Provider value={vedette ? h - 14 : h}>
        <VisuelStudio v={v} duree={duree} reperes={reperes} />
      </Hauteur.Provider>
    </div>
  );
};

export const Studio: React.FC<{ montage: Montage }> = ({ montage }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { cales } = montage;

  // Les éclairages demandés, chacun jusqu'au suivant.
  const lumieres = useMemo(() => cales.filter((c) => c.p.teinte).map((c, i, l) => ({ teinte: c.p.teinte!, de: i ? c.de : -30, a: l[i + 1]?.de ?? 1e6 })), [cales]);
  // Un petit coup de caméra à chaque montant prononcé.
  const zoom = cales.reduce((s, c) => (c.accent === null ? s : s + interpolate(f - c.de - c.accent, [-2, 3, 20], [0, 0.028, 0], fixe)), 1);

  const { blocs, cadres, etapes, total } = useMemo(() => {
    const blocs: { v: Visuel; de: number; duree: number; reperes: number[]; vedette: boolean }[] = [];
    // Le panneau reste en place d'un plan ordinaire à l'autre.
    const cadres: { de: number; a: number }[] = [];
    const etapes: { n: number; de: number; a: number }[] = [];
    for (const { p, de, duree, reperes } of cales) {
      const b = blocs[blocs.length - 1];
      if (p.suite && b) b.duree += duree;
      else if (p.visuel) blocs.push({ v: p.visuel, de, duree, reperes, vedette: !!p.vedette });
      const c = cadres[cadres.length - 1];
      if (!p.vedette) {
        if (c?.a === de) c.a += duree;
        else cadres.push({ de, a: de + duree });
      }
      if (p.etape) {
        const e = etapes[etapes.length - 1];
        if (e?.n === p.etape) e.a = de + duree;
        else etapes.push({ n: p.etape, de, a: de + duree });
      }
    }
    return { blocs, cadres, etapes, total: Math.max(0, ...etapes.map((e) => e.n)) };
  }, [cales]);

  const elan = cales.slice(1).reduce((s, c) => s + interpolate(f, [c.de - 3, c.de + 15], [0, 2.4], { ...fixe, easing: Easing.inOut(Easing.cubic) }), 0);
  const fete = cales.filter((c) => c.p.mascotte === "celebration" && c.p.vedette);

  return (
    <AbsoluteFill>
      <Piste z={f * 0.035 + elan} />
      {lumieres.map((l) => {
        const o = interpolate(f, [l.de - 4, l.de + 14, l.a - 4, l.a + 14], [0, 1, 1, 0], fixe);
        return o > 0 && <Lumiere key={l.de} teinte={l.teinte} o={o} />;
      })}
      {cales.filter((c) => c.accent !== null).map((c) => <Sequence key={c.de} from={c.de + c.accent! - 3} name="pièces"><AbsoluteFill style={{ opacity: 0.85 }}><Pieces /></AbsoluteFill></Sequence>)}
      {fete.map((c) => <Sequence key={c.de} from={c.de} durationInFrames={c.duree} name="confettis"><AbsoluteFill style={{ opacity: 0.8 }}><Confettis /></AbsoluteFill></Sequence>)}
      <AbsoluteFill style={{ transform: `scale(${zoom})`, transformOrigin: `${CENTRE_X}px 800px` }}>
        {cadres.map((c) => {
          const o = interpolate(f, [c.de - 1, c.de + 7, c.a - 1, c.a + 5], [0, 1, 1, 0], fixe);
          return o > 0 && <div key={c.de} style={{ position: "absolute", left: SUR.gauche, top: PANNEAU.haut, width: LARGEUR, height: PANNEAU.bas - PANNEAU.haut, borderRadius: 44, background: "radial-gradient(620px 460px at 50% 40%, #1b2543, #0e1424)", boxShadow: `inset 0 0 0 3px ${S.bord}`, opacity: o, transform: `scale(${0.97 + 0.03 * o})` }} />;
        })}
        {blocs.map((b, i) => (
          <Sequence key={b.de} from={b.de} durationInFrames={b.duree + SORTIE} name={b.v.type}>
            <Bloc {...b} premier={i === 0} dernier={i === blocs.length - 1} />
          </Sequence>
        ))}
        {total > 0 && <Progression etapes={etapes} total={total} />}
        {cales.map((c, i) => c.p.texte && (
          <Sequence key={c.de} from={c.de} durationInFrames={c.duree} name={c.p.texte}>
            {c.p.vedette ? <TitreGrand b={bouts(c.p.texte)} surtitre={c.p.surtitre} premier={i === 0} /> : <TitreLigne b={bouts(c.p.texte)} surtitre={c.p.surtitre} decale={c.p.etape ? 146 : 0} />}
          </Sequence>
        ))}
      </AbsoluteFill>
      <Avion cales={cales} />
      <Paroles lignes={montage.lignes} />
      <Bruitages cales={cales} blocs={blocs} fps={fps} fete={fete.map((c) => c.de)} />
    </AbsoluteFill>
  );
};

/** Un clic quand un élément s'allume, un coup sourd quand ça bloque. Toujours loin sous la voix. */
const Bruitages: React.FC<{ cales: Cale[]; blocs: { v: Visuel; de: number; reperes: number[] }[]; fps: number; fete: number[] }> = ({ cales, blocs, fps, fete }) => {
  const sons: { de: number; nom: string; volume: number }[] = [];
  cales.slice(1).forEach((c) => sons.push({ de: Math.max(0, c.de - 3), nom: "souffle", volume: 0.1 }));
  for (const b of blocs) {
    const des = declencheurs(b.v);
    b.reperes.forEach((r, k) => {
      if (!des[k]) return;
      const v = b.v;
      if (v.type === "compteur") return void sons.push({ de: b.de + Math.round(r * fps), nom: v.mystere ? "tampon" : "ding", volume: v.mystere ? 0.3 : 0.16 });
      const lourd = (v.type === "regles" && !v.items[k].vrai) || (v.type === "examen" && k === b.reperes.length - 1) || v.type === "decalage" || (v.type === "formulaire" && !!v.champs[k].manque);
      sons.push({ de: b.de + Math.round(r * fps), nom: lourd ? "tampon" : "clic", volume: lourd ? 0.42 : 0.2 });
    });
    if (b.v.type === "abonnement") sons.push({ de: b.de + 21, nom: "clic", volume: 0.25 });
  }
  cales.forEach((c) => c.accent !== null && c.p.visuel?.type !== "compteur" && sons.push({ de: c.de + c.accent, nom: "ding", volume: 0.12 }));
  fete.filter((de) => de > 0).forEach((de) => sons.push({ de, nom: "ding", volume: 0.14 }));
  return <>{sons.map((s, i) => <Sequence key={i} from={s.de} name={s.nom}><Audio src={staticFile(`sons/${s.nom}.mp3`)} volume={s.volume} /></Sequence>)}</>;
};
