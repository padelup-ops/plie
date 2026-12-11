import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const zh: Strings = {
  welcomeTitle: '给陌生人\n写封信。',
  welcomeText: '一封信，世界某处的一个人，一次回信。无需姓名，无需账号。',
  welcomeCta: '开始',

  rulesTitle: '写信之前',
  rules: [
    `${APP_NAME} 仅限 18 岁及以上人士使用。`,
    '禁止骚扰、仇恨言论、色情内容、垃圾信息和诈骗。',
    '不要写链接、地址、号码或用户名：信不是用来在别处相见的。',
    '你可以举报收到的任何来信或回信。多次被举报将被封禁。',
    '你的信只有一个人会读，对方只能看到你所在的国家。',
  ],
  accept: '我已年满 18 岁并接受这些规则',
  continue: '继续',
  readMore: '查看详情',

  tagline: '给陌生人写封信。',
  pitch: '你的信会送到世界某处的一个人手中。作为交换，下一封信会来到你这里。',
  write: '写一封信',
  onItsWay: '有一封信正在来的路上',
  onItsWayMany: (n: number) => `有 ${n} 封信正在来的路上`,
  onItsWayHint: '只要有别人写信，它就会送到。你可以离开应用。',
  delivered: (n: string) => `全世界已送达 ${n} 封信`,
  tabReceived: '收到',
  tabSent: '寄出',
  emptyReceived: '写一封信：下一封到来的信就是你的。',
  emptySent: '你还没有寄出任何信。',
  isNew: '新',
  fromTeam: `${APP_NAME} 团队`,
  unknownPlace: '🏳️ 某个地方',
  stateWaiting: '在路上',
  stateDelivered: '已送达',
  stateOpened: '已读',
  stateReplied: '已回信',

  writeTitle: '你的信',
  placeholder: '写点真实的事：你的一天、一段回忆、一个问题……',
  writeHint: '只有一个人会读到它，对方只能看到你所在的国家。',
  idea: '来点灵感？',
  ideas: [
    '这周你见到了什么美好的事物？',
    '你会给 15 岁的自己什么建议？',
    '描述一个让你有家的感觉的地方。',
    '有什么事，你从没对任何人说过？',
    '今天有什么小事让你笑了？',
  ],
  send: '寄出',
  charsLeft: (n: number) => `还差 ${n} 个字`,
  cancel: '取消',
  sentToast: '你的信已经上路了。',

  back: '返回',
  receivedTitle: '收到的信',
  sentTitle: '你的信',
  replyPlaceholder: '你的回信……',
  replyHint: '你只能回信一次。之后，这封信就此结束。',
  sendReply: '回信',
  yourReply: '你的回信',
  theirReply: '对方的回信',
  waitingHint: '你的信正在等待它的读者。一有人写信，它就会出发。',
  deliveredHint: '你的信已送达，还没有被打开。',
  openedHint: '你的信已被读过，暂时还没有回信。',
  report: '举报',
  remove: '从我的信箱移除',
  withdraw: '收回我的信',
  confirm: '确定？',

  reportTitle: '举报这封信',
  reportTitleReply: '举报这封回信',
  reportText: '它会从你的信箱消失，你们之后不会再互相通信。写下的内容会提交给审核人员。',
  reasons: {
    harassment: '骚扰或仇恨言论',
    sexual: '色情内容',
    spam: '垃圾信息、诈骗或联系方式',
    minor: '未成年人或危险情况',
    distress: '对方似乎处于危险中',
    other: '其他',
  },
  reportConfirm: '举报',
  reportedToast: '举报已提交，谢谢。',
  reportedLetterToast: '举报已提交。另一封信正在路上。',
  removedToast: '已从你的信箱移除。',

  errors: {
    short: (n: number) => `一封信至少要写 ${n} 个字。`,
    long: '内容太长了。',
    link: '不允许包含链接。',
    contact: '不要写联系方式或其他应用的名称：信不是用来在别处相见的。',
    term: '内容违反规则，请换个说法。',
    rate: '你今天已经写了很多，明天再来吧。',
    waiting: '你之前的信还在等待读者。',
    banned: (when: string) => `由于被举报，你的访问已暂停至 ${when}。`,
    gone: '这封信已无法查看。',
    replied: '你已经回过这封信了。',
    offline: '无法连接到服务器。',
  },
  retry: '重试',

  careTitle: '你并不孤单',
  careText:
    '你的信没有寄出：陌生人未必知道该如何回应你。现在就有受过专业训练的人可以倾听你，免费，也不会评判你。',
  careCta: '查找求助热线',
  careEmergency: '如遇紧急情况，请拨打当地的紧急求助电话。',
  careBack: '回到我的信',

  menuRules: '规则与隐私',
  menuHelp: '帮助与联系',
  menuErase: '删除我的信',
  eraseText:
    '你写过的所有信和回信都会被删除，包括你信箱里的，也包括收信人信箱里的。此操作无法撤销。',
  eraseConfirm: '全部删除',
  erasedToast: '你的信已删除。',
  close: '关闭',

  welcomeLetter: `欢迎。

在这里，素不相识的人互相写信。写一封信：它会被送到世界某处的一个人手中。作为交换，你会收到别人写下的下一封信。

一封信，一次回信，仅此而已。除了你所在的国家，没有人能看到关于你的任何信息。

你希望别人怎样给你写信，就怎样去写吧。`,
};
