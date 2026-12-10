const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** Rules and privacy notice shown from the app. A starting point, to be reviewed before release. */
export function legalPage(contactEmail) {
  const contact = contactEmail
    ? `<a href="mailto:${esc(contactEmail)}">${esc(contactEmail)}</a>`
    : 'l’adresse indiquée sur la fiche de l’application';
  return `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Somewho — règles et confidentialité</title>
<style>
  body { margin: 0; background: #fdf6e6; color: #3b2b21; font: 16px/1.6 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
  main { max-width: 640px; margin: 0 auto; padding: 40px 22px 80px; }
  h1 { font-size: 1.7rem; letter-spacing: -0.03em; line-height: 1.15; }
  h2 { font-size: 1.05rem; margin-top: 2em; }
  p, li { color: #5d4c3e; }
  a { color: #3b2b21; font-weight: 600; }
</style>
</head>
<body>
<main>
<h1>Règles et confidentialité</h1>

<h2>Règles d’utilisation</h2>
<ul>
  <li>Somewho est réservé aux personnes de 18 ans et plus.</li>
  <li>Aucune tolérance pour le harcèlement, les menaces, les propos haineux, les contenus sexuels non sollicités, le spam et les arnaques.</li>
  <li>Tout contenu sexualisant des mineurs entraîne un bannissement et peut être transmis aux autorités.</li>
  <li>Ne partagez pas d’informations personnelles (nom complet, adresse, coordonnées bancaires, mots de passe).</li>
  <li>Vous pouvez signaler la personne en face à tout moment ; vous ne serez plus mis en relation avec elle. Plusieurs signalements entraînent un bannissement temporaire.</li>
</ul>

<h2>Données traitées</h2>
<ul>
  <li><strong>Messages</strong> : relayés par le serveur entre les deux participants, sans être enregistrés. Les derniers messages d’une conversation sont conservés en mémoire le temps de celle-ci et ne sont enregistrés que si l’un des participants la signale, afin de permettre la modération.</li>
  <li><strong>Pays</strong> : déduit de votre adresse IP et affiché à la personne en face. L’adresse IP elle-même n’est ni affichée ni enregistrée en clair.</li>
  <li><strong>Identifiant d’appareil</strong> : un identifiant aléatoire créé à l’installation, conservé sous forme hachée, qui sert uniquement à appliquer les blocages et les bannissements.</li>
  <li><strong>Notifications</strong> : si vous les autorisez, l’adresse de notification de votre appareil est gardée en mémoire le temps de votre session. Quand vous quittez l’application en cours de discussion, votre place est gardée quelques minutes et les messages reçus vous sont envoyés en notification par le service d’Apple, texte compris.</li>
  <li>Aucun compte, aucun nom, aucun historique, aucune publicité ciblée.</li>
</ul>

<h2>Contact</h2>
<p>Pour toute question ou demande concernant vos données : ${contact}.</p>
</main>
</body>
</html>`;
}
