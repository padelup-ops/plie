import { getLocales } from 'expo-localization';
import { APP_NAME } from './brand';
import { COUNTRY_NAMES } from './countries';

const fr = {
  tagline: 'Parle à un inconnu.',
  pitch:
    'Un appui et tu discutes par écrit avec des personnes au hasard, partout dans le monde. Sans nom, sans compte, sans historique.',
  welcomeTitle: 'Parle au\nmonde entier.',
  welcomeText: 'Des inconnus de tous les pays, à un message de toi. Sans nom, sans compte, sans historique.',
  welcomeCta: 'Commencer',
  start: 'Lancer une discussion',
  sizeLabel: 'Vous serez combien ?',
  sizeHint: (n: number) => (n === 2 ? 'Toi et une autre personne' : `Toi et ${n - 1} autres personnes`),
  online: (n: string) => `${n} en ligne`,
  rulesLink: 'Règles et confidentialité',
  footer: 'Sois sympa avec la personne en face.',

  rulesTitle: 'Avant de commencer',
  rules: [
    `${APP_NAME} est réservé aux 18 ans et plus.`,
    'Pas de harcèlement, de propos haineux, de contenu sexuel non sollicité, de spam ni d’arnaque.',
    'Ne donne pas d’informations personnelles : nom complet, adresse, coordonnées bancaires.',
    'Tu peux signaler la personne en face à tout moment. Plusieurs signalements entraînent un bannissement.',
    'Les messages ne sont pas enregistrés, sauf ceux d’une conversation signalée, pour la modération.',
  ],
  accept: 'J’ai 18 ans ou plus et j’accepte ces règles',
  continue: 'Continuer',
  close: 'Fermer',
  readMore: 'Lire le détail',

  connecting: 'Connexion…',
  searching: 'Recherche de quelqu’un…',
  searchingGroup: (others: number) => `Recherche de ${others} autres personnes…`,
  queueProgress: (have: number, need: number) => `${have} sur ${need} dans la salle d’attente`,
  connectedTo: (place: string) => `Connecté à un inconnu · ${place}`,
  groupOf: (n: number, flags: string) => `Groupe de ${n} · ${flags}`,
  youAre: (name: string) => `tu es ${name}`,
  unknownPlace: '🏳️ Quelque part',
  member: (i: number) => `Inconnu ${i}`,
  typing: 'L’inconnu écrit',
  typingOne: (name: string) => `${name} écrit`,
  typingMany: 'Plusieurs personnes écrivent',
  placeholder: 'Écris quelque chose…',
  send: 'Envoyer',
  skip: 'Passer',
  skipConfirm: 'Sûr ?',
  next: 'Suivant',
  report: 'Signaler',
  notSent: 'Non envoyé',

  sysLeft: 'L’inconnu a quitté la discussion.',
  sysMemberLeft: (name: string) => `${name} a quitté la discussion.`,
  sysAlone: 'Tout le monde est parti.',
  sysReported: 'Signalement envoyé. Vous ne serez plus mis en relation.',
  sysLost: 'Connexion perdue.',
  sysExpired: 'La discussion s’est terminée pendant ton absence.',
  reconnecting: 'Reconnexion…',
  awayOne: 'L’inconnu est sorti de l’app · il peut revenir',
  awayOneNotified: 'L’inconnu est sorti de l’app · prévenu à chaque message',
  awayMember: (name: string) => `${name} est sorti de l’app`,
  awayMany: (n: number) => `${n} personnes sont sorties de l’app`,
  keepChat: 'Tu peux quitter l’app : tu es prévenu à chaque message.',
  keepSearch: (minutes: number) =>
    `Tu peux quitter l’app : ta place est gardée ${minutes} min et tu es prévenu dès que la discussion commence.`,

  offline: 'Connexion au serveur impossible.',
  full: 'Le serveur est complet pour le moment.',
  banned: (when: string) => `Ton accès est suspendu jusqu’au ${when} à la suite de signalements.`,
  retry: 'Réessayer',
  home: 'Accueil',

  noticeRate: 'Doucement, tu envoies trop de messages.',
  noticeLink: 'Les liens ne sont pas autorisés.',
  noticeFiltered: 'Ce message n’a pas été envoyé : il enfreint les règles.',

  reportTitle: 'Signaler cette personne',
  reportTitleGroup: 'Signaler quelqu’un',
  reportWho: 'Qui ?',
  reportText: 'Tu quittes la discussion et vous ne serez plus mis en relation. Les derniers messages sont transmis à la modération.',
  reasons: {
    harassment: 'Harcèlement ou propos haineux',
    sexual: 'Contenu sexuel non sollicité',
    spam: 'Spam ou arnaque',
    minor: 'Mineur ou mise en danger',
    other: 'Autre',
  },
  reportConfirm: 'Signaler et quitter',
  cancel: 'Annuler',
};

