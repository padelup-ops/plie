import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const de: Strings = {
  welcomeTitle: 'Schreib jemand\nUnbekanntem.',
  welcomeText: 'Ein Brief, ein einziger Mensch irgendwo auf der Welt, eine Antwort. Ohne Namen, ohne Konto.',
  welcomeCta: 'Los geht’s',

  rulesTitle: 'Bevor du schreibst',
  rules: [
    `${APP_NAME} ist für Personen ab 18 Jahren.`,
    'Keine Belästigung, keine Hassrede, keine sexuellen Inhalte, kein Spam, kein Betrug.',
    'Keine Links, Adressen, Nummern oder Nutzernamen: Ein Brief ist nicht dazu da, sich woanders zu treffen.',
    'Du kannst jeden Brief und jede Antwort melden, die du erhältst. Mehrere Meldungen führen zu einer Sperre.',
    'Dein Brief wird von nur einer Person gelesen, die nichts außer deinem Land sieht.',
  ],
  accept: 'Ich bin 18 oder älter und akzeptiere diese Regeln',
  continue: 'Weiter',
  readMore: 'Details lesen',

  tagline: 'Schreib jemand Unbekanntem.',
  pitch: 'Dein Brief geht an einen einzigen Menschen, irgendwo auf der Welt. Dafür bekommst du den nächsten.',
  write: 'Brief schreiben',
  onItsWay: 'Ein Brief ist unterwegs zu dir',
  onItsWayMany: (n: number) => `${n} Briefe sind unterwegs zu dir`,
  onItsWayHint: 'Er kommt an, sobald jemand anderes schreibt. Du kannst die App verlassen.',
  delivered: (n: string) => `${n} Briefe weltweit zugestellt`,
  tabReceived: 'Erhalten',
  tabSent: 'Gesendet',
  emptyReceived: 'Schreib einen Brief: Der nächste, der ankommt, ist für dich.',
  emptySent: 'Du hast noch nichts gesendet.',
  isNew: 'Neu',
  fromTeam: `Das ${APP_NAME}-Team`,
  unknownPlace: '🏳️ Irgendwo',
  stateWaiting: 'Unterwegs',
  stateDelivered: 'Angekommen',
  stateOpened: 'Gelesen',
  stateReplied: 'Antwort',

  writeTitle: 'Dein Brief',
  placeholder: 'Erzähl etwas Wahres: deinen Tag, eine Erinnerung, eine Frage…',
  writeHint: 'Nur eine Person wird ihn lesen. Sie sieht nichts außer deinem Land.',
  idea: 'Eine Idee?',
  ideas: [
    'Was hast du diese Woche Schönes gesehen?',
    'Welchen Rat würdest du deinem 15-jährigen Ich geben?',
    'Beschreib den Ort, an dem du dich zu Hause fühlst.',
    'Was hast du noch nie jemandem erzählt?',
    'Welche Kleinigkeit hat dich heute zum Lächeln gebracht?',
  ],
  send: 'Senden',
  charsLeft: (n: number) => `Noch ${n} Zeichen`,
  cancel: 'Abbrechen',
  sentToast: 'Dein Brief ist unterwegs.',

  back: 'Zurück',
  receivedTitle: 'Erhaltener Brief',
  sentTitle: 'Dein Brief',
  replyPlaceholder: 'Deine Antwort…',
  replyHint: 'Du kannst einmal antworten. Danach ist der Brief abgeschlossen.',
  sendReply: 'Antworten',
  yourReply: 'Deine Antwort',
  theirReply: 'Die Antwort',
  waitingHint: 'Dein Brief wartet darauf, gelesen zu werden. Er geht raus, sobald jemand schreibt.',
  deliveredHint: 'Dein Brief ist angekommen. Er wurde noch nicht geöffnet.',
  openedHint: 'Dein Brief wurde gelesen. Bisher keine Antwort.',
  report: 'Melden',
  remove: 'Aus meinem Briefkasten entfernen',
  withdraw: 'Meinen Brief zurückholen',
  confirm: 'Sicher?',

  reportTitle: 'Diesen Brief melden',
  reportTitleReply: 'Diese Antwort melden',
  reportText: 'Verschwindet aus deinem Briefkasten, und ihr schreibt euch nie wieder. Was geschrieben wurde, geht an die Moderation.',
  reasons: {
    harassment: 'Belästigung oder Hassrede',
    sexual: 'Sexuelle Inhalte',
    spam: 'Spam, Betrug oder Kontaktdaten',
    minor: 'Minderjährig oder Gefährdung',
    distress: 'Diese Person scheint in Gefahr zu sein',
    other: 'Sonstiges',
  },
  reportConfirm: 'Melden',
  reportedToast: 'Meldung gesendet. Danke.',
  reportedLetterToast: 'Meldung gesendet. Ein anderer Brief ist unterwegs.',
  removedToast: 'Aus deinem Briefkasten entfernt.',

  errors: {
    short: (n: number) => `Ein Brief hat mindestens ${n} Zeichen.`,
    long: 'Dieser Text ist zu lang.',
    link: 'Links sind nicht erlaubt.',
    contact: 'Keine Kontaktdaten und keine Namen anderer Apps: Ein Brief ist nicht dazu da, sich woanders zu treffen.',
    term: 'Dieser Text verstößt gegen die Regeln. Bitte formuliere ihn um.',
    rate: 'Du hast heute viel geschrieben. Komm morgen wieder.',
    waiting: 'Deine früheren Briefe warten noch darauf, gelesen zu werden.',
    banned: (when: string) => `Dein Zugang ist nach Meldungen bis ${when} gesperrt.`,
    gone: 'Dieser Brief ist nicht mehr verfügbar.',
    replied: 'Du hast auf diesen Brief schon geantwortet.',
    offline: 'Der Server ist nicht erreichbar.',
  },
  retry: 'Erneut versuchen',

  careTitle: 'Du bist nicht allein',
  careText:
    'Dein Brief wurde nicht gesendet: Ein fremder Mensch wüsste vielleicht nicht, was er dir antworten soll. Geschulte Menschen können dir jetzt gleich zuhören, kostenlos und ohne zu urteilen.',
  careCta: 'Hilfetelefon finden',
  careEmergency: 'Ruf im Notfall die Notrufnummer deines Landes an.',
  careBack: 'Zurück zu meinem Brief',

  menuRules: 'Regeln und Datenschutz',
  menuHelp: 'Hilfe und Kontakt',
  menuErase: 'Meine Briefe löschen',
  eraseText:
    'Alle Briefe und Antworten, die du geschrieben hast, werden gelöscht – aus deinem Briefkasten und bei den Menschen, die sie erhalten haben. Das lässt sich nicht rückgängig machen.',
  eraseConfirm: 'Alles löschen',
  erasedToast: 'Deine Briefe wurden gelöscht.',
  close: 'Schließen',

  welcomeLetter: `Willkommen.

Hier schreiben sich Menschen, ohne sich zu kennen. Schreib einen Brief: Er wird einem einzigen Menschen zugestellt, irgendwo auf der Welt. Dafür bekommst du den nächsten Brief, den jemand anderes schreibt.

Ein Brief, eine Antwort, mehr nicht. Niemand sieht etwas von dir außer deinem Land.

Schreib so, wie du dir wünschst, dass man dir schreibt.`,
};
