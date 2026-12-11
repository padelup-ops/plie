import type { ReactNode } from 'react';
import { Modal, Pressable, StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { t } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';
import { Txt } from './Txt';

type Props = { visible: boolean; title: string; text?: string; onClose: () => void; children: ReactNode };

/** A panel that slides over the bottom of the screen; touching outside closes it. */
export function Sheet({ visible, title, text, onClose, children }: Props) {
  const insets = useSafeAreaInsets();
  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={onClose} statusBarTranslucent>
      <Pressable style={styles.backdrop} onPress={onClose} accessibilityLabel={t.close} />
      <View style={styles.anchor} pointerEvents="box-none">
        <View style={[styles.sheet, { paddingBottom: Math.max(insets.bottom, 16) + 6 }]}>
          <Txt bold style={styles.title}>
            {title}
          </Txt>
          {text ? <Txt style={styles.text}>{text}</Txt> : null}
          {children}
        </View>
      </View>
    </Modal>
  );
}

/** The row of actions at the foot of a sheet: a quiet way out on the left of the main button. */
export function SheetActions({ onCancel, cancelLabel, children }: { onCancel: () => void; cancelLabel?: string; children?: ReactNode }) {
  return (
    <View style={styles.actions}>
      <Pressable onPress={onCancel} style={styles.cancel} hitSlop={6} testID="sheet-cancel">
        <Txt bold style={styles.cancelText}>
          {cancelLabel ?? t.cancel}
        </Txt>
      </Pressable>
      {children}
    </View>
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
  text: { marginTop: 6, fontSize: 13.5, lineHeight: 20, color: colors.muted },
  actions: { flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 18, marginTop: 18 },
  cancel: { paddingVertical: 8 },
  cancelText: { fontSize: 13.5, color: colors.muted },
});
