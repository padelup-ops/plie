import { Pressable, StyleSheet, View } from 'react-native';
import type { GroupSize } from '../chat/client';
import { t } from '../i18n';
import { colors } from '../theme';
import { Txt } from './Txt';

const SIZES: GroupSize[] = [2, 3, 4];

/** Choice of how many people take part in the chat, the person included. */
export function SizePicker({ value, onChange }: { value: GroupSize; onChange: (size: GroupSize) => void }) {
  return (
    <View style={styles.root}>
      <Txt bold style={styles.label}>
        {t.sizeLabel}
      </Txt>
      <View style={styles.row} accessibilityRole="radiogroup">
        {SIZES.map((size) => {
          const selected = size === value;
          return (
            <Pressable
              key={size}
              onPress={() => onChange(size)}
              accessibilityRole="radio"
              accessibilityState={{ selected }}
              accessibilityLabel={t.sizeHint(size)}
              testID={`size-${size}`}
              style={[styles.option, selected && styles.optionOn]}
            >
              <Txt bold style={[styles.number, !selected && styles.numberOff]}>
                {size}
              </Txt>
            </Pressable>
          );
        })}
      </View>
      <Txt style={styles.hint}>{t.sizeHint(value)}</Txt>
    </View>
  );
}

const styles = StyleSheet.create({
  root: { alignSelf: 'stretch', alignItems: 'center', marginTop: 30 },
  label: { fontSize: 13, letterSpacing: 0.1, marginBottom: 10 },
  row: { flexDirection: 'row', gap: 10 },
  option: {
    width: 64,
    height: 48,
    borderRadius: 11,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
    alignItems: 'center',
    justifyContent: 'center',
  },
  optionOn: { borderWidth: 2, borderColor: colors.ink, backgroundColor: colors.yellow },
  number: { fontSize: 19 },
  numberOff: { color: colors.muted },
  hint: { marginTop: 9, fontSize: 12.5, color: colors.muted },
});
