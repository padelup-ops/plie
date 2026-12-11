import type { ComponentRef, RefObject } from 'react';
import { StyleSheet, View } from 'react-native';
import { APP_NAME } from '../brand';
import { Airmail } from '../components/Airmail';
import { Logo } from '../components/Logo';
import { Paper } from '../components/Paper';
import { Postmark } from '../components/Postmark';
import { Txt } from '../components/Txt';
import { t } from '../i18n';
import { colors } from '../theme';

/** The card is laid out at this size and photographed three times larger. */
export const CARD = { width: 360, height: 640 };

/** The card as the screen holds it, to be photographed. */
export type CardRef = RefObject<ComponentRef<typeof View> | null>;

type Props = {
  cardRef: CardRef;
  text: string;
  /** Where and when a letter received was written; null for one's own letter. */
  from: { country: string | null; at: number } | null;
};

/** A short letter is set larger, so the card never looks empty nor overflows. */
function sizeOf(text: string) {
  if (text.length <= 110) return { fontSize: 20, lineHeight: 31 };
  if (text.length <= 210) return { fontSize: 17.5, lineHeight: 28 };
  return { fontSize: 15.5, lineHeight: 25 };
}

/** A letter as a picture to post elsewhere: the words, the country they came from, and the name of the app. */
export function ShareCard({ cardRef, text, from }: Props) {
  return (
    <View ref={cardRef} collapsable={false} style={styles.card} testID="share-card">
      <Airmail height={10} style={styles.edgeTop} />
      <Airmail height={10} style={styles.edgeBottom} />
      <View style={styles.brandRow}>
        <Logo size={30} />
        <Txt bold style={styles.brand}>
          {APP_NAME}
        </Txt>
      </View>
      <View style={styles.middle}>
        <Txt bold style={styles.label}>
          {from ? t.letters.cardReceived : t.letters.cardSent}
        </Txt>
        <Paper>
          {from && <Postmark country={from.country} at={from.at} />}
          <Txt numberOfLines={15} style={[sizeOf(text), from && styles.afterMark]}>
            {text}
          </Txt>
        </Paper>
      </View>
      <View style={styles.foot}>
        <Txt bold style={styles.tagline}>
          {t.letters.tagline}
        </Txt>
        <Txt numberOfLines={3} style={styles.pitch}>
          {t.letters.pitch}
        </Txt>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: { width: CARD.width, height: CARD.height, backgroundColor: colors.bg, paddingHorizontal: 26, paddingTop: 50, paddingBottom: 44 },
  edgeTop: { position: 'absolute', top: 0, left: 0, right: 0 },
  edgeBottom: { position: 'absolute', bottom: 0, left: 0, right: 0 },
  brandRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 9 },
  brand: { fontSize: 17, letterSpacing: -0.3 },
  middle: { flex: 1, justifyContent: 'center' },
  label: { marginBottom: 10, fontSize: 11.5, letterSpacing: 0.6, textTransform: 'uppercase', color: colors.inkSoft },
  afterMark: { marginTop: 16 },
  foot: { alignItems: 'center' },
  tagline: { fontSize: 21, letterSpacing: -0.6, textAlign: 'center' },
  pitch: { marginTop: 6, maxWidth: 270, fontSize: 12.5, lineHeight: 18, textAlign: 'center', color: colors.muted },
});
