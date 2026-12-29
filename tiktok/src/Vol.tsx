/**
 * Le format « vol » : un seul plan-séquence. Les panneaux flottent dans le ciel, et la caméra suit l'avion de l'un à
 * l'autre à travers les nuages. Tout est placé en 3D (x, y, z) puis projeté : ce qui est à 1 000 de la caméra a sa
 * taille normale. À l'arrêt, un panneau tombe donc exactement dans la zone sûre de TikTok.
 */
import { useMemo } from "react";
import { AbsoluteFill, Audio, Easing, Freeze, interpolate, interpolateColors, Loop, random, Sequence, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Confettis, NUAGE, Pieces } from "./Ciel";
import { Figure, IMAGES } from "./Mascotte";
import type { Montage } from "./montage";
import { TexteDecoupe } from "./Papier";
import { ajuster, bouts, largeurTexte, TITRE } from "./police";
import type { Ligne } from "./texte";
import { C, CENTRE_X, LARGEUR, SOUS_TITRES, SUR, VIDEO } from "./theme";
import type { Ambiance, Pose } from "./types";
import { HAUTEUR_VISUEL, VisuelVue } from "./Visuels";

const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const FOCALE = 1000;
/** Le point de fuite, en hauteur : le milieu des panneaux. */
const FUITE_Y = 800;
/** Distance entre deux panneaux. */
const PAS = 2600;
/** D'un panneau au suivant. Le suivant se voit au loin, au-dessus ou en dessous du texte, jamais derrière. */
const DIRECTIONS = [[900, -2150], [-1000, 2900], [-700, -2200], [1050, 2850], [-950, -2100], [800, 2950]] as const;
const ALLURE = Easing.bezier(0.65, 0, 0.12, 1);

const CIELS: Record<Ambiance, { haut: string; milieu: string; bas: string; nuage: string; ombre: string; trace: string }> = {
  jour: { haut: "#2f8ff2", milieu: "#7cc0ff", bas: "#d3ecff", nuage: "#ffffff", ombre: "#bcd9fa", trace: "#1f6fd6" },
  orage: { haut: "#10162e", milieu: "#2c3a68", bas: "#64759f", nuage: "#5a6a96", ombre: "#33406a", trace: "#a9c1f5" },
  eclaircie: { haut: "#2a9df4", milieu: "#8fd6ff", bas: "#fff1c2", nuage: "#ffffff", ombre: "#c5e2f6", trace: "#1f6fd6" },
  couchant: { haut: "#4a2f9e", milieu: "#f0648a", bas: "#ffc46b", nuage: "#ffe0cf", ombre: "#f59aa0", trace: "#fff0d6" },
  nuit: { haut: "#050a24", milieu: "#152660", bas: "#3f5bb5", nuage: "#33478c", ombre: "#1c2b63", trace: "#ffe28a" },
  aube: { haut: "#3f7be8", milieu: "#ffb38f", bas: "#ffe9a3", nuage: "#fff4e6", ombre: "#ffc9ad", trace: "#ffffff" },
};

interface Point { x: number; y: number; z: number }
interface Etat { cam: Point & { r: number }; i: number; e: number; vitesse: number }

