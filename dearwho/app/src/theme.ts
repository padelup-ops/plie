import { Platform } from 'react-native';

export const colors = {
  bg: '#fdf6e6',
  card: '#fffdf7',
  ink: '#3b2b21',
  inkSoft: '#a3927f',
  muted: '#7b6a5b',
  line: '#e8dcc4',
  /** The colour of what can be pressed, and of the app's mark. */
  accent: '#f58a6e',
  /** The two colours of an airmail envelope's border. */
  airRed: '#e2604c',
  airBlue: '#4f7ec4',
  good: '#4f9d57',
  placeholder: '#b7a68e',
  danger: '#9f2d20',
};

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
