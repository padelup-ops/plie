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
  /** A reporter and the person they reported are kept apart for this long (a year by default). */
  blockMs: num('BLOCK_HOURS', 8760) * 3600_000,
  /** Don't hand someone straight back to the person they just left. */
  rematchCooldownMs: 15_000,
  /**
   * How long someone who left the app keeps their place in a chat or in the queue.
   * Meanwhile their messages are held for them and they get a notification for each one.
   */
  awayMs: num('AWAY_MINUTES', 10) * 60_000,
  /** Someone whose connection drops without warning (and who cannot be notified) keeps their place this long. */
  reconnectMs: num('RECONNECT_SECONDS', 45) * 1000,
  /** The others are told someone is away only after this long, so a brief network blip goes unnoticed. */
  awayNoticeMs: num('AWAY_NOTICE_SECONDS', 8) * 1000,
  /** Apple push notifications: the .p8 key contents, its key id, the developer team id and the app's bundle id. */
  apns: {
    key: process.env.APNS_KEY || '',
    keyId: process.env.APNS_KEY_ID || '',
    teamId: process.env.APNS_TEAM_ID || '',
    topic: process.env.APNS_TOPIC || 'com.padelup.somewho',
    host: process.env.APNS_HOST || '',
    logFile: process.env.PUSH_LOG || '',
  },
  /** Reports older than this are deleted from the report log. The privacy page states this figure. */
  reportRetentionDays: num('REPORT_RETENTION_DAYS', 90),
  /** Optional Discord/Slack-style webhook that receives each report. */
  reportWebhookUrl: process.env.REPORT_WEBHOOK_URL || '',
  /**
   * Optional address that is sent one line of plain text for each report, without any message
   * from the chat (an ntfy topic, for instance), so the moderator is told on their phone.
   */
  reportAlertUrl: process.env.REPORT_ALERT_URL || '',
  /** Opens the moderation page at /moderation?key=…; without it the page does not exist. */
  adminKey: process.env.ADMIN_KEY || '',
  dataDir: process.env.DATA_DIR || './data',
  contactEmail: process.env.CONTACT_EMAIL || '',
  /**
   * Salt for hashing device ids and IPs. Set HASH_SALT in production so bans
   * survive a restart; without it a fresh salt is drawn at each boot.
   */
  hashSalt: process.env.HASH_SALT || crypto.randomBytes(16).toString('hex'),
  hasStableSalt: Boolean(process.env.HASH_SALT),
};
