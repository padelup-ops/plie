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

/** As `plain`, and undo common letter substitutions and held-down letters (down to `keep` of them). */
export function normalize(text, keep = 2) {
  return plain(text)
    // "!" stands for an "i" inside a word only: at the end of one it is punctuation.
    .replace(/[013457@$]|!(?=[\p{L}\p{N}@$])/gu, (c) => LEET[c] ?? c)
    .replace(/(.)\1{2,}/gu, keep === 1 ? '$1' : '$1$1');
}

/**
 * One line of a list as a piece of regular expression. A term stands for a whole word; a `*` at
 * either end lets it run on into a longer one. Scripts written without spaces need it on both sides.
 */
function termPattern(term) {
  const open = term.startsWith('*');
  const close = term.endsWith('*');
  const core = term
    .replace(/^\*+|\*+$/g, '')
    .trim()
    .replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    .replace(/\s+/g, '\\s+');
  if (!core) return null;
  return `${open ? '' : '(?<![\\p{L}\\p{M}])'}${core}${close ? '' : '(?![\\p{L}\\p{M}])'}`;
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
    .map((l) => termPattern(clean(l)))
    .filter(Boolean);
  return terms.length ? new RegExp(terms.join('|'), 'u') : null;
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
    if (termRe) {
      const twice = normalize(text);
      const once = normalize(text, 1);
      if (termRe.test(twice) || (once !== twice && termRe.test(once))) return 'term';
    }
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