/** Les panneaux dans l'espace, et la caméra à chaque image. */
const tracer = (m: Montage) => {
  const S: (Point & { r: number })[] = [];
  m.cales.forEach((_, i) => {
    const [dx, dy] = i ? DIRECTIONS[(i - 1) % DIRECTIONS.length] : [0, 0];
    const a = S[i - 1] ?? { x: 0, y: 0, z: -PAS };
    S.push({ x: a.x + dx, y: a.y + dy, z: a.z + PAS, r: i ? (random(`r${i}`) - 0.5) * 3 : 0 });
  });
  const trajets = m.cales.map((c, i) => {
    const scene = i > 0 && m.cales[i - 1].p.scene !== c.p.scene;
    const avant = i ? Math.min(scene ? 10 : 6, m.cales[i - 1].duree * 0.4) : 0;
    return { scene, de: Math.round(c.de - avant), a: c.de + (scene ? 11 : 10) };
  });
  const repos = (i: number, f: number) => {
    const t = interpolate((f - m.cales[i].de) / Math.max(1, m.cales[i].duree), [-0.2, 1.3], [-0.2, 1.3], fixe);
    const entree = i ? 0 : interpolate(f, [0, 13], [230, 0], { ...fixe, easing: Easing.out(Easing.back(1.4)) });
    return { x: S[i].x + 13 * Math.sin(f / 31 + i), y: S[i].y + 9 * Math.sin(f / 23 + i * 2), z: S[i].z - FOCALE - 45 + 72 * t - entree, r: S[i].r + 0.6 * Math.sin(f / 37 + i) };
  };
  const etat = (f: number): Etat => {
    let i = 0;
    while (i + 1 < trajets.length && f >= trajets[i + 1].de) i++;
    const b = repos(i, f);
    if (!i || f >= trajets[i].a) return { cam: b, i, e: 1, vitesse: 0 };
    const a = repos(i - 1, f);
    const t = (f - trajets[i].de) / (trajets[i].a - trajets[i].de);
    const e = ALLURE(t);
    const v = Math.sin(Math.PI * e);
    const mix = (u: number, w: number) => u + (w - u) * e;
    const cote = Math.sign(S[i].x - S[i - 1].x);
    return { cam: { x: mix(a.x, b.x) + v * 260 * cote, y: mix(a.y, b.y), z: mix(a.z, b.z), r: mix(a.r, b.r) + v * 13 * cote }, i, e, vitesse: v };
  };
  return { S, trajets, etat };
};
type Trace = ReturnType<typeof tracer>;

const projeter = (p: Point, cam: Point, vitesse: number) => {
  const d = p.z - cam.z;
  // Pendant la course, le champ s'ouvre : les bords filent plus vite.
  const s = (FOCALE * (1 - 0.22 * vitesse)) / d;
  return { d, s, x: (p.x - cam.x) * s, y: (p.y - cam.y) * s };
};

const Nuage: React.FC<{ nuage: string; ombre: string }> = ({ nuage, ombre }) => (
  <svg width={360} height={190} viewBox="0 0 360 190" style={{ overflow: "visible" }}>
    <path d={NUAGE} fill={ombre} transform="translate(10 26)" />
    <path d={NUAGE} fill={nuage} transform="translate(10 12)" />
    <path d="M52 112Q50 84 84 82M150 62Q172 44 200 56" fill="none" stroke={ombre} strokeWidth={7} strokeLinecap="round" opacity={0.55} transform="translate(10 12)" />
  </svg>
);

