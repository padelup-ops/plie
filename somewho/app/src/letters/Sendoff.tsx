import { useEffect, useRef } from 'react';
import { AccessibilityInfo, Animated, Easing, Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { Airmail } from '../components/Airmail';
import { colors } from '../theme';

const HEART =
  'M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z';

function Heart({ size, color = colors.airRed }: { size: number; color?: string }) {
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      <Path d={HEART} fill={color} />
    </Svg>
  );
}

const WIDTH = 172;
const HEIGHT = 116;
const DEPTH = 4;
/** Where the little hearts are left behind, as a share of the way the envelope travels. */
const TRAIL = [0.16, 0.34, 0.52];

/**
 * A letter leaving: the sheet slips into an envelope, a stamp lands on it, and the envelope flies away
 * leaving a few hearts behind. Shown over the screen once the server has taken the letter; `onDone` is
 * called when it is gone. People who asked their phone for less motion skip straight to `onDone`.
 */
export function Sendoff({ onDone, stays = false }: { onDone: () => void; /** The screen underneath stays: uncover it gently. */ stays?: boolean }) {
  const { width, height } = useWindowDimensions();
  const veil = useRef(new Animated.Value(0)).current;
  const pop = useRef(new Animated.Value(0)).current;
  const slip = useRef(new Animated.Value(0)).current;
  const stamp = useRef(new Animated.Value(0)).current;
  const wiggle = useRef(new Animated.Value(0)).current;
  const fly = useRef(new Animated.Value(0)).current;
  const done = useRef(onDone);
  done.current = onDone;

  useEffect(() => {
    const native = Platform.OS !== 'web';
    let run: Animated.CompositeAnimation | null = null;
    let over = false;
    AccessibilityInfo.isReduceMotionEnabled()
      .catch(() => false)
      .then((still) => {
        if (over) return;
        if (still) return done.current();
        run = Animated.sequence([
          Animated.parallel([
            Animated.timing(veil, { toValue: 1, duration: 180, useNativeDriver: native }),
            Animated.timing(pop, { toValue: 1, duration: 340, easing: Easing.out(Easing.back(1.7)), useNativeDriver: native }),
          ]),
          Animated.timing(slip, { toValue: 1, duration: 400, easing: Easing.inOut(Easing.cubic), useNativeDriver: native }),
          Animated.parallel([
            Animated.timing(stamp, { toValue: 1, duration: 260, easing: Easing.out(Easing.back(2.4)), useNativeDriver: native }),
            Animated.timing(wiggle, { toValue: 1, duration: 460, easing: Easing.linear, useNativeDriver: native }),
          ]),
          Animated.delay(120),
          Animated.timing(fly, { toValue: 1, duration: 780, easing: Easing.in(Easing.quad), useNativeDriver: native }),
          // When the screen changes afterwards, the veil stays up until it does.
          Animated.timing(veil, { toValue: stays ? 0 : 1, duration: stays ? 200 : 1, useNativeDriver: native }),
        ]);
        run.start(({ finished }) => finished && done.current());
      });
    return () => {
      over = true;
      run?.stop();
    };
  }, [veil, pop, slip, stamp, wiggle, fly, stays]);

  // The envelope leaves towards the top right, after a small dip to gather speed.
  const dx = Math.min(width, 620) * 0.62;
  const dy = height * 0.42;

  return (
    <View style={styles.fill} testID="sendoff" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Animated.View style={[styles.fill, styles.veil, { opacity: veil.interpolate({ inputRange: [0, 1], outputRange: [0, 0.96] }) }]} />
      <View style={styles.stage} pointerEvents="none">
        {TRAIL.map((at, i) => (
          <Animated.View
            key={at}
            style={[
              styles.trail,
              {
                opacity: fly.interpolate({ inputRange: [at - 0.08, at + 0.04, at + 0.3, at + 0.6], outputRange: [0, 1, 1, 0], extrapolate: 'clamp' }),
                transform: [
                  { translateX: dx * at - (i % 2 ? 14 : -6) },
                  { translateY: Animated.add(-dy * at * 0.9, fly.interpolate({ inputRange: [at, 1], outputRange: [0, -26], extrapolate: 'clamp' })) },
                  { scale: fly.interpolate({ inputRange: [at - 0.08, at + 0.08], outputRange: [0.3, 1], extrapolate: 'clamp' }) },
                ],
              },
            ]}
          >
            <Heart size={i === 1 ? 24 : 17} />
          </Animated.View>
        ))}

        <Animated.View
          style={{
            opacity: Animated.multiply(
              pop.interpolate({ inputRange: [0, 0.4], outputRange: [0, 1], extrapolate: 'clamp' }),
              fly.interpolate({ inputRange: [0, 0.78, 1], outputRange: [1, 1, 0] }),
            ),
            transform: [
              { translateX: fly.interpolate({ inputRange: [0, 0.18, 1], outputRange: [0, -8, dx] }) },
              { translateY: fly.interpolate({ inputRange: [0, 0.18, 1], outputRange: [0, 12, -dy] }) },
              { rotate: wiggle.interpolate({ inputRange: [0, 0.25, 0.5, 0.75, 1], outputRange: ['0deg', '-5deg', '4deg', '-2deg', '0deg'] }) },
              { rotate: fly.interpolate({ inputRange: [0, 0.18, 1], outputRange: ['0deg', '-6deg', '16deg'] }) },
              { scale: pop.interpolate({ inputRange: [0, 1], outputRange: [0.6, 1] }) },
              { scale: fly.interpolate({ inputRange: [0, 1], outputRange: [1, 0.55] }) },
            ],
          }}
        >
          {/* The sheet shows above the envelope, then slips inside it. */}
          <Animated.View style={[styles.sheet, { transform: [{ translateY: slip.interpolate({ inputRange: [0, 1], outputRange: [-58, 6] }) }] }]}>
            <View style={[styles.rule, styles.ruleLong]} />
            <View style={[styles.rule, styles.ruleMid]} />
            <View style={[styles.rule, styles.ruleShort]} />
          </Animated.View>

          <View style={styles.envelope}>
            <View style={styles.shadow} />
            <View style={styles.front}>
              <Airmail />
              <View style={styles.address}>
                <View style={[styles.line, styles.lineLong]} />
                <View style={[styles.line, styles.lineShort]} />
              </View>
              <Airmail style={styles.bottomEdge} />
            </View>
            <Animated.View
              style={[
                styles.stamp,
                {
                  opacity: stamp.interpolate({ inputRange: [0, 0.15], outputRange: [0, 1], extrapolate: 'clamp' }),
                  transform: [{ rotate: '7deg' }, { scale: stamp.interpolate({ inputRange: [0, 1], outputRange: [1.9, 1] }) }],
                },
              ]}
            >
              <Heart size={17} />
            </Animated.View>
          </View>
        </Animated.View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { position: 'absolute', top: 0, left: 0, right: 0, bottom: 0, zIndex: 50 },
  veil: { backgroundColor: colors.bg },
  stage: { flex: 1, alignItems: 'center', justifyContent: 'center', zIndex: 51 },
  trail: { position: 'absolute' },
  sheet: {
    position: 'absolute',
    top: 0,
    left: 18,
    width: WIDTH - 36,
    height: HEIGHT - 26,
    paddingTop: 16,
    paddingHorizontal: 14,
    gap: 9,
    borderWidth: 2,
    borderColor: colors.ink,
    borderRadius: 8,
    backgroundColor: colors.card,
  },
  rule: { height: 3, borderRadius: 2, backgroundColor: colors.line },
  ruleLong: { width: '100%' },
  ruleMid: { width: '82%' },
  ruleShort: { width: '56%' },
  envelope: { width: WIDTH + DEPTH, height: HEIGHT + DEPTH },
  shadow: { position: 'absolute', top: DEPTH, left: DEPTH, width: WIDTH, height: HEIGHT, borderRadius: 14, backgroundColor: colors.ink },
  front: { width: WIDTH, height: HEIGHT, borderWidth: 2, borderColor: colors.ink, borderRadius: 14, backgroundColor: colors.card, overflow: 'hidden' },
  address: { position: 'absolute', left: 20, bottom: 26, gap: 8 },
  line: { height: 4, borderRadius: 2, backgroundColor: colors.line },
  lineLong: { width: 78 },
  lineShort: { width: 52 },
  bottomEdge: { position: 'absolute', left: 0, right: 0, bottom: 0 },
  stamp: {
    position: 'absolute',
    top: 18,
    right: 18 + DEPTH,
    width: 32,
    height: 36,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: 2,
    borderColor: colors.ink,
    borderRadius: 5,
    backgroundColor: colors.yellow,
  },
});
