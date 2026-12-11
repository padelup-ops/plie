import { Platform } from 'react-native';

export const colors = {
  bg: '#fdf6e6',
  card: '#fffdf7',
  ink: '#3b2b21',
  inkSoft: '#a3927f',
  muted: '#7b6a5b',
  line: '#e8dcc4',
  yellow: '#f6c445',
  /** The two colours of an airmail envelope's border. */
  airRed: '#e2604c',
  airBlue: '#4f7ec4',
  placeholder: '#b7a68e',
  danger: '#9f2d20',
};

/** Bubble tints that tell people apart in a group chat, by room number. */
export const memberTints = ['#fbdde4', '#dcefd9', '#d9e8f6', '#e8ddf4'];
export const tintOf = (i: number) => memberTints[(i - 1) % memberTints.length];

/**
 * Satoshi only has Latin letters. On a phone the system fills in the other scripts with its own
 * sans-serif; a browser would fall back to a serif face, so the web names the fallback itself.
 */
const fallback = Platform.OS === 'web' ? ', system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans", sans-serif' : '';
export const fonts = {
  medium: `Satoshi-Medium${fallback}`,
  bold: `Satoshi-Bold${fallback}`,
};

/** Content never stretches wider than this on tablets and on the web. */
export const MAX_WIDTH = 620;

export const isWeb = Platform.OS === 'web';
