import Svg, { Path, Rect } from 'react-native-svg';
import { colors } from '../theme';

/** The microphone on the button that starts a voice message. */
export function Mic({ size = 22, color = colors.ink }: { size?: number; color?: string }) {
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24" fill="none">
      <Rect x={8.5} y={2.5} width={7} height={12} rx={3.5} fill={color} />
      <Path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3.5M8.5 21.5h7" stroke={color} strokeWidth={2} strokeLinecap="round" />
    </Svg>
  );
}