/** Le fond : couleurs, étoiles, soleil, arc-en-ciel. Il ne bouge presque pas, comme tout ce qui est très loin. */
const Fond: React.FC<{ part: (a: Ambiance) => number; teinte: (k: keyof (typeof CIELS)["jour"]) => string; cam: Point }> = ({ part, teinte, cam }) => {
  const f = useCurrentFrame();
  const [gx, gy] = [-cam.x * 0.035, -cam.y * 0.035];
  const [aube, couchant, nuit, eclaircie, jour] = [part("aube"), part("couchant"), part("nuit"), part("eclaircie"), part("jour")];
  const rayons = Math.max(aube, eclaircie * 0.8, jour * 0.45);
  const soleil = { x: CENTRE_X + 60 + gx, y: 1560 - 190 * aube + 60 * couchant + gy };
  return (
    <AbsoluteFill style={{ background: `linear-gradient(${teinte("haut")}, ${teinte("milieu")} 52%, ${teinte("bas")})` }}>
      <svg width={VIDEO.width} height={VIDEO.height}>
        {nuit > 0 && ETOILES.map((e, i) => (
          <circle key={i} cx={(((e.x + gx * 2) % 1300) + 1300) % 1300 - 100} cy={e.y + gy} r={e.r * (0.75 + 0.45 * Math.sin(f / 7 + i * 1.9))} fill="#fff" opacity={nuit * e.o} />
        ))}
        {nuit > 0 && (
          <g transform={`translate(${860 + gx} ${300 + gy})`} opacity={nuit}>
            <circle r={150} fill="#fff" opacity={0.08} />
            <circle r={92} fill="#fff3c4" />
            <path d="M-92 0A92 92 0 0 0 40 83 105 105 0 0 1 40-83 92 92 0 0 0-92 0Z" fill="#ffe08a" />
          </g>
        )}
        {rayons > 0 && (
          <g transform={`translate(${soleil.x} ${soleil.y}) rotate(${f * 0.22})`} fill="#fff" opacity={0.2 * rayons}>
            {Array.from({ length: 16 }, (_, i) => <path key={i} d="M0 0L-150 2300H150Z" transform={`rotate(${i * 22.5})`} />)}
          </g>
        )}
        {(aube > 0 || couchant > 0) && (
          <g transform={`translate(${soleil.x} ${soleil.y})`} opacity={Math.max(aube, couchant)}>
            <circle r={430} fill="#fff6d0" opacity={0.25} />
            <circle r={330} fill="#fff1b0" opacity={0.4} />
            <circle r={245} fill={couchant > aube ? "#ffe27a" : "#fff3a8"} />
          </g>
        )}
        {eclaircie > 0 && (
          <g transform={`translate(${CENTRE_X + gx} ${1650 + gy})`} fill="none" strokeWidth={46} opacity={0.72 * eclaircie}>
            {["#ff5b57", "#ff9f43", "#ffd94a", "#4fd08c", "#3f9bff", "#8a6cf0"].map((c, i) => (
              <circle key={c} r={1330 - i * 45} stroke={c} pathLength={100} strokeDasharray={`${50 * eclaircie} 100`} transform="rotate(180)" />
            ))}
          </g>
        )}
      </svg>
    </AbsoluteFill>
  );
};
const ETOILES = Array.from({ length: 110 }, (_, i) => ({ x: random(`ex${i}`) * 1300, y: random(`ey${i}`) * 1900, r: 2 + random(`er${i}`) * 5, o: 0.4 + random(`eo${i}`) * 0.6 }));

/** Des traits qui fuient depuis le point de fuite : la vitesse, ou la pluie qu'on traverse. */
const Traits: React.FC<{ n: number; graine: string; opacite: number; couleur: string; allure: number; largeur: number; long: number }> = ({ n, graine, opacite, couleur, allure, largeur, long }) => {
  const f = useCurrentFrame();
  if (opacite <= 0.01) return null;
  return (
    <svg width={VIDEO.width} height={VIDEO.height} style={{ position: "absolute", overflow: "visible" }} stroke={couleur} strokeLinecap="round" opacity={opacite}>
      {Array.from({ length: n }, (_, i) => {
        const a = random(`${graine}a${i}`) * Math.PI * 2;
        const t = (random(`${graine}t${i}`) + (f * allure) / 100) % 1;
        const r = 330 + 1250 * t * t;
        const l = long * (0.25 + t);
        const [c, s] = [Math.cos(a), Math.sin(a)];
        return <line key={i} x1={CENTRE_X + c * r} y1={FUITE_Y + s * r} x2={CENTRE_X + c * (r + l)} y2={FUITE_Y + s * (r + l)} strokeWidth={largeur * (0.4 + t)} opacity={0.35 + 0.65 * t} />;
      })}
    </svg>
  );
};

