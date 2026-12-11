import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const es: Strings = {
  welcomeTitle: 'Escribe a\nun desconocido.',
  welcomeText: 'Una carta, una sola persona en algún lugar del mundo, una respuesta. Sin nombre, sin cuenta.',
  welcomeCta: 'Empezar',

  rulesTitle: 'Antes de escribir',
  rules: [
    `${APP_NAME} es para mayores de 18 años.`,
    'Nada de acoso, discurso de odio, contenido sexual, spam ni estafas.',
    'Nada de enlaces, direcciones, números ni nombres de usuario: una carta no es para encontrarse en otro sitio.',
    'Puedes denunciar cualquier carta o respuesta que recibas. Varias denuncias conllevan una suspensión.',
    'Tu carta la lee una sola persona, que solo ve tu país.',
  ],
  accept: 'Tengo 18 años o más y acepto estas normas',
  continue: 'Continuar',
  readMore: 'Leer el detalle',

  tagline: 'Escribe a un desconocido.',
  pitch: 'Tu carta va a una sola persona, en algún lugar del mundo. A cambio, te llega la siguiente.',
  write: 'Escribir una carta',
  onItsWay: 'Hay una carta en camino para ti',
  onItsWayMany: (n: number) => `Hay ${n} cartas en camino para ti`,
  onItsWayHint: 'Llega en cuanto otra persona escriba. Puedes salir de la app.',
  delivered: (n: string) => `${n} cartas entregadas en todo el mundo`,
  tabReceived: 'Recibidas',
  tabSent: 'Enviadas',
  emptyReceived: 'Escribe una carta: la próxima que llegue será para ti.',
  emptySent: 'Todavía no has enviado nada.',
  isNew: 'Nueva',
  fromTeam: `El equipo de ${APP_NAME}`,
  unknownPlace: '🏳️ En algún lugar',
  stateWaiting: 'En camino',
  stateDelivered: 'Entregada',
  stateOpened: 'Leída',
  stateReplied: 'Respuesta',

  writeTitle: 'Tu carta',
  placeholder: 'Cuenta algo verdadero: tu día, un recuerdo, una pregunta…',
  writeHint: 'La leerá una sola persona. Solo verá tu país.',
  idea: '¿Una idea?',
  ideas: [
    '¿Qué cosa bonita has visto esta semana?',
    '¿Qué consejo le darías a quien eras a los 15 años?',
    'Describe el lugar donde te sientes en casa.',
    '¿Qué es lo que nunca le has contado a nadie?',
    '¿Qué pequeña cosa te ha hecho sonreír hoy?',
  ],
  send: 'Enviar',
  charsLeft: (n: number) => `${n} caracteres más`,
  cancel: 'Cancelar',
  sentToast: 'Tu carta está en camino.',

  back: 'Volver',
  receivedTitle: 'Carta recibida',
  sentTitle: 'Tu carta',
  replyPlaceholder: 'Tu respuesta…',
  replyHint: 'Solo puedes responder una vez. Después, la carta se cierra.',
  sendReply: 'Responder',
  yourReply: 'Tu respuesta',
  theirReply: 'La respuesta',
  waitingHint: 'Tu carta espera a quien la lea. Saldrá en cuanto alguien escriba.',
  deliveredHint: 'Tu carta ha llegado. Todavía no la han abierto.',
  openedHint: 'Han leído tu carta. Por ahora no hay respuesta.',
  report: 'Denunciar',
  remove: 'Quitar de mi buzón',
  withdraw: 'Recuperar mi carta',
  confirm: '¿Seguro?',

  reportTitle: 'Denunciar esta carta',
  reportTitleReply: 'Denunciar esta respuesta',
  reportText: 'Desaparece de tu buzón y no volverán a escribirse nunca más. Lo que se escribió se envía a moderación.',
  reasons: {
    harassment: 'Acoso o discurso de odio',
    sexual: 'Contenido sexual',
    spam: 'Spam, estafa o datos de contacto',
    minor: 'Menor o situación de peligro',
    distress: 'Esta persona parece estar en peligro',
    other: 'Otro',
  },
  reportConfirm: 'Denunciar',
  reportedToast: 'Denuncia enviada. Gracias.',
  reportedLetterToast: 'Denuncia enviada. Otra carta está en camino.',
  removedToast: 'Quitada de tu buzón.',

  errors: {
    short: (n: number) => `Una carta tiene al menos ${n} caracteres.`,
    long: 'Este texto es demasiado largo.',
    link: 'No se permiten enlaces.',
    contact: 'Nada de datos de contacto ni nombres de otras apps: una carta no es para encontrarse en otro sitio.',
    term: 'Este texto incumple las normas. Reformúlalo.',
    rate: 'Has escrito mucho hoy. Vuelve mañana.',
    waiting: 'Tus cartas anteriores todavía esperan a quien las lea.',
    banned: (when: string) => `Tu acceso está suspendido hasta el ${when} por denuncias.`,
    gone: 'Esta carta ya no está disponible.',
    replied: 'Ya has respondido a esta carta.',
    offline: 'No se pudo conectar con el servidor.',
  },
  retry: 'Reintentar',

  careTitle: 'No estás a solas',
  careText:
    'Tu carta no se ha enviado: quien no te conoce quizá no sepa qué responderte. Hay personas preparadas que pueden escucharte ahora mismo, gratis y sin juzgarte.',
  careCta: 'Encontrar una línea de ayuda',
  careEmergency: 'En caso de emergencia, llama al número de emergencias de tu país.',
  careBack: 'Volver a mi carta',

  menuRules: 'Normas y privacidad',
  menuHelp: 'Ayuda y contacto',
  menuErase: 'Borrar mis cartas',
  eraseText:
    'Se eliminan todas las cartas y respuestas que has escrito, de tu buzón y de los de quienes las recibieron. No se puede deshacer.',
  eraseConfirm: 'Borrar todo',
  erasedToast: 'Tus cartas se han borrado.',
  close: 'Cerrar',

  welcomeLetter: `Te damos la bienvenida.

Aquí la gente se escribe sin conocerse. Escribe una carta: se entregará a una sola persona, en algún lugar del mundo. A cambio, recibirás la próxima carta que escriba otra persona.

Una carta, una respuesta, nada más. Nadie ve nada de ti, salvo tu país.

Escribe como te gustaría que te escribieran.`,
};
