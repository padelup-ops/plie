import { useEffect, useMemo, useState } from 'react';
import { AccessibilityInfo, AppState, View, type StyleProp, type ViewStyle } from 'react-native';
import Svg, { Circle, ClipPath, Defs, G, Path } from 'react-native-svg';
import { Txt } from '../components/Txt';
import { colors } from '../theme';
import { GlobeSim, ORBIT, type GlobeFrame } from './sim';

type Props = {
  /** Diameter of the globe. The component takes exactly this much room; trails and bubbles may spill around it. */
  size: number;
  /** Play the opening (the globe pops in, spins and settles). Otherwise it is simply there, turning. */
  intro?: boolean;
  style?: StyleProp<ViewStyle>;
};

/** Room kept around the disc for the trails, which bow outwards. */
const MARGIN = 0.4;
/** The time shown when the person has asked their phone for less motion: a settled, lively frame. */
const STILL_AT = 9;

/**
 * The Earth as dots, turning, with messages flying between cities and a greeting
 * popping up where each one lands. Drawn again on every frame from `GlobeSim`.
 */
export function Globe({ size, intro = true, style }: Props) {
  const R = size / 2;
  const sim = useMemo(() => new GlobeSim(R, intro), [R, intro]);
  const [frame, setFrame] = useState<GlobeFrame>(() => sim.frame(0));

  useEffect(() => {
    let raf = 0;
    let elapsed = 0;
    let last: number | null = null;
    let stopped = false;

    const tick = (now: number) => {
      // Time only runs while frames are being drawn, so a pause does not make the globe jump.
      if (last !== null) elapsed += Math.min(0.1, (now - last) / 1000);
      last = now;
      setFrame(sim.frame(elapsed));
      raf = requestAnimationFrame(tick);
    };
    const start = () => {
      if (stopped || raf) return;
      last = null;
      raf = requestAnimationFrame(tick);
    };
    const stop = () => {
      if (raf) cancelAnimationFrame(raf);
      raf = 0;
    };

    AccessibilityInfo.isReduceMotionEnabled()
      .catch(() => false)
      .then((reduce) => {
        if (stopped) return;
        if (reduce) {
          // No animation: step quietly to a settled picture and stay there.
          let still = sim.frame(0);
          for (let t = 0.1; t <= STILL_AT; t += 0.1) still = sim.frame(t);
          setFrame(still);
        } else if (AppState.currentState !== 'background') start();
      });
    const subscription = AppState.addEventListener('change', (state) => (state === 'active' ? start() : stop()));

    return () => {
      stopped = true;
      stop();
      subscription.remove();
    };
  }, [sim]);

  const box = size * (1 + 2 * MARGIN);
  const c = box / 2;
  const line = Math.max(1.5, size * 0.011);
  const dot = size * 0.0155;
  const offset = -size * MARGIN;
  const clipId = `globe-${Math.round(size)}`;
  // The orbit is drawn in two halves: the far one before the ball, the near one after.
  const lean = (ORBIT.lean * 180) / Math.PI;
  const orbit = (near: boolean) =>
    `M${-ORBIT.rx * R} 0A${ORBIT.rx * R} ${ORBIT.ry * R} 0 0 ${near ? 0 : 1} ${ORBIT.rx * R} 0`;
  const orbitStyle = {
    stroke: colors.ink,
    strokeOpacity: 0.4,
    strokeWidth: line,
    strokeLinecap: 'round',
    strokeDasharray: [0.1, line * 4.2],
    fill: 'none',
  } as const;
  const moon = (
    <Circle cx={frame.moon.x} cy={frame.moon.y} r={size * 0.03} fill={colors.card} stroke={colors.ink} strokeWidth={line * 1.2} />
  );

  return (
    <View style={[{ width: size, height: size }, style]} accessible={false} pointerEvents="none" collapsable={false}>
      <Svg width={box} height={box} style={{ position: 'absolute', left: offset, top: offset }}>
        <Defs>
          <ClipPath id={clipId}>
            <Circle cx={0} cy={0} r={R} />
          </ClipPath>
        </Defs>
        <G transform={`translate(${c} ${c}) scale(${frame.scale})`}>
          <Path d={orbit(false)} transform={`rotate(${lean})`} {...orbitStyle} />
          {!frame.moon.front && moon}
          {/* The hard offset shadow of the brand, then the ball. */}
          <Circle cx={size * 0.035} cy={size * 0.045} r={R} fill={colors.ink} />
          <Circle cx={0} cy={0} r={R} fill={colors.yellow} />
          <G clipPath={`url(#${clipId})`}>
            {/* A crescent of shade on the lower right and a glint on the upper left give the ball its volume. */}
            <Path
              d={`M${-R} 0a${R} ${R} 0 1 0 ${2 * R} 0a${R} ${R} 0 1 0 ${-2 * R} 0ZM${-R * 1.22} ${-R * 0.2}a${R * 1.06} ${R * 1.06} 0 1 0 ${R * 2.12} 0a${R * 1.06} ${R * 1.06} 0 1 0 ${-R * 2.12} 0Z`}
              fill={colors.ink}
              fillOpacity={0.1}
              fillRule="evenodd"
            />
            <Path
              d={`M${-R * 0.74} ${-R * 0.33}A${R * 0.82} ${R * 0.82} 0 0 1 ${-R * 0.33} ${-R * 0.74}`}
              stroke={colors.card}
              strokeOpacity={0.75}
              strokeWidth={size * 0.028}
              strokeLinecap="round"
              fill="none"
            />
            <Path d={frame.dots[2]} stroke={colors.ink} strokeOpacity={0.55} strokeWidth={dot * 0.72} strokeLinecap="round" />
            <Path d={frame.dots[1]} stroke={colors.ink} strokeOpacity={0.85} strokeWidth={dot} strokeLinecap="round" />
            <Path d={frame.dots[0]} stroke={colors.ink} strokeWidth={dot * 1.24} strokeLinecap="round" />
          </G>
          <Circle cx={0} cy={0} r={R} fill="none" stroke={colors.ink} strokeWidth={line * 1.4} />

          <Path d={frame.markers} fill={colors.card} stroke={colors.ink} strokeWidth={line * 0.8} />
          {/* Trails: a cream line inside an ink one, readable on the ball and on the page alike. */}
          <Path d={frame.arcs} stroke={colors.ink} strokeWidth={line * 2.6} strokeLinecap="round" strokeLinejoin="round" fill="none" />
          <Path d={frame.arcs} stroke={colors.card} strokeWidth={line * 1.1} strokeLinecap="round" strokeLinejoin="round" fill="none" />
          {frame.pulses.map((p, i) => (
            <Circle key={i} cx={p.x} cy={p.y} r={p.r} fill="none" stroke={colors.ink} strokeOpacity={p.opacity} strokeWidth={line} />
          ))}
          {frame.heads.map((h, i) => (
            <Circle key={i} cx={h.x} cy={h.y} r={size * 0.02} fill={colors.card} stroke={colors.ink} strokeWidth={line} />
          ))}
          <Path d={orbit(true)} transform={`rotate(${lean})`} {...orbitStyle} />
          {frame.moon.front && moon}
        </G>
      </Svg>

      {/*
        Bubbles come and go many times a second. `collapsable={false}` keeps each one a real view on Android:
        left to itself the renderer merges and un-merges these views as their opacity changes, loses count
        of its children and the app stops ("addViewAt: failed to insert view").
      */}
      {frame.bubbles.map((b) => (
        <View
          key={b.key}
          collapsable={false}
          style={{
            position: 'absolute',
            left: R + b.x * frame.scale - (b.side === 'left' ? BUBBLE_ROOM : 0),
            top: R + b.y * frame.scale,
            width: BUBBLE_ROOM,
            height: 0,
            opacity: b.opacity,
          }}
        >
          <View
            collapsable={false}
            style={[
              bubbleStyle,
              b.side === 'left'
                ? { right: 7, borderBottomRightRadius: 3, transformOrigin: 'right bottom' }
                : { left: 7, borderBottomLeftRadius: 3, transformOrigin: 'left bottom' },
              { transform: [{ scale: b.scale }] },
            ]}
          >
            <Txt bold numberOfLines={1} style={{ fontSize: Math.max(11, size * 0.05), lineHeight: Math.max(15, size * 0.068) }}>
              {b.text}
            </Txt>
          </View>
        </View>
      ))}
    </View>
  );
}

/** Width given to a bubble's anchor so that its text is laid out on one line. */
const BUBBLE_ROOM = 180;

const bubbleStyle: ViewStyle = {
  position: 'absolute',
  bottom: 7,
  paddingVertical: 4,
  paddingHorizontal: 9,
  borderRadius: 11,
  borderWidth: 1.5,
  borderColor: colors.ink,
  backgroundColor: colors.card,
  // The small hard shadow used across the app.
  boxShadow: `2px 2px 0 ${colors.ink}`,
};