const Eclair: React.FC<{ graine: number }> = ({ graine }) => {
  const f = useCurrentFrame();
  const o = interpolate(f, [0, 1, 3, 4, 7, 13], [0, 1, 0.4, 1, 0.8, 0], fixe);
  let x = 700 + random(`fx${graine}`) * 160;
  const pts = [[x, -40]];
  for (let k = 1; k <= 7; k++) pts.push([(x += (random(`f${graine}-${k}`) - 0.56) * 260), k * 195]);
  const d = `M${pts.map((p) => p.join(" ")).join("L")}`;
  const branche = `M${pts[3].join(" ")}l-120 90 -30 130 -110 80`;
  return (
    <svg width={VIDEO.width} height={VIDEO.height} style={{ position: "absolute" }} fill="none" strokeLinejoin="round" strokeLinecap="round" opacity={o}>
      {[["#8fb4ff", 58, 0.35], ["#cfe0ff", 30, 0.7], ["#ffffff", 14, 1]].map(([c, w, a]) => (
        <g key={c} stroke={c as string} opacity={a as number}><path d={d} strokeWidth={w as number} /><path d={branche} strokeWidth={(w as number) * 0.6} /></g>
      ))}
    </svg>
  );
};

/** Le titre d'un panneau. Il se voit de loin ; le mot fort claque quand la caméra arrive. */
const Titre: React.FC<{ texte: string; vedette: boolean; accent: number | null; lf: number }> = ({ texte, vedette, accent, lf }) => {
  const blocs = useMemo(() => {
    const b = bouts(texte);
    return vedette ? b.map((x) => ajuster([x], LARGEUR - (x.fort ? 60 : 70), x.fort ? 1 : 2, x.fort ? 270 : 104)) : [ajuster(b, LARGEUR - 60, 2, 108)];
  }, [texte, vedette]);
  const claque = interpolate(lf, [1, 6, 10, 14], [0, 0.13, -0.035, 0], fixe) + (accent === null ? 0 : interpolate(lf - accent, [0, 4, 9, 14], [0, 0.12, -0.04, 0], fixe));
  return (
    <div style={{ position: "absolute", left: SUR.gauche, width: LARGEUR, top: SUR.haut + (vedette ? 16 : 24), display: "grid", justifyItems: "center", gap: vedette ? 14 : 0 }}>
      {blocs.map((x, i) => {
        const fort = x.lignes.some((l) => l.some((m) => m.fort)) ? 1 : 0;
        return (
          <div key={i} style={{ position: "relative", zIndex: fort, transform: `scale(${1 + claque * fort}) rotate(${claque * -22 * fort}deg)` }}>
            <TexteDecoupe lignes={x.lignes} taille={x.taille} interligne={vedette ? 1.04 : 1.1} />
          </div>
        );
      })}
    </div>
  );
};

/** Gros mots découpés, sans cadre. Le mot prononcé passe en jaune et saute. */
const Paroles: React.FC<{ lignes: Ligne[] }> = ({ lignes }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = f / fps;
  const ligne = lignes.find((l) => t >= l.debut && t < l.fin);
  if (!ligne) return null;
  const actif = ligne.mots.reduce((n, m, i) => (t >= m.debut - 0.02 ? i : n), 0);
  const taille = Math.min(84, (84 * (LARGEUR - 60)) / (largeurTexte(ligne.mots.map((m) => m.texte).join(" "), 84) + ligne.mots.length * 12));
  return (
    <div style={{ position: "absolute", left: CENTRE_X - LARGEUR / 2, width: LARGEUR, top: SOUS_TITRES.y, height: SOUS_TITRES.h, display: "flex", justifyContent: "center", alignItems: "center", gap: taille * 0.3, fontFamily: TITRE, fontSize: taille, lineHeight: 1, whiteSpace: "nowrap" }}>
      {ligne.mots.map((m, i) => {
        const p = i === actif ? spring({ frame: f - Math.round(m.debut * fps) + 1, fps, config: { damping: 9, stiffness: 260, mass: 0.6 } }) : 0;
        return (
          <span key={i} style={{ position: "relative", zIndex: i === actif ? 1 : 0, color: i === actif ? C.soleil : C.papier, WebkitTextStroke: `${taille * 0.26}px ${C.encre}`, paintOrder: "stroke fill", strokeLinejoin: "round", transform: `translateY(${-9 * p}px) scale(${1 + 0.1 * p}) rotate(${(i % 2 ? 2 : -2) * p}deg)`, filter: "drop-shadow(0 8px 0 rgba(5,12,34,.35))" }}>
            {m.texte}
          </span>
        );
      })}
    </div>
  );
};

