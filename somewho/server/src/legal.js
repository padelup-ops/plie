const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** French for a browser that prefers it, English otherwise; `?lang=` wins. */
export function pageLanguage(url, acceptLanguage = '') {
  const asked = url.searchParams.get('lang');
  if (asked === 'fr' || asked === 'en') return asked;
  return /^\s*fr\b/i.test(acceptLanguage) ? 'fr' : 'en';
}

function page({ lang, title, path, body }) {
  const other = lang === 'fr' ? 'en' : 'fr';
  const nav =
    lang === 'fr'
      ? { legal: 'Règles et confidentialité', support: 'Aide et contact', switch: 'English' }
      : { legal: 'Rules and privacy', support: 'Help and contact', switch: 'Français' };
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Somewho — ${esc(title)}</title>
<style>
  body { margin: 0; background: #fdf6e6; color: #3b2b21; font: 16px/1.6 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
  main { max-width: 660px; margin: 0 auto; padding: 28px 22px 80px; }
  nav { display: flex; flex-wrap: wrap; gap: 6px 18px; font-size: 0.9rem; padding-bottom: 18px; border-bottom: 1px solid #e8dcc4; }
  nav b { margin-right: auto; letter-spacing: -0.02em; }
  h1 { font-size: 1.8rem; letter-spacing: -0.03em; line-height: 1.15; margin-top: 1.4em; }
  h2 { font-size: 1.08rem; margin-top: 2.2em; }
  p, li { color: #5d4c3e; }
  li { margin: 0.35em 0; }
  a { color: #3b2b21; font-weight: 600; }
  .updated { font-size: 0.85rem; color: #a3927f; }
</style>
</head>
<body>
<main>
<nav><b>Somewho</b><a href="/legal?lang=${lang}">${nav.legal}</a><a href="/support?lang=${lang}">${nav.support}</a><a href="${path}?lang=${other}">${nav.switch}</a></nav>
${body}
</main>
</body>
</html>`;
}

const contactLink = (email, fallback) => (email ? `<a href="mailto:${esc(email)}">${esc(email)}</a>` : fallback);

/**
 * Rules of use and privacy notice, linked from the app and from its App Store page.
 * It describes what the server actually does: keep it in step with the code.
 * A starting point written by the developers, to be reviewed by whoever publishes the app.
 */
export function legalPage(contactEmail, lang = 'fr', retentionDays = 90) {
  if (lang === 'en') {
    const contact = contactLink(contactEmail, 'the address shown on the app’s App Store page');
    return page({
      lang,
      title: 'rules and privacy',
      path: '/legal',
      body: `<h1>Rules and privacy</h1>
<p class="updated">Last updated: December 2026</p>

<h2>Rules of use</h2>
<ul>
  <li>Somewho is for people aged 18 and over.</li>
  <li>There is no tolerance for harassment, threats, hate speech, unsolicited sexual content, spam or scams.</li>
  <li>Any content that sexualises minors leads to a ban and may be reported to the authorities.</li>
  <li>Do not share personal information (full name, address, bank details, passwords), yours or anyone else’s.</li>
  <li>You can report anyone you are talking to, at any time, from the chat. You leave the chat and are not matched with that person again. Reports are reviewed within 24 hours; several reports lead to a temporary ban, and serious breaches to removal from the service.</li>
  <li>By using Somewho you accept these rules. We may suspend access for anyone who breaks them.</li>
</ul>

<h2>What we process</h2>
<ul>
  <li><strong>Messages</strong>: relayed by the server to the other people in the chat, without being stored. The last 40 messages of a chat are held in memory while it lasts, so that an app that comes back can catch up. They are written to disk only if someone in the chat reports it, so that the report can be reviewed.</li>
  <li><strong>Reports</strong>: the reason, the last messages of the chat, the country of the person reported, and scrambled identifiers of the two people. Kept for ${retentionDays} days, then deleted.</li>
  <li><strong>Country</strong>: worked out from your IP address and shown to the people you talk to. The IP address itself is never shown, and is only kept in scrambled form, in memory, to apply bans.</li>
  <li><strong>Device identifier</strong>: a random identifier created when the app is installed, kept in scrambled form, used only to apply blocks and bans. It is not an advertising identifier and is not linked to your name or to any account.</li>
  <li><strong>Notifications</strong>: if you allow them, the address Apple gives your device for notifications is held in memory for the length of your session. When you leave the app during a chat, your place is kept for a few minutes and the messages you receive are sent to you as notifications through Apple’s service, text included.</li>
  <li>No account, no name, no contact list, no chat history, no advertising, no trackers, no analytics tools.</li>
</ul>

<h2>Who receives it</h2>
<ul>
  <li>The people in your chat receive your messages and see your country.</li>
  <li>Apple delivers the notifications.</li>
  <li>Our hosting provider runs the server; it may be located outside your country.</li>
  <li>We sell nothing and share nothing with advertisers. We may pass information on to the authorities where the law requires it.</li>
</ul>

<h2>Your rights</h2>
<p>You can ask what we hold about your device, and ask for it to be deleted, by writing to ${contact}. Since there is no account, tell us the date and approximate time of the chat concerned. Deleting the app removes the identifier from your device.</p>

<h2>Contact</h2>
<p>Questions, reports or requests about your data: ${contact}.</p>`,
    });
  }
  const contact = contactLink(contactEmail, 'l’adresse indiquée sur la fiche App Store de l’application');
  return page({
    lang: 'fr',
    title: 'règles et confidentialité',
    path: '/legal',
    body: `<h1>Règles et confidentialité</h1>
<p class="updated">Dernière mise à jour : décembre 2026</p>

<h2>Règles d’utilisation</h2>
<ul>
  <li>Somewho est réservé aux personnes de 18 ans et plus.</li>
  <li>Aucune tolérance pour le harcèlement, les menaces, les propos haineux, les contenus sexuels non sollicités, le spam et les arnaques.</li>
  <li>Tout contenu sexualisant des mineurs entraîne un bannissement et peut être signalé aux autorités.</li>
  <li>Ne partagez pas d’informations personnelles (nom complet, adresse, coordonnées bancaires, mots de passe), les vôtres comme celles des autres.</li>
  <li>Vous pouvez signaler toute personne avec qui vous discutez, à tout moment, depuis la discussion. Vous quittez la discussion et n’êtes plus mis en relation avec elle. Les signalements sont examinés sous 24 heures ; plusieurs signalements entraînent un bannissement temporaire, et les manquements graves l’exclusion du service.</li>
  <li>En utilisant Somewho, vous acceptez ces règles. Nous pouvons suspendre l’accès de toute personne qui les enfreint.</li>
</ul>

<h2>Ce que nous traitons</h2>
<ul>
  <li><strong>Messages</strong> : relayés par le serveur aux autres personnes de la discussion, sans être enregistrés. Les 40 derniers messages d’une discussion sont gardés en mémoire le temps de celle-ci, pour qu’une application qui revient puisse rattraper ce qu’elle a manqué. Ils ne sont écrits sur disque que si l’un des participants signale la discussion, afin que le signalement puisse être examiné.</li>
  <li><strong>Signalements</strong> : le motif, les derniers messages de la discussion, le pays de la personne signalée et des identifiants brouillés des deux personnes. Conservés ${retentionDays} jours, puis supprimés.</li>
  <li><strong>Pays</strong> : déduit de votre adresse IP et affiché aux personnes avec qui vous discutez. L’adresse IP elle-même n’est jamais affichée et n’est gardée que sous forme brouillée, en mémoire, pour appliquer les bannissements.</li>
  <li><strong>Identifiant d’appareil</strong> : un identifiant aléatoire créé à l’installation, conservé sous forme brouillée, qui sert uniquement à appliquer les blocages et les bannissements. Ce n’est pas un identifiant publicitaire et il n’est lié ni à votre nom ni à un compte.</li>
  <li><strong>Notifications</strong> : si vous les autorisez, l’adresse que donne Apple à votre appareil pour les notifications est gardée en mémoire le temps de votre session. Quand vous quittez l’application en cours de discussion, votre place est gardée quelques minutes et les messages reçus vous sont envoyés en notification par le service d’Apple, texte compris.</li>
  <li>Aucun compte, aucun nom, aucun carnet d’adresses, aucun historique, aucune publicité, aucun traceur, aucun outil de mesure d’audience.</li>
</ul>

<h2>Qui les reçoit</h2>
<ul>
  <li>Les personnes de votre discussion reçoivent vos messages et voient votre pays.</li>
  <li>Apple achemine les notifications.</li>
  <li>Notre hébergeur fait tourner le serveur ; il peut se trouver hors de votre pays.</li>
  <li>Nous ne vendons rien et ne partageons rien avec des annonceurs. Nous pouvons transmettre des informations aux autorités lorsque la loi l’exige.</li>
</ul>

<h2>Vos droits</h2>
<p>Vous pouvez demander ce que nous détenons au sujet de votre appareil, et en demander la suppression, en écrivant à ${contact}. Comme il n’y a pas de compte, indiquez la date et l’heure approximative de la discussion concernée. Supprimer l’application efface l’identifiant de votre appareil.</p>

<h2>Contact</h2>
<p>Questions, signalements ou demandes concernant vos données : ${contact}.</p>`,
  });
}

/** Help and contact page: the support address Apple asks every app to publish. */
export function supportPage(contactEmail, lang = 'fr') {
  if (lang === 'en') {
    const contact = contactLink(contactEmail, 'the address shown on the app’s App Store page');
    return page({
      lang,
      title: 'help and contact',
      path: '/support',
      body: `<h1>Help and contact</h1>
<h2>Contact us</h2>
<p>Write to ${contact}. We answer reports of abuse within 24 hours.</p>

<h2>Someone is behaving badly</h2>
<p>In the chat, tap <strong>Report</strong> at the top right, choose a reason (and, in a group, the person), then confirm. You leave the chat at once and are not matched with that person again. The last messages are sent to moderation.</p>

<h2>I left the app: is my chat lost?</h2>
<p>No. Your place is kept for 10 minutes. On iPhone, with notifications allowed, each message reaches you as a notification; open the app again and the chat is there with what you missed.</p>

<h2>I am not getting notifications</h2>
<p>Check that notifications are allowed for Somewho in your iPhone’s Settings. They are only sent while a chat is in progress, or while you are waiting for one.</p>

<h2>My access is suspended</h2>
<p>Several different people reported you within a short time. The suspension lifts on its own at the time shown in the app. If you think it is a mistake, write to us.</p>

<h2>What do you keep about me?</h2>
<p>No account, no name, no history. The details are on the <a href="/legal?lang=en">rules and privacy</a> page.</p>`,
    });
  }
  const contact = contactLink(contactEmail, 'l’adresse indiquée sur la fiche App Store de l’application');
  return page({
    lang: 'fr',
    title: 'aide et contact',
    path: '/support',
    body: `<h1>Aide et contact</h1>
<h2>Nous écrire</h2>
<p>Écrivez à ${contact}. Nous répondons aux signalements d’abus sous 24 heures.</p>

<h2>Quelqu’un se comporte mal</h2>
<p>Dans la discussion, touchez <strong>Signaler</strong> en haut à droite, choisissez un motif (et, dans un groupe, la personne), puis confirmez. Vous quittez aussitôt la discussion et n’êtes plus mis en relation avec cette personne. Les derniers messages sont transmis à la modération.</p>

<h2>J’ai quitté l’application : ma discussion est-elle perdue ?</h2>
<p>Non. Votre place est gardée 10 minutes. Sur iPhone, si les notifications sont autorisées, chaque message vous arrive en notification ; rouvrez l’application et la discussion est là, avec ce que vous avez manqué.</p>

<h2>Je ne reçois pas les notifications</h2>
<p>Vérifiez qu’elles sont autorisées pour Somewho dans les Réglages de votre iPhone. Elles ne sont envoyées que pendant une discussion, ou pendant que vous en attendez une.</p>

<h2>Mon accès est suspendu</h2>
<p>Plusieurs personnes différentes vous ont signalé en peu de temps. La suspension se lève d’elle-même à l’heure indiquée dans l’application. Si vous pensez qu’il s’agit d’une erreur, écrivez-nous.</p>

<h2>Que gardez-vous sur moi ?</h2>
<p>Ni compte, ni nom, ni historique. Le détail est sur la page <a href="/legal?lang=fr">règles et confidentialité</a>.</p>`,
  });
}
