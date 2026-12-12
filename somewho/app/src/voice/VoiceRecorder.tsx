import { useEffect, useRef, useState } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';
import { setAudioModeAsync, useAudioRecorder } from 'expo-audio';
import { ShadowButton } from '../components/ShadowButton';
import { Txt } from '../components/Txt';
import { t } from '../i18n';
import { colors } from '../theme';
import { clock, VOICE_MAX_MS, VOICE_MIN_MS, VOICE_RECORDING } from './audio';
import { stopVoice } from './player';

type Props = {
  /** The recording is ready: where its file is, and how long it lasts. */
  onSend: (uri: string, ms: number) => void;
  /** Nothing is sent. `why` says so when the person did not ask for it. */
  onCancel: (why?: 'short' | 'error') => void;
};

/**
 * Takes the place of the writing line while a voice message is recorded. Recording starts when this
 * shows (the microphone was allowed just before) and stops on its own at the longest length; nothing
 * leaves the phone until "Send" is tapped.
 */
export function VoiceRecorder({ onSend, onCancel }: Props) {
  const recorder = useAudioRecorder(VOICE_RECORDING);
  const [elapsed, setElapsed] = useState(0);
  const [stopped, setStopped] = useState(false);
  const startedAt = useRef(0);
  const length = useRef(0);
  const stopping = useRef<Promise<void> | null>(null);
  const done = useRef(false);

  /** Stop the recording once; the file is complete when the promise settles. */
  const stop = () => {
    if (!stopping.current) {
      length.current = startedAt.current ? Math.min(Date.now() - startedAt.current, VOICE_MAX_MS) : 0;
      setElapsed(length.current);
      setStopped(true);
      let finished: Promise<void> = Promise.resolve();
      if (startedAt.current) {
        try {
          finished = recorder.stop().catch(() => {});
        } catch {
          // The recorder was already let go of (the bar is closing).
        }
      }
      stopping.current = finished;
    }
    return stopping.current;
  };

  useEffect(() => {
    let gone = false;
    let tick: ReturnType<typeof setInterval> | null = null;
    (async () => {
      try {
        stopVoice();
        await setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true });
        await recorder.prepareToRecordAsync();
        if (gone) return;
        recorder.record();
        startedAt.current = Date.now();
        tick = setInterval(() => {
          const now = Date.now() - startedAt.current;
          if (now >= VOICE_MAX_MS) {
            if (tick) clearInterval(tick);
            stop();
          } else if (!stopping.current) setElapsed(now);
        }, 200);
      } catch {
        if (!gone && !done.current) {
          done.current = true;
          onCancel('error');
        }
      }
    })();
    return () => {
      gone = true;
      if (tick) clearInterval(tick);
      // Leaving the chat mid-recording: the microphone is let go of, the file is never sent.
      stop().finally(() => setAudioModeAsync({ allowsRecording: false, playsInSilentMode: true }).catch(() => {}));
    };
    // The recorder lives as long as this bar.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const send = async () => {
    if (done.current) return;
    done.current = true;
    await stop();
    const uri = recorder.uri;
    if (!uri) return onCancel('error');
    if (length.current < VOICE_MIN_MS) return onCancel('short');
    onSend(uri, length.current);
  };

  const cancel = () => {
    if (done.current) return;
    done.current = true;
    // Stop while the recorder is still ours: once the bar closes it is let go of.
    stop();
    onCancel();
  };

  return (
    <View style={styles.row} testID="voice-recorder">
      <Pressable onPress={cancel} accessibilityRole="button" testID="voice-cancel" style={({ pressed }) => [styles.cancel, pressed && { transform: [{ translateX: 1 }, { translateY: 1 }] }]}>
        <Txt bold style={styles.cancelText}>
          {t.cancel}
        </Txt>
      </Pressable>
      <View style={styles.meter}>
        <View style={[styles.dot, stopped && styles.dotStopped]} />
        <Txt bold numberOfLines={1} style={styles.time} testID="voice-time">
          {clock(elapsed)} / {clock(VOICE_MAX_MS)}
        </Txt>
        <View style={styles.track}>
          <View style={[styles.fill, { width: `${Math.min(100, (elapsed / VOICE_MAX_MS) * 100)}%` }]} />
        </View>
      </View>
      <ShadowButton size="sm" label={t.send} onPress={send} style={styles.send} testID="voice-send" />
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flex: 1, flexDirection: 'row', alignItems: 'stretch', gap: 6 },
  cancel: {
    height: 44,
    paddingHorizontal: 12,
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderRadius: 11,
    backgroundColor: colors.bg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  cancelText: { fontSize: 13 },
  meter: {
    flex: 1,
    minWidth: 0,
    height: 44,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    paddingHorizontal: 12,
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderRadius: 11,
    backgroundColor: colors.card,
  },
  dot: { width: 10, height: 10, borderRadius: 5, backgroundColor: colors.danger },
  dotStopped: { backgroundColor: colors.inkSoft },
  time: { fontSize: 13, fontVariant: ['tabular-nums'] },
  track: { flex: 1, minWidth: 0, height: 4, borderRadius: 2, backgroundColor: colors.line, overflow: 'hidden' },
  fill: { height: 4, backgroundColor: colors.ink },
  send: { height: 46 },
});
