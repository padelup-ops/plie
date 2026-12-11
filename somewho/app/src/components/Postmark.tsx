import { StyleSheet, View } from 'react-native';
import { flagOf, formatDay, placeName, t } from '../i18n';
import { colors } from '../theme';
import { Txt } from './Txt';

type Props = { country: string | null; at: number | null; team?: boolean };

/** Where a letter comes from and when, set like a postmark: a flag in a ring, the country, the date. */
export function Postmark({ country, at, team }: Props) {
  return (
    <View style={styles.row}>
      <View style={styles.ring}>
        <Txt style={styles.flag}>{team ? '✉️' : flagOf(country)}</Txt>
      </View>
      <View style={styles.words}>
        <Txt bold numberOfLines={1} style={styles.place}>
          {team ? t.letters.fromTeam : placeName(country)}
        </Txt>
        {at !== null && <Txt style={styles.date}>{formatDay(at)}</Txt>}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: 'row', alignItems: 'center', gap: 11 },
  ring: {
    width: 42,
    height: 42,
    borderRadius: 21,
    borderWidth: 1.5,
    borderStyle: 'dashed',
    borderColor: colors.inkSoft,
    alignItems: 'center',
    justifyContent: 'center',
  },
  flag: { fontSize: 20, lineHeight: 25 },
  words: { flex: 1 },
  place: { fontSize: 14.5, letterSpacing: -0.1 },
  date: { marginTop: 1, fontSize: 12, color: colors.inkSoft },
});
