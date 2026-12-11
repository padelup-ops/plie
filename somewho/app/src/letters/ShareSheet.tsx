import { useRef, useState } from 'react';
import { StyleSheet, useWindowDimensions, View } from 'react-native';
import { APP_NAME } from '../brand';
import { ShadowButton } from '../components/ShadowButton';
import { Sheet, SheetActions } from '../components/Sheet';
import { SHARE_URL } from '../config';
import { t } from '../i18n';
import { colors } from '../theme';
import { shareLetter } from './share';
import { CARD, ShareCard, type CardRef } from './ShareCard';

type Props = {
  visible: boolean;
  text: string;
  /** Where and when a letter received was written; null for one's own letter. */
  from: { country: string | null; at: number } | null;
  onClose: () => void;
  onNews: (message: string) => void;
};

/** Shows the picture a letter becomes, and sends it to the share sheet of the phone. */
export function ShareSheet({ visible, text, from, onClose, onNews }: Props) {
  const card: CardRef = useRef(null);
  const [busy, setBusy] = useState(false);
  const { height } = useWindowDimensions();
  // The card keeps its full size for the picture; what is shown is a reduction of it that fits the sheet.
  const scale = Math.max(0.3, Math.min(0.6, (height - 250) / CARD.height));

  const share = async () => {
    if (busy) return;
    setBusy(true);
    const words = `“${text.trim()}”\n\n${from ? t.letters.cardReceived : t.letters.cardSent} · ${APP_NAME}\n${SHARE_URL}`;
    const result = await shareLetter(card, words);
    setBusy(false);
    if (result === 'copied') onNews(t.letters.shareCopied);
    if (result !== 'failed') onClose();
  };

  return (
    <Sheet visible={visible} title={t.letters.share} onClose={onClose}>
      <View style={[styles.frame, { width: CARD.width * scale + 4, height: CARD.height * scale + 4 }]}>
        <View style={[styles.reduced, { transform: [{ scale }] }]}>
          <ShareCard cardRef={card} text={text} from={from} />
        </View>
      </View>
      <SheetActions onCancel={onClose}>
        <ShadowButton label={t.letters.share} size="md" disabled={busy} onPress={share} testID="share-confirm" />
      </SheetActions>
    </Sheet>
  );
}

const styles = StyleSheet.create({
  frame: { alignSelf: 'center', marginTop: 14, borderWidth: 2, borderColor: colors.ink, borderRadius: 12, overflow: 'hidden', backgroundColor: colors.bg },
  reduced: { width: CARD.width, height: CARD.height, transformOrigin: 'top left' },
});
