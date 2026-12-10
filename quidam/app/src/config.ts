/**
 * Address of the matchmaking server. Set EXPO_PUBLIC_SERVER_URL at build time
 * (see .env.example); the default targets a server running on this machine.
 */
const raw = process.env.EXPO_PUBLIC_SERVER_URL || 'http://localhost:8787';

export const HTTP_URL = raw.replace(/\/+$/, '');
export const WS_URL = `${HTTP_URL.replace(/^http/, 'ws')}/ws`;
export const LEGAL_URL = `${HTTP_URL}/legal`;

export const MAX_MESSAGE_LENGTH = 1000;
