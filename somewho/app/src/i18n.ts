import { getLocales } from 'expo-localization';
import { APP_NAME } from './brand';
import { COUNTRY_NAMES } from './countries';

const fr = {
  tagline: 'Parle à un inconnu.',
  pitch:
    'Un appui et tu discutes par écrit avec une personne au hasard, quelque part dans le monde. Sans nom, sans compte, sans historique.',
  start: 'Lancer une discussion',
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
  connectedTo: (place: string) => `Connecté à un inconnu · ${place}`,
  unknownPlace: '🏳️ Quelque part',
  typing: 'L’inconnu écrit',
  placeholder: 'Écris quelque chose…',
  send: 'Envoyer',
  skip: 'Passer',
  skipConfirm: 'Sûr ?',
  next: 'Suivant',
  report: 'Signaler',
  notSent: 'Non envoyé',

  sysLeft: 'L’inconnu a quitté la discussion.',
  sysReported: 'Signalement envoyé. Vous ne serez plus mis en relation.',
  sysLost: 'Connexion perdue.',

  offline: 'Connexion au serveur impossible.',
  full: 'Le serveur est complet pour le moment.',
  banned: (when: string) => `Ton accès est suspendu jusqu’au ${when} à la suite de signalements.`,
  retry: 'Réessayer',
  home: 'Accueil',

  noticeRate: 'Doucement, tu envoies trop de messages.',
  noticeLink: 'Les liens ne sont pas autorisés.',
  noticeFiltered: 'Ce message n’a pas été envoyé : il enfreint les règles.',

  reportTitle: 'Signaler cette personne',
  reportText: 'La discussion s’arrête et vous ne serez plus mis en relation. Les derniers messages sont transmis à la modération.',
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
    'One tap and you are chatting in writing with a random person somewhere in the world. No name, no account, no history.',
  start: 'Start a chat',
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
  connectedTo: (place) => `Connected to a stranger · ${place}`,
  unknownPlace: '🏳️ Somewhere',
  typing: 'Stranger is typing',
  placeholder: 'Write something…',
  send: 'Send',
  skip: 'Skip',
  skipConfirm: 'Sure?',
  next: 'Next',
  report: 'Report',
  notSent: 'Not sent',

  sysLeft: 'The stranger left the chat.',
  sysReported: 'Report sent. You will not be matched again.',
  sysLost: 'Connection lost.',

  offline: 'Could not reach the server.',
  full: 'The server is full right now.',
  banned: (when) => `Your access is suspended until ${when} following reports.`,
  retry: 'Try again',
  home: 'Home',

  noticeRate: 'Slow down, you are sending too many messages.',
  noticeLink: 'Links are not allowed.',
  noticeFiltered: 'This message was not sent: it breaks the rules.',

  reportTitle: 'Report this person',
  reportText: 'The chat ends and you will not be matched again. The last messages are sent to moderation.',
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

/** "🇫🇷 France" for a country code, or a neutral label when it is unknown. */
export function placeLabel(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return t.unknownPlace;
  const flag = String.fromCodePoint(...[...code].map((c) => 0x1f1e6 + c.charCodeAt(0) - 65));
  return `${flag} ${COUNTRY_NAMES[lang][code] ?? code}`;
}
