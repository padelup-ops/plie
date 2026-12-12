import crypto from 'node:crypto';
import fr from './pages/fr.js';
import en from './pages/en.js';
import es from './pages/es.js';
import pt from './pages/pt.js';
import de from './pages/de.js';
import it from './pages/it.js';
import ru from './pages/ru.js';
import ar from './pages/ar.js';
import hi from './pages/hi.js';
import zh from './pages/zh.js';
import ja from './pages/ja.js';
import ko from './pages/ko.js';
import id from './pages/id.js';
import tr from './pages/tr.js';
import LETTERS from './pages/letters.js';

/**
 * The rules, privacy and help pages, in the languages of the app (app/src/locales).
 * French and English are the reference texts; the others follow them sentence for sentence.
 * They describe what the server actually does: keep them in step with the code.
 */
const PAGES = { en, fr, es, pt, de, it, ru, ar, hi, zh, ja, ko, id, tr };

const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** The language asked for with `?lang=`, else the first language of the browser that we have, else English. */
export function pageLanguage(url, acceptLanguage = '') {
  const known = (tag) => {
    const code = String(tag).trim().toLowerCase().split(/[-_]/)[0];
    return code in PAGES ? code : null;
  };
  const asked = known(url.searchParams.get('lang') ?? '');
  if (asked) return asked;
  for (const part of String(acceptLanguage).split(',')) {
    const code = known(part.split(';')[0]);
    if (code) return code;
  }
  return 'en';
}

const STYLE = `
  body { margin: 0; background: #fdf6e6; color: #3b2b21; font: 16px/1.6 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Noto Sans", sans-serif; }
  main { max-width: 660px; margin: 0 auto; padding: 28px 22px 80px; }
  nav { display: flex; flex-wrap: wrap; gap: 6px 18px; font-size: 0.9rem; padding-bottom: 18px; border-bottom: 1px solid #e8dcc4; }
  nav b { margin-inline-end: auto; letter-spacing: -0.02em; }
  h1 { font-size: 1.8rem; letter-spacing: -0.03em; line-height: 1.15; margin-top: 1.4em; }
  h2 { font-size: 1.08rem; margin-top: 2.2em; }
  p, li { color: #5d4c3e; }
  li { margin: 0.35em 0; }
  a { color: #3b2b21; font-weight: 600; }
  .updated { font-size: 0.85rem; color: #a3927f; }
  footer { display: flex; flex-wrap: wrap; gap: 4px 14px; margin-top: 56px; padding-top: 18px; border-top: 1px solid #e8dcc4; font-size: 0.85rem; }
  footer a { font-weight: 500; color: #7b6a5b; }
  footer a[aria-current] { color: #3b2b21; font-weight: 700; text-decoration: none; }`;

function page({ lang, title, path, body, only }) {
  const text = PAGES[lang];
  const languages = Object.entries(PAGES)
    .filter(([code]) => !only || only.includes(code))
    .map(([code, p]) => `<a href="${path}?lang=${code}" lang="${code}"${code === lang ? ' aria-current="page"' : ''}>${esc(p.name)}</a>`)
    .join('');
  return `<!doctype html>
<html lang="${lang === 'zh' ? 'zh-Hans' : lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Somewho — ${esc(title)}</title>
<style>${STYLE}
</style>
</head>
<body>
<main>
<nav><b>Somewho</b><a href="/legal?lang=${lang}">${esc(text.nav.legal)}</a><a href="/support?lang=${lang}">${esc(text.nav.support)}</a></nav>
${body}
<footer>${languages}</footer>
</main>
</body>
</html>`;
}

const contactLink = (email, fallback) => (email ? `<a href="mailto:${esc(email)}">${esc(email)}</a>` : esc(fallback));

/** How long letters, and the reports about them, are kept when the caller does not say. */
const LETTER_DAYS = { days: 90, reportDays: 90 };

/** Rules of use and privacy notice, linked from the app and from its App Store page. */
export function legalPage(contactEmail, lang = 'en', retentionDays = 90, letters = LETTER_DAYS) {
  const text = PAGES[lang] ?? PAGES.en;
  return page({
    lang,
    title: text.legalTitle,
    path: '/legal',
    body: text.legal({
      contact: contactLink(contactEmail, text.contactFallback),
      days: retentionDays,
      letters: (LETTERS[lang] ?? LETTERS.en).legal(letters),
    }),
  });
}

