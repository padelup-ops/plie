import { Platform } from 'react-native';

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

/** Apple's standard licence agreement, which covers the app and the purchases made in it on the iPhone. */
export const APPLE_EULA_URL = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
/**
 * Terms of use next to the purchases. On the iPhone, Apple's standard licence agreement; on Android, where it
 * does not apply, the rules and privacy page of the server. The rules themselves are read in the app (TermsSheet).
 */
export const TERMS_URL = Platform.OS === 'android' ? `${HTTP_URL}/legal` : APPLE_EULA_URL;

/** Help page, written by the server in the languages of the app. */
export const supportUrl = (lang: string) => `${HTTP_URL}/support?lang=${lang}`;
/** A directory of free helplines by country, shown to someone whose letter suggests they are in distress. */
export const HELPLINES_URL = 'https://findahelpline.com';
/** How often the mailbox is checked while the app is on screen. */
export const REFRESH_MS = 20_000;
/** Where a shared letter sends the people who see it. */
export const SHARE_URL = Platform.OS === 'android' ? 'https://play.google.com/store/apps/details?id=com.padelup.somewho' : 'https://apps.apple.com/app/id6848245001';
