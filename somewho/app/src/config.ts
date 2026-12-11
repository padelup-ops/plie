/**
 * Address of the matchmaking server. Set EXPO_PUBLIC_SERVER_URL at build time
 * (see .env.example); the default targets a server running on this machine.
 */
const raw = process.env.EXPO_PUBLIC_SERVER_URL || 'http://localhost:8787';

export const HTTP_URL = raw.replace(/\/+$/, '');
export const WS_URL = `${HTTP_URL.replace(/^http/, 'ws')}/ws`;
/** Rules and privacy page. The server writes it in French or in English, English for any other language. */
export const legalUrl = (lang: string) => `${HTTP_URL}/legal?lang=${lang}`;

export const MAX_MESSAGE_LENGTH = 1000;

/** Apple's standard licence agreement, which covers the purchases made in the app. */
export const TERMS_URL = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