/** Où se pose la mascotte à l'écran : au centre quand elle est la vedette, sinon dans le coin. */
const place = (pose: Pose, vedette: boolean, bas: number) => {
  const im = IMAGES[pose];
  const surface = vedette ? 620 * 495 : 252 * 202;
  const h = Math.sqrt((surface * im.h) / im.l);
  const l = (h * im.l) / im.h;
  return { l, h, x: vedette ? CENTRE_X + 25 : 36 + l / 2, y: vedette ? 1078 - bas : SOUS_TITRES.y - h / 2 + 60 };
};

const Avion: React.FC<{ montage: Montage; trace: Trace; etat: Etat }> = ({ montage, trace, etat }) => {
  const f = useCurrentFrame();
  const { i, e, vitesse } = etat;
  const poseDe = (k: number) => {
    for (let n = k; n >= 0; n--) {
      const p = montage.cales[n].p;
      if (p.mascotte) return { pose: p.mascotte, vedette: !!p.vedette, bas: p.vedette && p.visuel ? 75 : 0, de: montage.cales[n].de };
    }
    return { pose: "salut" as Pose, vedette: true, bas: 0, de: 0 };
  };
  const [b, a] = [poseDe(i), poseDe(Math.max(0, i - 1))];
  const ici = e >= 0.5 ? b : a;
  const [pa, pb, pi] = [place(a.pose, a.vedette, a.bas), place(b.pose, b.vedette, b.bas), place(ici.pose, ici.vedette, ici.bas)];
  const u = i ? Easing.inOut(Easing.quad)(Math.min(1, e)) : 1;
  const [dx, dy] = i ? [trace.S[i].x - trace.S[i - 1].x, trace.S[i].y - trace.S[i - 1].y] : [0, 0];
  // En route, elle prend de l'avance vers le panneau suivant, puis la caméra la rattrape.
  const x = pa.x + (pb.x - pa.x) * u + vitesse * dx * 0.2;
  const y = pa.y + (pb.y - pa.y) * u + vitesse * (dy < 0 ? -330 : 240) + Math.sin(f / 13) * (ici.vedette ? 14 : 8);
  const arrivee = e >= 1 || !i ? interpolate(f - (i ? trace.trajets[i].a : 0), [0, 4, 9], [0.06, -0.03, 0], fixe) : 0;
  const echelle = (1 - 0.5 * vitesse) * (1 + arrivee);
  const boucle = i && trace.trajets[i].scene ? 360 * e * Math.sign(dx || 1) : 0;
  return (
    <div style={{ position: "absolute", left: x - pi.l / 2, top: y - pi.h / 2, width: pi.l, height: pi.h, transform: `scale(${echelle}) rotate(${boucle + vitesse * Math.sign(dx) * 22 + Math.sin(f / 17) * 2}deg)`, filter: "drop-shadow(0 16px 0 rgba(8,18,48,.16))" }}>
      <Sequence from={ici.de} layout="none">
        <Figure pose={ici.pose} l={pi.l} h={pi.h} e={ici.vedette ? 1.15 : 0.6} vedette={ici.vedette} />
      </Sequence>
      {f < ici.de && <Freeze frame={0}><Figure pose={ici.pose} l={pi.l} h={pi.h} e={1} vedette={false} /></Freeze>}
    </div>
  );
};

