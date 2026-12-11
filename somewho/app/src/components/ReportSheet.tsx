import { useState } from 'react';
import { Modal, Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { t, type ReportReason } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';
import { ShadowButton } from './ShadowButton';
import { Txt } from './Txt';

const REASONS = Object.keys(t.reasons) as ReportReason[];

type Props = {
  visible: boolean;
  /** People who can be reported, by room number. With a single one, the sheet does not ask who. */
  targets: { i: number; label: string }[];
  onCancel: () => void;
  onSubmit: (reason: ReportReason, target: number) => void;
  /** Block without reporting: nothing goes to moderation. */
  onBlock: (target: number) => void;
  /** Open the sheet that says who to write to. */
  onContact: () => void;
};

/** Bottom sheet to block someone, or to report them and say why. */
export function ReportSheet({ visible, targets, onCancel, onSubmit, onBlock, onContact }: Props) {
  const insets = useSafeAreaInsets();
  const { height } = useWindowDimensions();
  const [reason, setReason] = useState<ReportReason | null>(null);
  const [picked, setPicked] = useState<number | null>(null);

  const group = targets.length > 1;
  const target = group ? picked : (targets[0]?.i ?? null);

  const reset = () => {
    setReason(null);
    setPicked(null);
  };
  const close = () => {
    reset();
    onCancel();
  };

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={close} statusBarTranslucent>
      <Pressable style={styles.backdrop} onPress={close} accessibilityLabel={t.cancel} />
      <View style={styles.anchor} pointerEvents="box-none">
        <ScrollView
          style={[styles.sheet, { maxHeight: height - insets.top - 24 }]}
          contentContainerStyle={{ paddingBottom: Math.max(insets.bottom, 16) + 6 }}
          bounces={false}
          showsVerticalScrollIndicator={false}
        >
          <Txt bold style={styles.title}>
            {t.reportOrBlock}
          </Txt>

          {group && (
            <View style={styles.who}>
              <Txt bold style={styles.whoLabel}>
                {t.reportWho}
              </Txt>
              <View style={styles.chips} accessibilityRole="radiogroup">
                {targets.map(({ i, label }) => {
                  const selected = picked === i;
                  return (
                    <Pressable
                      key={i}
                      onPress={() => setPicked(i)}
                      accessibilityRole="radio"
                      accessibilityState={{ selected }}
                      testID={`target-${i}`}
                      style={[styles.chip, selected && styles.chipOn]}
                    >
                      <Txt bold style={styles.chipText}>
                        {label}
                      </Txt>
                    </Pressable>
                  );
                })}
              </View>
            </View>
          )}

          <View style={styles.blockCard}>
            <Txt style={styles.blockText}>{t.blockText}</Txt>
            <Pressable
              disabled={target === null}
              onPress={() => {
                if (target === null) return;
                reset();
                onBlock(target);
              }}
              accessibilityRole="button"
              accessibilityState={{ disabled: target === null }}
              testID="block-submit"
              style={({ pressed }) => [styles.blockBtn, target === null && styles.blockBtnOff, pressed && styles.blockBtnPressed]}
            >
              <Txt bold style={styles.blockBtnText}>
                {t.block}
              </Txt>
            </Pressable>
          </View>

          <Txt bold style={styles.section}>
            {group ? t.reportTitleGroup : t.reportTitle}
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
              disabled={!reason || target === null}
              testID="report-submit"
              onPress={() => {
                if (!reason || target === null) return;
                reset();
                onSubmit(reason, target);
              }}
            />
          </View>
          <Pressable
            onPress={() => {
              reset();
              onContact();
            }}
            hitSlop={8}
            style={styles.contact}
            testID="report-contact"
          >
            <Txt bold style={styles.contactText}>
              {t.letters.menuHelp}
            </Txt>
          </Pressable>
        </ScrollView>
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
  who: { marginTop: 16, gap: 8 },
  whoLabel: { fontSize: 13 },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  chip: {
    paddingHorizontal: 12,
    paddingVertical: 8,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
  },
  chipOn: { borderColor: colors.ink, backgroundColor: colors.yellow },
  chipText: { fontSize: 13 },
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
  section: { marginTop: 18, fontSize: 15, letterSpacing: -0.2 },
  blockCard: {
    marginTop: 14,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    padding: 14,
    gap: 12,
  },
  blockText: { fontSize: 13, lineHeight: 19, color: colors.muted },
  blockBtn: {
    alignSelf: 'flex-start',
    minHeight: 40,
    justifyContent: 'center',
    paddingHorizontal: 18,
    borderRadius: 11,
    borderWidth: 2,
    borderColor: colors.ink,
    backgroundColor: colors.bg,
  },
  blockBtnOff: { opacity: 0.4 },
  blockBtnPressed: { backgroundColor: colors.line },
  blockBtnText: { fontSize: 14 },
  contact: { alignSelf: 'center', marginTop: 16 },
  contactText: { fontSize: 12.5, color: colors.muted, textDecorationLine: 'underline' },
});
