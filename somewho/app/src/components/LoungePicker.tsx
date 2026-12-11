import { Pressable, StyleSheet, View } from 'react-native';
import { formatCount, t } from '../i18n';
import { colors } from '../theme';
import { Txt } from './Txt';

type Props = {
  /** Whether the lounge of the app's language is chosen, rather than the whole world. */
  own: boolean;
  onChange: (own: boolean) => void;
  /** People waiting or chatting in each of the two lounges right now. */
  counts: { world: number; own: number };
  /** Small screen: no caption, less air. */
  compact?: boolean;
  /** Name and caption of the language lounge when it is not the app's own (a paid option). */
  ownLabel?: string;
  ownHint?: string;
};

/** Choice of who to meet: the whole world, or only people whose app is in the same language. */
export function LoungePicker({ own, onChange, counts, compact = false, ownLabel = t.loungeOwn, ownHint = t.loungeHintOwn }: Props) {
  const options = [
    { key: false, label: `🌍 ${t.loungeWorld}`, count: counts.world, hint: t.loungeHintWorld, testID: 'lounge-world' },
    { key: true, label: ownLabel, count: counts.own, hint: ownHint, testID: 'lounge-own' },
  ];
  return (
    <View style={[styles.root, compact && styles.rootCompact]}>
      <Txt bold style={styles.label}>
        {t.loungeLabel}
      </Txt>
      <View style={styles.row} accessibilityRole="radiogroup">
        {options.map((option) => {
          const selected = option.key === own;
          return (
            <Pressable
              key={String(option.key)}
              onPress={() => onChange(option.key)}
              accessibilityRole="radio"
              accessibilityState={{ selected }}
              accessibilityLabel={option.hint}
              testID={option.testID}
              style={[styles.option, selected && styles.optionOn]}
            >
              <Txt bold numberOfLines={1} style={[styles.name, !selected && styles.nameOff]}>
                {option.label}
              </Txt>
              {option.count > 0 && (
                <View style={styles.count}>
                  <View style={styles.dot} />
                  <Txt bold style={styles.countText}>
                    {formatCount(option.count)}
                  </Txt>
                </View>
              )}
            </Pressable>
          );
        })}
      </View>
      {!compact && <Txt style={styles.hint}>{own ? ownHint : t.loungeHintWorld}</Txt>}
    </View>
  );
}

const styles = StyleSheet.create({
  root: { alignSelf: 'stretch', alignItems: 'center', marginTop: 26 },
  rootCompact: { marginTop: 18 },
  label: { fontSize: 13, letterSpacing: 0.1, marginBottom: 10 },
  row: { flexDirection: 'row', gap: 10, alignSelf: 'stretch', maxWidth: 320, width: '100%', marginHorizontal: 'auto' },
  option: {
    flex: 1,
    height: 48,
    paddingHorizontal: 10,
    borderRadius: 11,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
  },
  optionOn: { borderWidth: 2, borderColor: colors.ink, backgroundColor: colors.yellow },
  name: { flexShrink: 1, fontSize: 14.5 },
  nameOff: { color: colors.muted },
  count: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  dot: { width: 6, height: 6, borderRadius: 3, backgroundColor: '#4f9d57' },
  countText: { fontSize: 11.5, color: colors.ink, fontVariant: ['tabular-nums'] },
  hint: { marginTop: 9, fontSize: 12.5, lineHeight: 17, textAlign: 'center', color: colors.muted },
});
