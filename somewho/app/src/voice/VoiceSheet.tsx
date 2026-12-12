import { StyleSheet, View } from 'react-native';
import { ShadowButton } from '../components/ShadowButton';
import { Sheet, SheetActions } from '../components/Sheet';
import { Txt } from '../components/Txt';
import { t } from '../i18n';
import { colors } from '../theme';
import { setVoiceConsent, useVoiceConsent } from './consent';

type Props = {
  visible: boolean;
  onClose: () => void;
  /** Called after the choice is kept, with what it is. */
  onChange?: (on: boolean) => void;
};

/**
 * Where someone chooses to take voice messages, or stops taking them. It says what a voice message
 * is here before anything is switched on: who can send one, that nothing plays by itself, and that
 * a recording can be reported.
 */
export function VoiceSheet({ visible, onClose, onChange }: Props) {
  const on = useVoiceConsent() === true;
  const choose = (next: boolean) => {
    setVoiceConsent(next);
    onChange?.(next);
    onClose();
  };
  return (
    <Sheet visible={visible} title={t.voice.title} text={on ? t.voice.isOn : t.voice.intro} onClose={onClose}>
      <View style={styles.points}>
        {t.voice.points.map((point) => (
          <View key={point} style={styles.point}>
            <View style={styles.bullet} />
            <Txt style={styles.pointText}>{point}</Txt>
          </View>
        ))}
      </View>
      {on ? (
        <SheetActions onCancel={onClose} cancelLabel={t.close}>
          <ShadowButton label={t.voice.off} size="md" onPress={() => choose(false)} testID="voice-off" />
        </SheetActions>
      ) : (
        <SheetActions onCancel={() => choose(false)} cancelLabel={t.voice.decline}>
          <ShadowButton label={t.voice.accept} size="md" onPress={() => choose(true)} testID="voice-accept" />
        </SheetActions>
      )}
    </Sheet>
  );
}

const styles = StyleSheet.create({
  points: { marginTop: 14, gap: 9 },
  point: { flexDirection: 'row', alignItems: 'flex-start', gap: 10 },
  bullet: { width: 6, height: 6, borderRadius: 3, marginTop: 7, backgroundColor: colors.ink },
  pointText: { flex: 1, fontSize: 13.5, lineHeight: 20 },
});
