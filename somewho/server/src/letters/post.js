import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { FOR_GOOD_MS } from '../moderation.js';
import { arrivalNotification, LANGUAGES } from '../push.js';

/** "Author" of the welcome letter every new mailbox starts with. The app writes its text. */
export const TEAM = 'team';
export const REPORT_REASONS = new Set(['harassment', 'sexual', 'spam', 'minor', 'distress', 'other']);
const PUSH_TOKEN = /^[0-9a-f]{64,200}$/i;
const DAY = 24 * 3600_000;

const SCHEMA = `
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
CREATE TABLE IF NOT EXISTS users (
  device TEXT PRIMARY KEY,
  lang TEXT NOT NULL DEFAULT 'en',
  country TEXT,
  push TEXT,
  push_sandbox INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  seen_at INTEGER NOT NULL,
  owed INTEGER NOT NULL DEFAULT 0,
  waiting_since INTEGER,
  day_start INTEGER NOT NULL DEFAULT 0,
  day_count INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS letters (
  id TEXT PRIMARY KEY,
  author TEXT NOT NULL,
  author_country TEXT,
  lang TEXT,
  body TEXT NOT NULL,
  shareable INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  recipient TEXT,
  recipient_country TEXT,
  delivered_at INTEGER,
  opened_at INTEGER,
  reply TEXT,
  replied_at INTEGER,
  reply_seen_at INTEGER,
  reported_at INTEGER,
  reply_reported_at INTEGER,
  author_hidden INTEGER NOT NULL DEFAULT 0,
  recipient_hidden INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS letters_author ON letters (author);
CREATE INDEX IF NOT EXISTS letters_recipient ON letters (recipient);
CREATE INDEX IF NOT EXISTS letters_waiting ON letters (created_at) WHERE recipient IS NULL;
CREATE TABLE IF NOT EXISTS blocks (a TEXT NOT NULL, b TEXT NOT NULL, until INTEGER NOT NULL, PRIMARY KEY (a, b));
CREATE TABLE IF NOT EXISTS bans (device TEXT PRIMARY KEY, until INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS strikes (reported TEXT NOT NULL, reporter TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (reported, reporter));
CREATE TABLE IF NOT EXISTS reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at INTEGER NOT NULL,
  kind TEXT NOT NULL,
  reason TEXT NOT NULL,
  reporter TEXT NOT NULL,
  reported TEXT NOT NULL,
  reported_country TEXT,
  letter TEXT NOT NULL,
  reply TEXT,
  strikes INTEGER NOT NULL,
  banned INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS counters (name TEXT PRIMARY KEY, value INTEGER NOT NULL);
`;

/**
 * The post office: mailboxes, letters, and who gets which.
 *
 * A letter goes to exactly one stranger, who may answer it once. Whoever sends a letter is
 * owed one in return: the next letter that arrives from someone else is theirs.
 * Nobody is identified by anything but a hash of the random id their app drew at install.
 */
