import { STICKER_EMOJI, STICKER_IDS, type StickerId } from '../stickers/art';
import { parseTags, type Card, type Tag } from '../card';
import { WS_URL, MAX_MESSAGE_LENGTH } from '../config';
import { lang, type ReportReason } from '../i18n';
import { currentProofs } from '../plus/proofs';
import { clipUrl, readClip, VOICE_MAX_MS } from '../voice/audio';
import { voiceConsent } from '../voice/consent';

/**
 * 'proposal': people were found and their cards are on screen; the chat opens once everyone accepts.
 * 'missed': we did not answer a proposal in time and are no longer looking. 'card': the server would
 * not show our card (the name), so nothing was searched.
 */
export type Phase = 'connecting' | 'searching' | 'proposal' | 'chatting' | 'ended' | 'missed' | 'card' | 'offline' | 'full' | 'banned';
/** 'plus': the person asked for something that needs the paid options. */
export type NoticeCode = 'rate' | 'link' | 'filtered' | 'plus' | 'voiceoff' | 'voicebad';
/**
 * Finding the previous person again after a one-to-one chat: 'offer' it can be asked, 'asked' we asked
 * and wait for the other, 'invited' the other asked and waits for us, 'gone' the other is no longer there.
 */
export type Again = 'offer' | 'asked' | 'invited' | 'gone';
/**
 * 'voiceAsk': someone would like to exchange voice messages with us, who have not switched them on.
 * 'voiceOn': someone switched them on. 'voiceNobody': we wanted to send one and nobody here takes them.
 */
export type SystemCode = 'left' | 'alone' | 'reported' | 'blocked' | 'blockedMember' | 'lost' | 'expired' | 'safety' | 'voiceAsk' | 'voiceOn' | 'voiceNobody';
/** Why the server keeps this device out: reports, a report being reviewed, an age under 18, or the moderator. */
export type BanReason = 'reports' | 'review' | 'age' | 'mod';
export type GroupSize = 2 | 3 | 4;

/** Someone else in the room. `i` is their number in the room, stable for the whole chat. */
export type Member = {
  i: number;
  /** What their card says: the name they chose and what they are into. */
  name: string;
  tags: Tag[];
  country: string | null;
  left: boolean;
  /** Out of the app for now; they may come back. */
  away: boolean;
  /** While away, they are told about each message by notification. */
  notified: boolean;
  /** We blocked them in this room: their messages are off our screen and none will come. */
  blocked: boolean;
  /** They switched voice messages on: one can be sent to them. */
  voice: boolean;
};

/** A voice message: where its sound is (a file of this phone for our own, the server for the others') and its length. */
export type Voice = { uri: string; ms: number };

export type Message =
  | { id: number; kind: 'me'; text: string; sticker?: StickerId; voice?: Voice; failed?: boolean }
  | { id: number; kind: 'them'; text: string; sticker?: StickerId; voice?: Voice; from: number }
  | { id: number; kind: 'system'; code: SystemCode; from?: number };

export type ChatState = {
  phase: Phase;
  messages: Message[];
  /** Group size asked for: 2 is a one-to-one chat. */
  size: GroupSize;
  /** Everyone else in the current (or just-ended) room, or in the proposal on screen. */
  members: Member[];
  /** The proposal on screen: when it runs out, out of how long, whether we accepted and how many did. */
  proposal: { until: number; total: number; accepted: boolean; have: number } | null;
  /** The last proposal fell through because of someone else: we are looking again. */
  passed: boolean;
  /** Our own number in the room, as the others see it. */
  you: number | null;
  /** Room numbers of the people typing right now. */
  typing: number[];
  /** While searching for a group: how many people are ready out of how many are needed. */
  queue: { have: number; need: number } | null;
  online: number | null;
  /** Last refusal from the server; `n` changes on every notice so effects re-run. */
  notice: { code: NoticeCode; n: number } | null;
  /** True while there is a current or just-ended conversation that can still be reported. */
  canReport: boolean;
  bannedUntil: number | null;
  bannedWhy: BanReason;
  /** The link to the server dropped and is being restored; the chat is kept meanwhile. */
  reconnecting: boolean;
  /** True when leaving the app is safe: the place is kept and each message comes as a notification. */
  canNotify: boolean;
  /** How long the server keeps our place while we are out of the app, in minutes. */
  keepMinutes: number;
  again: Again | null;
};

