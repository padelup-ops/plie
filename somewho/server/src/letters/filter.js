import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

const LEET = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', '@': 'a', $: 's', '!': 'i' };

/** Lowercase and strip accents. */
const plain = (text) =>
  text
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '');

/** As `plain`, and undo common letter substitutions and stretched letters. */
export function normalize(text) {
  return plain(text)
    .replace(/[013457@$!]/g, (c) => LEET[c] ?? c)
    .replace(/(.)\1{2,}/g, '$1$1');
}

const LINK_RE =
  /(https?:\/\/|www\.)\S+|\b[a-z0-9-]{2,}\.(com|net|org|io|gg|me|ly|xyz|ru|fr|co|tv|link|app|dev|info|biz|top|site|online|shop)\b/i;
const EMAIL_RE = /[\w.+-]+@[\w-]+\.[a-z]{2,}/i;
const HANDLE_RE = /(^|[\s(:])@[a-z0-9_.]{3,}/i;
/** Eight digits or more, however they are spaced out: a phone number. */
const PHONE_RE = /(?:\d[\s().\-]{0,2}){8,}/;
/** Names that only come up to move the conversation somewhere else. */
const ELSEWHERE_RE =
  /(?<![a-z])(snapchat|instagram|insta|telegram|whatsapp|whats app|kik|discord|tiktok|wechat|onlyfans|facebook|messenger|skype|viber)(?![a-z])/;

function loadTerms(file, clean) {
  let raw = '';
  try {
    raw = fs.readFileSync(file, 'utf8');
  } catch {
    return null;
  }
  const terms = raw
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
    .map((l) => clean(l).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  return terms.length ? new RegExp(`(?<![a-z])(${terms.join('|')})(?![a-z])`) : null;
}

/**
 * Decides whether a letter or a reply may be sent.
 * @returns a function giving null when the text passes, or why it is refused:
 *   'care'    the writer may be in distress: they are shown where to find help instead
 *   'link'    a web address
 *   'contact' a way to reach the writer elsewhere (e-mail, handle, phone number, another app)
 *   'term'    a word from the blocklist
 */
export function createFilter({
  allowLinks = false,
  blocklistFile = path.join(here, '..', '..', 'blocklist.txt'),
  careFile = path.join(here, '..', '..', 'care.txt'),
} = {}) {
  const termRe = loadTerms(blocklistFile, normalize);
  const careRe = loadTerms(careFile, plain);

  return function check(text) {
    if (careRe && careRe.test(plain(text))) return 'care';
    if (EMAIL_RE.test(text) || HANDLE_RE.test(text) || PHONE_RE.test(text)) return 'contact';
    if (!allowLinks && LINK_RE.test(text)) return 'link';
    if (ELSEWHERE_RE.test(plain(text))) return 'contact';
    if (termRe && termRe.test(normalize(text))) return 'term';
    return null;
  };
}

/** Simple token bucket: `capacity` actions at once, refilled at `perSecond`. */
export class Bucket {
  constructor(capacity, perSecond) {
    this.capacity = capacity;
    this.perSecond = perSecond;
    this.tokens = capacity;
    this.at = Date.now();
  }
  take() {
    const now = Date.now();
    this.tokens = Math.min(this.capacity, this.tokens + ((now - this.at) / 1000) * this.perSecond);
    this.at = now;
    if (this.tokens < 1) return false;
    this.tokens -= 1;
    return true;
  }
}