/** Help and contact page: the support address Apple asks every app to publish. */
export function supportPage(contactEmail, lang = 'en', letters = LETTER_DAYS) {
  const text = PAGES[lang] ?? PAGES.en;
  return page({
    lang,
    title: text.supportTitle,
    path: '/support',
    body: text.support({
      contact: contactLink(contactEmail, text.contactFallback),
      legalHref: `/legal?lang=${lang}`,
      letters: (LETTERS[lang] ?? LETTERS.en).support(letters),
    }),
  });
}

const SAFETY = {
  en: {
    title: 'Child safety standards',
    body: ({ contact, holdHours }) => `<h1>Child safety standards</h1>
<p class="updated">Somewho (app id com.padelup.somewho) — standards against child sexual abuse and exploitation.</p>
<h2>Zero tolerance</h2>
<p>Somewho forbids child sexual abuse and exploitation in every form: any sexual content involving a minor, grooming, sexualising a minor, sextortion, trafficking, and any attempt to reach a minor for sexual purposes or to move such a contact to another app. Anyone who does so is banned for good.</p>
<h2>Adults only</h2>
<ul>
<li>Somewho is reserved for people aged 18 and over. Everyone confirms it before their first chat.</li>
<li>Someone who writes that they are under 18 is taken out of the chat at once and their device is kept out of the app.</li>
</ul>
<h2>What the app limits</h2>
<ul>
<li>No photos, no videos, no files. Links are refused.</li>
<li>Voice messages are optional and last 30 seconds at most. One only passes between people who have each switched them on in their own app, nothing plays until the person taps it, and a report sends the recordings of the chat to the moderator.</li>
<li>No public profiles and no search: nobody can look for a particular person.</li>
<li>When someone names another app or gives a phone number, the people who receive it are shown a safety reminder.</li>
</ul>
<h2>Reporting in the app</h2>
<ul>
<li>Every chat, and every card shown before a chat, has a Report button and a Block button. “Minor or endangerment” is one of the reasons offered.</li>
<li>A single report of that kind suspends the reported person immediately, until a moderator has reviewed it (${holdHours} hours at most without a decision).</li>
<li>Every report is reviewed by a person within 24 hours.</li>
</ul>
<h2>What we do</h2>
<ul>
<li>A confirmed case leads to a permanent ban.</li>
<li>When we become aware of child sexual abuse material or of an attempt to sexually exploit a minor, we report it to the competent authorities (the National Center for Missing &amp; Exploited Children, or the national hotline or police of the country concerned, such as PHAROS in France) and keep the report at their disposal as the law requires.</li>
<li>We comply with the child safety laws that apply to us.</li>
</ul>
<h2>Contact</h2>
<p>Child safety contact: ${contact}. We answer questions from the public, from parents and from authorities at this address.</p>
<p>If a child is in immediate danger, call your local emergency number first.</p>`,
  },
  fr: {
    title: 'Normes de sécurité des enfants',
    body: ({ contact, holdHours }) => `<h1>Normes de sécurité des enfants</h1>
<p class="updated">Somewho (identifiant com.padelup.somewho) — normes contre les abus et l’exploitation sexuels d’enfants.</p>
<h2>Tolérance zéro</h2>
<p>Somewho interdit les abus et l’exploitation sexuels d’enfants sous toutes leurs formes : tout contenu sexuel impliquant un mineur, le pédopiégeage (« grooming »), la sexualisation d’un mineur, le chantage sexuel, la traite, et toute tentative d’entrer en contact avec un mineur à des fins sexuelles ou de poursuivre un tel contact sur une autre application. Toute personne qui le fait est bannie définitivement.</p>
<h2>Réservé aux adultes</h2>
<ul>
<li>Somewho est réservé aux personnes de 18 ans et plus. Chacun le confirme avant sa première discussion.</li>
<li>Une personne qui écrit avoir moins de 18 ans est aussitôt sortie de la discussion et son appareil n’a plus accès à l’application.</li>
</ul>
<h2>Ce que l’application limite</h2>
<ul>
<li>Ni photo, ni vidéo, ni fichier. Les liens sont refusés.</li>
<li>Les messages vocaux sont facultatifs et durent 30 secondes au plus. Un vocal ne passe qu’entre des personnes qui les ont chacune activés dans leur application, rien ne se lit tant que la personne n’appuie pas, et un signalement transmet les enregistrements de la discussion au modérateur.</li>
<li>Pas de profil public ni de recherche : personne ne peut chercher une personne en particulier.</li>
<li>Quand quelqu’un cite une autre application ou donne un numéro de téléphone, les personnes qui le reçoivent voient un rappel de prudence.</li>
</ul>
<h2>Signaler dans l’application</h2>
<ul>
<li>Chaque discussion, et chaque carte présentée avant une discussion, a un bouton Signaler et un bouton Bloquer. « Mineur ou mise en danger » fait partie des motifs proposés.</li>
<li>Un seul signalement de ce type suspend immédiatement la personne signalée, jusqu’à l’examen par un modérateur (${holdHours} heures au plus sans décision).</li>
<li>Chaque signalement est examiné par une personne sous 24 heures.</li>
</ul>
<h2>Ce que nous faisons</h2>
<ul>
<li>Un cas confirmé entraîne un bannissement définitif.</li>
<li>Lorsque nous avons connaissance d’un contenu pédocriminel ou d’une tentative d’exploitation sexuelle d’un mineur, nous le signalons aux autorités compétentes (le National Center for Missing &amp; Exploited Children, ou la plateforme ou la police du pays concerné, comme PHAROS en France) et nous tenons le signalement à leur disposition comme la loi l’exige.</li>
<li>Nous respectons les lois sur la protection de l’enfance qui s’appliquent à nous.</li>
</ul>
<h2>Contact</h2>
<p>Contact pour la sécurité des enfants : ${contact}. Nous répondons à cette adresse aux questions du public, des parents et des autorités.</p>
<p>Si un enfant est en danger immédiat, appelez d’abord le numéro d’urgence de votre pays.</p>`,
  },
};