const MAX_MESSAGES = 400;
const TYPING_PING_MS = 1500;
const TYPING_IDLE_MS = 1400;
const PEER_TYPING_TTL_MS = 3000;
const MAX_AUTO_RETRIES = 6;
const MAX_RETRY_DELAY_MS = 8000;
/** The socket was closed by the server because the same device connected again elsewhere. */
const CLOSE_REPLACED = 4002;

const initial: ChatState = {
  phase: 'connecting',
  messages: [],
  size: 2,
  members: [],
  proposal: null,
  passed: false,
  you: null,
  typing: [],
  queue: null,
  online: null,
  notice: null,
  canReport: false,
  bannedUntil: null,
  bannedWhy: 'reports',
  reconnecting: false,
  canNotify: false,
  keepMinutes: 10,
  again: null,
};

function parseMembers(list: unknown): Member[] {
  if (!Array.isArray(list)) return [];
  return list
    .filter((m: any) => m && typeof m.i === 'number')
    .map((m: any) => ({
      i: m.i,
      name: typeof m.name === 'string' ? m.name : '',
      tags: parseTags(m.tags),
      country: typeof m.country === 'string' ? m.country : null,
      left: m.left === true,
      away: m.away === true,
      notified: m.push === true,
      blocked: m.blocked === true,
      voice: m.voice === true,
    }));
}

/**
 * One session with the matchmaking server: connects, asks for a partner and
 * relays messages. State is exposed through subscribe/getSnapshot so it plugs
 * into React's useSyncExternalStore.
 *
 * The server keeps our place for a while when the socket goes away. So the app can
 * let go of the socket when it moves to the background (`sleep`), be told about new
 * messages by notification, and pick the chat up where it was on return (`wake`).
 */
/** The sticker a message names, when this app has it. */
const stickerOf = (s: unknown): StickerId | undefined =>
  typeof s === 'string' && (STICKER_IDS as readonly string[]).includes(s) ? (s as StickerId) : undefined;

/** The voice message a server message names, when it names one. */
const voiceOf = (v: any): Voice | undefined =>
  v && typeof v.k === 'string' && /^[0-9a-f]{32}$/.test(v.k) && (v.x === 'm4a' || v.x === 'webm') && typeof v.ms === 'number'
    ? { uri: clipUrl(v.k, v.x), ms: Math.min(Math.max(0, v.ms), VOICE_MAX_MS) }
    : undefined;

export class ChatClient {
  private state: ChatState = initial;
  private listeners = new Set<() => void>();
  private ws: WebSocket | null = null;
  private nextId = 1;
  private noticeCount = 0;
  private retries = 0;
  private retryTimer: ReturnType<typeof setTimeout> | null = null;
  private typingSent = false;
  private lastTypingAt = 0;
  private typingTimer: ReturnType<typeof setTimeout> | null = null;
  private peerTypingTimers = new Map<number, ReturnType<typeof setTimeout>>();
  /** The server's name for our session and the number of the last event received from it. */
  private sid: string | null = null;
  private seq = 0;
  /** True while reconnecting to a session whose state we still hold. */
  private resuming = false;
  /** False when the person asked for someone new: a chat still held by the server is not taken back. */
  private adopt = true;
  /** Ignore what the server replays until our new search is acknowledged. */
  private skipping = false;
  private asleep = false;
  private pushToken: string | null = null;
  private serverPush = false;