export const Vol: React.FC<{ montage: Montage }> = ({ montage }) => {
  const f = useCurrentFrame();
  const { cales } = montage;
  const trace = useMemo(() => tracer(montage), [montage]);
  const { S, trajets } = trace;
  const etat = trace.etat(f);
  const { cam, i, e, vitesse } = etat;

  // Le ciel de chaque plan : celui qu'il demande, sinon celui d'avant.
  const ciels = useMemo(() => {
    let c: Ambiance = "jour";
    return cales.map(({ p }) => (c = p.ciel ?? c));
  }, [cales]);
  const [avant, apres] = [ciels[Math.max(0, i - 1)], ciels[i]];
  const part = (a: Ambiance) => (avant === a ? 1 - e : 0) + (apres === a ? e : 0);
  const teinte = (k: keyof (typeof CIELS)["jour"]) => interpolateColors(e, [0, 1], [CIELS[avant][k], CIELS[apres][k]]);
  const [cNuage, cOmbre, cTrace] = [teinte("nuage"), teinte("ombre"), teinte("trace")];

  const nuages = useMemo(
    () =>
      S.flatMap((s, k) =>
        Array.from({ length: 9 }, (_, n) => {
          const g = `${k}-${n}`;
          const a = random(`na${g}`) * Math.PI * 2;
          const q = S[k - 1] ?? { x: s.x, y: s.y, z: s.z - PAS };
          const t = random(`nt${g}`);
          const r = 1050 + random(`nr${g}`) * 1300;
          return { x: q.x + (s.x - q.x) * t + Math.cos(a) * r, y: q.y + (s.y - q.y) * t + Math.sin(a) * r * 1.25, z: q.z - 500 + PAS * t, t: 1.5 + random(`ne${g}`) * 2.2 };
        }),
      ),
    [S],
  );
  /** Le chemin en pointillés, sous la caméra. */
  const chemin = (z: number): Point => {
    const k = Math.min(S.length - 1, Math.max(0, Math.floor(z / PAS)));
    const [a, b] = [S[k], S[Math.min(S.length - 1, k + 1)]];
    const t = Easing.inOut(Easing.quad)(Math.min(1, Math.max(0, z / PAS - k)));
    return { x: a.x + (b.x - a.x) * t + 170 * Math.sin(z / 620), y: a.y + (b.y - a.y) * t + 780, z };
  };
  const points = Array.from({ length: 40 }, (_, n) => {
    const z = (Math.floor(cam.z / 115) + 3 + n) * 115;
    return { n: z, ...projeter(chemin(z), cam, vitesse) };
  }).filter((p) => p.d > 260);

  const eclairs = cales.filter((c) => c.eclair !== null).map((c) => c.eclair!);
  const flash = Math.max(0, ...eclairs.map((x) => interpolate(f - x, [-1, 0, 2, 3, 5, 11], [0, 0.95, 0.25, 0.7, 0.3, 0], fixe)));
  const choc = Math.max(0, ...eclairs.map((x) => interpolate(f - x, [-1, 0, 13], [0, 1, 0], fixe)), i && trajets[i].scene ? 0.3 * interpolate(f - trajets[i].a, [-4, -2, 8], [0, 1, 0], fixe) : 0);
  const secousse = { x: Math.sin(f * 2.7) * 24 * choc, y: Math.cos(f * 3.3) * 20 * choc };
  // On traverse un nuage à chaque changement de scène.
  const voile = i && trajets[i].scene ? 0.72 * Math.exp(-(((e - 0.5) / 0.2) ** 2)) : 0;

  const couches: { d: number; vue: React.ReactNode }[] = [];
  nuages.forEach((n, k) => {
    const p = projeter(n, cam, vitesse);
    if (p.d < 170 || p.d > 6800 || Math.abs(p.x) > 1500 + 250 * n.t * p.s || Math.abs(p.y) > 1900) return;
    const o = interpolate(p.d, [170, 420, 3800, 6800], [0, 1, 0.75, 0], fixe);
    const flou = p.d < 750 ? (750 - p.d) / 60 : 0;
    couches.push({ d: p.d, vue: (
      <div key={`n${k}`} style={{ position: "absolute", left: CENTRE_X - 180, top: FUITE_Y - 95, transform: `translate(${p.x}px, ${p.y}px) scale(${p.s * n.t})`, opacity: o, filter: flou > 1 ? `blur(${flou / (p.s * n.t)}px)` : undefined }}>
        <Nuage nuage={cNuage} ombre={cOmbre} />
      </div>
    ) });
  });
  cales.forEach((c, k) => {
    if (k < i - 1 || k > i + 2) return;
    const lf = f - c.de;
    const vedette = !!c.p.vedette;
    const arrive = k < i ? 1 : k > i ? 0 : e;
    const cote = k % 2 ? 1 : -1;
    // Le titre flotte un peu devant le panneau : ils glissent l'un sur l'autre quand la caméra bouge.
    [["visuel", 0], ["titre", -70]].forEach(([quoi, dz]) => {
      if (quoi === "visuel" ? !c.p.visuel : !c.p.texte) return;
      const p = projeter({ ...S[k], z: S[k].z + (dz as number) }, cam, vitesse);
      if (p.d < 180 || p.d > 6200) return;
      const s = (p.s * (FOCALE + (dz as number))) / FOCALE;
      const o = Math.min(interpolate(p.d, [1150, 2300, 3500, 6200], [1, 0.75, 0.32, 0], fixe), interpolate(s, [1.6, 2.9], [1, 0], fixe));
      if (o <= 0) return;
      const corps = quoi === "titre" ? (
        <Titre texte={c.p.texte!} vedette={vedette} accent={c.accent} lf={lf} />
      ) : (
        <div style={{ position: "absolute", left: CENTRE_X - 540, width: 1080, top: vedette ? SOUS_TITRES.y - 10 : SUR.haut + 266, height: vedette ? 180 : HAUTEUR_VISUEL, display: "grid", justifyItems: "center", alignItems: c.p.visuel!.type === "capture" && c.p.visuel!.cadre === "decoupe" ? "start" : "center", transform: `perspective(1500px) rotateY(${(1 - arrive) * 62 * cote + 4 * Math.sin(f / 19 + k)}deg) rotateX(${(1 - arrive) * -18 + 2.5 * Math.cos(f / 23 + k)}deg)` }}>
          {lf >= 0 ? <Sequence from={c.de} layout="none"><VisuelVue v={c.p.visuel!} duree={c.duree} reperes={c.reperes} /></Sequence> : <Freeze frame={0}><VisuelVue v={c.p.visuel!} duree={c.duree} reperes={c.reperes} /></Freeze>}
        </div>
      );
      couches.push({ d: p.d, vue: (
        <div key={`${quoi}${k}`} style={{ position: "absolute", width: VIDEO.width, height: VIDEO.height, transformOrigin: `${CENTRE_X}px ${FUITE_Y}px`, transform: `translate(${p.x}px, ${p.y}px) rotate(${S[k].r}deg) scale(${s})`, opacity: o }}>{corps}</div>
      ) });
    });
  });
  couches.sort((a, b) => b.d - a.d);
  // À l'arrêt, le titre passe devant la mascotte. En vol, elle est devant tout, même devant le nuage qu'on traverse.
  const titreDevant = !vitesse && cales[i].p.vedette ? S[i].z - cam.z - 69 : 0;
  const monde = (vues: React.ReactNode) => (
    <AbsoluteFill style={{ transform: `translate(${secousse.x}px, ${secousse.y}px) rotate(${-cam.r + choc * Math.sin(f * 1.9)}deg)`, transformOrigin: `${CENTRE_X}px ${FUITE_Y}px` }}>{vues}</AbsoluteFill>
  );

  const pointilles = (devant: boolean) => (
    <svg key={String(devant)} width={VIDEO.width} height={VIDEO.height} style={{ position: "absolute", overflow: "visible" }} fill={cTrace}>
      {points.filter((p) => p.d < 960 === devant).map((p) => (
        <ellipse key={p.n} cx={CENTRE_X + p.x} cy={FUITE_Y + p.y} rx={17 * p.s} ry={13 * p.s} opacity={interpolate(p.d, [260, 500, 2500, 4800], [0, 1, 0.8, 0], fixe)} />
      ))}
    </svg>
  );
  const pluie = part("orage");
  const fete = cales.filter((c) => c.p.mascotte === "celebration" && c.p.vedette);

  return (
    <AbsoluteFill>
      <Fond part={part} teinte={teinte} cam={cam} />
      {eclairs.map((x) => <Sequence key={x} from={x} durationInFrames={14} name="éclair"><Eclair graine={x} /></Sequence>)}
      {monde([pointilles(false), couches.filter((c) => c.d >= titreDevant).map((c) => c.vue), pointilles(true)])}
      <Traits n={70} graine="pluie" opacite={0.55 * pluie} couleur="#c9dbff" allure={7.5} largeur={5} long={120} />
      <Traits n={46} graine="vent" opacite={0.75 * vitesse} couleur="#ffffff" allure={11} largeur={11} long={520} />
      {fete.map((c) => <Sequence key={c.de} from={c.de} durationInFrames={c.duree} name="confettis"><Confettis /></Sequence>)}
      {cales.filter((c) => c.accent !== null).map((c) => <Sequence key={c.de} from={c.de + c.accent! - 3} name="pièces"><Pieces /></Sequence>)}
      <AbsoluteFill style={{ background: cNuage, opacity: voile }} />
      <AbsoluteFill style={{ transform: `translate(${secousse.x * 0.5}px, ${secousse.y * 0.5}px)` }}>
        <Avion montage={montage} trace={trace} etat={etat} />
      </AbsoluteFill>
      {monde(couches.filter((c) => c.d < titreDevant).map((c) => c.vue))}
      <AbsoluteFill style={{ background: "#eaf1ff", opacity: flash * 0.75 }} />
      <Paroles lignes={montage.lignes} />
      <Bruitages montage={montage} trace={trace} ciels={ciels} eclairs={eclairs} fete={fete.map((c) => c.de)} />
    </AbsoluteFill>
  );
};