/**
 * The standards against child sexual abuse and exploitation that Google Play asks every social app
 * to publish, with a contact. English and French; the other languages get the English text.
 * It describes what the server does (safety.js, moderation.js): keep it in step with the code.
 */
export function safetyPage(contactEmail, lang = 'en', { holdHours = 72 } = {}) {
  const code = SAFETY[lang] ? lang : 'en';
  return page({
    lang: code,
    title: SAFETY[code].title,
    path: '/safety',
    only: Object.keys(SAFETY),
    body: SAFETY[code].body({ contact: contactLink(contactEmail, PAGES[code].contactFallback), holdHours }),
  });
}

/** Whether `given` is the moderation key. Compared in constant time; an unset key lets nobody in. */
export function isModerator(given, key) {
  if (!key || typeof given !== 'string') return false;
  const a = crypto.createHash('sha256').update(given).digest();
  const b = crypto.createHash('sha256').update(key).digest();
  return crypto.timingSafeEqual(a, b);
}

const REASONS = {
  harassment: 'Harcèlement ou propos haineux',
  sexual: 'Contenu sexuel non sollicité',
  spam: 'Spam ou arnaque',
  minor: 'Mineur ou mise en danger',
  age: 'A écrit avoir moins de 18 ans (exclusion automatique)',
  other: 'Autre',
};
const OUT_WHY = {
  reports: 'suspendue après plusieurs signalements',
  review: 'suspendue en attendant ta décision',
  age: 'exclue pour âge déclaré inférieur à 18 ans',
  mod: 'bannie définitivement par toi',
};
const WHO = { reported: 'Signalé', reporter: 'Auteur du signalement', other: 'Autre personne' };

/** A voice message in a report: a player when the recording was kept, its length either way. */
function voiceLine(v, key) {
  const length = `${Math.round((v.ms ?? 0) / 1000)} s`;
  if (!v.f) return ` (message vocal, ${length} : enregistrement non conservé)`;
  return ` message vocal, ${length}<br><audio controls preload="none" src="/moderation/voice?key=${encodeURIComponent(key)}&amp;f=${encodeURIComponent(v.f)}"></audio>`;
}

/**
 * The moderator's page: the reports still on file, newest first, each with the messages that
 * came with it. Only served with the moderation key (see index.js).
 */
