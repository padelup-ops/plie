/** Les maquettes de la fiche App Store : l'envoi qui bloque, la fiche qui se remplit, le build qu'on attache, l'ordre des étapes. */
import { useContext } from "react";
import { Easing, Img, interpolate, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { GRAS, TEXTE } from "./police";
import { Etat, Etiquette, Fenetre, Hauteur, S, secousse, tient, useP } from "./StudioBase";
import { LARGEUR } from "./theme";
import type { Visuel } from "./types";

type V<T extends Visuel["type"]> = Extract<Visuel, { type: T }>;
const fixe = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const DEDANS = 790;

/** Le doigt qui appuie : p va de 0 (loin) à 1 (posé). */
export const Doigt: React.FC<{ x: number; y: number; p: number; appui: number }> = ({ x, y, p, appui }) => (
  <svg width={130} height={150} viewBox="0 0 96 110" style={{ position: "absolute", left: x + (1 - p) * 190, top: y + (1 - p) * 230, opacity: Math.min(1, p * 2), transform: `scale(${1 - 0.12 * appui})`, transformOrigin: "30% 0", filter: "drop-shadow(0 12px 16px rgba(0,0,0,.55))" }}>
    <path d="M24 10Q34 2 42 12V44Q50 38 57 45 66 41 71 50 82 48 84 60V78Q82 104 56 104H46Q32 104 24 90L8 64Q6 52 18 54L24 60Z" fill="#fff" stroke={S.encre} strokeWidth={5} strokeLinejoin="round" />
  </svg>
);

const useImages = (r: number[]) => {
  const { fps } = useVideoConfig();
  return r.map((x) => Math.round(x * fps));
};

/** Une étape déjà faite, ou celle qu'on a oubliée. */
const Pastille: React.FC<{ nom: string; i: number; oubli?: number; l: number; taille: number }> = ({ nom, i, oubli, l, taille }) => {
  const f = useCurrentFrame();
  const vu = useP(oubli ?? -30, true);
  const p = useP(-6 + i * 4, true);
  const jaune = oubli !== undefined && vu > 0.4;
  const pouls = jaune ? 1 + 0.12 * Math.sin(Math.min(1, vu) * Math.PI) + 0.03 * Math.sin((f - (oubli ?? 0)) / 4) : 1;
  return (
    <div style={{ width: l, height: 96, borderRadius: 26, boxSizing: "border-box", display: "flex", alignItems: "center", justifyContent: "center", gap: 12, background: jaune ? S.jaune : S.creux, border: `4px ${oubli !== undefined && !jaune ? "dashed" : "solid"} ${jaune ? S.jaune : S.bord}`, color: jaune ? S.encre : S.texte, transform: `scale(${pouls})`, fontSize: jaune ? 74 : taille, lineHeight: 1, whiteSpace: "nowrap" }}>
      {oubli === undefined ? <><Etat p={Math.max(0, p)} taille={40} />{nom}</> : <span style={{ opacity: jaune ? 1 : 0.4 }}>?</span>}
    </div>
  );
};

/** L'envoi à Apple : la barre file, puis tape contre une barrière. */
export const Blocage: React.FC<{ v: V<"blocage">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const h = useContext(Hauteur);
  const [des, fin] = useImages(r);
  const bloque = f >= des;
  const large = LARGEUR - 88;
  const butee = 0.84;
  const place = (large - 20 * v.faits.length) / (v.faits.length + 1);
  const taille = Math.min(...v.faits.map((x) => tient(x, 38, place - 74)));
  const part = interpolate(f, [0, des], [0.42, butee], { ...fixe, easing: Easing.in(Easing.quad) }) - 0.05 * interpolate(f - des, [0, 4, 12], [0, 1, 0], fixe);
  const barriere = useP(des - 5, true);
  const teinte = bloque ? S.rouge : S.vert;
  return (
    <div style={{ transform: `translateX(${secousse(f, des, 1.8)}px)` }}>
      <Fenetre bord={bloque ? S.rouge : S.bord} style={{ width: LARGEUR, height: h, padding: "0 44px", boxSizing: "border-box", display: "grid", alignContent: "center", gap: 36 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
          <span style={{ fontSize: 58, lineHeight: 1 }}>{v.titre}</span>
          <Etiquette couleur={bloque ? S.rouge : S.vert} style={{ fontSize: 28 }}>{bloque ? "● bloqué" : "● en cours"}</Etiquette>
        </div>
        <div style={{ position: "relative", height: 92, borderRadius: 92, background: S.creux, boxShadow: `inset 0 0 0 4px ${S.bord}` }}>
          <div style={{ position: "absolute", left: 0, top: 0, bottom: 0, width: large * part, borderRadius: 92, background: `repeating-linear-gradient(115deg, rgba(255,255,255,.2) 0 26px, transparent 26px 52px) ${bloque ? 0 : f * 5}px 0, ${teinte}` }} />
          <svg width={104} height={104} viewBox="0 0 48 48" style={{ position: "absolute", left: large * part - 82, top: -6, overflow: "visible", transform: `rotate(${bloque ? 24 : 12}deg)` }}>
            <path d="M4 26L46 6 32 42 22 31Z" fill="#fff" stroke={S.encre} strokeWidth={4} strokeLinejoin="round" paintOrder="stroke" />
            <path d="M22 31L46 6 26 34 24 42Z" fill="#c6d3ee" />
          </svg>
          <div style={{ position: "absolute", left: large * butee + 14, top: -24, width: 34, height: 140, borderRadius: 12, background: `repeating-linear-gradient(-35deg, ${S.rouge} 0 18px, #fff 18px 36px)`, boxShadow: "0 12px 26px rgba(0,0,0,.6)", transform: `translateY(${(1 - barriere) * -150}px)`, opacity: Math.min(1, Math.max(0, barriere * 1.5)) }} />
        </div>
        <div style={{ display: "flex", justifyContent: "space-between" }}>
          {[...v.faits, "?"].map((nom, i, t) => <Pastille key={i} nom={nom} i={i} oubli={i === t.length - 1 ? fin : undefined} l={(large - 20 * (t.length - 1)) / t.length} taille={taille} />)}
        </div>
      </Fenetre>
    </div>
  );
};

/** Le texte qui s'écrit dans un champ, avec son curseur. */
const Frappe: React.FC<{ t: string; de: number; duree: number; taille: number }> = ({ t, de, duree, taille }) => {
  const f = useCurrentFrame();
  const n = Math.round(interpolate(f, [de, de + duree], [0, t.length], fixe));
  return (
    <span style={{ whiteSpace: "pre", fontSize: taille, lineHeight: 1.15 }}>
      {t.slice(0, n)}
      {f >= de && n < t.length && <span style={{ display: "inline-block", width: 5, height: taille, marginLeft: 4, background: S.jaune, verticalAlign: "-0.12em" }} />}
      <span style={{ opacity: 0 }}>{t.slice(n)}</span>
    </span>
  );
};

const Mot: React.FC<{ t: string; de: number }> = ({ t, de }) => {
  const p = useP(de, true);
  const vu = Math.min(1, Math.max(0, p));
  return (
    <span style={{ height: 60, padding: "0 24px", borderRadius: 60, display: "inline-flex", alignItems: "center", fontSize: 36, background: vu > 0.3 ? "#1d3f78" : S.creux, boxShadow: `inset 0 0 0 3px ${vu > 0.3 ? S.bleu : S.bord}`, transform: `scale(${0.86 + 0.14 * p})` }}>
      <span style={{ opacity: vu }}>{t}</span>
    </span>
  );
};

const Prix: React.FC<{ nom: string; prix: string; de: number }> = ({ nom, prix, de }) => {
  const p = useP(de, true);
  const vu = p > 0.35;
  return (
    <div style={{ flex: 1, height: 124, borderRadius: 28, padding: "0 28px", display: "grid", alignContent: "center", gap: 6, background: vu ? S.jaune : S.creux, boxShadow: vu ? "0 14px 34px rgba(255,208,46,.22)" : `inset 0 0 0 3px ${S.bord}`, color: vu ? S.encre : S.doux, transform: `scale(${1 + 0.07 * Math.sin(Math.min(1, Math.max(0, p)) * Math.PI)})` }}>
      <span style={{ fontFamily: TEXTE, fontSize: 32, lineHeight: 1 }}>{nom}</span>
      <span style={{ fontSize: 58, lineHeight: 1, whiteSpace: "nowrap" }}>{vu ? prix : "…"}</span>
    </div>
  );
};

/** La fiche App Store : elle se remplit champ par champ, au moment où on le dit. */
export const Fiche: React.FC<{ v: V<"fiche">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const [nom, mots, ...prix] = useImages(r);
  const zones = [nom, mots, prix[0], 1e6];
  const cadre = (i: number) => ({ borderRadius: 30, boxShadow: `0 0 0 4px ${f >= zones[i] && f < zones[i + 1] ? S.bleu : "transparent"}` });
  return (
    <Fenetre style={{ width: DEDANS, height: 556 }}>
      <div style={{ height: 68, padding: "0 38px", display: "flex", alignItems: "center", justifyContent: "space-between", background: S.creux }}>
        <span style={{ fontSize: 38 }}>App Store Connect</span>
        <Etiquette couleur={S.rouge} style={{ fontSize: 23, opacity: 0.55 + 0.45 * Math.cos(f / 5) }}>● en direct</Etiquette>
      </div>
      <div style={{ padding: "10px 26px", display: "grid", gap: 9 }}>
        <div style={{ ...cadre(0), display: "flex", alignItems: "center", gap: 26, padding: "10px 12px" }}>
          <Img src={staticFile(`captures/${v.icone}`)} style={{ width: 116, height: 116, borderRadius: 27, flex: "none", boxShadow: `0 0 0 3px ${S.bord}` }} />
          <div style={{ position: "relative", flex: 1, minHeight: 100, display: "grid", alignContent: "center", gap: 6 }}>
            {f < nom && <div style={{ position: "absolute", inset: "12px 60px 12px 0", borderRadius: 20, background: S.creux, boxShadow: `inset 0 0 0 3px ${S.bord}` }} />}
            <Frappe t={v.nom} de={nom} duree={11} taille={tient(v.nom, 52, 545)} />
            <span style={{ fontFamily: TEXTE, fontSize: 32, color: S.doux }}><Frappe t={v.sousTitre} de={nom + 8} duree={10} taille={32} /></span>
          </div>
        </div>
        <div style={{ ...cadre(1), padding: "12px 12px 14px", display: "flex", flexWrap: "wrap", gap: 12 }}>
          {v.mots.map((m, i) => <Mot key={m} t={m} de={mots + i * 3} />)}
        </div>
        <div style={{ ...cadre(2), padding: 10, display: "flex", gap: 18 }}>
          {v.prix.map((x, i) => <Prix key={x.nom} nom={x.nom} prix={x.prix} de={prix[i]} />)}
        </div>
      </div>
    </Fenetre>
  );
};

/** Le build arrive en volant, s'accroche à la fiche, puis le bouton part chez Apple. */
export const Envoi: React.FC<{ v: V<"envoi">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const [arrive, des, clic] = useImages(r);
  const vol = useP(arrive - 6);
  const pose = interpolate(f, [des, des + 6], [0, 1], { ...fixe, easing: Easing.in(Easing.quad) });
  const pris = f >= des + 6;
  const choc = useP(des + 6, true);
  const doigt = interpolate(f, [clic - 12, clic + 1], [0, 1], { ...fixe, easing: Easing.out(Easing.cubic) });
  const appui = interpolate(f, [clic + 1, clic + 4, clic + 9], [0, 1, 0], fixe);
  const parti = f >= clic + 5;
  const ok = useP(clic + 5, true);
  const flotte = pris ? 0 : Math.sin(f / 7) * 7;
  return (
    <div style={{ transform: `translateY(${secousse(f, des + 6, 0.9)}px)` }}>
      <Fenetre bord={parti ? S.vert : S.bord} style={{ width: DEDANS, height: 556, position: "relative" }}>
        <div style={{ height: 124, padding: "0 34px", display: "flex", alignItems: "center", gap: 24, background: S.creux }}>
          <Img src={staticFile(`captures/${v.icone}`)} style={{ width: 84, height: 84, borderRadius: 20 }} />
          <span style={{ flex: 1, fontSize: 48, whiteSpace: "nowrap" }}>{v.nom}</span>
          <Etiquette couleur={parti ? S.vert : S.jaune} style={{ fontSize: 24 }}>{parti ? "● envoyée" : pris ? "● complète" : "● sans build"}</Etiquette>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", padding: "24px 34px 0" }}>
          {v.faits.map((x) => <span key={x} style={{ display: "inline-flex", alignItems: "center", gap: 14, fontSize: 36, whiteSpace: "nowrap" }}><Etat p={1} taille={42} />{x}</span>)}
        </div>
        <div style={{ position: "absolute", left: 34, right: 34, top: 214, height: 134, borderRadius: 30, border: `4px dashed ${pris ? "transparent" : S.doux}`, boxSizing: "border-box", display: "grid", placeItems: "center", color: S.doux, fontFamily: TEXTE, fontSize: 38 }}>{pris ? "" : "Build"}</div>
        <div style={{ position: "absolute", left: 34, right: 34, top: 384, height: 138, borderRadius: 36, display: "flex", alignItems: "center", justifyContent: "center", gap: 22, fontSize: 76, lineHeight: 1, background: parti ? S.vert : pris ? S.jaune : S.creux, color: pris ? S.encre : S.doux, transform: `scale(${1 - 0.05 * appui + (parti ? 0.05 * Math.sin(Math.min(1, ok) * Math.PI) : 0)})` }}>
          {parti && <svg width={72} height={72} viewBox="0 0 48 48" fill="none" stroke={S.encre} strokeWidth={7} strokeLinecap="round" strokeLinejoin="round" style={{ transform: `scale(${ok})` }}><path d="M9 26l10 10 20-24" /></svg>}
          {parti ? v.resultat : v.bouton}
        </div>
        {f >= arrive - 6 && (
          <div style={{ position: "absolute", left: 34, right: 34, top: 214, height: 134, borderRadius: 30, boxSizing: "border-box", padding: "0 30px", display: "flex", alignItems: "center", gap: 26, background: pris ? "linear-gradient(120deg, #17503d, #123a37)" : "linear-gradient(120deg, #2d63c9, #24489a)", boxShadow: `inset 0 0 0 4px ${pris ? S.vert : S.bleu}, 0 ${30 * (1 - pose) + 6}px ${50 * (1 - pose) + 16}px rgba(0,0,0,.5)`, transform: `translate(${(1 - vol) * 620 + (1 - pose) * 12}px, ${(1 - vol) * -260 + (1 - pose) * 10 + flotte}px) rotate(${(1 - vol) * 16 + (1 - pose) * 2.4}deg) scale(${1 + 0.04 * Math.sin(Math.min(1, Math.max(0, choc)) * Math.PI)})` }}>
            <svg width={82} height={82} viewBox="0 0 96 96" fill="none" stroke="#fff" strokeWidth={6.5} strokeLinejoin="round" strokeLinecap="round"><path d="M48 10L84 28V68L48 86 12 68V28ZM12 28L48 47 84 28M48 47V86M30 19L66 38" /></svg>
            <span style={{ flex: 1, fontSize: 56 }}>{v.build}</span>
            {pris ? <Etat p={choc} taille={66} /> : <Etiquette couleur="#cfe0ff" style={{ fontSize: 24 }}>prêt</Etiquette>}
          </div>
        )}
        {!parti && f > clic - 12 && <Doigt x={560} y={468} p={doigt} appui={appui} />}
      </Fenetre>
    </div>
  );
};

/** Une liste numérotée : au mot « des », la dernière ligne passe devant toutes les autres. */
export const Ordre: React.FC<{ v: V<"ordre">; r: number[] }> = ({ v, r }) => {
  const f = useCurrentFrame();
  const [des] = useImages(r);
  const p = useP(des);
  const n = v.items.length;
  const pas = 136;
  const saut = Math.sin(Math.min(1, Math.max(0, p)) * Math.PI);
  return (
    <div style={{ position: "relative", width: DEDANS, height: pas * n - 16 }}>
      {v.items.map((x, i) => {
        const monte = i === n - 1;
        const rang = monte ? i * (1 - p) : i + p;
        const actif = monte && f >= des;
        return (
          <div key={x} style={{ position: "absolute", left: 0, right: 0, top: rang * pas, height: pas - 16, zIndex: monte ? 1 : 0, borderRadius: 30, boxSizing: "border-box", padding: "0 34px", display: "flex", alignItems: "center", gap: 30, fontFamily: GRAS, fontSize: 58, background: actif ? S.jaune : `linear-gradient(${S.carteHaut}, ${S.carte})`, color: actif ? S.encre : S.texte, boxShadow: `inset 0 0 0 3px ${actif ? S.jaune : S.bord}, 0 ${10 + (actif ? 30 * saut : 0)}px ${24 + (actif ? 40 * saut : 0)}px rgba(0,0,0,.45)`, transform: `translateX(${monte ? 34 * saut : -14 * saut}px) scale(${monte ? 1 + 0.05 * saut : 1 - 0.02 * saut})` }}>
            <span style={{ width: 74, height: 74, borderRadius: 74, flex: "none", display: "grid", placeItems: "center", fontSize: 48, background: actif ? S.encre : S.creux, color: actif ? S.jaune : S.doux }}>{Math.round(rang) + 1}</span>
            {x}
          </div>
        );
      })}
    </div>
  );
};
