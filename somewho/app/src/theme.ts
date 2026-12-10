import { Platform } from 'react-native';

export const colors = {
  bg: '#fdf6e6',
  card: '#fffdf7',
  ink: '#3b2b21',
  inkSoft: '#a3927f',
  muted: '#7b6a5b',
  line: '#e8dcc4',
  yellow: '#f6c445',
  placeholder: '#b7a68e',
  danger: '#9f2d20',
};

/** Bubble tints that tell people apart in a group chat, by room number. */
export const memberTints = ['#fbdde4', '#dcefd9', '#d9e8f6', '#e8ddf4'];
export const tintOf = (i: number) => memberTints[(i - 1) % memberTints.length];

export const fonts = {
  medium: 'Satoshi-Medium',
  bold: 'Satoshi-Bold',
};

/** Content never stretches wider than this on tablets and on the web. */
export const MAX_WIDTH = 620;

export const isWeb = Platform.OS === 'web';
