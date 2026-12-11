import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const ko: Strings = {
  welcomeTitle: '낯선 사람에게\n편지를 쓰세요.',
  welcomeText: '편지 한 통, 세상 어딘가의 단 한 사람, 답장 한 번. 이름도, 계정도 없어요.',
  welcomeCta: '시작하기',

  rulesTitle: '쓰기 전에',
  rules: [
    `${APP_NAME}는 만 18세 이상만 이용할 수 있어요.`,
    '괴롭힘, 혐오 발언, 성적 콘텐츠, 스팸, 사기는 금지예요.',
    '링크, 주소, 전화번호, 아이디는 쓰지 마세요. 편지는 다른 곳에서 만나기 위한 수단이 아니에요.',
    '받은 편지나 답장은 언제든지 신고할 수 있어요. 신고가 누적되면 이용이 정지돼요.',
    '내 편지는 단 한 사람만 읽고, 그 사람에게는 내 나라만 보여요.',
  ],
  accept: '만 18세 이상이며 이 규칙에 동의합니다',
  continue: '계속',
  readMore: '자세히 보기',

  tagline: '낯선 사람에게 편지를 써 보세요.',
  pitch: '내 편지는 세상 어딘가의 단 한 사람에게 전해져요. 그 대신 다음 편지가 나에게 와요.',
  write: '편지 쓰기',
  onItsWay: '편지 한 통이 오고 있어요',
  onItsWayMany: (n: number) => `편지 ${n}통이 오고 있어요`,
  onItsWayHint: '다른 누군가가 편지를 쓰면 바로 도착해요. 앱을 나가도 괜찮아요.',
  delivered: (n: string) => `전 세계에 편지 ${n}통이 전해졌어요`,
  tabReceived: '받은 편지',
  tabSent: '보낸 편지',
  emptyReceived: '편지를 써 보세요. 다음에 도착하는 편지가 내 것이 돼요.',
  emptySent: '아직 보낸 편지가 없어요.',
  isNew: '새로 도착',
  fromTeam: `${APP_NAME} 팀`,
  unknownPlace: '🏳️ 어딘가',
  stateWaiting: '가는 중',
  stateDelivered: '도착',
  stateOpened: '읽음',
  stateReplied: '답장',

  writeTitle: '내 편지',
  placeholder: '진짜 이야기를 들려주세요. 오늘 하루, 추억 하나, 궁금한 것…',
  writeHint: '단 한 사람만 읽어요. 그 사람에게는 내 나라만 보여요.',
  idea: '글감이 필요한가요?',
  ideas: [
    '이번 주에 본 아름다운 것은 무엇인가요?',
    '열다섯 살의 나에게 어떤 조언을 해 주고 싶나요?',
    '집처럼 편안하게 느껴지는 곳을 묘사해 보세요.',
    '누구에게도 말해 본 적 없는 이야기는 무엇인가요?',
    '오늘 나를 미소 짓게 한 작은 일은 무엇인가요?',
  ],
  send: '보내기',
  charsLeft: (n: number) => `${n}자 더 써 주세요`,
  cancel: '취소',
  sentToast: '편지가 길을 떠났어요.',

  back: '뒤로',
  receivedTitle: '받은 편지',
  sentTitle: '내 편지',
  replyPlaceholder: '답장 쓰기…',
  replyHint: '답장은 한 번만 할 수 있어요. 그 뒤에는 편지가 닫혀요.',
  sendReply: '답장하기',
  yourReply: '내 답장',
  theirReply: '받은 답장',
  waitingHint: '편지가 읽어 줄 사람을 기다리고 있어요. 누군가 편지를 쓰면 바로 출발해요.',
  deliveredHint: '편지가 도착했어요. 아직 열어 보지 않았어요.',
  openedHint: '편지가 읽혔어요. 아직 답장은 없어요.',
  report: '신고',
  remove: '내 편지함에서 지우기',
  withdraw: '내 편지 회수하기',
  confirm: '정말요?',

  reportTitle: '이 편지 신고하기',
  reportTitleReply: '이 답장 신고하기',
  reportText: '내 편지함에서 사라지고, 이 사람과는 다시 편지를 주고받지 않아요. 적힌 내용은 검토팀에 전달돼요.',
  reasons: {
    harassment: '괴롭힘 또는 혐오 발언',
    sexual: '성적 콘텐츠',
    spam: '스팸, 사기 또는 연락처',
    minor: '미성년자 또는 위험 상황',
    distress: '이 사람이 위험에 처한 것 같아요',
    other: '기타',
  },
  reportConfirm: '신고하기',
  reportedToast: '신고가 접수됐어요. 고마워요.',
  reportedLetterToast: '신고가 접수됐어요. 다른 편지가 오고 있어요.',
  removedToast: '내 편지함에서 지웠어요.',

  errors: {
    short: (n: number) => `편지는 ${n}자 이상이어야 해요.`,
    long: '글이 너무 길어요.',
    link: '링크는 보낼 수 없어요.',
    contact: '연락처나 다른 앱 이름은 쓸 수 없어요. 편지는 다른 곳에서 만나기 위한 수단이 아니에요.',
    term: '이 글은 규칙에 어긋나요. 다르게 써 주세요.',
    rate: '오늘은 많이 썼어요. 내일 다시 와 주세요.',
    waiting: '이전에 쓴 편지들이 아직 읽어 줄 사람을 기다리고 있어요.',
    banned: (when: string) => `신고로 인해 ${when}까지 이용이 정지됐어요.`,
    gone: '이 편지는 더 이상 볼 수 없어요.',
    replied: '이 편지에는 이미 답장했어요.',
    offline: '서버에 연결할 수 없어요.',
  },
  retry: '다시 시도',

  careTitle: '혼자가 아니에요',
  careText:
    '편지는 보내지지 않았어요. 낯선 사람은 어떻게 답해야 할지 모를 수도 있어요. 훈련받은 사람들이 지금 바로, 무료로, 판단하지 않고 이야기를 들어 줄 수 있어요.',
  careCta: '상담 전화 찾기',
  careEmergency: '긴급한 상황이라면 지역 긴급 전화번호로 전화하세요.',
  careBack: '내 편지로 돌아가기',

  menuRules: '규칙 및 개인정보',
  menuHelp: '도움말 및 문의',
  menuErase: '내 편지 지우기',
  eraseText:
    '내가 쓴 모든 편지와 답장이 내 편지함에서도, 받은 사람들의 편지함에서도 삭제돼요. 되돌릴 수 없어요.',
  eraseConfirm: '모두 지우기',
  erasedToast: '편지를 모두 지웠어요.',
  close: '닫기',

  welcomeLetter: `환영해요.

여기서는 서로 모르는 사람들이 편지를 주고받아요. 편지를 한 통 써 보세요. 세상 어딘가의 단 한 사람에게 전해져요. 그 대신 다른 누군가가 쓴 다음 편지를 받게 돼요.

편지 한 통, 답장 한 번, 그게 전부예요. 나에 대해서는 나라 말고는 아무것도 보이지 않아요.

내가 받고 싶은 편지처럼 써 주세요.`,
};
