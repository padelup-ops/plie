import { WS_URL, MAX_MESSAGE_LENGTH } from '../config';
import { lang, type ReportReason } from '../i18n';

export type Phase = 'connecting' | 'searching' | 'chatting' | 'ended' | 'offline' | 'full' | 'banned';
export type NoticeCode = 'rate' | 'link' | 'filtered';
export type SystemCode = 'left' | 'alone' | 'reported' | 'lost';
export type GroupSize = 2 | 3 | 4;

/** Someone else in the room. `i` is their number in the room, stable for the whole chat. */
export type Member = { i: number; country: string | null; left: boolean };

export type Message =
  | { id: number; kind: 'me'; text: string; failed?: boolean }
  | { id: number; kind: 'them'; text: string; from: number }
  | { id: number; kind: 'system'; code: SystemCode; from?: number };

export type ChatState = {
  phase: Phase;
  messages: Message[];
  /** Group size asked for: 2 is a one-to-one chat. */
  size: GroupSize;
  /** Everyone else in the current (or just-ended) room. */
  members: Member[];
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
};

const MAX_MESSAGES = 400;
const TYPING_PING_MS = 1500;
const TYPING_IDLE_MS = 1400;
const PEER_TYPING_TTL_MS = 3000;
const MAX_AUTO_RETRIES = 4;

const initial: ChatState = {
  phase: 'connecting',
  messages: [],
  size: 2,
  members: [],
  you: null,
  typing: [],
  queue: null,
  online: null,
  notice: null,
  canReport: false,
  bannedUntil: null,
};

/**
 * One session with the matchmaking server: connects, asks for a partner and
 * relays messages. State is exposed through subscribe/getSnapshot so it plugs
 * into React's useSyncExternalStore.
 */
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

  constructor(
    private readonly device: string,
    private readonly size: GroupSize,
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

  /** Connect and start looking for someone. */
  start() {
    this.retries = 0;
    this.connect();
  }

  /** Leave for good (screen closed). */
  stop() {
    this.clearTimers();
    this.sendJson({ t: 'leave' });
    this.closeSocket();
  }

  private connect() {
    this.closeSocket();
    this.clearTimers();
    this.set({ ...initial, size: this.size, online: this.state.online });

    const ws = new WebSocket(WS_URL);
    this.ws = ws;
    ws.onopen = () => {
      if (this.ws === ws) this.sendJson({ t: 'hello', v: 2, device: this.device, lang });
    };
    ws.onmessage = (event) => {
      if (this.ws !== ws || typeof event.data !== 'string') return;
      try {
        this.handle(JSON.parse(event.data));
      } catch {
        // Ignore anything that is not valid JSON.
      }
    };
    ws.onclose = () => {
      if (this.ws !== ws) return;
      this.ws = null;
      this.onDropped();
    };
    ws.onerror = () => {};
  }

  private onDropped() {
    this.clearTimers();
    const { phase } = this.state;
    if (phase === 'banned' || phase === 'full') return;

    if (phase === 'chatting' || phase === 'ended') {
      // Keep the conversation on screen; the person decides when to move on.
      this.push({ kind: 'system', code: 'lost' });
      this.set({ phase: 'offline', typing: [], canReport: false });
      return;
    }
    if (this.retries < MAX_AUTO_RETRIES) {
      const delay = 800 * 2 ** this.retries++;
      this.set({ phase: 'connecting' });
      this.retryTimer = setTimeout(() => this.connect(), delay);
      return;
    }
    this.set({ phase: 'offline', messages: [] });
  }

  // ------------------------------------------------------------ server → app

  private handle(msg: any) {
    if (!msg || typeof msg.t !== 'string') return;
    switch (msg.t) {
      case 'ready':
        this.retries = 0;
        if (typeof msg.online === 'number') this.set({ online: msg.online });
        this.sendJson({ t: 'find', size: this.size });
        this.set({ phase: 'searching' });
        break;
      case 'online':
        if (typeof msg.n === 'number') this.set({ online: msg.n });
        break;
      case 'waiting':
        this.clearPeerTyping();
        this.set({ phase: 'searching', messages: [], members: [], queue: null, canReport: false });
        break;
      case 'queue':
        if (this.state.phase === 'searching' && typeof msg.have === 'number' && typeof msg.need === 'number') {
          this.set({ queue: { have: msg.have, need: msg.need } });
        }
        break;
      case 'matched': {
        const members: Member[] = Array.isArray(msg.members)
          ? msg.members
              .filter((m: any) => m && typeof m.i === 'number')
              .map((m: any) => ({ i: m.i, country: typeof m.country === 'string' ? m.country : null, left: false }))
          : [];
        this.clearPeerTyping();
        this.set({
          phase: 'chatting',
          messages: [],
          members,
          you: typeof msg.you === 'number' ? msg.you : null,
          queue: null,
          canReport: true,
        });
        break;
      }
      case 'msg':
        if (typeof msg.m === 'string' && typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, false);
          this.push({ kind: 'them', text: msg.m, from: msg.from });
        }
        break;
      case 'typing':
        if (this.state.phase === 'chatting' && typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, msg.on === true);
        }
        break;
      case 'left':
        if (typeof msg.from === 'number') {
          this.setPeerTyping(msg.from, false);
          this.set({ members: this.state.members.map((m) => (m.i === msg.from ? { ...m, left: true } : m)) });
          this.push({ kind: 'system', code: 'left', from: msg.from });
        }
        break;
      case 'ended':
        // Everyone else has gone. In a group, say so: the last "left" line only names one person.
        this.stopTyping(false);
        this.clearPeerTyping();
        if (this.state.members.length > 1) this.push({ kind: 'system', code: 'alone' });
        this.set({ phase: 'ended' });
        break;
      case 'reported':
        this.stopTyping(false);
        this.clearPeerTyping();
        this.push({ kind: 'system', code: 'reported' });
        this.set({ phase: 'ended', canReport: false });
        break;
      case 'notice':
        if (msg.code === 'rate' || msg.code === 'link' || msg.code === 'filtered') {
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
          bannedUntil: typeof msg.until === 'number' ? msg.until : null,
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
      this.connect();
      return;
    }
    this.stopTyping(false);
    this.clearPeerTyping();
    this.set({ phase: 'searching', messages: [], members: [], queue: null, canReport: false });
    this.sendJson({ t: 'find', size: this.size });
  }

  /** Report someone from the current (or just-ended) room; `target` is their room number. The server takes us out of the room. */
  report(reason: ReportReason, target: number) {
    if (!this.state.canReport || !this.isOpen()) return;
    this.set({ canReport: false });
    this.sendJson({ t: 'report', reason, target });
  }

  // ------------------------------------------------------------ helpers

  private push(
    message:
      | { kind: 'me'; text: string }
      | { kind: 'them'; text: string; from: number }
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
