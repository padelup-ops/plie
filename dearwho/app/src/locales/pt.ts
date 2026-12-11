import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const pt: Strings = {
  welcomeTitle: 'Escreva para\num desconhecido.',
  welcomeText: 'Uma carta, uma única pessoa em algum lugar do mundo, uma resposta. Sem nome, sem conta.',
  welcomeCta: 'Começar',

  rulesTitle: 'Antes de escrever',
  rules: [
    `${APP_NAME} é para maiores de 18 anos.`,
    'Nada de assédio, discurso de ódio, conteúdo sexual, spam ou golpes.',
    'Nada de links, endereços, números ou nomes de usuário: uma carta não serve para se encontrar em outro lugar.',
    'Você pode denunciar qualquer carta ou resposta que receber. Várias denúncias levam a uma suspensão.',
    'Sua carta é lida por uma única pessoa, que só vê o seu país.',
  ],
  accept: 'Tenho 18 anos ou mais e aceito estas regras',
  continue: 'Continuar',
  readMore: 'Ler os detalhes',

  tagline: 'Escreva para um desconhecido.',
  pitch: 'Sua carta vai para uma única pessoa, em algum lugar do mundo. Em troca, a próxima chega para você.',
  write: 'Escrever uma carta',
  onItsWay: 'Uma carta está a caminho para você',
  onItsWayMany: (n: number) => `${n} cartas estão a caminho para você`,
  onItsWayHint: 'Ela chega assim que outra pessoa escrever. Você pode sair do app.',
  delivered: (n: string) => `${n} cartas entregues pelo mundo`,
  tabReceived: 'Recebidas',
  tabSent: 'Enviadas',
  emptyReceived: 'Escreva uma carta: a próxima que chegar será sua.',
  emptySent: 'Você ainda não enviou nada.',
  isNew: 'Nova',
  fromTeam: `Equipe ${APP_NAME}`,
  unknownPlace: '🏳️ Em algum lugar',
  stateWaiting: 'A caminho',
  stateDelivered: 'Entregue',
  stateOpened: 'Lida',
  stateReplied: 'Resposta',

  writeTitle: 'Sua carta',
  placeholder: 'Conte algo verdadeiro: seu dia, uma lembrança, uma pergunta…',
  writeHint: 'Uma única pessoa vai ler. Ela só verá o seu país.',
  idea: 'Uma ideia?',
  ideas: [
    'O que você viu de bonito esta semana?',
    'Que conselho você daria a quem você era aos 15 anos?',
    'Descreva o lugar onde você se sente em casa.',
    'O que você nunca contou a ninguém?',
    'Que pequena coisa fez você sorrir hoje?',
  ],
  send: 'Enviar',
  charsLeft: (n: number) => `Mais ${n} caracteres`,
  cancel: 'Cancelar',
  sentToast: 'Sua carta está a caminho.',

  back: 'Voltar',
  receivedTitle: 'Carta recebida',
  sentTitle: 'Sua carta',
  replyPlaceholder: 'Sua resposta…',
  replyHint: 'Você só pode responder uma vez. Depois disso, a carta é encerrada.',
  sendReply: 'Responder',
  yourReply: 'Sua resposta',
  theirReply: 'A resposta',
  waitingHint: 'Sua carta espera por quem vai ler. Ela parte assim que alguém escrever.',
  deliveredHint: 'Sua carta chegou. Ainda não foi aberta.',
  openedHint: 'Sua carta foi lida. Sem resposta por enquanto.',
  report: 'Denunciar',
  remove: 'Tirar da minha caixa de correio',
  withdraw: 'Pegar minha carta de volta',
  confirm: 'Certeza?',

  reportTitle: 'Denunciar esta carta',
  reportTitleReply: 'Denunciar esta resposta',
  reportText: 'Ela some da sua caixa de correio e vocês nunca mais trocarão cartas. O que foi escrito é enviado à moderação.',
  reasons: {
    harassment: 'Assédio ou discurso de ódio',
    sexual: 'Conteúdo sexual',
    spam: 'Spam, golpe ou dados de contato',
    minor: 'Menor de idade ou risco',
    distress: 'Esta pessoa parece estar em perigo',
    other: 'Outro',
  },
  reportConfirm: 'Denunciar',
  reportedToast: 'Denúncia enviada. Obrigado.',
  reportedLetterToast: 'Denúncia enviada. Outra carta está a caminho.',
  removedToast: 'Removida da sua caixa de correio.',

  errors: {
    short: (n: number) => `Uma carta tem pelo menos ${n} caracteres.`,
    long: 'Este texto é longo demais.',
    link: 'Links não são permitidos.',
    contact: 'Nada de dados de contato nem nomes de outros apps: uma carta não serve para se encontrar em outro lugar.',
    term: 'Este texto viola as regras. Reescreva, por favor.',
    rate: 'Você escreveu bastante hoje. Volte amanhã.',
    waiting: 'Suas cartas anteriores ainda esperam por alguém que as leia.',
    banned: (when: string) => `Seu acesso está suspenso até ${when} por causa de denúncias.`,
    gone: 'Esta carta não está mais disponível.',
    replied: 'Você já respondeu a esta carta.',
    offline: 'Não foi possível conectar ao servidor.',
  },
  retry: 'Tentar de novo',

  careTitle: 'Você não está só',
  careText:
    'Sua carta não foi enviada: quem não conhece você talvez não saiba o que responder. Pessoas preparadas podem ouvir você agora mesmo, de graça e sem julgar.',
  careCta: 'Encontrar uma linha de apoio',
  careEmergency: 'Em caso de emergência, ligue para o número de emergência do seu país.',
  careBack: 'Voltar para a minha carta',

  menuRules: 'Regras e privacidade',
  menuHelp: 'Ajuda e contato',
  menuErase: 'Apagar minhas cartas',
  eraseText:
    'Todas as cartas e respostas que você escreveu são apagadas, da sua caixa de correio e das caixas de quem as recebeu. Não dá para desfazer.',
  eraseConfirm: 'Apagar tudo',
  erasedToast: 'Suas cartas foram apagadas.',
  close: 'Fechar',

  welcomeLetter: `Boas-vindas.

Aqui, as pessoas se escrevem sem se conhecer. Escreva uma carta: ela será entregue a uma única pessoa, em algum lugar do mundo. Em troca, você receberá a próxima carta escrita por outra pessoa.

Uma carta, uma resposta, nada mais. Ninguém vê nada sobre você além do seu país.

Escreva como você gostaria que escrevessem para você.`,
};
