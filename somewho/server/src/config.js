import crypto from 'node:crypto';

const num = (name, fallback) => {
  const v = Number(process.env[name]);
  return Number.isFinite(v) && v > 0 ? v : fallback;
};

export const config = {
  port: num('PORT', 8787),
  /** Hard cap on simultaneous sockets; beyond it new clients get "full". */
  maxConnections: num('MAX_CONNECTIONS', 5000),
  /** Simultaneous sockets allowed from one IP address. */
  maxPerIp: num('MAX_PER_IP', 6),
  maxMessageLength: 1000,
  /** Links are refused by default: they are the main vector for spam and scams. */
  allowLinks: process.env.ALLOW_LINKS === '1',
  /** Distinct reporters within the window that trigger an automatic ban. */
  reportBanThreshold: num('REPORT_BAN_THRESHOLD', 3),
  reportWindowMs: num('REPORT_WINDOW_HOURS', 24) * 3600_000,
  banMs: num('BAN_HOURS', 24) * 3600_000,
  /** A reporter and the person they reported are kept apart for this long. */
  blockMs: num('BLOCK_HOURS', 72) * 3600_000,
  /** Don't hand someone straight back to the person they just left. */
  rematchCooldownMs: 15_000,
  /** Optional Discord/Slack-style webhook that receives each report. */
  reportWebhookUrl: process.env.REPORT_WEBHOOK_URL || '',
  dataDir: process.env.DATA_DIR || './data',
  contactEmail: process.env.CONTACT_EMAIL || '',
  /**
   * Salt for hashing device ids and IPs. Set HASH_SALT in production so bans
   * survive a restart; without it a fresh salt is drawn at each boot.
   */
  hashSalt: process.env.HASH_SALT || crypto.randomBytes(16).toString('hex'),
  hasStableSalt: Boolean(process.env.HASH_SALT),
};