export function createPostOffice({ config, filter, pusher, log = console, now = () => Date.now() }) {
  fs.mkdirSync(config.dataDir, { recursive: true });
  const db = new DatabaseSync(path.join(config.dataDir, 'letters.db'));
  db.exec(SCHEMA);

  const q = (sql) => db.prepare(sql);
  const sql = {
    user: q('SELECT * FROM users WHERE device = ?'),
    addUser: q('INSERT INTO users (device, lang, country, created_at, seen_at) VALUES (?, ?, ?, ?, ?)'),
    seen: q('UPDATE users SET lang = ?, country = COALESCE(?, country), seen_at = ? WHERE device = ?'),
    setPush: q('UPDATE users SET push = ?, push_sandbox = 0 WHERE device = ?'),
    pushSandbox: q('UPDATE users SET push_sandbox = 1 WHERE device = ? AND push = ?'),
    dropPush: q('UPDATE users SET push = NULL WHERE device = ? AND push = ?'),
    owe: q('UPDATE users SET owed = ?, waiting_since = ? WHERE device = ?'),
    count: q('UPDATE users SET day_start = ?, day_count = ? WHERE device = ?'),
    waitingUsers: q('SELECT device, lang, country, owed FROM users WHERE owed > 0 ORDER BY waiting_since ASC'),
    letter: q('SELECT * FROM letters WHERE id = ?'),
    addLetter: q('INSERT INTO letters (id, author, author_country, lang, body, shareable, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)'),
    addWelcome: q(
      "INSERT INTO letters (id, author, body, created_at, recipient, delivered_at) VALUES (?, 'team', '', ?, ?, ?)",
    ),
    waitingOf: q('SELECT COUNT(*) AS n FROM letters WHERE author = ? AND recipient IS NULL'),
    candidates: q(
      `SELECT id, author, author_country, body FROM letters
       WHERE recipient IS NULL AND author != ?
       ORDER BY (lang = ? OR created_at < ?) DESC, created_at ASC LIMIT 60`,
    ),
    assign: q('UPDATE letters SET recipient = ?, recipient_country = ?, delivered_at = ? WHERE id = ? AND recipient IS NULL'),
    received: q(
      `SELECT * FROM letters WHERE recipient = ? AND recipient_hidden = 0 AND reported_at IS NULL
       ORDER BY delivered_at DESC LIMIT 200`,
    ),
    sent: q('SELECT * FROM letters WHERE author = ? AND author_hidden = 0 ORDER BY created_at DESC LIMIT 200'),
    unread: q(
      `SELECT
         (SELECT COUNT(*) FROM letters WHERE recipient = ?1 AND opened_at IS NULL AND recipient_hidden = 0 AND reported_at IS NULL)
       + (SELECT COUNT(*) FROM letters WHERE author = ?1 AND reply IS NOT NULL AND reply_seen_at IS NULL
            AND reply_reported_at IS NULL AND author_hidden = 0) AS n`,
    ),
    open: q('UPDATE letters SET opened_at = ? WHERE id = ? AND recipient = ? AND opened_at IS NULL'),
    seeReply: q('UPDATE letters SET reply_seen_at = ? WHERE id = ? AND author = ? AND reply IS NOT NULL AND reply_seen_at IS NULL'),
    reply: q('UPDATE letters SET reply = ?, replied_at = ?, opened_at = COALESCE(opened_at, ?) WHERE id = ?'),
    markReported: q('UPDATE letters SET reported_at = ? WHERE id = ?'),
    markReplyReported: q('UPDATE letters SET reply_reported_at = ? WHERE id = ?'),
    hideForAuthor: q('UPDATE letters SET author_hidden = 1 WHERE id = ?'),
    hideForRecipient: q('UPDATE letters SET recipient_hidden = 1 WHERE id = ?'),
    deleteLetter: q('DELETE FROM letters WHERE id = ?'),
    deleteWaitingOf: q('DELETE FROM letters WHERE author = ? AND recipient IS NULL'),
    deleteWrittenBy: q('DELETE FROM letters WHERE author = ?'),
    forgetReader: q(
      'UPDATE letters SET reply = NULL, replied_at = NULL, recipient_hidden = 1 WHERE recipient = ?',
    ),
    deleteWelcome: q("DELETE FROM letters WHERE recipient = ? AND author = 'team'"),
    deleteUser: q('DELETE FROM users WHERE device = ?'),
    block: q('INSERT OR REPLACE INTO blocks (a, b, until) VALUES (?, ?, ?)'),
    blocked: q('SELECT 1 FROM blocks WHERE a = ? AND b = ? AND until > ?'),
    ban: q('INSERT OR REPLACE INTO bans (device, until) VALUES (?, ?)'),
    banned: q('SELECT until FROM bans WHERE device = ? AND until > ?'),
    strike: q('INSERT OR REPLACE INTO strikes (reported, reporter, at) VALUES (?, ?, ?)'),
    strikes: q('SELECT COUNT(*) AS n FROM strikes WHERE reported = ? AND at > ?'),
    clearStrikes: q('DELETE FROM strikes WHERE reported = ?'),
    addReport: q(
      `INSERT INTO reports (at, kind, reason, reporter, reported, reported_country, letter, reply, strikes, banned)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ),
    reports: q('SELECT * FROM reports ORDER BY at DESC LIMIT ?'),
    bump: q('INSERT INTO counters (name, value) VALUES (?, 1) ON CONFLICT (name) DO UPDATE SET value = value + 1'),
    counter: q('SELECT value FROM counters WHERE name = ?'),
    waitingLetters: q('SELECT COUNT(*) AS n FROM letters WHERE recipient IS NULL'),
    purgeLetters: q('DELETE FROM letters WHERE created_at < ?'),
    purgeReports: q('DELETE FROM reports WHERE at < ?'),
    purgeBlocks: q('DELETE FROM blocks WHERE until < ?'),
    purgeBans: q('DELETE FROM bans WHERE until < ?'),
    purgeStrikes: q('DELETE FROM strikes WHERE at < ?'),
    purgeUsers: q(
      `DELETE FROM users WHERE seen_at < ? AND owed = 0
       AND NOT EXISTS (SELECT 1 FROM letters WHERE author = users.device OR recipient = users.device)`,
    ),
  };

  const hash = (value) => crypto.createHmac('sha256', config.hashSalt).update(String(value)).digest('hex').slice(0, 32);
  const newId = () => crypto.randomBytes(9).toString('base64url');
  const pair = (a, b) => (a < b ? [a, b] : [b, a]);
  const isBlocked = (a, b) => Boolean(sql.blocked.get(...pair(a, b), now()));
  const bannedUntil = (device) => sql.banned.get(device, now())?.until ?? 0;

  // ---------------------------------------------------------------- notifications

  function notify(device, kind, letter, text, country) {
    if (!pusher.enabled) return;
    const user = sql.user.get(device);
    if (!user?.push) return;
    const token = { value: user.push, sandbox: Boolean(user.push_sandbox) };
    const payload = arrivalNotification({
      kind,
      lang: user.lang,
      country,
      text,
      badge: sql.unread.get(device).n,
      id: letter,
    });
    pusher
      .send(token, payload, {})
      .then((result) => {
        if (result.gone) sql.dropPush.run(device, token.value);
        else if (token.sandbox && !user.push_sandbox) sql.pushSandbox.run(device, token.value);
      })
      .catch((err) => log.error('[push] failed:', err.message));
  }

  // ---------------------------------------------------------------- delivery

  /** The letter this person should get next, or undefined. */
  function pick(user) {
    const t = now();
    for (const letter of sql.candidates.all(user.device, user.lang, t - config.anyLanguageAfterMs)) {
      if (isBlocked(letter.author, user.device)) continue;
      if (bannedUntil(letter.author)) continue;
      return letter;
    }
    return undefined;
  }

  /** Hand waiting letters to the people who are owed one, those who have waited longest first. */
  function deliver() {
    let delivered = 0;
    for (const user of sql.waitingUsers.all()) {
      let owed = user.owed;
      while (owed > 0) {
        const letter = pick(user);
        if (!letter) break;
        const t = now();
        if (sql.assign.run(user.device, user.country, t, letter.id).changes === 0) continue;
        owed -= 1;
        delivered += 1;
        sql.bump.run('delivered');
        sql.owe.run(owed, owed > 0 ? t : null, user.device);
        notify(user.device, 'letter', letter.id, letter.body, letter.author_country);
      }
    }
    return delivered;
  }

  /** One more letter is owed to this person. */
  function owe(device) {
    const user = sql.user.get(device);
    if (!user) return;
    sql.owe.run(user.owed + 1, user.waiting_since ?? now(), device);
  }

  // ---------------------------------------------------------------- mailboxes

  /**
   * Called for every request: finds the mailbox of this app, opening one on first contact.
   * A new mailbox holds a welcome letter from the team.
   * @returns the device hash that names the mailbox from here on
   */
  function visit(deviceId, { country = null, lang = 'en' } = {}) {
    const device = hash(`d:${deviceId}`);
    const language = LANGUAGES.includes(lang) ? lang : 'en';
    const t = now();
    if (sql.user.get(device)) {
      sql.seen.run(language, country, t, device);
    } else {
      sql.addUser.run(device, language, country, t, t);
      sql.addWelcome.run(newId(), t, device, t);
    }
    return device;
  }

  /** `token` is the address Apple gave the phone for notifications, or null to stop them. */
  function setPush(device, token) {
    if (token === null) sql.setPush.run(null, device);
    else if (typeof token === 'string' && PUSH_TOKEN.test(token)) {
      if (sql.user.get(device)?.push !== token) sql.setPush.run(token, device);
    }
  }

  /** Everything the app shows: letters received, letters sent, and whether one is on its way. */
  function box(device) {
    const user = sql.user.get(device);
    const received = sql.received.all(device).map((l) => ({
      id: l.id,
      team: l.author === TEAM,
      country: l.author_country,
      text: l.body,
      at: l.delivered_at,
      opened: l.opened_at !== null,
      share: l.shareable === 1,
      reply: l.reply === null ? null : { text: l.reply, at: l.replied_at },
    }));
    const sent = sql.sent.all(device).map((l) => {
      const reply = l.reply !== null && l.reply_reported_at === null;
      return {
        id: l.id,
        text: l.body,
        at: l.created_at,
        state: l.recipient === null ? 'waiting' : reply ? 'replied' : l.opened_at !== null ? 'opened' : 'delivered',
        share: l.shareable === 1,
        country: l.recipient === null ? null : l.recipient_country,
        reply: reply ? { text: l.reply, at: l.replied_at, seen: l.reply_seen_at !== null } : null,
      };
    });
    return {
      received,
      sent,
      owed: user?.owed ?? 0,
      banned: bannedUntil(device),
      limits: { letter: config.maxLetter, reply: config.maxReply, min: config.minLetter },
    };
  }

  const clean = (text) => (typeof text === 'string' ? text.replace(/\r\n?/g, '\n').replace(/\n{3,}/g, '\n\n').trim() : '');

  /**
   * Post a letter. It waits for a reader, and its writer is owed the next letter that comes in.
   * With `share`, the writer lets the person who receives it show it to others.
   * @returns {{ok: true, id: string} | {error: string, until?: number}}
   */
  function send(device, raw, { share = false } = {}) {
    const until = bannedUntil(device);
    if (until) return { error: 'banned', until };
    const text = clean(raw);
    if (text.length < config.minLetter) return { error: 'short' };
    if (text.length > config.maxLetter) return { error: 'long' };
    const refused = filter(text);
    if (refused) return { error: refused };

    const user = sql.user.get(device);
    const t = now();
    const today = t - user.day_start < DAY ? user.day_count : 0;
    if (today >= config.lettersPerDay) return { error: 'rate' };
    if (sql.waitingOf.get(device).n >= config.maxWaiting) return { error: 'waiting' };

    const id = newId();
    sql.addLetter.run(id, device, user.country, user.lang, text, share ? 1 : 0, t);
    sql.count.run(today === 0 ? t : user.day_start, today + 1, device);
    owe(device);
    deliver();
    return { ok: true, id };
  }

  /** The reader opens a letter, or the writer looks at the reply to theirs. */
  function open(device, id) {
    const t = now();
    const changed = sql.open.run(t, id, device).changes + sql.seeReply.run(t, id, device).changes;
    return { ok: changed > 0 };
  }

  /** The one reply a letter can get, from the person it was delivered to. */
  function reply(device, id, raw) {
    const until = bannedUntil(device);
    if (until) return { error: 'banned', until };
    const letter = sql.letter.get(id);
    if (!letter || letter.recipient !== device || letter.author === TEAM || letter.reported_at !== null) {
      return { error: 'gone' };
    }
    // A letter taken out of the mailbox, or whose writer was blocked, can no longer be answered.
    if (letter.recipient_hidden || isBlocked(letter.author, device)) return { error: 'gone' };
    if (letter.reply !== null) return { error: 'replied' };
    const text = clean(raw);
    if (text.length < 1) return { error: 'short' };
    if (text.length > config.maxReply) return { error: 'long' };
    const refused = filter(text);
    if (refused) return { error: refused };
    const t = now();
    sql.reply.run(text, t, t, id);
    if (!isBlocked(letter.author, device)) notify(letter.author, 'reply', id, text, letter.recipient_country);
    return { ok: true };
  }

  function alert(entry) {
    const post = (url, headers, body) =>
      fetch(url, { method: 'POST', headers, body }).catch((err) => log.error('[report] alert failed:', err.message));
    if (config.reportWebhookUrl) {
      const content =
        `**Signalement Somewho, lettres** — ${entry.kind === 'reply' ? 'réponse' : 'lettre'}, motif : ${entry.reason}\n` +
        `Signalé : \`${entry.reported.slice(0, 12)}\` (${entry.reported_country ?? '??'}) · ` +
        `${entry.strikes} signalement(s) / ${config.reportBanThreshold}${entry.banned ? ' · **suspendu**' : ''}\n` +
        `${(entry.kind === 'reply' ? entry.reply : entry.letter).slice(0, 1200)}`;
      post(config.reportWebhookUrl, { 'content-type': 'application/json' }, JSON.stringify({ content, text: content }));
    }
    // This one says that a report came in, never what was written.
    if (config.reportAlertUrl) {
      post(
        config.reportAlertUrl,
        { 'content-type': 'text/plain; charset=utf-8', title: 'Somewho', tags: 'warning' },
        `Nouveau signalement d’une lettre (${entry.reason})${entry.banned ? ' : personne suspendue' : ''}. Le détail est sur la page de modération.`,
      );
    }
  }

  /**
   * The reader reports a letter, or the writer reports the reply they got. What was reported
   * disappears for the person who reported it, and the two never get each other's letters again.
   */
  function report(device, id, reason) {
    if (!REPORT_REASONS.has(reason)) return { error: 'reason' };
    const letter = sql.letter.get(id);
    if (!letter || letter.author === TEAM) return { error: 'gone' };
    const t = now();
    let kind;
    let reported;
    let reportedCountry;
    if (letter.recipient === device && letter.reported_at === null) {
      kind = 'letter';
      reported = letter.author;
      reportedCountry = letter.author_country;
      sql.markReported.run(t, id);
      // The reader came for a letter worth reading: another one is owed to them.
      owe(device);
    } else if (letter.author === device && letter.reply !== null && letter.reply_reported_at === null) {
      kind = 'reply';
      reported = letter.recipient;
      reportedCountry = letter.recipient_country;
      sql.markReplyReported.run(t, id);
    } else {
      return { error: 'gone' };
    }

    sql.block.run(...pair(device, reported), t + config.blockMs);
    sql.strike.run(reported, device, t);
    const strikes = sql.strikes.get(reported, t - config.reportWindowMs).n;
    const banned = strikes >= config.reportBanThreshold;
    if (banned) {
      sql.ban.run(reported, t + config.banMs);
      sql.clearStrikes.run(reported);
      // Letters of theirs that nobody has read yet are withdrawn, and nothing more is owed to them.
      sql.deleteWaitingOf.run(reported);
      sql.owe.run(0, null, reported);
    }
    const entry = { kind, reason, reported, reported_country: reportedCountry, letter: letter.body, reply: letter.reply, strikes, banned };
    sql.addReport.run(t, kind, reason, device, reported, reportedCountry, letter.body, kind === 'reply' ? letter.reply : null, strikes, banned ? 1 : 0);
    alert(entry);
    deliver();
    return { ok: true };
  }

  /**
   * Block the other person of a letter without reporting them: the reader blocks the writer, or the
   * writer blocks whoever replied. The letter leaves the mailbox of the person who blocks and the two
   * never get each other's letters again: this block does not expire. Nothing goes to moderation and nobody is told.
   */
  function block(device, id) {
    const letter = sql.letter.get(id);
    if (!letter || letter.author === TEAM) return { error: 'gone' };
    const t = now();
    if (letter.recipient === device) {
      sql.block.run(...pair(device, letter.author), t + FOR_GOOD_MS);
      sql.hideForRecipient.run(id);
    } else if (letter.author === device && letter.reply !== null) {
      sql.block.run(...pair(device, letter.recipient), t + FOR_GOOD_MS);
      sql.hideForAuthor.run(id);
    } else {
      return { error: 'gone' };
    }
    return { ok: true };
  }

  /** Take a letter out of one's own mailbox. A letter nobody has read yet is withdrawn for good. */
  function remove(device, id) {
    const letter = sql.letter.get(id);
    if (!letter) return { ok: true };
    if (letter.author === device) {
      if (letter.recipient === null) {
        sql.deleteLetter.run(id);
        // It was never delivered: the letter owed in exchange goes with it.
        const user = sql.user.get(device);
        if (user.owed > 0) sql.owe.run(user.owed - 1, user.owed > 1 ? user.waiting_since : null, device);
      } else {
        sql.hideForAuthor.run(id);
      }
      return { ok: true };
    }
    if (letter.recipient === device) {
      sql.hideForRecipient.run(id);
      return { ok: true };
    }
    return { error: 'gone' };
  }

  /** Erase a mailbox: every letter and reply this person wrote, and the mailbox itself. */
  function erase(device) {
    sql.deleteWrittenBy.run(device);
    sql.deleteWelcome.run(device);
    sql.forgetReader.run(device);
    sql.deleteUser.run(device);
    return { ok: true };
  }

  // ---------------------------------------------------------------- housekeeping

  /** Delete what has reached the end of its retention period. */
  function purge() {
    const t = now();
    const letters = sql.purgeLetters.run(t - config.letterRetentionDays * DAY).changes;
    const reports = sql.purgeReports.run(t - config.reportRetentionDays * DAY).changes;
    sql.purgeBlocks.run(t);
    sql.purgeBans.run(t);
    sql.purgeStrikes.run(t - config.reportWindowMs);
    // A mailbox nobody has opened for as long, with nothing left in it, is forgotten too.
    sql.purgeUsers.run(t - config.letterRetentionDays * DAY);
    return { letters, reports };
  }

  const stats = () => ({
    delivered: sql.counter.get('delivered')?.value ?? 0,
    waiting: sql.waitingLetters.get().n,
  });

  const reports = (limit = 200) => sql.reports.all(limit);

  return { visit, setPush, box, send, open, reply, report, block, remove, erase, deliver, purge, stats, reports, close: () => db.close() };
}
