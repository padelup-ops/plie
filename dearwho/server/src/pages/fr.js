/** Français : le texte de référence, avec l’anglais. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Français",
  nav: { legal: "Règles et confidentialité", support: "Aide et contact" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "l’adresse indiquée sur la fiche App Store de l’application",
  legalTitle: "règles et confidentialité",
  supportTitle: "aide et contact",
  legal: ({ contact, days, reportDays }) => `<h1>Règles et confidentialité</h1>
<p class="updated">Dernière mise à jour : décembre 2026</p>

<h2>Règles d’utilisation</h2>
<ul>
  <li>Dearwho est réservé aux personnes de 18 ans et plus.</li>
  <li>Aucune tolérance pour le harcèlement, les menaces, les propos haineux, les contenus sexuels, le spam et les arnaques.</li>
  <li>Tout contenu sexualisant des mineurs entraîne un bannissement et peut être signalé aux autorités.</li>
  <li>Une lettre ne donne aucun moyen de vous joindre ailleurs : ni lien, ni adresse e-mail, ni numéro de téléphone, ni pseudonyme, ni nom d’une autre application. Ne partagez pas d’informations personnelles (nom complet, adresse, coordonnées bancaires, mots de passe), les vôtres comme celles des autres.</li>
  <li>Vous pouvez signaler toute lettre ou réponse que vous recevez. Elle disparaît de votre boîte et vous n’échangez plus jamais de lettres avec cette personne. Les signalements sont examinés sous 24 heures ; plusieurs signalements entraînent une suspension, et les manquements graves l’exclusion du service.</li>
  <li>En utilisant Dearwho, vous acceptez ces règles. Nous pouvons suspendre l’accès de toute personne qui les enfreint.</li>
</ul>

<h2>Ce que nous traitons</h2>
<ul>
  <li><strong>Lettres et réponses</strong> : conservées sur notre serveur pour pouvoir être remises et affichées dans les deux boîtes concernées. Une lettre est remise à une seule personne, qui peut y répondre une fois. Les lettres et les réponses sont supprimées ${days} jours après l’écriture de la lettre, ou plus tôt si vous les effacez.</li>
  <li><strong>Contrôles automatiques</strong> : avant l’envoi d’une lettre ou d’une réponse, un logiciel y cherche des liens, des coordonnées, des mots d’une liste de termes injurieux et des expressions laissant penser que la personne qui écrit est en danger. Un texte refusé n’est pas conservé.</li>
  <li><strong>Signalements</strong> : le motif, la lettre, la réponse lorsque c’est elle qui est signalée, le pays de la personne signalée et des identifiants brouillés des deux personnes. Conservés ${reportDays} jours, puis supprimés.</li>
  <li><strong>Pays</strong> : déduit de votre adresse IP et affiché à la personne qui reçoit votre lettre ou votre réponse. L’adresse IP elle-même n’est jamais affichée et n’est pas enregistrée.</li>
  <li><strong>Identifiant d’appareil</strong> : un identifiant aléatoire créé à l’installation, conservé sous forme brouillée. Il désigne votre boîte aux lettres et sert à appliquer les blocages et les suspensions. Ce n’est pas un identifiant publicitaire et il n’est lié ni à votre nom ni à un compte.</li>
  <li><strong>Notifications</strong> : si vous les autorisez, nous gardons l’adresse que donne Apple à votre appareil afin de vous prévenir quand une lettre ou une réponse arrive. La notification est acheminée par le service d’Apple et montre le début du texte.</li>
  <li>Aucun compte, aucun nom, aucun carnet d’adresses, aucune publicité, aucun traceur, aucun outil de mesure d’audience.</li>
</ul>

<h2>Qui les reçoit</h2>
<ul>
  <li>La personne à qui votre lettre est remise la lit et voit votre pays. La personne à qui vous répondez lit votre réponse et voit votre pays.</li>
  <li>Apple achemine les notifications.</li>
  <li>Notre hébergeur fait tourner le serveur ; il peut se trouver hors de votre pays.</li>
  <li>Nous ne vendons rien et ne partageons rien avec des annonceurs. Nous pouvons transmettre des informations aux autorités lorsque la loi l’exige.</li>
</ul>

<h2>Vos droits</h2>
<p>Dans l’application, <strong>Effacer mes lettres</strong> supprime aussitôt toutes les lettres et réponses que vous avez écrites, ainsi que votre boîte. Vous pouvez aussi demander ce que nous détenons au sujet de votre appareil, ou nous demander de le supprimer, en écrivant à ${contact}. Supprimer l’application efface l’identifiant de votre appareil.</p>

<h2>Contact</h2>
<p>Questions, signalements ou demandes concernant vos données : ${contact}.</p>`,
  support: ({ contact, legalHref }) => `<h1>Aide et contact</h1>
<h2>Nous écrire</h2>
<p>Écrivez à ${contact}. Nous répondons aux signalements d’abus sous 24 heures.</p>

<h2>Comment ça marche ?</h2>
<p>Vous écrivez une courte lettre. Elle est remise à une seule personne, quelque part dans le monde, qui peut y répondre une fois. En échange, la prochaine lettre écrite par quelqu’un d’autre vous est remise. Personne ne voit rien de vous, sauf votre pays.</p>

<h2>J’ai envoyé une lettre et je n’ai rien reçu</h2>
<p>Une lettre vous arrive dès que quelqu’un d’autre en poste une. Quand peu de personnes écrivent, cela peut prendre un moment : quittez l’application, une notification vous préviendra de son arrivée.</p>

<h2>Une lettre ou une réponse dépasse les bornes</h2>
<p>Ouvrez-la, touchez <strong>Signaler</strong> et choisissez un motif. Elle disparaît de votre boîte, vous n’échangez plus jamais de lettres avec cette personne, et ce qu’elle a écrit est transmis à la modération. S’il s’agissait d’une lettre, une autre vous sera remise.</p>

<h2>Ma lettre n’est pas partie</h2>
<p>Une lettre ne peut contenir ni lien, ni adresse e-mail, ni numéro de téléphone, ni pseudonyme, ni nom d’une autre application, ni mot injurieux. Si votre lettre évoquait l’envie de vous faire du mal, elle n’a pas été envoyée à un inconnu, qui ne saurait pas forcément quoi répondre : l’application vous indique où trouver des personnes formées à l’écoute, gratuitement. En cas d’urgence, appelez le numéro d’urgence de votre pays.</p>

<h2>Je ne reçois pas les notifications</h2>
<p>Vérifiez qu’elles sont autorisées pour Dearwho dans les Réglages de votre iPhone. Elles ne sont envoyées que lorsqu’une lettre ou une réponse arrive pour vous.</p>

<h2>Mon accès est suspendu</h2>
<p>Plusieurs personnes différentes ont signalé ce que vous avez écrit. La suspension se lève d’elle-même à la date indiquée dans l’application. Si vous pensez qu’il s’agit d’une erreur, écrivez-nous.</p>

<h2>Que gardez-vous sur moi ?</h2>
<p>Ni compte, ni nom. Le détail est sur la page <a href="${legalHref}">règles et confidentialité</a>.</p>`,
};
