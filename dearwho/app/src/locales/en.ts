import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const en: Strings = {
  welcomeTitle: 'Write to\na stranger.',
  welcomeText: 'One letter, one person somewhere in the world, one reply. No name, no account.',
  welcomeCta: 'Get started',

  rulesTitle: 'Before you write',
  rules: [
    `${APP_NAME} is for people aged 18 and over.`,
    'No harassment, hate speech, sexual content, spam or scams.',
    'No links, addresses, numbers or usernames: a letter is not a way to meet up elsewhere.',
    'You can report any letter or reply you receive. Several reports lead to a suspension.',
    'Your letter is read by one person only, who sees nothing but your country.',
  ],
  accept: 'I am 18 or older and I accept these rules',
  continue: 'Continue',
  readMore: 'Read the details',

  tagline: 'Write to a stranger.',
  pitch: 'Your letter goes to one person, somewhere in the world. In exchange, the next one comes to you.',
  write: 'Write a letter',
  onItsWay: 'A letter is on its way to you',
  onItsWayMany: (n: number) => `${n} letters are on their way to you`,
  onItsWayHint: 'It arrives as soon as someone else writes. You can leave the app.',
  delivered: (n: string) => `${n} letters delivered around the world`,
  tabReceived: 'Received',
  tabSent: 'Sent',
  emptyReceived: 'Write a letter: the next one to arrive will be yours.',
  emptySent: 'You have not sent anything yet.',
  isNew: 'New',
  fromTeam: `The ${APP_NAME} team`,
  unknownPlace: '🏳️ Somewhere',
  stateWaiting: 'On its way',
  stateDelivered: 'Arrived',
  stateOpened: 'Read',
  stateReplied: 'Reply',

  writeTitle: 'Your letter',
  placeholder: 'Tell something true: your day, a memory, a question…',
  writeHint: 'One person will read it. They will see nothing but your country.',
  idea: 'Need an idea?',
  ideas: [
    'What is something beautiful you saw this week?',
    'What advice would you give to who you were at 15?',
    'Describe the place where you feel at home.',
    'What have you never told anyone?',
    'What small thing made you smile today?',
  ],
  send: 'Send',
  charsLeft: (n: number) => `${n} more characters`,
  cancel: 'Cancel',
  sentToast: 'Your letter is on its way.',

  back: 'Back',
  receivedTitle: 'Letter received',
  sentTitle: 'Your letter',
  replyPlaceholder: 'Your reply…',
  replyHint: 'You can reply once. After that, the letter is closed.',
  sendReply: 'Reply',
  yourReply: 'Your reply',
  theirReply: 'The reply',
  waitingHint: 'Your letter is waiting for its reader. It leaves as soon as someone writes.',
  deliveredHint: 'Your letter has arrived. It has not been opened yet.',
  openedHint: 'Your letter has been read. No reply so far.',
  report: 'Report',
  remove: 'Remove from my mailbox',
  withdraw: 'Take my letter back',
  confirm: 'Sure?',

  reportTitle: 'Report this letter',
  reportTitleReply: 'Report this reply',
  reportText: 'It disappears from your mailbox and the two of you will never exchange letters again. What was written is sent to moderation.',
  reasons: {
    harassment: 'Harassment or hate speech',
    sexual: 'Sexual content',
    spam: 'Spam, scam or contact details',
    minor: 'Minor or endangerment',
    distress: 'This person seems to be in danger',
    other: 'Other',
  },
  reportConfirm: 'Report',
  reportedToast: 'Report sent. Thank you.',
  reportedLetterToast: 'Report sent. Another letter is on its way.',
  removedToast: 'Removed from your mailbox.',

  errors: {
    short: (n: number) => `A letter is at least ${n} characters long.`,
    long: 'This text is too long.',
    link: 'Links are not allowed.',
    contact: 'No contact details or names of other apps: a letter is not a way to meet up elsewhere.',
    term: 'This text breaks the rules. Please rephrase it.',
    rate: 'You have written a lot today. Come back tomorrow.',
    waiting: 'Your earlier letters are still waiting for a reader.',
    banned: (when: string) => `Your access is suspended until ${when} following reports.`,
    gone: 'This letter is no longer available.',
    replied: 'You have already replied to this letter.',
    offline: 'Cannot reach the server.',
  },
  retry: 'Try again',

  careTitle: 'You are not alone',
  careText:
    'Your letter was not sent: a stranger might not know how to answer you. Trained people can listen to you right now, free of charge and without judging.',
  careCta: 'Find a helpline',
  careEmergency: 'In an emergency, call your local emergency number.',
  careBack: 'Back to my letter',

  menuRules: 'Rules and privacy',
  menuHelp: 'Help and contact',
  menuErase: 'Erase my letters',
  eraseText:
    'Every letter and reply you wrote is deleted, from your mailbox and from those of the people who received them. This cannot be undone.',
  eraseConfirm: 'Erase everything',
  erasedToast: 'Your letters have been erased.',
  close: 'Close',

  welcomeLetter: `Welcome.

Here, people write to each other without knowing each other. Write a letter: it will be delivered to one person, somewhere in the world. In exchange, you will receive the next letter written by someone else.

One letter, one reply, no more. Nobody sees anything about you but your country.

Write the way you would like to be written to.`,
};
