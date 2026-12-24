import crypto from 'node:crypto';

const num = (name, fallback) => {
  const v = Number(process.env[name]);
  return Number.isFinite(v) && v > 0 ? v : fallback;
};

export const config = {
  port: num('PORT', 8787),
  /**
   * Hard cap on simultaneous sockets; beyond it new clients get "full". The load test (tools/load.js)
   * held this many people chatting on one processor core with room to spare; it was not run higher.
   */
  maxConnections: num('MAX_CONNECTIONS', 20000),
  /**
   * Simultaneous sockets allowed from one IP address. Phone networks, schools and offices put many
   * people behind one address, so this cannot be very low.
   */
  maxPerIp: num('MAX_PER_IP', 20),
  maxMessageLength: 1000,
  /** Links are refused by default: they are the main vector for spam and scams. */
  allowLinks: process.env.ALLOW_LINKS === '1',
  /** Distinct reporters within the window that trigger an automatic ban. */
  reportBanThreshold: num('REPORT_BAN_THRESHOLD', 3),
  reportWindowMs: num('REPORT_WINDOW_HOURS', 24) * 3600_000,
  banMs: num('BAN_HOURS', 24) * 3600_000,
  /**
   * Child safety (see safety.js and moderation.js). One report "minor or danger to a minor" takes the
   * reported person out until the moderator decides, this long at most; each reporter can do so a few
   * times a day. Someone who writes that they are under 18 is kept out for `minorBanMs`.
   */
  minorHoldMs: num('MINOR_HOLD_HOURS', 72) * 3600_000,
  minorHoldsPerReporter: num('MINOR_HOLDS_PER_REPORTER', 2),
  minorBanMs: num('MINOR_BAN_DAYS', 365) * 24 * 3600_000,
  /** A reporter and the person they reported are kept apart for this long (a year by default). */
  blockMs: num('BLOCK_HOURS', 8760) * 3600_000,
  /** Don't hand someone straight back to the person they just left. */
  rematchCooldownMs: 15_000,
  /**
   * Before a chat opens, everyone found for each other is shown the others' cards and has this long
   * to accept or pass. Longer when one of them is out of the app and has to be called back by a notification.
   */
  proposalMs: num('PROPOSAL_SECONDS', 30) * 1000,
  proposalAwayMs: num('PROPOSAL_AWAY_SECONDS', 30) * 1000,
  /**
   * Two people are not shown to each other again for this long once one of them passed: `passQuietMs`
   * while fewer than `quietBelow` people are here (there are too few to keep them apart for long).
   */
  passMs: num('PASS_MINUTES', 30) * 60_000,
  passQuietMs: num('PASS_QUIET_MINUTES', 5) * 60_000,
  quietBelow: num('QUIET_BELOW', 20),
  /**
   * Someone who has waited this long in the lounge of a language is also put together with the people
   * waiting in the whole world, for the same group size. 0 keeps the lounges apart.
   */
  widenMs: num('WIDEN_SECONDS', 20) * 1000,
  /**
   * How long someone who left the app keeps their place in a chat or in the queue.
   * Meanwhile their messages are held for them and they get a notification for each one.
   */
  awayMs: num('AWAY_MINUTES', 10) * 60_000,
  /** Someone whose connection drops without warning (and who cannot be notified) keeps their place this long. */
  reconnectMs: num('RECONNECT_SECONDS', 45) * 1000,
  /** The others are told someone is away only after this long, so a brief network blip goes unnoticed. */
  awayNoticeMs: num('AWAY_NOTICE_SECONDS', 8) * 1000,
  /**
   * Somewho Plus, the paid options (see plus.js): the app the purchases come from, the product ids of
   * the subscriptions and of the passes with how long each pass lasts, and what the options give.
   */
  plus: {
    // Two App Store records carry the app (com.padelup.somewhoapp, and com.padelup.somewho before it):
    // a purchase from either is accepted, each with its own product ids.
    bundleIds: (process.env.PLUS_BUNDLE_ID || 'com.padelup.somewhoapp,com.padelup.somewho').split(',').filter(Boolean),
    subscriptions: (process.env.PLUS_SUBSCRIPTIONS || 'com.padelup.somewhoapp.plus.monthly,com.padelup.somewho.plus.monthly').split(',').filter(Boolean),
    passes: Object.fromEntries(
      (process.env.PLUS_PASS || 'com.padelup.somewhoapp.plus.pass24,com.padelup.somewho.plus.pass24')
        .split(',')
        .filter(Boolean)
        .map((id) => [id, num('PLUS_PASS_HOURS', 24) * 3600_000]),
    ),
    /** Fingerprints (SHA-256) of the roots that may sign a purchase: Apple's, unless a test says otherwise. */
    roots: (process.env.PLUS_ROOTS || '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179').toLowerCase().split(',').filter(Boolean),
    /** Devices that may use the same purchase (the iPhone and iPad of one person). */
    maxDevices: num('PLUS_MAX_DEVICES', 3),
    /** How long a place is kept for someone with the options who left the app. */
    awayMs: num('PLUS_AWAY_MINUTES', 60) * 60_000,
    /** How long after a one-to-one chat the two people can still ask to find each other again. */
    againMs: num('PLUS_AGAIN_MINUTES', 30) * 60_000,
  },
  /**
   * Apple push notifications: the .p8 key contents, its key id, the developer team id and the bundle ids
   * of the app (APNS_TOPIC, separated by commas: the first is tried first, see push.js).
   */
  apns: {
    key: process.env.APNS_KEY || '',
    keyId: process.env.APNS_KEY_ID || '',
    teamId: process.env.APNS_TEAM_ID || '',
    topics: [...new Set([...(process.env.APNS_TOPIC || '').split(','), 'com.padelup.somewhoapp', 'com.padelup.somewho'].filter(Boolean))],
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
