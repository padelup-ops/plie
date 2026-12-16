import crypto from 'node:crypto';
import fs from 'node:fs';
import http2 from 'node:http2';

const PRODUCTION = 'https://api.push.apple.com';
const SANDBOX = 'https://api.sandbox.push.apple.com';
const TOKEN_TTL_MS = 40 * 60_000; // Apple accepts a provider token for up to an hour

/**
 * Sends notifications to iPhones through Apple's push service (APNs), authenticated
 * with a .p8 key. Without a key, `enabled` is false and `send` does nothing.
 *
 * With `logFile` set, notifications are appended to that file instead of being sent
 * (used by the tests and for local development).
 *
 * `topics` are the bundle ids of the app, when it lives under more than one App Store record:
 * a device token only works with the bundle id of the app that asked for it, and nothing in the
 * token says which, so they are tried in order and the one Apple accepts is remembered.
 */
export function createPusher({ key, keyId, teamId, topic, topics = [topic], host, logFile }, log = console) {
  if (logFile) {
    return {
      enabled: true,
      async send(token, payload, options = {}) {
        fs.appendFileSync(logFile, JSON.stringify({ token, payload, ...options }) + '\n');
        return { ok: true };
      },
      close() {},
    };
  }
  if (!key || !keyId || !teamId) {
    return { enabled: false, async send() { return { ok: false, reason: 'not configured' }; }, close() {} };
  }

  const privateKey = crypto.createPrivateKey(key.replace(/\\n/g, '\n'));
  let jwt = '';
  let jwtAt = 0;
  const sessions = new Map(); // origin -> http2 session

  function providerToken() {
    const now = Date.now();
    if (jwt && now - jwtAt < TOKEN_TTL_MS) return jwt;
    const b64 = (obj) => Buffer.from(JSON.stringify(obj)).toString('base64url');
    const head = `${b64({ alg: 'ES256', kid: keyId })}.${b64({ iss: teamId, iat: Math.floor(now / 1000) })}`;
    const signature = crypto.sign('sha256', Buffer.from(head), { key: privateKey, dsaEncoding: 'ieee-p1363' });
    jwt = `${head}.${signature.toString('base64url')}`;
    jwtAt = now;
    return jwt;
  }

  function connection(origin) {
    let session = sessions.get(origin);
    if (session && !session.closed && !session.destroyed) return session;
    session = http2.connect(origin);
    session.on('error', (err) => log.error('[push] connection error:', err.message));
    session.on('close', () => sessions.get(origin) === session && sessions.delete(origin));
    session.setTimeout(10 * 60_000, () => session.close());
    sessions.set(origin, session);
    return session;
  }

  function post(origin, token, payload, { collapseId, topic } = {}) {
    return new Promise((resolve) => {
      let req;
      try {
        req = connection(origin).request({
          ':method': 'POST',
          ':path': `/3/device/${token}`,
          authorization: `bearer ${providerToken()}`,
          'apns-topic': topic,
          'apns-push-type': 'alert',
          'apns-priority': '10',
          'apns-expiration': String(Math.floor(Date.now() / 1000) + 600),
          ...(collapseId ? { 'apns-collapse-id': collapseId } : {}),
          'content-type': 'application/json',
        });
      } catch (err) {
        return resolve({ ok: false, status: 0, reason: err.message });
      }
      let status = 0;
      let body = '';
      req.setTimeout(10_000, () => req.close());
      req.on('response', (headers) => (status = Number(headers[':status'])));
      req.on('data', (chunk) => (body += chunk));
      req.on('error', (err) => resolve({ ok: false, status: 0, reason: err.message }));
      req.on('close', () => {
        let reason = '';
        try {
          reason = body ? JSON.parse(body).reason : '';
        } catch {
          reason = body.slice(0, 100);
        }
        resolve({ ok: status === 200, status, reason });
      });
      req.end(JSON.stringify(payload));
    });
  }

  return {
    enabled: true,
    /**
     * @param {{value: string, sandbox?: boolean, topic?: string}} token device token; `sandbox` and `topic` are remembered once discovered
     * @returns {Promise<{ok: boolean, status?: number, reason?: string, gone?: boolean}>} `gone` when the token is dead
     */
    async send(token, payload, options) {
      // A token from a development build is only known to the sandbox service.
      const origins = host ? [host] : token.sandbox ? [SANDBOX] : [PRODUCTION, SANDBOX];
      const order = token.topic ? [token.topic, ...topics.filter((t) => t !== token.topic)] : topics;
      let result;
      for (const origin of origins) {
        for (const topic of order) {
          result = await post(origin, token.value, payload, { ...options, topic });
          if (result.ok) token.topic = topic;
          // A token given to the app under its other bundle id: the next one is tried.
          if (!(result.status === 400 && result.reason === 'DeviceTokenNotForTopic')) break;
        }
        if (result.ok && origin === SANDBOX && !host) token.sandbox = true;
        if (result.ok || !(result.status === 400 && result.reason === 'BadDeviceToken')) break;
      }
      if (!result.ok) {
        result.gone = result.status === 410 || result.reason === 'BadDeviceToken' || result.reason === 'Unregistered';
        log.error(`[push] refused (${result.status} ${result.reason})`);
      }
      return result;
    },
    close() {
      for (const session of sessions.values()) session.close();
    },
  };
}

/**
 * Notification texts, in the languages of the app (app/src/locales).
 * `stranger` titles a message in a pair, `member` (when it differs) a numbered person in a group.
 */
