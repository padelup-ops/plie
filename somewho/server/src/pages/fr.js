/** Français : le texte de référence, avec l’anglais. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Français",
  nav: { legal: "Règles et confidentialité", support: "Aide et contact" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "l’adresse indiquée sur la fiche App Store de l’application",
  legalTitle: "règles et confidentialité",
  supportTitle: "aide et contact",
  legal: ({ contact, days, letters }) => `<h1>Règles et confidentialité</h1>
<p class="updated">Dernière mise à jour : décembre 2026</p>

<h2>Règles d’utilisation</h2>
<ul>
  <li>Somewho est réservé aux personnes de 18 ans et plus.</li>
  <li>Avant chaque discussion, vous voyez la fiche de l’autre personne (pseudo, pays, centres d’intérêt) et vous acceptez ou vous passez. La discussion ne s’ouvre que si chacun accepte.</li>
  <li>Aucune tolérance pour le harcèlement, les menaces, les propos haineux, les contenus sexuels non sollicités, le spam et les arnaques.</li>
  <li>Tout contenu sexualisant des mineurs entraîne un bannissement et peut être signalé aux autorités.</li>
  <li>Ne partagez pas d’informations personnelles (nom complet, adresse, coordonnées bancaires, mots de passe), les vôtres comme celles des autres.</li>
  <li>Vous pouvez signaler toute personne avec qui vous discutez, à tout moment, depuis la discussion. Vous quittez la discussion et n’êtes plus mis en relation avec elle. Les signalements sont examinés sous 24 heures ; plusieurs signalements entraînent un bannissement temporaire, et les manquements graves l’exclusion du service.</li>
  <li><strong>Bloquer</strong>. Bloquer seulement : vous ne serez plus jamais mis en relation avec cette personne et ses messages disparaissent de votre écran. Rien n’est transmis à la modération.</li>
  <li>En utilisant Somewho, vous acceptez ces règles. Nous pouvons suspendre l’accès de toute personne qui les enfreint.</li>
</ul>

<h2>Ce que nous traitons</h2>
<ul>
  <li><strong>Messages</strong> : relayés par le serveur aux autres personnes de la discussion, sans être enregistrés. Les 40 derniers messages d’une discussion sont gardés en mémoire le temps de celle-ci, pour qu’une application qui revient puisse rattraper ce qu’elle a manqué. Ils ne sont écrits sur disque que si l’un des participants signale la discussion, afin que le signalement puisse être examiné.</li>
  <li><strong>Messages vocaux</strong> : facultatifs, et échangés seulement entre personnes qui les ont toutes les deux activés. Un vocal dure 30 secondes au plus. Le serveur le garde en mémoire le temps de la discussion, pour qu’il puisse être écouté, puis l’efface. Il n’est écrit sur disque que si quelqu’un de la discussion la signale, pour que le signalement puisse être examiné, et il est supprimé avec le signalement. L’application n’utilise le micro que pendant que vous enregistrez.</li>
  <li><strong>Signalements</strong> : le motif, les derniers messages de la discussion, le pays de la personne signalée et des identifiants brouillés des deux personnes. Conservés ${days} jours, puis supprimés.</li>
  <li><strong>Fiche</strong> : le pseudo et les centres d’intérêt que vous choisissez. Avec votre pays, ils sont montrés aux personnes à qui vous êtes proposé et avec qui vous discutez. Ils restent sur votre appareil ; le serveur ne les garde qu’en mémoire, le temps de votre connexion. Le pseudo d’une personne signalée est conservé avec le signalement.</li>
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

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus regroupe des options payantes vendues dans l'app iPhone : un abonnement mensuel renouvelé automatiquement, ou un pass de 24 heures payé une seule fois. Le prix est affiché dans l'app avant l'achat. Tout le reste de l'app reste gratuit.</p>
<p>Le paiement passe par votre compte Apple ; nous ne voyons jamais vos coordonnées de paiement. L'abonnement se renouvelle au même prix tant qu'il n'est pas annulé, au moins 24 heures avant la fin de la période, dans les réglages de votre compte Apple. Un pass ne se renouvelle pas. Les remboursements se demandent à Apple.</p>
<p>Pour activer les options, l'app envoie à notre serveur la preuve d'achat délivrée par Apple (un reçu signé qui indique le produit et ses dates, sans votre nom ni vos coordonnées de paiement). Le serveur la vérifie et ne la conserve pas.</p>
<p>Les achats sont couverts par le contrat de licence standard d'Apple : <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Conditions d'utilisation (EULA)</a>. Les règles d'utilisation s'appliquent de la même façon avec ou sans les options.</p>
<h2>Vos droits</h2>
<p>Vous pouvez demander ce que nous détenons au sujet de votre appareil, et en demander la suppression, en écrivant à ${contact}. Comme il n’y a pas de compte, indiquez la date et l’heure approximative de la discussion concernée. Supprimer l’application efface l’identifiant de votre appareil.</p>

<h2>Contact</h2>
<p>Questions, signalements ou demandes concernant vos données : ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Aide et contact</h1>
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
<p>Ni compte, ni nom, ni historique. Le détail est sur la page <a href="${legalHref}">règles et confidentialité</a>.</p>

${letters}`,
};
