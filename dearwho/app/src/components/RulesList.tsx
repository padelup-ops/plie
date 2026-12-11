import { StyleSheet, View } from 'react-native';
import { t } from '../i18n';
import { colors } from '../theme';
import { Txt } from './Txt';

export function RulesList() {
  return (
    <View style={styles.card}>
      {t.rules.map((rule, i) => (
        <View key={i} style={[styles.row, i > 0 && styles.divider]}>
          <Txt bold style={styles.index}>
            {i + 1}
          </Txt>
          <Txt style={styles.text}>{rule}</Txt>
        </View>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    paddingHorizontal: 14,
  },
  row: { flexDirection: 'row', gap: 12, paddingVertical: 12 },
  divider: { borderTopWidth: 1, borderTopColor: colors.line },
  index: { width: 14, fontSize: 13.5, lineHeight: 20, color: colors.inkSoft },
  text: { flex: 1, fontSize: 13.5, lineHeight: 20, color: colors.ink },
});
