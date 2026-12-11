import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const num = (value, fallback) => {
  const v = Number(value);
  return Number.isFinite(v) && v > 0 ? v : fallback;
};

const DAY = 24 * 3600_000;

/**
 * The salt that device ids and IP addresses are hashed with. It must not change, or every
 * mailbox is lost: unless HASH_SALT is given, one is drawn once and kept in the data folder.
 */
export function stableSalt(dataDir, given = process.env.HASH_SALT) {
  if (given) return given;
  const file = path.join(dataDir, 'salt');
  try {
    const saved = fs.readFileSync(file, 'utf8').trim();
    if (saved) return saved;
  } catch {
    // First start.
  }
  const salt = crypto.randomBytes(24).toString('hex');
  fs.mkdirSync(dataDir, { recursive: true });
  fs.writeFileSync(file, salt, { mode: 0o600 });
  return salt;
}

export function loadConfig(env = process.env) {
  const dataDir = env.DATA_DIR || './data';
  return {
    port: num(env.PORT, 8788),
    dataDir,
    /** Longest letter and longest reply, in characters. */
    maxLetter: 300,
    maxReply: 300,
    /** A letter is more than a hello. */
    minLetter: 20,
    /** Letters one person may send per day, and letters of theirs that may wait for a reader at once. */
    lettersPerDay: num(env.LETTERS_PER_DAY, 10),
    maxWaiting: num(env.MAX_WAITING, 3),
    /** A letter first looks for a reader who uses its language; after this long it goes to anyone. */
    anyLanguageAfterMs: num(env.ANY_LANGUAGE_AFTER_HOURS, 6) * 3600_000,
    /** Letters and their replies are deleted this long after they were written. The privacy page states it. */
    letterRetentionDays: num(env.LETTER_RETENTION_DAYS, 90),
    /** Reports are deleted this long after they were filed. The privacy page states it. */
    reportRetentionDays: num(env.REPORT_RETENTION_DAYS, 90),
    /** Distinct reporters within the window that suspend a writer. */
    reportBanThreshold: num(env.REPORT_BAN_THRESHOLD, 3),
    reportWindowMs: num(env.REPORT_WINDOW_DAYS, 30) * DAY,
    banMs: num(env.BAN_DAYS, 30) * DAY,
    /** A reporter and the person they reported never get each other's letters again for this long. */
    blockMs: num(env.BLOCK_DAYS, 3650) * DAY,
    /** Requests one IP address may make per minute. */
    requestsPerMinute: num(env.REQUESTS_PER_MINUTE, 120),
    allowLinks: env.ALLOW_LINKS === '1',
    apns: {
      key: env.APNS_KEY || '',
      keyId: env.APNS_KEY_ID || '',
      teamId: env.APNS_TEAM_ID || '',
      topic: env.APNS_TOPIC || 'com.padelup.dearwho',
      host: env.APNS_HOST || '',
      logFile: env.PUSH_LOG || '',
    },
    /** Optional Discord/Slack-style webhook that receives each report. */
    reportWebhookUrl: env.REPORT_WEBHOOK_URL || '',
    /** Optional address that is sent one line of plain text per report, without anything that was written (an ntfy topic, for instance). */
    reportAlertUrl: env.REPORT_ALERT_URL || '',
    /** Opens the moderation page at /moderation?key=…; without it the page does not exist. */
    adminKey: env.ADMIN_KEY || '',
    contactEmail: env.CONTACT_EMAIL || '',
    hashSalt: stableSalt(dataDir, env.HASH_SALT),
  };
}