/** Des sons fabriqués pour l'usine, bien plus bas que la voix. */
const Bruitages: React.FC<{ montage: Montage; trace: Trace; ciels: Ambiance[]; eclairs: number[]; fete: number[] }> = ({ montage, trace, ciels, eclairs, fete }) => {
  const orages = ciels.flatMap((c, k) => (c === "orage" && ciels[k - 1] !== "orage" ? [k] : [])).map((k) => {
    let n = k;
    while (ciels[n + 1] === "orage") n++;
    return { de: montage.cales[k].de, duree: montage.cales[n].de + montage.cales[n].duree - montage.cales[k].de };
  });
  return (
    <>
      {trace.trajets.slice(1).map((t, k) => (
        <Sequence key={k} from={Math.max(0, t.de - (t.scene ? 5 : 3))} durationInFrames={34} name="souffle">
          <Audio src={staticFile(`sons/${t.scene ? "grand-souffle" : "souffle"}.mp3`)} volume={t.scene ? 0.2 : 0.13} />
        </Sequence>
      ))}
      {eclairs.map((x) => <Sequence key={`t${x}`} from={x} name="tonnerre"><Audio src={staticFile("sons/tonnerre.mp3")} volume={0.38} /></Sequence>)}
      {orages.map((o) => (
        <Sequence key={`p${o.de}`} from={o.de} durationInFrames={o.duree} name="pluie">
          <Loop durationInFrames={165}><Audio src={staticFile("sons/pluie.mp3")} volume={0.07} /></Loop>
        </Sequence>
      ))}
      {fete.map((x) => <Sequence key={`d${x}`} from={x} name="ding"><Audio src={staticFile("sons/ding.mp3")} volume={0.16} /></Sequence>)}
    </>
  );
};