export function moderationPage(reports, { key = '', retentionDays, banThreshold, windowHours, banHours, holdHours = 72 }) {
  const date = (iso) => `${String(iso).slice(0, 10)} ${String(iso).slice(11, 16)} UTC`;
  const action = `/moderation/decide?key=${encodeURIComponent(key)}`;
  const button = (r, what, label, sure) =>
    `<form method="post" action="${esc(action)}"><input type="hidden" name="id" value="${esc(r.id)}" /><input type="hidden" name="action" value="${what}" /><button class="${what}" onclick="return confirm('${sure}')">${label}</button></form>`;
  const cards = reports
    .map((r) => {
      const lines = (r.transcript ?? [])
        .map((m) => `<li class="${esc(m.from)}"><span>${esc(WHO[m.from] ?? m.from)}</span>${esc(m.m)}${m.s ? ` (sticker « ${esc(m.s)} »)` : ''}${m.v ? voiceLine(m.v, key) : ''}</li>`)
        .join('');
      const urgent = (r.reason === 'minor' || r.reason === 'age') && !r.decision;
      // Where the person stands right now, then what was decided, then what can still be done.
      const now = r.outUntil
        ? `Actuellement ${esc(OUT_WHY[r.outWhy] ?? 'suspendue')}${r.outWhy === 'mod' ? '' : `, jusqu’au ${esc(date(new Date(r.outUntil).toISOString()))}`}.`
        : 'Actuellement libre d’utiliser l’app.';
      const decided = r.decision
        ? `<p class="decided">Ta décision du ${esc(date(r.decision.at))} : ${r.decision.action === 'ban' ? 'bannie définitivement' : 'classé sans suite, suspension levée'}.</p>`
        : '';
      const buttons = r.id
        ? `<div class="actions">${r.outWhy === 'mod' ? '' : button(r, 'ban', 'Bannir définitivement', 'Bannir définitivement cette personne ?')}${button(r, 'lift', r.outUntil ? 'Classer sans suite et lever la suspension' : 'Classer sans suite', 'Classer ce signalement et laisser cette personne utiliser l’app ?')}</div>`
        : '';
      return `<article id="r${esc(r.id)}"${urgent ? ' class="urgent"' : ''}>
<header><b>${esc(REASONS[r.reason] ?? r.reason)}</b><time>${esc(date(r.at))}</time></header>
<p>Personne signalée : ${r.reportedName ? `<b>${esc(r.reportedName)}</b> · ` : ''}<code>${esc(String(r.reported).slice(0, 12))}</code> · pays ${esc(r.reportedCountry ?? 'inconnu')}${r.reason === 'age' ? '' : ` · ${esc(r.strikes)} signalement(s) sur ${banThreshold}`}</p>
<ol>${lines || '<li class="other">Aucun message dans cette discussion.</li>'}</ol>
<p class="state">${now}</p>
${decided}${buttons}
</article>`;
    })
    .join('\n');
  return `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<meta name="robots" content="noindex, nofollow" />
<meta name="referrer" content="no-referrer" />
<title>Somewho — signalements</title>
<style>${STYLE}
  article { margin-top: 22px; padding: 14px 16px; border: 1.5px solid #e8dcc4; border-radius: 12px; background: #fffdf7; }
  article header { display: flex; justify-content: space-between; gap: 12px; }
  time { font-size: 0.85rem; color: #a3927f; }
  article p { margin: 6px 0 10px; font-size: 0.9rem; }
  ol { list-style: none; margin: 0; padding: 0; }
  ol li { margin: 0; padding: 6px 0; border-top: 1px solid #f1e8d5; color: #3b2b21; overflow-wrap: anywhere; }
  ol li span { display: block; font-size: 0.72rem; letter-spacing: 0.04em; text-transform: uppercase; color: #a3927f; }
  ol li.reported span { color: #9f2d20; font-weight: 700; }
  article.urgent { border-color: #9f2d20; border-width: 2.5px; }
  article .state { margin: 10px 0 0; font-weight: 600; color: #3b2b21; }
  article .decided { margin: 4px 0 0; color: #7b6a5b; }
  .actions { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 12px; }
  .actions form { margin: 0; }
  button { font: inherit; font-weight: 600; padding: 9px 14px; border-radius: 10px; border: 1.5px solid #3b2b21; background: #fffdf7; color: #3b2b21; cursor: pointer; }
  button.ban { background: #9f2d20; border-color: #9f2d20; color: #fff; }
</style>
</head>
<body>
<main>
<nav><b>Somewho</b><span>Signalements</span></nav>
<h1>Signalements</h1>
<p class="updated">${reports.length} signalement(s) en mémoire, du plus récent au plus ancien. Chacun est effacé au bout de ${retentionDays} jours. ${banThreshold} signalements par des personnes différentes en ${windowHours} heures suspendent la personne automatiquement pendant ${banHours} heures. Un seul signalement « mineur ou mise en danger » la suspend tout de suite, ${holdHours} heures au plus, en attendant ta décision : ces signalements sont encadrés en rouge. Une personne qui écrit avoir moins de 18 ans est exclue automatiquement ; si le serveur a mal compris son message, « Classer sans suite » lui rend l’accès.</p>
${cards || '<p>Aucun signalement pour le moment.</p>'}
</main>
</body>
</html>`;
}

