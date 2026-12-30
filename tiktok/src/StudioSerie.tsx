/** Les maquettes de la série « 14 jours » : compteur, bilan, calendrier… Même dessin que StudioVisuels, même règle : un état clair par mot dit. */
import { useContext } from "react";
import { Easing, Img, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { GRAS, largeurTexte, TEXTE } from "./police";
import { Dessin, Etat, Etiquette, Fenetre, Hauteur, S, secousse, tient, useP } from "./StudioBase";
import { LARGEUR } from "./theme";
import type { Visuel } from "./types";

type V<T extends Visuel["type"]> = Extract<Visuel, { type: T }>;
const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** Une couleur par format testé, la même du calendrier aux tuiles. */
export const FORMATS = [S.rouge, S.jaune, S.bleu, S.vert];

const milliers = (n: number) => String(Math.round(n)).replace(/\B(?=(\d{3})+$)/g, " ");

/**
 * Un nombre sur des rouleaux. n : la valeur à cet instant, à virgule quand ça tourne. final : la valeur d'arrivée, qui
 * fixe la largeur. Chaque rouleau n'avance que si celui de droite passe de 9 à 0, comme un vrai compteur.
 */
const Rouleaux: React.FC<{ n: number; final: number; taille: number; vitesse?: number; couleur?: string; prefixe?: string; suffixe?: string }> = ({ n, final, taille, vitesse = 0, couleur, prefixe, suffixe }) => {
  const l = Math.max(..."0123456789".split("").map((c) => largeurTexte(c, taille, GRAS)));
  const chiffres = milliers(final).split("");
  const total = chiffres.filter((c) => c !== " ").length;
  let rang = total;
  const h = taille * 1.08;
  return (
    <span style={{ display: "inline-flex", alignItems: "flex-end", fontFamily: GRAS, fontSize: taille, lineHeight: `${h}px`, height: h, color: couleur, whiteSpace: "pre", letterSpacing: 0 }}>
      {prefixe && <span style={{ marginRight: taille * 0.1 }}>{prefixe}</span>}
      {chiffres.map((c, i) => {
        if (c === " ") return <span key={i} style={{ width: taille * 0.2 }} />;
        const k = --rang;
        const p = 10 ** k;
        const retenue = k === 0 ? n % 1 : Math.max(0, (n % p) - (p - 1));
        const pos = (Math.floor(n / p) % 10) + retenue;
        const vu = k === 0 ? 1 : interpolate(n, [p - 1, p], [0, 1], fixe);
        // Les rouleaux de droite filent : on les floute, sinon ils clignotent.
        const flou = Math.min(9, (vitesse / p) * 3.2);
        return (
          <span key={i} style={{ width: l, height: h, overflow: "hidden", position: "relative", opacity: vu, WebkitMaskImage: "linear-gradient(transparent, #000 9%, #000 91%, transparent)" }}>
            <span style={{ position: "absolute", left: 0, width: l, top: -pos * h, textAlign: "center", filter: flou > 0.6 ? `blur(${flou}px)` : undefined }}>
              {[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0].map((x, j) => <span key={j} style={{ display: "block", height: h }}>{x}</span>)}
            </span>
          </span>
        );
      })}
      {suffixe && <span style={{ marginLeft: taille * 0.16 }}>{suffixe}</span>}
    </span>
  );
};

/** De quelle taille écrire un nombre pour qu'il tienne, préfixe et suffixe compris. */
const tailleNombre = (v: { valeur: number; prefixe?: string; suffixe?: string }, max: number, largeur: number) =>
  tient(`${v.prefixe ?? ""}${milliers(v.valeur).replace(/\d/g, "8")}  ${v.suffixe ?? ""}`, max, largeur);

export const Compteur: React.FC<{ v: V<"compteur">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const h = useContext(Hauteur);
  const t = v.des ? Math.max(8, Math.round(r[0] * fps)) : 34;
  const arrive = f >= t;
  const choc = useP(t, true);
  const eclat = interpolate(f, [t, t + 16], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
  // Dans le panneau, la même marge que les autres fenêtres.
  const l = h > 500 ? 800 : LARGEUR;
  const taille = tailleNombre(v, 214, l - 90);
  let n: number;
  let vitesse = 0;
  if (v.mystere) {
    // Trois rouleaux qui tournent sans fin : aucun montant à lire avant le mot.
    n = arrive ? v.valeur : 0;
  } else {
    const a = (x: number) => v.valeur * interpolate(x, [-10, t], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
    n = a(f);
    vitesse = arrive ? 0 : a(f + 1) - n;
  }
  return (
    <div style={{ transform: `translateX(${v.mystere ? secousse(f, t) : 0}px) scale(${1 + 0.05 * Math.sin(Math.min(1, choc) * Math.PI)})` }}>
      <div style={{ position: "absolute", inset: -46 * eclat, borderRadius: 44 + 46 * eclat, border: `8px solid ${S.jaune}`, opacity: arrive ? 1 - eclat : 0 }} />
      <Fenetre bord={arrive ? S.jaune : S.bord} style={{ width: l, height: Math.min(h, 440), display: "grid", alignContent: "center", justifyItems: "center", gap: 20 }}>
        <div style={{ fontFamily: TEXTE, fontSize: 44, lineHeight: 1.1, color: S.doux }}>{v.libelle}</div>
        <div style={{ color: arrive ? S.papier : S.texte, height: taille * 1.08, display: "flex", alignItems: "center" }}>
          {v.mystere && !arrive ? (
            <span style={{ display: "inline-flex", gap: 18, alignItems: "center", fontFamily: GRAS, fontSize: 150 }}>
              {[0, 1, 2].map((i) => (
                <span key={i} style={{ width: 150, height: 190, borderRadius: 30, background: S.creux, boxShadow: `inset 0 0 0 4px ${S.bord}`, overflow: "hidden", position: "relative" }}>
                  <span style={{ position: "absolute", left: 0, right: 0, top: -(((f * (31 + i * 9)) % 1500)), textAlign: "center", filter: "blur(13px)", color: S.doux }}>
                    {Array.from({ length: 14 }, (_, k) => <span key={k} style={{ display: "block", height: 150, lineHeight: "150px" }}>{(k * 7 + i * 3) % 10}</span>)}
                  </span>
                </span>
              ))}
              <span style={{ marginLeft: 8, color: S.jaune }}>{v.suffixe}</span>
            </span>
          ) : (
            <Rouleaux n={n} final={v.valeur} taille={taille} vitesse={vitesse} prefixe={v.prefixe} suffixe={v.suffixe} />
          )}
        </div>
        {v.note && (
          <div style={{ opacity: v.mystere ? 1 : 0.25 + 0.75 * Math.min(1, choc), marginTop: 6, height: 62, padding: "0 30px", borderRadius: 62, display: "flex", alignItems: "center", gap: 16, background: S.creux, boxShadow: `inset 0 0 0 3px ${S.bord}`, fontFamily: TEXTE, fontSize: 34, whiteSpace: "nowrap", color: S.texte }}>
            {!v.mystere && <Etat p={choc} taille={38} />}
            {v.note}
          </div>
        )}
      </Fenetre>
    </div>
  );
};

export const Interrupteur: React.FC<{ v: V<"interrupteur">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = Math.round(r[r.length - 1] * fps);
  const p = useP(t, true);
  const oui = p > 0.5;
  const course = Math.min(1.06, p);
  const onde = interpolate(f, [t + 2, t + 20], [0, 1], fixe);
  return (
    <Fenetre bord={oui ? S.vert : S.bord} style={{ width: 800, transform: `scale(${1 + 0.04 * Math.sin(Math.min(1, p) * Math.PI)})` }}>
      <div style={{ padding: "0 44px", height: 224, display: "flex", alignItems: "center", justifyContent: "space-between", background: oui ? "rgba(46,212,145,.13)" : S.creux }}>
        <div>
          <div style={{ fontSize: tient(v.titre, 66, 430), lineHeight: 1.1, whiteSpace: "nowrap" }}>{v.titre}</div>
          {v.sousTitre && <div style={{ fontFamily: TEXTE, fontSize: 33, color: S.doux, marginTop: 8 }}>{v.sousTitre}</div>}
        </div>
        <div style={{ position: "relative", width: 236, height: 128, borderRadius: 128, background: oui ? S.vert : "#2b3655", boxShadow: `inset 0 0 0 5px ${S.bord}` }}>
          <div style={{ position: "absolute", inset: -44 * onde, borderRadius: 128, border: `7px solid ${S.vert}`, opacity: onde > 0 ? 1 - onde : 0 }} />
          <div style={{ position: "absolute", top: 11, left: 11 + 108 * course, width: 106, height: 106, borderRadius: 106, background: S.papier, boxShadow: "0 8px 20px rgba(0,0,0,.45)", display: "grid", placeItems: "center", fontSize: 66, lineHeight: 1, color: S.encre }}>{oui ? "€" : ""}</div>
        </div>
      </div>
      <div style={{ padding: "4px 44px 10px" }}>
        {v.lignes.map((l, i) => <Condition key={i} nom={l.nom} t={l.des ? r[i] * fps : 5 + i * 9} premiere={!i} />)}
      </div>
    </Fenetre>
  );
};
const Condition: React.FC<{ nom: string; t: number; premiere: boolean }> = ({ nom, t, premiere }) => {
  const p = useP(t, true);
  return (
    <div style={{ height: 132, display: "flex", alignItems: "center", justifyContent: "space-between", borderTop: premiere ? 0 : `3px solid ${S.bord}` }}>
      <span style={{ fontSize: tient(nom, 50, 600), whiteSpace: "nowrap", opacity: 0.4 + 0.6 * Math.min(1, p) }}>{nom}</span>
      <Etat p={p} taille={66} />
    </div>
  );
};

export const Regles: React.FC<{ v: V<"regles">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const h = useContext(Hauteur);
  const H = Math.min(176, (h - 40 - 20 * (v.items.length - 1)) / v.items.length);
  const coup = v.items.reduce((s, x, i) => s + (x.vrai ? 0 : secousse(f, Math.round(r[i] * fps) + 3, 0.8)), 0);
  return <div style={{ display: "grid", gap: 20, transform: `translateX(${coup}px)` }}>{v.items.map((x, i) => <Regle key={i} x={x} i={i} t={Math.round(r[i] * fps)} h={H} />)}</div>;
};
const Regle: React.FC<{ x: V<"regles">["items"][number]; i: number; t: number; h: number }> = ({ x, i, t, h }) => {
  const f = useCurrentFrame();
  const entree = useP(1 + i * 4, true);
  const p = useP(t, true);
  const trait = interpolate(f, [t + 2, t + 11], [0, 1], { ...fixe, easing: Easing.out(Easing.quad) });
  const dit = p > 0.4;
  const vrai = x.vrai && dit;
  return (
    <div style={{ transform: `translateX(${(1 - entree) * 150}px) scale(${vrai ? 1 + 0.05 * Math.sin(Math.min(1, p) * Math.PI) : 1})`, opacity: Math.min(1, entree * 1.7) }}>
      <Fenetre bord={dit ? (x.vrai ? S.jaune : S.rouge) : S.bord} style={{ width: 800, height: h, display: "flex", alignItems: "center", gap: 34, padding: "0 40px", boxSizing: "border-box", background: vrai ? S.jaune : undefined, color: vrai ? S.encre : S.texte }}>
        <Etat p={p} faux={!x.vrai} taille={86} />
        <span style={{ position: "relative", fontSize: tient(x.texte, 68, 580), whiteSpace: "nowrap", opacity: x.vrai ? 0.4 + 0.6 * Math.min(1, p) : 1 - 0.45 * trait }}>
          {x.texte}
          {!x.vrai && <span style={{ position: "absolute", left: -14, right: -14, top: "54%", height: 11, borderRadius: 11, background: S.rouge, transform: `rotate(-2deg) scaleX(${trait})`, transformOrigin: "0 50%" }} />}
        </span>
      </Fenetre>
    </div>
  );
};

const Mesure: React.FC<{ x: V<"bilan">["items"][number]; t: number; l: number; h: number; max: number; grand?: boolean }> = ({ x, t, l, h, max, grand }) => {
  const f = useCurrentFrame();
  const p = useP(t, true);
  const monte = (y: number) => x.valeur * interpolate(y, [t - 2, t + 22], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
  const n = monte(f);
  const dit = f >= t - 2;
  const taille = tailleNombre(x, max, l - 56);
  return (
    <div style={{ width: l, height: h, borderRadius: 30, background: grand && dit ? S.jaune : S.creux, color: grand && dit ? S.encre : S.texte, boxShadow: `inset 0 0 0 4px ${dit && !grand ? S.vert : S.bord}`, display: "grid", alignContent: "center", justifyItems: "center", gap: grand ? 2 : 6, transform: `scale(${1 + 0.05 * Math.sin(Math.min(1, p) * Math.PI)})` }}>
      {dit ? <Rouleaux n={n} final={x.valeur} taille={taille} vitesse={monte(f + 1) - n} prefixe={x.prefixe} suffixe={x.suffixe} /> : <span style={{ width: l * 0.4, height: taille * 0.34, margin: `${taille * 0.37}px 0`, borderRadius: 30, background: S.bord }} />}
      <span style={{ fontFamily: TEXTE, fontSize: tient(x.libelle, grand ? 38 : 34, l - 50, TEXTE), lineHeight: 1.15, whiteSpace: "nowrap", color: grand && dit ? S.encre : S.doux }}>{x.libelle}</span>
    </div>
  );
};
export const Bilan: React.FC<{ v: V<"bilan">; r: number[] }> = ({ v, r }) => {
  const { fps } = useVideoConfig();
  const l = 804;
  const [premier, ...autres] = v.items;
  const petit = (l - 20 * (autres.length - 1)) / Math.max(1, autres.length);
  return (
    <div style={{ width: l, display: "grid", gap: 20, color: S.texte, fontFamily: GRAS }}>
      <div style={{ display: "flex", alignItems: "center", gap: 24, height: 92 }}>
        <Img src={staticFile(`captures/${v.icone}`)} style={{ width: 92, height: 92, borderRadius: 22, boxShadow: `0 0 0 3px ${S.bord}` }} />
        <div style={{ fontSize: 54, lineHeight: 1 }}>{v.nom}</div>
        <Etiquette style={{ marginLeft: "auto", fontSize: 23, letterSpacing: "0.04em", textTransform: "none" }}>{v.detail}</Etiquette>
      </div>
      <Mesure x={premier} t={Math.round(r[0] * fps)} l={l} h={232} max={158} grand />
      <div style={{ display: "flex", gap: 20 }}>{autres.map((x, i) => <Mesure key={i} x={x} t={Math.round(r[i + 1] * fps)} l={petit} h={182} max={88} />)}</div>
    </div>
  );
};

export const Chaine: React.FC<{ v: V<"chaine">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const n = v.maillons.length;
  const [H, ecart] = [156, 26];
  const quand = v.maillons.map((_, i) => Math.round(r[i] * fps));
  return (
    <div style={{ position: "relative", display: "grid", gap: ecart }}>
      {/* Le fil : une impulsion descend jusqu'au maillon qu'on nomme. */}
      {quand.slice(1).map((t, i) => {
        const p = interpolate(f, [t - 9, t], [0, 1], { ...fixe, easing: Easing.in(Easing.quad) });
        const y = i * (H + ecart) + H - 24;
        return (
          <div key={i} style={{ position: "absolute", zIndex: 1, left: 96, top: y, width: 12, height: ecart + 48, borderRadius: 12, background: S.bord, overflow: "hidden" }}>
            <div style={{ width: 12, height: `${p * 100}%`, background: S.vert }} />
          </div>
        );
      })}
      {v.maillons.map((m, i) => <Maillon key={i} m={m} i={i} t={quand[i]} fin={quand[i + 1] ?? 1e6} h={H} dernier={i === n - 1} />)}
    </div>
  );
};
const Maillon: React.FC<{ m: V<"chaine">["maillons"][number]; i: number; t: number; fin: number; h: number; dernier: boolean }> = ({ m, i, t, fin, h, dernier }) => {
  const f = useCurrentFrame();
  const entree = useP(1 + i * 4, true);
  const p = useP(t, true);
  const allume = p > 0.4;
  const actif = allume && f < fin;
  const fait = useP(dernier ? t + 16 : fin, true);
  return (
    <div style={{ transform: `translateX(${(1 - entree) * 150}px) scale(${1 + 0.035 * Math.sin(Math.min(1, p) * Math.PI)})`, opacity: Math.min(1, entree * 1.7) }}>
      <Fenetre bord={actif ? S.vert : S.bord} style={{ width: 800, height: h, display: "flex", alignItems: "center", gap: 34, padding: "0 40px", boxSizing: "border-box" }}>
        <div style={{ width: 124, height: 124, flex: "none", borderRadius: 34, display: "grid", placeItems: "center", background: allume ? S.papier : S.creux }}><Dessin nom={m.picto} taille={78} couleur={allume ? S.encre : S.doux} /></div>
        <div style={{ opacity: allume ? 1 : 0.4 }}>
          <div style={{ fontSize: 58, lineHeight: 1.1, whiteSpace: "nowrap" }}>{m.nom}</div>
          <div style={{ fontFamily: TEXTE, fontSize: tient(m.role, 38, 420, TEXTE), color: S.doux, marginTop: 4, whiteSpace: "nowrap" }}>{m.role}</div>
        </div>
        <div style={{ marginLeft: "auto" }}><Etat p={fait} taille={64} /></div>
      </Fenetre>
    </div>
  );
};

export const Calendrier: React.FC<{ v: V<"calendrier">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = v.couleurs ? Math.round(r[0] * fps) : 1e6;
  const [c, ecart] = [102, 14];
  // Sans la légende, la grille est au milieu du panneau ; elle monte pour lui faire de la place.
  const monte = interpolate(f, [t - 9, t + 3], [98, 0], { ...fixe, easing: Easing.inOut(Easing.cubic) });
  const pas = Math.max(1.6, Math.min(4.2, (t - 14) / v.jours));
  return (
    <div style={{ width: 7 * c + 6 * ecart, display: "grid", gap: 34 }}>
      <div style={{ display: "grid", gridTemplateColumns: `repeat(7, ${c}px)`, gap: ecart, transform: `translateY(${monte}px)` }}>
        {Array.from({ length: v.jours }, (_, i) => {
          const p = spring({ frame: f - 3 - Math.round(i * pas), fps, config: { damping: 12, stiffness: 210, mass: 0.6 } });
          const q = spring({ frame: f - t - i, fps, config: { damping: 11, stiffness: 220, mass: 0.6 } });
          const teint = q > 0.35;
          const couleur = FORMATS[i % v.formats.length];
          return (
            <div key={i} style={{ height: 138, borderRadius: 26, position: "relative", background: S.creux, boxShadow: `inset 0 0 0 4px ${S.bord}`, fontFamily: GRAS, transform: `scale(${1 + 0.12 * Math.sin(Math.min(1, q) * Math.PI)})` }}>
              <div style={{ position: "absolute", inset: 0, borderRadius: 26, background: teint ? couleur : S.papier, color: S.encre, transform: `scale(${p})`, display: "grid", placeItems: "center", alignContent: "center", gap: 4 }}>
                <span style={{ fontSize: 56, lineHeight: 1 }}>{i + 1}</span>
                <svg width={26} height={28} viewBox="0 0 26 28"><path d="M4 3L23 14 4 25Z" fill={S.encre} stroke={S.encre} strokeWidth={4} strokeLinejoin="round" /></svg>
              </div>
            </div>
          );
        })}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16 }}>
        {v.formats.map((nom, i) => {
          const q = spring({ frame: f - t - 3 - i * 4, fps, config: { damping: 13, stiffness: 190, mass: 0.7 } });
          return (
            <div key={nom} style={{ height: 78, borderRadius: 26, background: S.carteHaut, boxShadow: `inset 0 0 0 3px ${S.bord}`, display: "flex", alignItems: "center", gap: 20, padding: "0 24px", fontFamily: GRAS, fontSize: tient(nom, 38, 280), color: S.texte, whiteSpace: "nowrap", opacity: Math.min(1, q * 1.5), transform: `translateY(${(1 - q) * 50}px)` }}>
              <span style={{ width: 34, height: 34, borderRadius: 10, background: FORMATS[i], flex: "none" }} />
              {nom}
            </div>
          );
        })}
      </div>
    </div>
  );
};

export const Grille: React.FC<{ v: V<"grille">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const t = v.choix ? Math.round(r[r.length - 1] * fps) : 1e6;
  // La lumière saute d'une tuile à l'autre, de moins en moins vite, sans jamais désigner de gagnant.
  const tour = f < t ? -1 : Math.floor(9 * Math.log2(1 + (f - t) / 14));
  const choisi = tour < 0 ? -1 : [0, 1, 3, 2][tour % 4];
  return (
    <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 20, width: 800 }}>
      {v.items.map((x, i) => <TuileFormat key={i} x={x} i={i} t={x.des ? Math.round(r[i] * fps) : 4 + i * 5} etat={choisi < 0 ? "tous" : choisi === i ? "choisi" : "autre"} />)}
    </div>
  );
};
const TuileFormat: React.FC<{ x: V<"grille">["items"][number]; i: number; t: number; etat: "tous" | "choisi" | "autre" }> = ({ x, i, t, etat }) => {
  const entree = useP(1 + i * 3, true);
  const p = useP(t, true);
  const dit = p > 0.4;
  const couleur = FORMATS[i];
  const plein = etat === "choisi" || (etat === "tous" && dit);
  return (
    <div style={{ transform: `translateY(${(1 - entree) * 90}px) scale(${etat === "choisi" ? 1.05 : etat === "autre" ? 0.96 : 1 + 0.05 * Math.sin(Math.min(1, p) * Math.PI)})`, opacity: Math.min(1, entree * 1.7) * (etat === "autre" ? 0.4 : 1) }}>
      <div style={{ width: 390, height: 252, borderRadius: 34, background: plein ? couleur : S.creux, boxShadow: `inset 0 0 0 5px ${plein ? couleur : S.bord}, 0 24px 44px rgba(0,0,0,.4)`, color: plein ? S.encre : S.doux, display: "grid", placeItems: "center", alignContent: "center", gap: 18, fontFamily: GRAS }}>
        <Dessin nom={x.picto} taille={112} couleur={plein ? S.encre : S.doux} />
        <span style={{ fontSize: tient(x.nom, 48, 340), lineHeight: 1.1, whiteSpace: "nowrap" }}>{x.nom}</span>
      </div>
    </div>
  );
};
