import { StyleSheet, View } from 'react-native';
import { TAG_EMOJI, type Tag } from '../card';
import { placeLabel, t } from '../i18n';
import { colors, tintOf } from '../theme';
import { Txt } from './Txt';

type Props = {
  name: string;
  /** Country code as the server saw it; `undefined` leaves the line out (one's own card, before any connection). */
  country?: string | null;
  tags: Tag[];
  /** Which tint the round initial takes: the person's number in the chat. */
  tint?: number;
  /** A row among others (a group) rather than one card on its own. */
  compact?: boolean;
  testID?: string;
};

/** Someone's card: their initial, the name they chose, where they are and what they are into. */
export function PersonCard({ name, country, tags, tint = 1, compact = false, testID }: Props) {
  const initial = [...name.trim()][0]?.toUpperCase() ?? '?';
  return (
    <View style={[styles.card, compact && styles.cardCompact]} testID={testID}>
      <View style={[styles.avatar, compact && styles.avatarCompact, { backgroundColor: tintOf(tint) }]}>
        <Txt bold style={[styles.initial, compact && styles.initialCompact]}>
          {initial}
        </Txt>
      </View>
      <View style={[styles.words, compact && styles.wordsCompact]}>
        <Txt bold numberOfLines={1} style={[styles.name, compact && styles.nameCompact]} testID={testID ? `${testID}-name` : undefined}>
          {name}
        </Txt>
        {country !== undefined && <Txt style={styles.place}>{placeLabel(country)}</Txt>}
        {tags.length > 0 && (
          <View style={[styles.tags, compact && styles.tagsCompact]}>
            {tags.map((tag) => (
              <View key={tag} style={styles.tag}>
                <Txt style={styles.tagText}>
                  {TAG_EMOJI[tag]} {t.card.tags[tag]}
                </Txt>
              </View>
            ))}
          </View>
        )}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    alignSelf: 'stretch',
    alignItems: 'center',
    paddingVertical: 22,
    paddingHorizontal: 18,
    borderRadius: 16,
    borderWidth: 2,
    borderColor: colors.ink,
    backgroundColor: colors.card,
  },
  cardCompact: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 12, paddingHorizontal: 14, borderWidth: 1.5, borderRadius: 13 },
  avatar: {
    width: 68,
    height: 68,
    borderRadius: 34,
    borderWidth: 2,
    borderColor: colors.ink,
    alignItems: 'center',
    justifyContent: 'center',
  },
  avatarCompact: { width: 42, height: 42, borderRadius: 21, borderWidth: 1.5 },
  initial: { fontSize: 28, lineHeight: 34 },
  initialCompact: { fontSize: 18, lineHeight: 23 },
  words: { alignSelf: 'stretch', alignItems: 'center', marginTop: 12 },
  wordsCompact: { flex: 1, alignSelf: 'auto', alignItems: 'flex-start', marginTop: 0 },
  name: { fontSize: 23, lineHeight: 28, letterSpacing: -0.5 },
  nameCompact: { fontSize: 16, lineHeight: 21, letterSpacing: -0.2 },
  place: { marginTop: 2, fontSize: 13.5, lineHeight: 19, color: colors.muted },
  tags: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 6, marginTop: 12 },
  tagsCompact: { justifyContent: 'flex-start', marginTop: 6, gap: 5 },
  tag: { paddingVertical: 4, paddingHorizontal: 9, borderRadius: 9, borderWidth: 1, borderColor: colors.line, backgroundColor: colors.bg },
  tagText: { fontSize: 12, lineHeight: 16 },
});
