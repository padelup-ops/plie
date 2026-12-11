import { HTTP_URL } from '../config';
import { lang } from '../i18n';

/** A letter delivered to this mailbox. `team` marks the welcome letter, whose text the app writes itself. */
export type Received = {
  id: string;
  team: boolean;
  country: string | null;
  text: string;
  at: number;
  opened: boolean;
  /** Whether its author agreed to it being shared outside the app. */
  share: boolean;
  reply: { text: string; at: number } | null;
};

/** A letter written from this mailbox. `country` is where it was delivered, once it has been. */
export type Sent = {
  id: string;
  text: string;
  at: number;
  state: 'waiting' | 'delivered' | 'opened' | 'replied';
  country: string | null;
  /** Whether the person who gets it may share it. One's own letter can always be shared. */
  share: boolean;
  reply: { text: string; at: number; seen: boolean } | null;
};

export type Box = {
  received: Received[];
  sent: Sent[];
  /** Letters still owed to this person: one for each letter they sent that has not been matched yet. */
  owed: number;
  /** When a suspension ends, or 0. */
  banned: number;
  limits: { letter: number; reply: number; min: number };
};

/** Why the server turned a request down; `offline` when it could not be reached. */
export type Refusal =
  | 'short'
  | 'long'
  | 'link'
  | 'contact'
  | 'term'
  | 'care'
  | 'rate'
  | 'waiting'
  | 'banned'
  | 'gone'
  | 'replied'
  | 'offline';

export type Result = { ok: true; box: Box } | { ok: false; error: Refusal; until?: number };
export type ReportReason = 'harassment' | 'sexual' | 'spam' | 'minor' | 'distress' | 'other';

const KNOWN = new Set<string>(['short', 'long', 'link', 'contact', 'term', 'care', 'rate', 'waiting', 'banned', 'gone', 'replied']);

/** The server's API for one mailbox, named by the id this app drew at install. */
export function createApi(device: string) {
  async function call(method: 'GET' | 'POST' | 'DELETE', route: string, body?: object): Promise<Result> {
    try {
      const res = await fetch(`${HTTP_URL}/v1${route}`, {
        method,
        headers: { 'x-device': device, 'x-lang': lang, ...(body ? { 'content-type': 'application/json' } : {}) },
        body: body ? JSON.stringify(body) : undefined,
      });
      const data = await res.json();
      if (data && data.ok && data.box) return { ok: true, box: data.box as Box };
      const error = data && KNOWN.has(data.error) ? (data.error as Refusal) : 'offline';
      return { ok: false, error, until: typeof data?.until === 'number' ? data.until : undefined };
    } catch {
      return { ok: false, error: 'offline' };
    }
  }
  return {
    /** Say hello: opens the mailbox on first contact. `push` is the notification address, when there is one. */
    hello: (push?: string | null) => call('POST', '/hello', push === undefined ? {} : { push }),
    box: () => call('GET', '/box'),
    send: (text: string, share: boolean) => call('POST', '/letters', { text, share }),
    open: (id: string) => call('POST', `/letters/${id}/open`),
    reply: (id: string, text: string) => call('POST', `/letters/${id}/reply`, { text }),
    report: (id: string, reason: ReportReason) => call('POST', `/letters/${id}/report`, { reason }),
    block: (id: string) => call('POST', `/letters/${id}/block`),
    remove: (id: string) => call('DELETE', `/letters/${id}`),
    /** Erase everything this person wrote, then start again from an empty mailbox. */
    erase: async (): Promise<Result> => {
      try {
        await fetch(`${HTTP_URL}/v1/me`, { method: 'DELETE', headers: { 'x-device': device, 'x-lang': lang } });
      } catch {
        return { ok: false, error: 'offline' };
      }
      return call('POST', '/hello');
    },
  };
}

export type Api = ReturnType<typeof createApi>;