const LETTER_REASONS = {
  harassment: 'Harcèlement ou propos haineux',
  sexual: 'Contenu sexuel',
  spam: 'Spam, arnaque ou coordonnées',
  minor: 'Mineur ou mise en danger',
  distress: 'Personne en détresse',
  other: 'Autre',
};

/**
 * The moderator's page for letters: the reports still on file, newest first, each with what was written.
 * Only served with the moderation key (see index.js).
 */
export function lettersModerationPage(reports, { retentionDays, banThreshold, windowDays, banDays }) {
  const date = (ms) => `${new Date(ms).toISOString().slice(0, 16).replace('T', ' ')} UTC`;
  const cards = reports
    .map((r) => {
      const reply = r.kind === 'reply';
      return `<article>
<header><b>${esc(LETTER_REASONS[r.reason] ?? r.reason)}</b><time>${esc(date(r.at))}</time></header>
<p>${reply ? 'Réponse signalée par l’auteur de la lettre' : 'Lettre signalée par la personne qui l’a reçue'} · personne signalée : <code>${esc(String(r.reported).slice(0, 12))}</code> · pays ${esc(r.reported_country ?? 'inconnu')} · ${esc(r.strikes)} signalement(s) sur ${banThreshold}${r.banned ? ' · <strong>suspendue automatiquement</strong>' : ''}</p>
<ol>
<li class="${reply ? 'other' : 'reported'}"><span>La lettre</span>${esc(r.letter)}</li>
${r.reply ? `<li class="reported"><span>La réponse</span>${esc(r.reply)}</li>` : ''}
</ol>
</article>`;
    })
    .join('\n');
  return `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<meta name="robots" content="noindex, nofollow" />
<meta name="referrer" content="no-referrer" />
<title>Somewho — lettres signalées</title>
<style>${STYLE}
  article { margin-top: 22px; padding: 14px 16px; border: 1.5px solid #e8dcc4; border-radius: 12px; background: #fffdf7; }
  article header { display: flex; justify-content: space-between; gap: 12px; }
  time { font-size: 0.85rem; color: #a3927f; }
  article p { margin: 6px 0 10px; font-size: 0.9rem; }
  ol { list-style: none; margin: 0; padding: 0; }
  ol li { margin: 0; padding: 6px 0; border-top: 1px solid #f1e8d5; color: #3b2b21; overflow-wrap: anywhere; white-space: pre-wrap; }
  ol li span { display: block; font-size: 0.72rem; letter-spacing: 0.04em; text-transform: uppercase; color: #a3927f; }
  ol li.reported span { color: #9f2d20; font-weight: 700; }
</style>
</head>
<body>
<main>
<nav><b>Somewho</b><span>Lettres signalées</span></nav>
<h1>Lettres signalées</h1>
<p class="updated">${reports.length} signalement(s) en mémoire, du plus récent au plus ancien. Chacun est effacé au bout de ${retentionDays} jours. ${banThreshold} signalements par des personnes différentes en ${windowDays} jours suspendent la personne automatiquement pendant ${banDays} jours.</p>
${cards || '<p>Aucun signalement pour le moment.</p>'}
</main>
</body>
</html>`;
}
