import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

const LEET = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', '@': 'a', $: 's', '!': 'i' };

/** Lowercase, strip accents, undo common letter substitutions. */
export function normalize(text) {
  return text
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[013457@$!]/g, (c) => LEET[c] ?? c)
    .replace(/(.)\1{2,}/g, '$1$1');
}

const LINK_RE =
  /(https?:\/\/|www\.)\S+|\b[a-z0-9-]{2,}\.(com|net|org|io|gg|me|ly|xyz|ru|fr|co|tv|link|app|dev|info|biz|top|site|online|shop)\b/i;

function loadTerms(file) {
  let raw = '';
  try {
    raw = fs.readFileSync(file, 'utf8');
  } catch {
    return [];
  }
  return raw
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
    .map((l) => normalize(l));
}

export function createFilter({ allowLinks, blocklistFile = path.join(here, '..', 'blocklist.txt') }) {
  const terms = loadTerms(blocklistFile);
  const escaped = terms.map((t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  const termRe = escaped.length ? new RegExp(`(?<![a-z])(${escaped.join('|')})(?![a-z])`) : null;

  /** @returns {null | 'link' | 'term'} why the text is refused, or null if it passes */
  return function check(text) {
    if (!allowLinks && LINK_RE.test(text)) return 'link';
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

/** How long a block asked for by a person lasts: a century, in other words for good. */
export const FOR_GOOD_MS = 100 * 365 * 24 * 3600 * 1000;

/**
 * Reports, bans and blocks. The report log is appended to `<dataDir>/reports.jsonl`
 * so a moderator can review it; blocks and bans are kept in `<dataDir>/state.json`
 * so they survive a restart (they only mean something across restarts with a fixed HASH_SALT).
 */
export function createModeration(config, log = console) {
  const bans = new Map(); // subject hash -> expiry timestamp
  const strikes = new Map(); // reported device hash -> Map(reporter hash -> timestamp)
  const blocks = new Map(); // "a|b" -> expiry timestamp

  const pairKey = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`);
  const stateFile = path.join(config.dataDir, 'state.json');

  try {
    const saved = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
    const now = Date.now();
    for (const [key, until] of saved.blocks ?? []) if (until > now) blocks.set(key, until);
    for (const [key, until] of saved.bans ?? []) if (until > now) bans.set(key, until);
  } catch {
    // No saved state yet.
  }

  /** Reports are rare: the file is simply rewritten each time a block or a ban is added. */
  function saveState() {
    try {
      fs.mkdirSync(config.dataDir, { recursive: true });
      fs.writeFileSync(stateFile, JSON.stringify({ blocks: [...blocks], bans: [...bans] }));
    } catch (err) {
      log.error('[report] could not save blocks and bans:', err.message);
    }
  }

  function bannedUntil(...hashes) {
    const now = Date.now();
    let until = 0;
    for (const h of hashes) {
      const t = bans.get(h);
      if (!t) continue;
      if (t <= now) bans.delete(h);
      else until = Math.max(until, t);
    }
    return until;
  }

  function isBlocked(a, b) {
    const key = pairKey(a, b);
    const t = blocks.get(key);
    if (!t) return false;
    if (t <= Date.now()) {
      blocks.delete(key);
      return false;
    }
    return true;
  }

  /**
   * Keeps two devices apart. After a report it lasts `blockMs`. A block someone asked for themselves
   * (`forGood`) does not expire, and is written to disk at once (a report saves the state itself).
   */
  function block(a, b, forGood = false) {
    blocks.set(pairKey(a, b), Date.now() + (forGood ? FOR_GOOD_MS : config.blockMs));
    if (forGood) saveState();
  }

  function persist(entry) {
    try {
      fs.mkdirSync(config.dataDir, { recursive: true });
      fs.appendFileSync(path.join(config.dataDir, 'reports.jsonl'), JSON.stringify(entry) + '\n');
    } catch (err) {
      log.error('[report] could not write report log:', err.message);
    }
    if (config.reportWebhookUrl) {
      const lines = entry.transcript.map((m) => `${m.from === 'reported' ? '🔴' : '⚪'} ${m.m}`);
      const content =
        `**Signalement** — motif : ${entry.reason}\n` +
        `Signalé : \`${entry.reported.slice(0, 12)}\` (${entry.reportedCountry ?? '??'}) · ` +
        `${entry.strikes} signalement(s) / ${config.reportBanThreshold}` +
        (entry.banned ? ' · **banni**' : '') +
        `\n${lines.join('\n').slice(0, 1500)}`;
      fetch(config.reportWebhookUrl, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ content, text: content }),
      }).catch((err) => log.error('[report] webhook failed:', err.message));
    }
    // The alert says that a report came in, never what was written: the messages stay on this server.
    if (config.reportAlertUrl) {
      fetch(config.reportAlertUrl, {
        method: 'POST',
        headers: { 'content-type': 'text/plain; charset=utf-8', title: 'Somewho', tags: 'warning' },
        body: `Nouveau signalement (${entry.reason})${entry.banned ? ' : personne suspendue' : ''}. Le détail est sur la page de modération.`,
      }).catch((err) => log.error('[report] alert failed:', err.message));
    }
  }

  /** The reports on file, newest first, for the moderation page. */
  function listReports(limit = 200) {
    try {
      const lines = fs.readFileSync(path.join(config.dataDir, 'reports.jsonl'), 'utf8').split('\n').filter(Boolean);
      const reports = [];
      for (const line of lines.slice(-limit).reverse()) {
        try {
          reports.push(JSON.parse(line));
        } catch {
          // A damaged line is skipped.
        }
      }
      return reports;
    } catch {
      return [];
    }
  }

  /**
   * Record a report. Returns true when it pushed the reported person over the
   * ban threshold.
   */
  function report({ reporter, reported, reportedIp, reportedCountry, reportedName, reason, transcript }) {
    const now = Date.now();
    block(reporter, reported);

    let byReporter = strikes.get(reported);
    if (!byReporter) strikes.set(reported, (byReporter = new Map()));
    byReporter.set(reporter, now);
    for (const [who, at] of byReporter) if (now - at > config.reportWindowMs) byReporter.delete(who);

    const banned = byReporter.size >= config.reportBanThreshold;
    if (banned) {
      const until = now + config.banMs;
      bans.set(reported, until);
      // IPs are shared (mobile carriers, offices): keep that part of the ban short.
      if (reportedIp) bans.set(reportedIp, now + Math.min(config.banMs, 3600_000));
      strikes.delete(reported);
    }
    saveState();

    persist({
      at: new Date(now).toISOString(),
      reason,
      reporter,
      reported,
      reportedCountry,
      reportedName,
      strikes: banned ? config.reportBanThreshold : byReporter.size,
      banned,
      transcript,
    });
    return banned;
  }

  /** Drop reports older than the retention period from the log. */
  function purgeReports(now = Date.now()) {
    const file = path.join(config.dataDir, 'reports.jsonl');
    try {
      if (!fs.existsSync(file)) return 0;
      const limit = now - config.reportRetentionDays * 24 * 3600_000;
      const lines = fs.readFileSync(file, 'utf8').split('\n').filter(Boolean);
      const kept = lines.filter((line) => {
        try {
          return Date.parse(JSON.parse(line).at) >= limit;
        } catch {
          return false;
        }
      });
      if (kept.length !== lines.length) fs.writeFileSync(file, kept.length ? kept.join('\n') + '\n' : '');
      return lines.length - kept.length;
    } catch (err) {
      log.error('[report] could not purge the report log:', err.message);
      return 0;
    }
  }

  function sweep() {
    const now = Date.now();
    for (const [k, t] of bans) if (t <= now) bans.delete(k);
    for (const [k, t] of blocks) if (t <= now) blocks.delete(k);
    for (const [k, m] of strikes) {
      for (const [who, at] of m) if (now - at > config.reportWindowMs) m.delete(who);
      if (m.size === 0) strikes.delete(k);
    }
  }

  return { bannedUntil, isBlocked, block, report, sweep, purgeReports, listReports };
}