const en: typeof fr = {
  tagline: 'Meet a stranger.',
  pitch:
    'One tap and you are chatting in writing with random people from all over the world. No name, no account, no history.',
  welcomeTitle: 'Talk to the\nwhole world.',
  welcomeText: 'Strangers from every country, one message away. No name, no account, no history.',
  welcomeCta: 'Get started',
  start: 'Start a chat',
  sizeLabel: 'How many of you?',
  sizeHint: (n) => (n === 2 ? 'You and one other person' : `You and ${n - 1} other people`),
  online: (n) => `${n} online`,
  rulesLink: 'Rules and privacy',
  footer: 'Be kind to the person on the other side.',

  rulesTitle: 'Before you start',
  rules: [
    `${APP_NAME} is for people aged 18 and over.`,
    'No harassment, hate speech, unsolicited sexual content, spam or scams.',
    'Do not share personal information: full name, address, bank details.',
    'You can report the other person at any time. Repeated reports lead to a ban.',
    'Messages are not stored, except those of a reported chat, for moderation.',
  ],
  accept: 'I am 18 or older and I accept these rules',
  continue: 'Continue',
  close: 'Close',
  readMore: 'Read the details',

  connecting: 'Connecting…',
  searching: 'Looking for a stranger…',
  searchingGroup: (others) => `Looking for ${others} other people…`,
  queueProgress: (have, need) => `${have} of ${need} in the waiting room`,
  connectedTo: (place) => `Connected to a stranger · ${place}`,
  groupOf: (n, flags) => `Group of ${n} · ${flags}`,
  youAre: (name) => `you are ${name}`,
  unknownPlace: '🏳️ Somewhere',
  member: (i) => `Stranger ${i}`,
  typing: 'Stranger is typing',
  typingOne: (name) => `${name} is typing`,
  typingMany: 'Several people are typing',
  placeholder: 'Write something…',
  send: 'Send',
  skip: 'Skip',
  skipConfirm: 'Sure?',
  next: 'Next',
  report: 'Report',
  notSent: 'Not sent',

  sysLeft: 'The stranger left the chat.',
  sysMemberLeft: (name) => `${name} left the chat.`,
  sysAlone: 'Everyone has left.',
  sysReported: 'Report sent. You will not be matched again.',
  sysLost: 'Connection lost.',
  sysExpired: 'The chat ended while you were away.',
  reconnecting: 'Reconnecting…',
  awayOne: 'The stranger left the app · they may come back',
  awayOneNotified: 'The stranger left the app · notified of each message',
  awayMember: (name) => `${name} left the app`,
  awayMany: (n) => `${n} people left the app`,
  keepChat: 'You can leave the app: you are notified of every message.',
  keepSearch: (minutes) =>
    `You can leave the app: your place is kept for ${minutes} min and you are notified as soon as the chat starts.`,

  offline: 'Could not reach the server.',
  full: 'The server is full right now.',
  banned: (when) => `Your access is suspended until ${when} following reports.`,
  retry: 'Try again',
  home: 'Home',

  noticeRate: 'Slow down, you are sending too many messages.',
  noticeLink: 'Links are not allowed.',
  noticeFiltered: 'This message was not sent: it breaks the rules.',

  reportTitle: 'Report this person',
  reportTitleGroup: 'Report someone',
  reportWho: 'Who?',
  reportText: 'You leave the chat and you will not be matched again. The last messages are sent to moderation.',
  reasons: {
    harassment: 'Harassment or hate speech',
    sexual: 'Unsolicited sexual content',
    spam: 'Spam or scam',
    minor: 'Minor or endangerment',
    other: 'Other',
  },
  reportConfirm: 'Report and leave',
  cancel: 'Cancel',
};

const locale = getLocales()[0];
export const lang: 'fr' | 'en' = locale?.languageCode === 'fr' ? 'fr' : 'en';
export const t = lang === 'fr' ? fr : en;

export type ReportReason = keyof typeof fr.reasons;

export function formatCount(n: number): string {
  return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, lang === 'fr' ? ' ' : ',');
}

export function formatDateTime(ts: number): string {
  const d = new Date(ts);
  const pad = (n: number) => String(n).padStart(2, '0');
  const time = `${pad(d.getHours())}:${pad(d.getMinutes())}`;
  if (lang === 'fr') return `${pad(d.getDate())}/${pad(d.getMonth() + 1)} à ${time}`;
  const month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getMonth()];
  return `${month} ${d.getDate()}, ${time}`;
}

/** The flag emoji for a country code, or a white flag when it is unknown. */
export function flagOf(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return '🏳️';
  return String.fromCodePoint(...[...code].map((c) => 0x1f1e6 + c.charCodeAt(0) - 65));
}

/** "🇫🇷 France" for a country code, or a neutral label when it is unknown. */
export function placeLabel(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return t.unknownPlace;
  return `${flagOf(code)} ${COUNTRY_NAMES[lang][code] ?? code}`;
}