const TEXT = {
  fr: { stranger: 'Inconnu', ready: 'Ta discussion est prête', readyBody: 'Reviens dire bonjour avant que les autres ne partent.' },
  en: { stranger: 'Stranger', ready: 'Your chat is ready', readyBody: 'Come back and say hi before the others leave.' },
  es: { stranger: 'Desconocido', ready: 'Tu chat está listo', readyBody: 'Vuelve a saludar antes de que los demás se vayan.' },
  pt: { stranger: 'Desconhecido', ready: 'Sua conversa está pronta', readyBody: 'Volte para dizer oi antes que os outros saiam.' },
  de: { stranger: 'Dein Gegenüber', member: 'Person', ready: 'Dein Chat ist bereit', readyBody: 'Komm zurück und sag Hallo, bevor die anderen gehen.' },
  it: { stranger: 'Sconosciuto', ready: 'La tua chat è pronta', readyBody: 'Torna a salutare prima che gli altri se ne vadano.' },
  ru: { stranger: 'Собеседник', member: 'Незнакомец', ready: 'Чат готов', readyBody: 'Вернись и поздоровайся, пока остальные не ушли.' },
  ar: { stranger: 'شخص غريب', member: 'غريب', ready: 'محادثتك جاهزة', readyBody: 'عُد وألقِ التحية قبل أن يغادر الآخرون.' },
  hi: { stranger: 'अजनबी', ready: 'आपकी चैट तैयार है', readyBody: 'दूसरों के जाने से पहले वापस आकर नमस्ते कहें।' },
  zh: { stranger: '陌生人', ready: '聊天已准备好', readyBody: '趁大家还没离开，回来打个招呼吧。' },
  ja: { stranger: 'チャット相手', member: 'メンバー', ready: 'チャットの準備ができました', readyBody: 'みんなが退出する前に、戻ってあいさつしましょう。' },
  ko: { stranger: '낯선 사람', member: '참가자', ready: '대화가 준비됐어요', readyBody: '다른 사람들이 떠나기 전에 돌아와 인사해 보세요.' },
  id: { stranger: 'Lawan bicara', member: 'Orang', ready: 'Obrolanmu sudah siap', readyBody: 'Kembali dan sapa sebelum yang lain pergi.' },
  tr: { stranger: 'Yabancı', ready: 'Sohbetin hazır', readyBody: 'Diğerleri ayrılmadan geri dön ve merhaba de.' },
};

/** The languages a client may ask for; anything else is served in English. */
export const LANGUAGES = Object.keys(TEXT);

const clip = (text, max) => (text.length > max ? `${text.slice(0, max - 1)}…` : text);

/** The notification for a message received while away, under the name on the sender's card. */
export function messageNotification({ lang, from, name, group, text, badge, appName }) {
  const t = TEXT[lang] ?? TEXT.en;
  return {
    aps: {
      alert: { title: name || (group ? `${t.member ?? t.stranger} ${from}` : t.stranger), body: clip(text, 140) },
      sound: 'default',
      badge,
      'thread-id': 'chat',
    },
    app: appName,
  };
}

/** The notification sent when a group fills up while the person is away. */
export function readyNotification({ lang, appName }) {
  const t = TEXT[lang] ?? TEXT.en;
  return { aps: { alert: { title: t.ready, body: t.readyBody }, sound: 'default', 'thread-id': 'chat' }, app: appName };
}

/** Titles of the notifications about letters, in the same languages. */
const LETTER_TEXT = {
  fr: { letter: 'Une lettre est arrivée', reply: 'Quelqu’un a répondu à ta lettre' },
  en: { letter: 'A letter has arrived', reply: 'Someone replied to your letter' },
  es: { letter: 'Ha llegado una carta', reply: 'Alguien respondió a tu carta' },
  pt: { letter: 'Chegou uma carta', reply: 'Alguém respondeu à sua carta' },
  de: { letter: 'Ein Brief ist angekommen', reply: 'Jemand hat auf deinen Brief geantwortet' },
  it: { letter: 'È arrivata una lettera', reply: 'Qualcuno ha risposto alla tua lettera' },
  ru: { letter: 'Вам пришло письмо', reply: 'На ваше письмо ответили' },
  ar: { letter: 'وصلتك رسالة', reply: 'ردّ أحدهم على رسالتك' },
  hi: { letter: 'एक चिट्ठी आई है', reply: 'किसी ने आपकी चिट्ठी का जवाब दिया' },
  zh: { letter: '你收到了一封信', reply: '有人回复了你的信' },
  ja: { letter: '手紙が届きました', reply: 'あなたの手紙に返事が届きました' },
  ko: { letter: '편지가 도착했어요', reply: '누군가 내 편지에 답장했어요' },
  id: { letter: 'Ada surat untukmu', reply: 'Seseorang membalas suratmu' },
  tr: { letter: 'Bir mektup geldi', reply: 'Biri mektubuna cevap yazdı' },
};

const flag = (code) =>
  code && /^[A-Z]{2}$/.test(code) ? `${String.fromCodePoint(...[...code].map((c) => 0x1f1e6 + c.charCodeAt(0) - 65))} ` : '';

/**
 * The notification for a letter (`kind` "letter") or a reply (`kind` "reply") that has just arrived.
 * `country` is where it was written; `badge` is how many things wait to be read.
 */
export function arrivalNotification({ kind, lang, country, text, badge, id }) {
  const t = LETTER_TEXT[lang] ?? LETTER_TEXT.en;
  return {
    aps: {
      alert: { title: t[kind], body: `${flag(country)}${clip(text, 140)}` },
      sound: 'default',
      badge,
      'thread-id': 'letters',
    },
    app: 'Somewho',
    kind,
    id,
  };
}