  constructor(
    private readonly device: string,
    /** What the others are shown about us before they accept a chat. */
    private readonly card: Card,
    private readonly size: GroupSize,
    /** Where to look for people: 'world', or the code of the app's language for the lounge of that language. */
    private readonly lounge: string = 'world',
    /** Only meet people from this country (a paid option), or anyone. */
    private readonly country: string | null = null,
  ) {
    this.state = { ...initial, size };
  }

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };

  getSnapshot = () => this.state;

  private set(patch: Partial<ChatState>) {
    this.state = { ...this.state, ...patch };
    for (const l of this.listeners) l();
  }

  // ------------------------------------------------------------ lifecycle

  /**
   * Connect and start looking for someone. If the server still holds a chat for this
   * device (the app was closed and reopened), that chat is shown instead.
   */
  start() {
    this.retries = 0;
    this.asleep = false;
    this.adopt = true;
    this.connect(false);
  }

  /** Leave for good (screen closed). */
  stop() {
    this.clearTimers();
    this.asleep = false;
    this.sendJson({ t: 'leave' });
    this.closeSocket();
  }

  /**
   * The app is going to the background. The socket would die there anyway, silently:
   * tell the server, which keeps our place and switches to notifications.
   */
  sleep() {
    const { phase } = this.state;
    if (this.asleep || (phase !== 'chatting' && phase !== 'searching' && phase !== 'proposal')) return;
    this.asleep = true;
    this.stopTyping(true);
    this.sendJson({ t: 'bg' });
    this.clearTimers();
    this.closeSocket();
  }

  /** Back in the foreground: reconnect and fetch what was missed. */
  wake() {
    if (!this.asleep) return;
    this.asleep = false;
    this.retries = 0;
    this.connect(true);
  }

  /** The address the phone gave us for notifications; passed on to the server. */
  setPushToken(token: string) {
    this.pushToken = token;
    this.sendJson({ t: 'push', token });
    this.set({ canNotify: this.serverPush });
  }

  private connect(resume: boolean) {
    this.closeSocket();
    this.clearTimers();
    this.resuming = resume && this.sid !== null;
    this.skipping = false;
    if (this.resuming) {
      this.set({ reconnecting: true, typing: [] });
    } else {
      this.sid = null;
      this.seq = 0;
      const { online, canNotify, keepMinutes } = this.state;
      this.set({ ...initial, size: this.size, online, canNotify, keepMinutes });
    }

    const ws = new WebSocket(WS_URL);
    this.ws = ws;
    ws.onopen = () => {
      if (this.ws !== ws) return;
      const where = this.resuming ? { sid: this.sid, seq: this.seq } : {};
      this.sendJson({ t: 'hello', v: 4, device: this.device, lang, card: this.card, voice: voiceConsent() === true, ...where });
    };
    ws.onmessage = (event) => {
      if (this.ws !== ws || typeof event.data !== 'string') return;
      try {
        this.handle(JSON.parse(event.data));
      } catch {
        // Ignore anything that is not valid JSON.
      }
    };
    ws.onclose = (event) => {
      if (this.ws !== ws) return;
      this.ws = null;
      this.onDropped(event?.code);
    };
    ws.onerror = () => {};
  }

  private onDropped(code?: number) {
    this.clearTimers();
    const { phase } = this.state;
    if (phase === 'banned' || phase === 'full') return;
    // The chat is over already: nothing to restore. "Next" reconnects when asked.
    if (phase === 'ended') return this.set({ canReport: false, reconnecting: false, again: null });

    const inSession = this.sid !== null && (phase === 'chatting' || phase === 'searching' || phase === 'proposal');
    const canRetry = code !== CLOSE_REPLACED && this.retries < MAX_AUTO_RETRIES;
    if (canRetry) {
      const delay = Math.min(800 * 2 ** this.retries++, MAX_RETRY_DELAY_MS);
      if (inSession) {
        // The server holds our place for a moment: keep the chat on screen and come back to it.
        this.set({ reconnecting: true, typing: [] });
        this.retryTimer = setTimeout(() => this.connect(true), delay);
      } else {
        this.set({ phase: 'connecting' });
        this.retryTimer = setTimeout(() => this.connect(false), delay);
      }
      return;
    }
    if (phase === 'chatting') {
      // Keep the conversation on screen; the person decides when to move on.
      this.push({ kind: 'system', code: 'lost' });
      this.set({ phase: 'offline', typing: [], canReport: false, reconnecting: false });
      return;
    }
    this.set({ phase: 'offline', messages: [], reconnecting: false });
  }

  /** The chat we were in is gone (we stayed away too long, or the server restarted). */
  private expired() {
    this.clearPeerTyping();
    this.push({ kind: 'system', code: 'expired' });
    this.set({ phase: 'ended', canReport: false, reconnecting: false });
  }

  private search() {
    this.sendJson({ t: 'find', size: this.size, lounge: this.lounge, ...(this.country ? { country: this.country } : {}) });
    this.set({
      phase: 'searching',
      messages: [],
      members: [],
      proposal: null,
      passed: false,
      queue: null,
      canReport: false,
      reconnecting: false,
      again: this.keptInvite(),
    });
  }

  // ------------------------------------------------------------ server → app

  private handle(msg: any) {
    if (!msg || typeof msg.t !== 'string') return;
    if (typeof msg.n === 'number') this.seq = msg.n;
    if (this.skipping && msg.t !== 'waiting' && msg.t !== 'card' && msg.t !== 'online' && msg.t !== 'banned') return;
    switch (msg.t) {
      case 'ready': {
        const wasResuming = this.resuming;
        this.resuming = false;
        this.retries = 0;
        this.sid = typeof msg.sid === 'string' ? msg.sid : null;
        this.serverPush = msg.push === true;
        this.set({
          online: typeof msg.online === 'number' ? msg.online : this.state.online,
          canNotify: this.serverPush && this.pushToken !== null,
          keepMinutes: typeof msg.keep === 'number' ? Math.max(1, Math.round(msg.keep / 60_000)) : this.state.keepMinutes,
        });
        if (this.pushToken) this.sendJson({ t: 'push', token: this.pushToken });
        // Purchases are shown before anything is asked, so the search that follows already counts them.
        this.showProofs();

        if (msg.session === 'resumed') {
          if (wasResuming) {
            // What we missed follows, event by event (or as a "sync" if it was too much).
            this.set({ reconnecting: false });
            break;
          }
          if (this.adopt) break; // a "sync" follows with the chat the server kept for us
          // The person asked for someone new: let the old chat go.
          this.skipping = true;
          this.search();
          break;
        }
        // A brand-new session: whatever we were in no longer exists.
        this.seq = 0;
        if (wasResuming && this.state.phase === 'chatting') this.expired();
        else this.search();
        break;
      }
      case 'sync': {
        this.adopt = true;
        if (msg.state === 'chatting') {
          const you = typeof msg.you === 'number' ? msg.you : null;
          const messages: Message[] = (Array.isArray(msg.log) ? msg.log : [])
            .filter((e: any) => e && typeof e.m === 'string' && typeof e.from === 'number')
            .map((e: any) =>
              e.from === you
                ? { id: this.nextId++, kind: 'me', text: e.m, sticker: stickerOf(e.s), voice: voiceOf(e.v) }
                : { id: this.nextId++, kind: 'them', text: e.m, sticker: stickerOf(e.s), voice: voiceOf(e.v), from: e.from },
            );
          this.clearPeerTyping();
          this.set({
            phase: 'chatting',
            messages,
            members: parseMembers(msg.members),
            you,
            queue: null,
            canReport: true,
            reconnecting: false,
          });
        } else if (msg.state === 'proposed' && msg.proposal) {
          this.showProposal(msg.proposal);
          this.set({ reconnecting: false });
        } else if (msg.state === 'waiting') {
          const q = msg.queue;
          this.set({
            phase: 'searching',
            messages: [],
            members: [],
            proposal: null,
            queue: q && typeof q.have === 'number' && typeof q.need === 'number' ? { have: q.have, need: q.need } : null,
            canReport: false,
            reconnecting: false,
          });
        } else if (this.state.phase === 'chatting') {
          this.expired();
        } else if (this.state.phase === 'proposal') {
          this.set({ phase: 'missed', members: [], proposal: null, canReport: false, reconnecting: false });
        } else if (this.state.phase !== 'ended' && this.state.phase !== 'missed') {
          this.search();
        }
        break;
      }
      case 'online':
        if (typeof msg.n === 'number') this.set({ online: msg.n });
        break;
      case 'plus':
        if (typeof msg.keep === 'number') this.set({ keepMinutes: Math.max(1, Math.round(msg.keep / 60_000)) });
        break;
      case 'again':
        if (msg.state === 'asked' || msg.state === 'invited' || msg.state === 'gone') this.set({ again: msg.state });
        break;
      case 'waiting':
        this.skipping = false;
        this.clearPeerTyping();
        this.set({
          phase: 'searching',
          messages: [],
          members: [],
          proposal: null,
          passed: false,
          queue: null,
          canReport: false,
          again: this.keptInvite(),
        });
        break;
      case 'queue':
        if (this.state.phase === 'searching' && typeof msg.have === 'number' && typeof msg.need === 'number') {
          this.set({ queue: { have: msg.have, need: msg.need } });
        }
        break;
      case 'proposal':
        this.showProposal(msg);
        break;
      case 'accepted':
        if (this.state.proposal && typeof msg.have === 'number') this.set({ proposal: { ...this.state.proposal, have: msg.have } });
        break;
      case 'passed':
        // The proposal fell through. We passed: we are looking again already. Someone else did: we kept
        // our place and look again. We let the time run out: we are out of the line.
        if (msg.by === 'time') this.set({ phase: 'missed', members: [], proposal: null, canReport: false, queue: null });
        else this.set({ phase: 'searching', messages: [], members: [], proposal: null, passed: msg.by === 'other', queue: null, canReport: false });
        break;
      case 'card':
        // The server will not show our card: nothing is searched until it is changed.
        this.skipping = false;
        this.set({ phase: 'card', messages: [], members: [], proposal: null, canReport: false, reconnecting: false });
        break;
      case 'matched': {
        const members = parseMembers(msg.members);
        this.clearPeerTyping();
        this.set({
          phase: 'chatting',
          messages: [],
          proposal: null,
          passed: false,
          members,
          you: typeof msg.you === 'number' ? msg.you : null,
          queue: null,
          canReport: true,
          again: null,
        });
        break;
      }
      case 'msg':
        if (typeof msg.m === 'string' && typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, false);
          // A sticker comes as a message whose text is an emoji (what an older app shows) and whose `s` names the drawing.
          // A voice message names a recording (`v`) that is fetched from the server when it is listened to.
          this.push({ kind: 'them', text: msg.m, sticker: stickerOf(msg.s), voice: voiceOf(msg.v), from: msg.from });
        }
        break;
      case 'vopt':
        // Someone switched voice messages on or off: said in the thread when it opens the way for ours.
        if (typeof msg.from === 'number') {
          const on = msg.on === true;
          this.set({ members: this.state.members.map((m) => (m.i === msg.from ? { ...m, voice: on } : m)) });
          if (on && voiceConsent() === true && this.state.phase === 'chatting') this.push({ kind: 'system', code: 'voiceOn', from: msg.from });
        }
        break;
      case 'vask':
        // Someone would like to send us a voice message. Whoever already said no is not asked again.
        if (typeof msg.from === 'number' && voiceConsent() === null && this.state.phase === 'chatting') {
          this.push({ kind: 'system', code: 'voiceAsk', from: msg.from });
        }
        break;
      case 'typing':
        if (this.state.phase === 'chatting' && typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, msg.on === true);
        }
        break;
      case 'away':
        if (typeof msg.from === 'number') {
          const away = msg.on === true;
          if (away) this.setPeerTyping(msg.from, false);
          const notified = away && msg.push === true;
          this.set({ members: this.state.members.map((m) => (m.i === msg.from ? { ...m, away, notified } : m)) });
        }
        break;
      case 'left':
        if (typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, false);
          this.set({
            members: this.state.members.map((m) => (m.i === msg.from ? { ...m, left: true, away: false } : m)),
          });
          this.push({ kind: 'system', code: 'left', from: msg.from });
        }
        break;
      case 'ended':
        // Everyone else has gone. In a group, say so: the last "left" line only names one person.
        this.stopTyping(false);
        this.clearPeerTyping();
        if (this.state.members.length > 1) this.push({ kind: 'system', code: 'alone' });
        // After a one-to-one chat the two can ask to find each other again.
        this.set({ phase: 'ended', again: this.state.members.length === 1 ? (this.keptInvite() ?? 'offer') : null });
        break;
      case 'reported':
        this.stopTyping(false);
        this.clearPeerTyping();
        this.push({ kind: 'system', code: 'reported' });
        this.set({ phase: 'ended', proposal: null, canReport: false });
        break;
      case 'blocked':
        if (typeof msg.target === 'number') {
          // In a group we stay: everything that person wrote leaves the screen at once.
          this.setPeerTyping(msg.target, false);
          this.set({
            messages: this.state.messages.filter((m) => !((m.kind === 'them' || m.kind === 'system') && m.from === msg.target)),
            members: this.state.members.map((m) => (m.i === msg.target ? { ...m, blocked: true } : m)),
          });
          this.push({ kind: 'system', code: 'blockedMember', from: msg.target });
        } else {
          this.stopTyping(false);
          this.clearPeerTyping();
          this.push({ kind: 'system', code: 'blocked' });
          this.set({ phase: 'ended', proposal: null, canReport: false, again: null });
        }
        break;
      case 'notice':
        // Someone named another app or gave a number: a reminder in the thread, once per chat.
        if (msg.code === 'safety') this.push({ kind: 'system', code: 'safety' });
        if (msg.code === 'rate' || msg.code === 'link' || msg.code === 'filtered' || msg.code === 'plus' || msg.code === 'voiceoff' || msg.code === 'voicebad') {
          const patch: Partial<ChatState> = { notice: { code: msg.code, n: ++this.noticeCount } };
          if (typeof msg.id === 'number') {
            patch.messages = this.state.messages.map((m) =>
              m.kind === 'me' && m.id === msg.id ? { ...m, failed: true } : m,
            );
          }
          this.set(patch);
        }
        break;
      case 'full':
        this.set({ phase: 'full', messages: [] });
        break;
      case 'banned':
        this.set({
          phase: 'banned',
          messages: [],
          canReport: false,
          reconnecting: false,
          bannedUntil: typeof msg.until === 'number' ? msg.until : null,
          bannedWhy: msg.why === 'review' || msg.why === 'age' || msg.why === 'mod' ? msg.why : 'reports',
        });
        break;
    }
  }

  // ------------------------------------------------------------ app → server

  /** Send a message to the current partner. Returns false when nothing was sent. */
  send(text: string): boolean {
    const body = text.trim().slice(0, MAX_MESSAGE_LENGTH);
    if (!body || this.state.phase !== 'chatting' || !this.isOpen()) return false;
    const id = this.nextId++;
    this.sendJson({ t: 'msg', m: body, id });
    this.push({ kind: 'me', text: body }, id);
    this.stopTyping(true);
    return true;
  }

  /** Send one of the app's stickers. Returns false when nothing was sent. */
  sendSticker(sticker: StickerId): boolean {
    if (this.state.phase !== 'chatting' || !this.isOpen()) return false;
    const id = this.nextId++;
    this.sendJson({ t: 'sticker', s: sticker, id });
    this.push({ kind: 'me', text: STICKER_EMOJI[sticker], sticker }, id);
    return true;
  }

  /** Tell the server whether we take voice messages (the choice was just made, or changed). */
  setVoice(on: boolean) {
    this.sendJson({ t: 'vopt', on });
  }

  /** True when a voice message would reach someone: at least one other person here takes them. */
  canVoice(): boolean {
    return this.state.members.some((m) => m.voice && !m.left && !m.blocked);
  }

  /** We would like to send a voice message and nobody here takes them: they are told, and so are we. */
  askVoice() {
    if (this.state.phase !== 'chatting' || !this.isOpen()) return;
    this.sendJson({ t: 'vask' });
    const last = this.state.messages.at(-1);
    if (!(last?.kind === 'system' && last.code === 'voiceNobody')) this.push({ kind: 'system', code: 'voiceNobody' });
  }

  /**
   * Send a recording made on this phone. It shows in the thread at once, played from its own file;
   * reading the file takes a moment, and the message is marked as not sent if that fails.
   */
  sendVoice(uri: string, ms: number): boolean {
    if (this.state.phase !== 'chatting' || !this.isOpen()) return false;
    const id = this.nextId++;
    this.push({ kind: 'me', text: '🎤', voice: { uri, ms } }, id);
    const failed = () => this.set({ messages: this.state.messages.map((m) => (m.kind === 'me' && m.id === id ? { ...m, failed: true } : m)) });
    readClip(uri).then((d) => {
      if (!d || this.state.phase !== 'chatting' || !this.isOpen()) return failed();
      this.sendJson({ t: 'voice', d, ms: Math.round(ms), id });
    }, failed);
    return true;
  }

  /** Call on every change of the input so the partner sees "is typing". */
  notifyInput(hasText: boolean) {
    if (this.state.phase !== 'chatting') return;
    if (!hasText) {
      if (this.typingSent) this.stopTyping(true);
      return;
    }
    const now = Date.now();
    if (!this.typingSent || now - this.lastTypingAt >= TYPING_PING_MS) {
      this.typingSent = true;
      this.lastTypingAt = now;
      this.sendJson({ t: 'typing', on: true });
    }
    if (this.typingTimer) clearTimeout(this.typingTimer);
    this.typingTimer = setTimeout(() => this.stopTyping(true), TYPING_IDLE_MS);
  }

  /** Leave the current chat (if any) and look for someone else. */
  next() {
    if (!this.isOpen()) {
      this.retries = 0;
      this.asleep = false;
      this.adopt = false;
      this.connect(false);
      return;
    }
    this.stopTyping(false);
    this.clearPeerTyping();
    this.search();
  }

  /** Accept the proposal on screen: the chat opens once everyone has. */
  accept() {
    const { proposal } = this.state;
    if (!proposal || proposal.accepted || !this.isOpen()) return;
    this.sendJson({ t: 'answer', ok: true });
    this.set({ proposal: { ...proposal, accepted: true, have: proposal.have + 1 } });
  }

  /** Pass on the proposal on screen and go on looking. */
  pass() {
    if (this.state.phase !== 'proposal' || !this.isOpen()) return;
    this.sendJson({ t: 'answer', ok: false });
    this.set({ phase: 'searching', messages: [], members: [], proposal: null, passed: false, queue: null, canReport: false });
  }

  /** Ask to find the previous person again, or agree when they asked first. */
  again() {
    if (this.isOpen()) this.sendJson({ t: 'again' });
  }

  /** Show the server the purchases kept on the phone (at each connection, and right after a purchase). */
  showProofs() {
    for (const jws of currentProofs()) this.sendJson({ t: 'plus', jws });
  }

  /** Report someone from the current (or just-ended) room; `target` is their room number. The server takes us out of the room. */
  report(reason: ReportReason, target: number) {
    if (!this.state.canReport || !this.isOpen()) return;
    this.set({ canReport: false });
    this.sendJson({ t: 'report', reason, target });
  }

  /** Block someone from the current (or just-ended) room without reporting them; `target` is their room number. */
  block(target: number) {
    if (!this.state.canReport || !this.isOpen()) return;
    this.sendJson({ t: 'block', target });
  }

  // ------------------------------------------------------------ helpers

  /** Put a proposal from the server on screen: the others' cards, and the time left to answer. */
  private showProposal(msg: any) {
    const ms = typeof msg.ms === 'number' && msg.ms > 0 ? msg.ms : 0;
    const kept = this.state.proposal;
    this.clearPeerTyping();
    this.set({
      phase: 'proposal',
      messages: [],
      members: parseMembers(msg.members),
      you: typeof msg.you === 'number' ? msg.you : null,
      // A proposal shown again (the app came back) keeps the length it started with.
      proposal: { until: Date.now() + ms, total: Math.max(kept?.total ?? 0, ms), accepted: msg.accepted === true, have: typeof msg.have === 'number' ? msg.have : 0 },
      passed: false,
      queue: null,
      canReport: true,
    });
  }

  /** An invitation from the previous person stays on screen while we look for someone else. */
  private keptInvite(): Again | null {
    return this.state.again === 'invited' ? 'invited' : null;
  }

  private push(
    message:
      | { kind: 'me'; text: string; sticker?: StickerId; voice?: Voice }
      | { kind: 'them'; text: string; sticker?: StickerId; voice?: Voice; from: number }
      | { kind: 'system'; code: SystemCode; from?: number },
    id?: number,
  ) {
    const full = { ...message, id: id ?? this.nextId++ } as Message;
    const list = this.state.messages;
    this.set({ messages: list.length >= MAX_MESSAGES ? [...list.slice(1 - MAX_MESSAGES), full] : [...list, full] });
  }

  private setPeerTyping(from: number, on: boolean) {
    const timer = this.peerTypingTimers.get(from);
    if (timer) clearTimeout(timer);
    this.peerTypingTimers.delete(from);
    if (on) this.peerTypingTimers.set(from, setTimeout(() => this.setPeerTyping(from, false), PEER_TYPING_TTL_MS));
    const { typing } = this.state;
    if (typing.includes(from) !== on) this.set({ typing: on ? [...typing, from] : typing.filter((i) => i !== from) });
  }

  private clearPeerTyping() {
    for (const timer of this.peerTypingTimers.values()) clearTimeout(timer);
    this.peerTypingTimers.clear();
    if (this.state.typing.length) this.set({ typing: [] });
  }

  private stopTyping(tellServer: boolean) {
    if (this.typingTimer) {
      clearTimeout(this.typingTimer);
      this.typingTimer = null;
    }
    if (this.typingSent && tellServer) this.sendJson({ t: 'typing', on: false });
    this.typingSent = false;
    this.lastTypingAt = 0;
  }

  private isOpen() {
    return this.ws !== null && this.ws.readyState === WebSocket.OPEN;
  }

  private sendJson(payload: object) {
    if (this.isOpen()) this.ws!.send(JSON.stringify(payload));
  }

  private clearTimers() {
    for (const timer of [this.retryTimer, this.typingTimer, ...this.peerTypingTimers.values()]) {
      if (timer) clearTimeout(timer);
    }
    this.peerTypingTimers.clear();
    this.retryTimer = this.typingTimer = null;
    this.typingSent = false;
  }

  private closeSocket() {
    const ws = this.ws;
    this.ws = null;
    if (ws) {
      try {
        ws.close();
      } catch {
        // Already closed.
      }
    }
  }
}
