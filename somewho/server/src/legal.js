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

function page({ lang, title, path, body }) {
  const text = PAGES[lang];
  const languages = Object.entries(PAGES)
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
  other: 'Autre',
};
const WHO = { reported: 'Signalé', reporter: 'Auteur du signalement', other: 'Autre personne' };

/**
 * The moderator's page: the reports still on file, newest first, each with the messages that
 * came with it. Only served with the moderation key (see index.js).
 */
export function moderationPage(reports, { retentionDays, banThreshold, windowHours, banHours }) {
  const date = (iso) => `${String(iso).slice(0, 10)} ${String(iso).slice(11, 16)} UTC`;
  const cards = reports
    .map((r) => {
      const lines = (r.transcript ?? [])
        .map((m) => `<li class="${esc(m.from)}"><span>${esc(WHO[m.from] ?? m.from)}</span>${esc(m.m)}</li>`)
        .join('');
      return `<article>
<header><b>${esc(REASONS[r.reason] ?? r.reason)}</b><time>${esc(date(r.at))}</time></header>
<p>Personne signalée : ${r.reportedName ? `<b>${esc(r.reportedName)}</b> · ` : ''}<code>${esc(String(r.reported).slice(0, 12))}</code> · pays ${esc(r.reportedCountry ?? 'inconnu')} · ${esc(r.strikes)} signalement(s) sur ${banThreshold}${r.banned ? ' · <strong>suspendue automatiquement</strong>' : ''}</p>
<ol>${lines || '<li class="other">Aucun message dans cette discussion.</li>'}</ol>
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
</style>
</head>
<body>
<main>
<nav><b>Somewho</b><span>Signalements</span></nav>
<h1>Signalements</h1>
<p class="updated">${reports.length} signalement(s) en mémoire, du plus récent au plus ancien. Chacun est effacé au bout de ${retentionDays} jours. ${banThreshold} signalements par des personnes différentes en ${windowHours} heures suspendent la personne automatiquement pendant ${banHours} heures.</p>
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
