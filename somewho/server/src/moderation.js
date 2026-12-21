import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

const LEET = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', '@': 'a', $: 's', '!': 'i' };

/**
 * Lowercase, strip accents, undo common letter substitutions. A letter held down ("fuuuuck") comes
 * back as `keep` of it: two by default, since that is the most a word is spelled with.
 */
export function normalize(text, keep = 2) {
  return text
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')
    // "!" stands for an "i" inside a word only: at the end of one it is punctuation.
    .replace(/[013457@$]|!(?=[\p{L}\p{N}@$])/gu, (c) => LEET[c] ?? c)
    .replace(/(.)\1{2,}/gu, keep === 1 ? '$1' : '$1$1');
}

/**
 * One line of the blocklist as a piece of regular expression. A term stands for a whole word; a `*`
 * at either end lets it run on into a longer one ("fuck*" also refuses "fucking", "*хуй*" any word
 * that holds it). Scripts written without spaces need the `*` on both sides.
 */
export function termPattern(term) {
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

/** The lines of a blocklist as one regular expression, or null when the list is empty or missing. */
export function termsRegExp(file, clean = normalize) {
  let raw = '';
  try {
    raw = fs.readFileSync(file, 'utf8');
  } catch {
    return null;
  }
  const patterns = raw
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
    .map((l) => termPattern(clean(l)))
    .filter(Boolean);
  return patterns.length ? new RegExp(patterns.join('|'), 'u') : null;
}

/** True when the text holds a term of the list, as written or with its held-down letters let go. */
export function hasTerm(termRe, text) {
  if (!termRe) return false;
  const twice = normalize(text);
  if (termRe.test(twice)) return true;
  const once = normalize(text, 1);
  return once !== twice && termRe.test(once);
}

const LINK_RE =
  /(https?:\/\/|www\.)\S+|\b[a-z0-9-]{2,}\.(com|net|org|io|gg|me|ly|xyz|ru|fr|co|tv|link|app|dev|info|biz|top|site|online|shop)\b/i;

export function createFilter({ allowLinks, blocklistFile = path.join(here, '..', 'blocklist.txt') }) {
  const termRe = termsRegExp(blocklistFile);

  /** @returns {null | 'link' | 'term'} why the text is refused, or null if it passes */
  return function check(text) {
    if (!allowLinks && LINK_RE.test(text)) return 'link';
    if (hasTerm(termRe, text)) return 'term';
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

/** A report written before reports had an id of their own is known by what it says. */
const reportId = (entry) =>
  entry.id ?? crypto.createHash('sha256').update(`${entry.at}|${entry.reporter}|${entry.reported}`).digest('hex').slice(0, 16);

/**
 * Reports, bans and blocks. The report log is appended to `<dataDir>/reports.jsonl`
 * so a moderator can review it; blocks and bans are kept in `<dataDir>/state.json`
 * so they survive a restart (they only mean something across restarts with a fixed HASH_SALT).
 *
 * Why someone is kept out is remembered next to the ban, so their app can say it:
 *   'reports' several people reported them (the default, lasts `banMs`);
 *   'review'  one person reported a minor or a danger to one: out at once, until the moderator
 *             decides, `minorHoldMs` at most;
 *   'age'     they wrote that they are under 18 (`minorBanMs`);
 *   'mod'     the moderator banned them, for good.
 */
export function createModeration(config, log = console) {
  const bans = new Map(); // subject hash -> expiry timestamp
  const reasons = new Map(); // subject hash -> why, for the bans that are not the default
  const strikes = new Map(); // reported device hash -> Map(reporter hash -> timestamp)
  const blocks = new Map(); // "a|b" -> expiry timestamp
  const holds = new Map(); // reporter hash -> when each of their "minor" reports suspended someone
  const decisions = new Map(); // report id -> { action: 'ban' | 'lift', at }
  const minorHoldMs = config.minorHoldMs ?? 72 * 3600_000;
  const minorBanMs = config.minorBanMs ?? 365 * 24 * 3600_000;
  const minorHoldsPerReporter = config.minorHoldsPerReporter ?? 2;

  const pairKey = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`);
  const stateFile = path.join(config.dataDir, 'state.json');

  try {
    const saved = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
    const now = Date.now();
    for (const [key, until] of saved.blocks ?? []) if (until > now) blocks.set(key, until);
    for (const [key, until] of saved.bans ?? []) if (until > now) bans.set(key, until);
    for (const [key, why] of saved.reasons ?? []) if (bans.has(key)) reasons.set(key, why);
    for (const [id, decision] of saved.decisions ?? []) decisions.set(id, decision);
  } catch {
    // No saved state yet.
  }

  /** Reports are rare: the file is simply rewritten each time a block or a ban is added. */
  function saveState() {
    try {
      fs.mkdirSync(config.dataDir, { recursive: true });
      fs.writeFileSync(stateFile, JSON.stringify({ blocks: [...blocks], bans: [...bans], reasons: [...reasons], decisions: [...decisions] }));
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
      if (t <= now) unban(h);
      else until = Math.max(until, t);
    }
    return until;
  }

  function unban(subject) {
    bans.delete(subject);
    reasons.delete(subject);
  }

  /** Keeps someone out until `until`; a ban already running for longer is left as it is. */
  function setBan(subject, until, why) {
    if ((bans.get(subject) ?? 0) >= until) return;
    bans.set(subject, until);
    if (why && why !== 'reports') reasons.set(subject, why);
    else reasons.delete(subject);
  }

  /** Why this device is kept out right now ('reports' when nothing else was noted), or null. */
  function banReason(subject) {
    return bannedUntil(subject) ? (reasons.get(subject) ?? 'reports') : null;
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
        (entry.held ? ' · **suspendu en attente de décision**' : '') +
        `\n${lines.join('\n').slice(0, 1500)}`;
      fetch(config.reportWebhookUrl, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ content, text: content }),
      }).catch((err) => log.error('[report] webhook failed:', err.message));
    }
    // The alert says that a report came in, never what was written: the messages stay on this server.
    if (config.reportAlertUrl) {
      // Anything about a minor is urgent: the alert rings through, and says a decision is waiting.
      const urgent = entry.reason === 'minor' || entry.reason === 'age';
      const body =
        entry.reason === 'age'
          ? 'Une personne a écrit avoir moins de 18 ans : elle est exclue automatiquement. À vérifier sur la page de modération.'
          : entry.reason === 'minor'
            ? `URGENT. Signalement « mineur ou mise en danger »${entry.held ? ' : la personne est suspendue en attendant ta décision' : ''}. À traiter sur la page de modération.`
            : `Nouveau signalement (${entry.reason})${entry.banned ? ' : personne suspendue' : ''}. Le détail est sur la page de modération.`;
      fetch(config.reportAlertUrl, {
        method: 'POST',
        headers: {
          'content-type': 'text/plain; charset=utf-8',
          title: urgent ? 'Somewho : mineur' : 'Somewho',
          tags: urgent ? 'rotating_light' : 'warning',
          ...(urgent ? { priority: 'urgent' } : {}),
        },
        body,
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
          const entry = JSON.parse(line);
          const id = reportId(entry);
          // What the moderator decided, and whether the person is kept out right now.
          reports.push({ ...entry, id, decision: decisions.get(id) ?? null, outUntil: bannedUntil(entry.reported), outWhy: banReason(entry.reported) });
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
   * Record a report. Returns until when the reported person is now kept out because of it, or 0:
   * several reporters over the threshold, or a single report about a minor (held for review).
   */
  function report({ reporter, reported, reportedIp, reportedCountry, reportedName, reason, transcript }) {
    const now = Date.now();
    block(reporter, reported);

    let byReporter = strikes.get(reported);
    if (!byReporter) strikes.set(reported, (byReporter = new Map()));
    byReporter.set(reporter, now);
    for (const [who, at] of byReporter) if (now - at > config.reportWindowMs) byReporter.delete(who);

    const banned = byReporter.size >= config.reportBanThreshold;
    const count = banned ? config.reportBanThreshold : byReporter.size;
    if (banned) {
      setBan(reported, now + config.banMs, 'reports');
      // IPs are shared (mobile carriers, offices): keep that part of the ban short.
      if (reportedIp) setBan(reportedIp, now + Math.min(config.banMs, 3600_000), 'reports');
      strikes.delete(reported);
    }
    // One report about a minor is enough to take the person out until the moderator has looked.
    // So that nobody can empty the app with false reports, each reporter can do this a few times a day.
    let held = false;
    if (reason === 'minor') {
      const mine = (holds.get(reporter) ?? []).filter((at) => now - at < config.reportWindowMs);
      if (mine.length < minorHoldsPerReporter) {
        held = true;
        mine.push(now);
        setBan(reported, now + minorHoldMs, 'review');
      }
      holds.set(reporter, mine);
    }
    saveState();

    persist({
      id: crypto.randomBytes(8).toString('hex'),
      at: new Date(now).toISOString(),
      reason,
      reporter,
      reported,
      reportedCountry,
      reportedName,
      strikes: count,
      banned,
      held,
      transcript,
    });
    return banned || held ? bannedUntil(reported) : 0;
  }

  /**
   * Someone wrote that they are under 18: they are kept out, and the moderator is shown the one
   * message that says so (nothing else from the chat), to lift it if the server misread.
   */
  function minorStated({ device, country, name, message }) {
    const now = Date.now();
    setBan(device, now + minorBanMs, 'age');
    saveState();
    persist({
      id: crypto.randomBytes(8).toString('hex'),
      at: new Date(now).toISOString(),
      reason: 'age',
      reporter: 'server',
      reported: device,
      reportedCountry: country,
      reportedName: name,
      strikes: 0,
      banned: true,
      held: false,
      transcript: [{ from: 'reported', m: message }],
    });
    return bannedUntil(device);
  }

  /**
   * The moderator's decision on a report: 'ban' keeps the reported person out for good, 'lift'
   * closes the report and lets them back in. Returns the device concerned and until when it is out.
   */
  function decide(id, action) {
    if (action !== 'ban' && action !== 'lift') return null;
    const entry = listReports(Infinity).find((r) => r.id === id);
    if (!entry || entry.reported === undefined) return null;
    if (action === 'ban') {
      bans.set(entry.reported, Date.now() + FOR_GOOD_MS);
      reasons.set(entry.reported, 'mod');
    } else {
      unban(entry.reported);
      strikes.delete(entry.reported);
    }
    decisions.set(id, { action, at: new Date().toISOString() });
    saveState();
    return { device: entry.reported, until: bannedUntil(entry.reported) };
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
      if (kept.length !== lines.length) {
        fs.writeFileSync(file, kept.length ? kept.join('\n') + '\n' : '');
        // A decision is forgotten with its report.
        const ids = new Set(kept.map((line) => reportId(JSON.parse(line))));
        for (const id of decisions.keys()) if (!ids.has(id)) decisions.delete(id);
        saveState();
      }
      return lines.length - kept.length;
    } catch (err) {
      log.error('[report] could not purge the report log:', err.message);
      return 0;
    }
  }

  function sweep() {
    const now = Date.now();
    for (const [k, t] of bans) if (t <= now) unban(k);
    for (const [k, list] of holds) if (!list.some((at) => now - at < config.reportWindowMs)) holds.delete(k);
    for (const [k, t] of blocks) if (t <= now) blocks.delete(k);
    for (const [k, m] of strikes) {
      for (const [who, at] of m) if (now - at > config.reportWindowMs) m.delete(who);
      if (m.size === 0) strikes.delete(k);
    }
  }

  return { bannedUntil, banReason, isBlocked, block, report, minorStated, decide, sweep, purgeReports, listReports };
}
