import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const it: Strings = {
  welcomeTitle: 'Scrivi a\nuno sconosciuto.',
  welcomeText: 'Una lettera, una sola persona da qualche parte nel mondo, una risposta. Senza nome, senza account.',
  welcomeCta: 'Inizia',

  rulesTitle: 'Prima di scrivere',
  rules: [
    `${APP_NAME} è riservato ai maggiori di 18 anni.`,
    'Niente molestie, discorsi d’odio, contenuti sessuali, spam o truffe.',
    'Niente link, indirizzi, numeri o nomi utente: una lettera non serve a ritrovarsi altrove.',
    'Puoi segnalare qualsiasi lettera o risposta che ricevi. Più segnalazioni portano a una sospensione.',
    'La tua lettera viene letta da una sola persona, che vede soltanto il tuo paese.',
  ],
  accept: 'Ho 18 anni o più e accetto queste regole',
  continue: 'Continua',
  readMore: 'Leggi i dettagli',

  tagline: 'Scrivi a uno sconosciuto.',
  pitch: 'La tua lettera arriva a una sola persona, da qualche parte nel mondo. In cambio, ricevi la prossima.',
  write: 'Scrivi una lettera',
  onItsWay: 'Una lettera è in viaggio verso di te',
  onItsWayMany: (n: number) => `${n} lettere sono in viaggio verso di te`,
  onItsWayHint: 'Arriva appena qualcun altro scrive. Puoi uscire dall’app.',
  delivered: (n: string) => `${n} lettere consegnate nel mondo`,
  tabReceived: 'Ricevute',
  tabSent: 'Inviate',
  emptyReceived: 'Scrivi una lettera: la prossima che arriva sarà tua.',
  emptySent: 'Non hai ancora inviato nulla.',
  isNew: 'Nuova',
  fromTeam: `Il team di ${APP_NAME}`,
  unknownPlace: '🏳️ Da qualche parte',
  stateWaiting: 'In viaggio',
  stateDelivered: 'Arrivata',
  stateOpened: 'Letta',
  stateReplied: 'Risposta',

  writeTitle: 'La tua lettera',
  placeholder: 'Racconta qualcosa di vero: la tua giornata, un ricordo, una domanda…',
  writeHint: 'La leggerà una sola persona. Vedrà soltanto il tuo paese.',
  idea: 'Un’idea?',
  ideas: [
    'Che cosa hai visto di bello questa settimana?',
    'Che consiglio daresti a chi eri a 15 anni?',
    'Descrivi il posto in cui ti senti a casa.',
    'Che cosa non hai mai detto a nessuno?',
    'Quale piccola cosa ti ha fatto sorridere oggi?',
  ],
  send: 'Invia',
  charsLeft: (n: number) => `Ancora ${n} caratteri`,
  cancel: 'Annulla',
  sentToast: 'La tua lettera è in viaggio.',

  back: 'Indietro',
  receivedTitle: 'Lettera ricevuta',
  sentTitle: 'La tua lettera',
  replyPlaceholder: 'La tua risposta…',
  replyHint: 'Puoi rispondere una sola volta. Poi la lettera si chiude.',
  sendReply: 'Rispondi',
  yourReply: 'La tua risposta',
  theirReply: 'La risposta',
  waitingHint: 'La tua lettera aspetta chi la leggerà. Partirà appena qualcuno scrive.',
  deliveredHint: 'La tua lettera è arrivata. Non è ancora stata aperta.',
  openedHint: 'La tua lettera è stata letta. Nessuna risposta per ora.',
  report: 'Segnala',
  remove: 'Togli dalla mia cassetta delle lettere',
  withdraw: 'Ritira la mia lettera',
  confirm: 'Sicuro?',

  reportTitle: 'Segnala questa lettera',
  reportTitleReply: 'Segnala questa risposta',
  reportText: 'Sparisce dalla tua cassetta delle lettere e non vi scriverete mai più. Ciò che è stato scritto viene inviato alla moderazione.',
  reasons: {
    harassment: 'Molestie o discorsi d’odio',
    sexual: 'Contenuti sessuali',
    spam: 'Spam, truffa o recapiti',
    minor: 'Minore o situazione di pericolo',
    distress: 'Questa persona sembra in pericolo',
    other: 'Altro',
  },
  reportConfirm: 'Segnala',
  reportedToast: 'Segnalazione inviata. Grazie.',
  reportedLetterToast: 'Segnalazione inviata. Un’altra lettera è in viaggio.',
  removedToast: 'Tolta dalla tua cassetta delle lettere.',

  errors: {
    short: (n: number) => `Una lettera ha almeno ${n} caratteri.`,
    long: 'Questo testo è troppo lungo.',
    link: 'I link non sono consentiti.',
    contact: 'Niente recapiti né nomi di altre app: una lettera non serve a ritrovarsi altrove.',
    term: 'Questo testo viola le regole. Riformulalo.',
    rate: 'Hai scritto molto oggi. Torna domani.',
    waiting: 'Le tue lettere precedenti aspettano ancora chi le legga.',
    banned: (when: string) => `Il tuo accesso è sospeso fino al ${when} in seguito a segnalazioni.`,
    gone: 'Questa lettera non è più disponibile.',
    replied: 'Hai già risposto a questa lettera.',
    offline: 'Impossibile connettersi al server.',
  },
  retry: 'Riprova',

  careTitle: 'C’è chi può ascoltarti',
  careText:
    'La tua lettera non è partita: chi non ti conosce potrebbe non sapere cosa risponderti. Ci sono persone preparate che possono ascoltarti adesso, gratis e senza giudicarti.',
  careCta: 'Trova una linea d’ascolto',
  careEmergency: 'In caso di emergenza, chiama il numero di emergenza del tuo paese.',
  careBack: 'Torna alla mia lettera',

  menuRules: 'Regole e privacy',
  menuHelp: 'Aiuto e contatti',
  menuErase: 'Cancella le mie lettere',
  eraseText:
    'Tutte le lettere e le risposte che hai scritto vengono eliminate, dalla tua cassetta delle lettere e da quelle di chi le ha ricevute. Non si può annullare.',
  eraseConfirm: 'Cancella tutto',
  erasedToast: 'Le tue lettere sono state cancellate.',
  close: 'Chiudi',

  welcomeLetter: `Ti diamo il benvenuto.

Qui ci si scrive senza conoscersi. Scrivi una lettera: sarà consegnata a una sola persona, da qualche parte nel mondo. In cambio, riceverai la prossima lettera scritta da qualcun altro.

Una lettera, una risposta, niente di più. Nessuno vede nulla di te, tranne il tuo paese.

Scrivi come vorresti che scrivessero a te.`,
};
