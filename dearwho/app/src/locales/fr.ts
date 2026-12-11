import { APP_NAME } from '../brand';

/** The source texts: every other language follows this shape. */
export const fr = {
  welcomeTitle: 'Écris à\nun inconnu.',
  welcomeText: 'Une lettre, une seule personne quelque part dans le monde, une réponse. Sans nom, sans compte.',
  welcomeCta: 'Commencer',

  rulesTitle: 'Avant d’écrire',
  rules: [
    `${APP_NAME} est réservé aux 18 ans et plus.`,
    'Pas de harcèlement, de propos haineux, de contenu sexuel, de spam ni d’arnaque.',
    'Pas de lien, d’adresse, de numéro ni de pseudo : une lettre ne sert pas à se retrouver ailleurs.',
    'Tu peux signaler toute lettre ou réponse reçue. Plusieurs signalements entraînent une suspension.',
    'Ta lettre est lue par une seule personne, qui ne voit que ton pays.',
  ],
  accept: 'J’ai 18 ans ou plus et j’accepte ces règles',
  continue: 'Continuer',
  readMore: 'Lire le détail',

  tagline: 'Écris à un inconnu.',
  pitch: 'Ta lettre part chez une seule personne, quelque part dans le monde. En échange, tu reçois la prochaine.',
  write: 'Écrire une lettre',
  onItsWay: 'Une lettre est en route vers toi',
  onItsWayMany: (n: number) => `${n} lettres sont en route vers toi`,
  onItsWayHint: 'Elle arrive dès que quelqu’un d’autre écrit. Tu peux quitter l’app.',
  delivered: (n: string) => `${n} lettres remises dans le monde`,
  tabReceived: 'Reçues',
  tabSent: 'Envoyées',
  emptyReceived: 'Écris une lettre : tu recevras la prochaine qui arrive.',
  emptySent: 'Tu n’as encore rien envoyé.',
  isNew: 'Nouvelle',
  fromTeam: `L’équipe ${APP_NAME}`,
  unknownPlace: '🏳️ Quelque part',
  stateWaiting: 'En route',
  stateDelivered: 'Arrivée',
  stateOpened: 'Lue',
  stateReplied: 'Réponse',

  writeTitle: 'Ta lettre',
  placeholder: 'Raconte quelque chose de vrai : ta journée, un souvenir, une question…',
  writeHint: 'Une seule personne la lira. Elle ne verra que ton pays.',
  idea: 'Une idée ?',
  ideas: [
    'Qu’as-tu vu de beau cette semaine ?',
    'Quel conseil donnerais-tu à celui ou celle que tu étais à 15 ans ?',
    'Décris l’endroit où tu te sens chez toi.',
    'Qu’est-ce que tu n’as jamais dit à personne ?',
    'Quelle petite chose t’a fait sourire aujourd’hui ?',
  ],
  send: 'Envoyer',
  charsLeft: (n: number) => `Encore ${n} caractères`,
  cancel: 'Annuler',
  sentToast: 'Ta lettre est partie.',

  back: 'Retour',
  receivedTitle: 'Lettre reçue',
  sentTitle: 'Ta lettre',
  replyPlaceholder: 'Ta réponse…',
  replyHint: 'Une seule réponse possible. Ensuite, la lettre est close.',
  sendReply: 'Répondre',
  yourReply: 'Ta réponse',
  theirReply: 'La réponse',
  waitingHint: 'Ta lettre attend son lecteur. Elle partira dès que quelqu’un écrit.',
  deliveredHint: 'Ta lettre est arrivée. Elle n’a pas encore été ouverte.',
  openedHint: 'Ta lettre a été lue. Pas de réponse pour l’instant.',
  report: 'Signaler',
  remove: 'Retirer de ma boîte',
  withdraw: 'Reprendre ma lettre',
  confirm: 'Sûr ?',

  reportTitle: 'Signaler cette lettre',
  reportTitleReply: 'Signaler cette réponse',
  reportText: 'Elle disparaît de ta boîte et vous n’échangerez plus jamais de lettres. Ce qui a été écrit est transmis à la modération.',
  reasons: {
    harassment: 'Harcèlement ou propos haineux',
    sexual: 'Contenu sexuel',
    spam: 'Spam, arnaque ou coordonnées',
    minor: 'Mineur ou mise en danger',
    distress: 'Cette personne semble en danger',
    other: 'Autre',
  },
  reportConfirm: 'Signaler',
  reportedToast: 'Signalement envoyé. Merci.',
  reportedLetterToast: 'Signalement envoyé. Une autre lettre est en route.',
  removedToast: 'Retirée de ta boîte.',

  errors: {
    short: (n: number) => `Une lettre fait au moins ${n} caractères.`,
    long: 'Ce texte est trop long.',
    link: 'Les liens ne sont pas autorisés.',
    contact: 'Pas de coordonnées ni de nom de réseau : une lettre ne sert pas à se retrouver ailleurs.',
    term: 'Ce texte enfreint les règles. Reformule-le.',
    rate: 'Tu as beaucoup écrit aujourd’hui. Reviens demain.',
    waiting: 'Tes lettres précédentes attendent encore un lecteur.',
    banned: (when: string) => `Ton accès est suspendu jusqu’au ${when} à la suite de signalements.`,
    gone: 'Cette lettre n’est plus disponible.',
    replied: 'Tu as déjà répondu à cette lettre.',
    offline: 'Connexion au serveur impossible.',
  },
  retry: 'Réessayer',

  careTitle: 'Tu n’es pas seul',
  careText:
    'Ta lettre n’est pas partie : un inconnu ne saurait pas forcément quoi te répondre. Des personnes formées peuvent t’écouter maintenant, gratuitement et sans te juger.',
  careCta: 'Trouver une ligne d’écoute',
  careEmergency: 'En cas d’urgence, appelle les secours de ton pays.',
  careBack: 'Revenir à ma lettre',

  menuRules: 'Règles et confidentialité',
  menuHelp: 'Aide et contact',
  menuErase: 'Effacer mes lettres',
  eraseText:
    'Toutes les lettres et réponses que tu as écrites sont supprimées, chez toi comme chez les personnes qui les ont reçues. C’est définitif.',
  eraseConfirm: 'Tout effacer',
  erasedToast: 'Tes lettres ont été effacées.',
  close: 'Fermer',

  welcomeLetter: `Bienvenue.

Ici, on s’écrit sans se connaître. Écris une lettre : elle sera remise à une seule personne, quelque part dans le monde. En échange, tu recevras la prochaine lettre écrite par quelqu’un d’autre.

Une lettre, une réponse, pas plus. Personne ne voit rien de toi, sauf ton pays.

Écris comme tu aimerais qu’on t’écrive.`,
};

export type Strings = typeof fr;
