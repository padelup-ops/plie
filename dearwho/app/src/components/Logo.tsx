import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { colors } from '../theme';

/** The app mark: a sealed envelope on a coral tile. */
export function Logo({ size = 64 }: { size?: number }) {
  const border = Math.max(1.5, size * 0.045);
  const inner = size - border * 2;
  return (
    <View
      style={{
        width: size,
        height: size,
        borderRadius: size * 0.25,
        borderWidth: border,
        borderColor: colors.ink,
        backgroundColor: colors.accent,
        overflow: 'hidden',
      }}
    >
      <Svg width={inner} height={inner} viewBox="0 0 100 100">
        <Rect x={17} y={29} width={66} height={44} rx={6} fill={colors.card} stroke={colors.ink} strokeWidth={5.5} />
        <Path d="M19 33l31 23 31-23" fill="none" stroke={colors.ink} strokeWidth={5.5} strokeLinecap="round" strokeLinejoin="round" />
      </Svg>
    </View>
  );
}
