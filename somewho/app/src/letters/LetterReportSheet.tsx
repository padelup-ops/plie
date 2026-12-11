import { useState } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';
import type { ReportReason } from './api';
import { t } from '../i18n';
import { colors } from '../theme';
import { ShadowButton } from '../components/ShadowButton';
import { Sheet, SheetActions } from '../components/Sheet';
import { Txt } from '../components/Txt';

const REASONS = Object.keys(t.letters.reasons) as ReportReason[];

type Props = {
  visible: boolean;
  /** What is being reported: a letter received, or the reply to a letter sent. */
  kind: 'letter' | 'reply';
  onCancel: () => void;
  onSubmit: (reason: ReportReason) => void;
};

/** Asks why the letter or the reply is being reported. */
export function LetterReportSheet({ visible, kind, onCancel, onSubmit }: Props) {
  const [reason, setReason] = useState<ReportReason | null>(null);
  const close = () => {
    setReason(null);
    onCancel();
  };
  return (
    <Sheet visible={visible} title={kind === 'reply' ? t.letters.reportTitleReply : t.letters.reportTitle} text={t.letters.reportText} onClose={close}>
      <View style={styles.list} accessibilityRole="radiogroup">
        {REASONS.map((key, i) => {
          const selected = reason === key;
          return (
            <Pressable
              key={key}
              onPress={() => setReason(key)}
              accessibilityRole="radio"
              accessibilityState={{ selected }}
              testID={`reason-${key}`}
              style={[styles.row, i > 0 && styles.divider, selected && styles.rowOn]}
            >
              <View style={[styles.radio, selected && styles.radioOn]} />
              <Txt bold={selected} style={styles.rowText}>
                {t.letters.reasons[key]}
              </Txt>
            </Pressable>
          );
        })}
      </View>
      <SheetActions onCancel={close}>
        <ShadowButton
          label={t.letters.reportConfirm}
          size="md"
          disabled={!reason}
          testID="report-submit"
          onPress={() => {
            if (!reason) return;
            setReason(null);
            onSubmit(reason);
          }}
        />
      </SheetActions>
    </Sheet>
  );
}

const styles = StyleSheet.create({
  list: {
    marginTop: 16,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    overflow: 'hidden',
  },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 14, minHeight: 46 },
  rowOn: { backgroundColor: '#fde9e1' },
  divider: { borderTopWidth: 1, borderTopColor: colors.line },
  radio: { width: 18, height: 18, borderRadius: 9, borderWidth: 2, borderColor: colors.ink, backgroundColor: colors.card },
  radioOn: { backgroundColor: colors.ink },
  rowText: { flex: 1, fontSize: 14.5 },
});
