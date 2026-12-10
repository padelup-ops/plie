import { useEffect, useRef } from 'react';
import { Animated, Easing, StyleSheet, View } from 'react-native';
import { colors, fonts, isWeb } from '../theme';

/** Three dots that hop one after the other. */
export function TypingDots() {
  const progress = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    const loop = Animated.loop(
      Animated.timing(progress, { toValue: 1, duration: 1200, easing: Easing.linear, useNativeDriver: !isWeb }),
    );
    loop.start();
    return () => loop.stop();
  }, [progress]);

  return (
    <View style={styles.row}>
      {[0, 1, 2].map((i) => {
        const start = i * 0.15;
        const range = [0, start, start + 0.15, start + 0.3, 1];
        return (
          <Animated.Text
            key={i}
            style={[
              styles.dot,
              {
                opacity: progress.interpolate({ inputRange: range, outputRange: [0.25, 0.25, 1, 0.25, 0.25] }),
                transform: [
                  { translateY: progress.interpolate({ inputRange: range, outputRange: [0, 0, -2.5, 0, 0] }) },
                ],
              },
            ]}
          >
            .
          </Animated.Text>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: 'row', marginLeft: 1 },
  dot: { fontFamily: fonts.bold, fontSize: 12, lineHeight: 20, color: colors.muted },
});
