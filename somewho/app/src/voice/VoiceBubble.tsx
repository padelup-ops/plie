import { Pressable, StyleSheet, View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { Txt } from '../components/Txt';
import { t } from '../i18n';
import { colors } from '../theme';
import { clock } from './audio';
import { toggleVoice, useVoicePlayback } from './player';

type Props = {
  /** The message this recording belongs to. */
  id: number;
  uri: string;
  ms: number;
  mine: boolean;
  /** The tint of the person in a group, when there is one. */
  tint?: string;
};

/** Bars of uneven height, the same for a given message: a drawing of a voice, not its real shape. */
const BARS = 22;
const heights = (seed: number) => Array.from({ length: BARS }, (_, i) => 6 + (((seed + 3) * (i + 7) * 2654435761) >>> 0) % 15);

/** A voice message in the thread: a button to listen, bars that fill as it plays, and its length. */
export function VoiceBubble({ id, uri, ms, mine, tint }: Props) {
  const playback = useVoicePlayback();
  const active = playback.id === id;
  const failed = playback.failed === id;
  const total = active && playback.duration > 0 ? playback.duration : ms;
  const progress = active && total > 0 ? Math.min(1, playback.position / total) : 0;
  const bars = heights(id);
  return (
    <View style={styles.wrap}>
      <View style={[styles.bubble, mine ? styles.me : styles.them, tint ? { backgroundColor: tint, borderColor: 'transparent' } : null]} testID={mine ? 'msg-voice-me' : 'msg-voice-them'}>
        <Pressable
          onPress={() => toggleVoice(id, uri)}
          accessibilityRole="button"
          accessibilityLabel={active && playback.playing ? t.voice.pause : t.voice.listen}
          hitSlop={8}
          testID="voice-play"
          style={({ pressed }) => [styles.play, pressed && { transform: [{ translateX: 1 }, { translateY: 1 }] }]}
        >
          <Svg width={16} height={16} viewBox="0 0 16 16">
            {active && playback.playing ? (
              <>
                <Rect x={3} y={2} width={3.6} height={12} rx={1} fill={colors.ink} />
                <Rect x={9.4} y={2} width={3.6} height={12} rx={1} fill={colors.ink} />
              </>
            ) : (
              <Path d="M4.2 2.3c0-.8.9-1.3 1.6-.9l8 5.7c.6.4.6 1.4 0 1.8l-8 5.7c-.7.4-1.6-.1-1.6-.9z" fill={colors.ink} />
            )}
          </Svg>
        </Pressable>
        <View style={styles.bars}>
          {bars.map((h, i) => (
            <View key={i} style={[styles.bar, { height: h, opacity: (i + 0.5) / BARS <= progress ? 1 : 0.32 }]} />
          ))}
        </View>
        <Txt bold style={styles.time}>
          {clock(active && playback.position > 0 ? playback.position : total)}
        </Txt>
      </View>
      {failed && (
        <Txt style={styles.failed} testID="voice-failed">
          {t.voice.gone}
        </Txt>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { alignItems: 'flex-start' },
  bubble: { flexDirection: 'row', alignItems: 'center', gap: 10, paddingVertical: 8, paddingLeft: 8, paddingRight: 13, borderRadius: 13 },
  me: { backgroundColor: colors.yellow, borderWidth: 1.5, borderColor: colors.ink, borderBottomRightRadius: 4 },
  them: { backgroundColor: colors.card, borderWidth: 1, borderColor: colors.line, borderBottomLeftRadius: 4 },
  play: {
    width: 34,
    height: 34,
    borderRadius: 17,
    borderWidth: 1.5,
    borderColor: colors.ink,
    backgroundColor: colors.bg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  bars: { flexDirection: 'row', alignItems: 'center', gap: 2.5, height: 24 },
  bar: { width: 2.5, borderRadius: 2, backgroundColor: colors.ink },
  time: { minWidth: 30, fontSize: 12, fontVariant: ['tabular-nums'] },
  failed: { marginTop: 3, fontSize: 11, color: colors.danger },
});
