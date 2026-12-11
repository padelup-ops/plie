/**
 * Address of the Dearwho server. Set EXPO_PUBLIC_SERVER_URL at build time
 * (see .env.example); the default targets a server running on this machine.
 */
const raw = process.env.EXPO_PUBLIC_SERVER_URL || 'http://localhost:8788';

export const HTTP_URL = raw.replace(/\/+$/, '');
/** Rules and privacy page, and help page: the server writes them in the languages of the app. */
export const legalUrl = (lang: string) => `${HTTP_URL}/legal?lang=${lang}`;
export const supportUrl = (lang: string) => `${HTTP_URL}/support?lang=${lang}`;
/** A directory of free helplines by country, shown to someone whose letter suggests they are in distress. */
export const HELPLINES_URL = 'https://findahelpline.com';

/** How often the mailbox is checked while the app is on screen. */
export const REFRESH_MS = 20_000;
