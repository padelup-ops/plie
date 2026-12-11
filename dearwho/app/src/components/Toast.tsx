import { useEffect, useRef } from 'react';
import { Animated, Platform, StyleSheet } from 'react-native';
import { colors } from '../theme';
import { Txt } from './Txt';

/** A line of news that rises from the bottom of the screen and leaves by itself. */
export function Toast({ message, onDone }: { message: string | null; onDone: () => void }) {
  const shown = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!message) return;
    const native = Platform.OS !== 'web';
    const run = Animated.sequence([
      Animated.timing(shown, { toValue: 1, duration: 220, useNativeDriver: native }),
      Animated.delay(2600),
      Animated.timing(shown, { toValue: 0, duration: 260, useNativeDriver: native }),
    ]);
    run.start(({ finished }) => finished && onDone());
    return () => run.stop();
  }, [message, onDone, shown]);
  if (!message) return null;
  return (
    <Animated.View
      pointerEvents="none"
      style={[
        styles.toast,
        { opacity: shown, transform: [{ translateY: shown.interpolate({ inputRange: [0, 1], outputRange: [14, 0] }) }] },
      ]}
    >
      <Txt bold style={styles.text} testID="toast">
        {message}
      </Txt>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  toast: {
    position: 'absolute',
    left: 20,
    right: 20,
    bottom: 26,
    alignSelf: 'center',
    maxWidth: 420,
    marginHorizontal: 'auto',
    paddingVertical: 12,
    paddingHorizontal: 16,
    borderRadius: 12,
    backgroundColor: colors.ink,
  },
  text: { fontSize: 13.5, lineHeight: 19, textAlign: 'center', color: colors.bg },
});
