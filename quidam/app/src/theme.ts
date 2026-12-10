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

export const fonts = {
  medium: 'Satoshi-Medium',
  bold: 'Satoshi-Bold',
};

/** Content never stretches wider than this on tablets and on the web. */
export const MAX_WIDTH = 620;

export const isWeb = Platform.OS === 'web';
