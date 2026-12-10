import { Pressable, StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';
import { colors } from '../theme';
import { Txt } from './Txt';

type Props = {
  label: string;
  onPress: () => void;
  disabled?: boolean;
  /** `lg` for the main call to action, `md` for secondary ones, `sm` inside the composer. */
  size?: 'lg' | 'md' | 'sm';
  style?: StyleProp<ViewStyle>;
  testID?: string;
};

const SIZES = {
  lg: { depth: 3, border: 2, radius: 11, padV: 15, padH: 28, font: 15.5 },
  md: { depth: 2, border: 1.5, radius: 10, padV: 10, padH: 18, font: 13.5 },
  sm: { depth: 2, border: 1.5, radius: 11, padV: 0, padH: 16, font: 13.5 },
};

/** Yellow button with a hard offset shadow that the face sinks into when pressed. */
export function ShadowButton({ label, onPress, disabled, size = 'lg', style, testID }: Props) {
  const s = SIZES[size];
  return (
    <Pressable
      onPress={onPress}
      disabled={disabled}
      accessibilityRole="button"
      accessibilityState={{ disabled: !!disabled }}
      testID={testID}
      style={[{ paddingRight: s.depth, paddingBottom: s.depth, opacity: disabled ? 0.4 : 1 }, style]}
    >
      {({ pressed }) => (
        <View style={size === 'sm' && styles.fill}>
          {!disabled && (
            <View
              style={[
                styles.shadow,
                { top: s.depth, left: s.depth, right: -s.depth, bottom: -s.depth, borderRadius: s.radius },
              ]}
            />
          )}
          <View
            style={[
              styles.face,
              size === 'sm' && styles.fill,
              {
                borderWidth: s.border,
                borderRadius: s.radius,
                paddingVertical: s.padV,
                paddingHorizontal: s.padH,
              },
              pressed && { transform: [{ translateX: s.depth }, { translateY: s.depth }] },
            ]}
          >
            <Txt bold numberOfLines={1} style={{ fontSize: s.font, letterSpacing: 0.1 }}>
              {label}
            </Txt>
          </View>
        </View>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  shadow: { position: 'absolute', backgroundColor: colors.ink },
  face: {
    backgroundColor: colors.yellow,
    borderColor: colors.ink,
    alignItems: 'center',
    justifyContent: 'center',
  },
});
