import { View } from 'react-native';
import { colors } from '../theme';

/** The app mark: two people crossing paths, on a yellow tile. */
export function Logo({ size = 64 }: { size?: number }) {
  const dot = size * 0.44;
  const border = Math.max(1.5, size * 0.045);
  const top = (size - dot) / 2 - border;
  return (
    <View
      style={{
        width: size,
        height: size,
        borderRadius: size * 0.25,
        borderWidth: border,
        borderColor: colors.ink,
        backgroundColor: colors.yellow,
      }}
    >
      <View
        style={{
          position: 'absolute',
          top,
          left: size * 0.14 - border,
          width: dot,
          height: dot,
          borderRadius: dot / 2,
          borderWidth: border,
          borderColor: colors.ink,
          backgroundColor: colors.card,
        }}
      />
      <View
        style={{
          position: 'absolute',
          top,
          left: size * 0.42 - border,
          width: dot,
          height: dot,
          borderRadius: dot / 2,
          borderWidth: border,
          borderColor: colors.ink,
          backgroundColor: colors.ink,
        }}
      />
    </View>
  );
}
