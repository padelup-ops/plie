import { useState } from 'react';
import { Modal, Pressable, StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { t, type ReportReason } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';
import { ShadowButton } from './ShadowButton';
import { Txt } from './Txt';

const REASONS = Object.keys(t.reasons) as ReportReason[];

type Props = { visible: boolean; onCancel: () => void; onSubmit: (reason: ReportReason) => void };

/** Bottom sheet asking why the person is being reported. */
export function ReportSheet({ visible, onCancel, onSubmit }: Props) {
  const insets = useSafeAreaInsets();
  const [reason, setReason] = useState<ReportReason | null>(null);

  const close = () => {
    setReason(null);
    onCancel();
  };

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={close} statusBarTranslucent>
      <Pressable style={styles.backdrop} onPress={close} accessibilityLabel={t.cancel} />
      <View style={styles.anchor} pointerEvents="box-none">
        <View style={[styles.sheet, { paddingBottom: Math.max(insets.bottom, 16) + 6 }]}>
          <Txt bold style={styles.title}>
            {t.reportTitle}
          </Txt>
          <Txt style={styles.text}>{t.reportText}</Txt>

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
                    {t.reasons[key]}
                  </Txt>
                </Pressable>
              );
            })}
          </View>

          <View style={styles.actions}>
            <Pressable onPress={close} style={styles.cancel} hitSlop={6} testID="report-cancel">
              <Txt bold style={styles.cancelText}>
                {t.cancel}
              </Txt>
            </Pressable>
            <ShadowButton
              label={t.reportConfirm}
              size="md"
              disabled={!reason}
              testID="report-submit"
              onPress={() => {
                if (!reason) return;
                setReason(null);
                onSubmit(reason);
              }}
            />
          </View>
        </View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  backdrop: { ...StyleSheet.absoluteFill, backgroundColor: 'rgba(59, 43, 33, 0.45)' },
  anchor: { flex: 1, justifyContent: 'flex-end', alignItems: 'center' },
  sheet: {
    width: '100%',
    maxWidth: MAX_WIDTH,
    backgroundColor: colors.bg,
    borderTopLeftRadius: 18,
    borderTopRightRadius: 18,
    borderWidth: 2,
    borderBottomWidth: 0,
    borderColor: colors.ink,
    paddingHorizontal: 18,
    paddingTop: 20,
  },
  title: { fontSize: 19, letterSpacing: -0.4 },
  text: { marginTop: 6, fontSize: 13, lineHeight: 19, color: colors.muted },
  list: {
    marginTop: 16,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    overflow: 'hidden',
  },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 14, minHeight: 48 },
  rowOn: { backgroundColor: '#fdf0c8' },
  divider: { borderTopWidth: 1, borderTopColor: colors.line },
  radio: {
    width: 18,
    height: 18,
    borderRadius: 9,
    borderWidth: 2,
    borderColor: colors.ink,
    backgroundColor: colors.card,
  },
  radioOn: { backgroundColor: colors.ink },
  rowText: { flex: 1, fontSize: 14.5 },
  actions: { flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 18, marginTop: 18 },
  cancel: { paddingVertical: 8 },
  cancelText: { fontSize: 13.5, color: colors.muted },
});
