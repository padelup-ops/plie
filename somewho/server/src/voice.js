import crypto from 'node:crypto';

/**
 * Voice messages. A clip is a short recording made in the app (AAC in an MP4 file from the phones and
 * most browsers, Opus in a WebM file from the others). The server keeps it in memory under a name
 * nobody can guess, for the people of the chat to listen to, and forgets it shortly after the chat
 * ends. Nothing is written to disk here: only a report does that (see moderation.js).
 */

/** The kinds of file accepted, with the extension the app asks for them by. */
export const VOICE_TYPES = { m4a: 'audio/mp4', webm: 'audio/webm' };

/** What a file is, from its first bytes: 'm4a', 'webm', or null for anything else. */
export function sniff(data) {
  if (!Buffer.isBuffer(data) || data.length < 16) return null;
  if (data.toString('latin1', 4, 8) === 'ftyp') return 'm4a';
  if (data[0] === 0x1a && data[1] === 0x45 && data[2] === 0xdf && data[3] === 0xa3) return 'webm';
  return null;
}

/**
 * @param {{ perRoom: number, budgetBytes: number, lingerMs: number }} limits how many clips one chat
 *   keeps, how much memory all the clips together may take, and how long they outlive their chat
 *   (so that a report filed just after can still carry them).
 */
export function createVoices({ perRoom, budgetBytes, lingerMs }) {
  /** @type {Map<string, { key: string, ext: string, type: string, ms: number, data: Buffer, room: object }>} oldest first */
  const clips = new Map();
  /** @type {Map<object, { keys: string[], endedAt: number }>} */
  const rooms = new Map();
  let bytes = 0;

  function remove(key) {
    const clip = clips.get(key);
    if (!clip) return;
    clips.delete(key);
    bytes -= clip.data.length;
    const held = rooms.get(clip.room);
    if (!held) return;
    held.keys = held.keys.filter((k) => k !== key);
    if (!held.keys.length) rooms.delete(clip.room);
  }

  /** Keep a clip for this chat. Returns what the apps are told about it: its name, kind and length. */
  function put(room, data, ms) {
    const ext = sniff(data);
    if (!ext) return null;
    const key = crypto.randomBytes(16).toString('hex');
    let held = rooms.get(room);
    if (!held) rooms.set(room, (held = { keys: [], endedAt: 0 }));
    clips.set(key, { key, ext, type: VOICE_TYPES[ext], ms, data, room });
    held.keys.push(key);
    bytes += data.length;
    // The oldest clips make room: those of this chat first, then those of everyone.
    while (held.keys.length > perRoom) remove(held.keys[0]);
    while (bytes > budgetBytes && clips.size > 1) remove(clips.keys().next().value);
    return { k: key, x: ext, ms };
  }

  const get = (key) => clips.get(key) ?? null;

  /** The chat is over: its clips are forgotten a little later. */
  function close(room, now = Date.now()) {
    const held = rooms.get(room);
    if (held && !held.endedAt) held.endedAt = now;
  }

  function sweep(now = Date.now()) {
    for (const [, held] of rooms) {
      if (held.endedAt && now - held.endedAt >= lingerMs) for (const key of [...held.keys]) remove(key);
    }
  }

  return { put, get, close, sweep, stats: () => ({ clips: clips.size, bytes }) };
}
