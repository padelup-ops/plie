import { Linking, Pressable, StyleSheet } from 'react-native';
import { APP_NAME } from '../brand';
import { supportUrl } from '../config';
import { useContact } from '../contact';
import { lang, t } from '../i18n';
import { colors } from '../theme';
import { ShadowButton } from './ShadowButton';
import { Sheet, SheetActions } from './Sheet';
import { Txt } from './Txt';

/** Who to write to, inside the app: the address itself, a button that opens an email, and the help page. */
export function ContactSheet({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const contact = useContact(visible);
  const write = () => Linking.openURL(contact ? `mailto:${contact}?subject=${encodeURIComponent(APP_NAME)}` : supportUrl(lang));
  return (
    <Sheet visible={visible} title={t.letters.menuHelp} text={t.contactText} onClose={onClose}>
      {contact && (
        <Pressable onPress={write} accessibilityRole="link" style={styles.address}>
          <Txt bold selectable style={styles.addressText} testID="contact-email">
            {contact}
          </Txt>
        </Pressable>
      )}
      <Pressable onPress={() => Linking.openURL(supportUrl(lang))} hitSlop={8} style={styles.more} testID="contact-help">
        <Txt bold style={styles.moreText}>
          {t.readMore}
        </Txt>
      </Pressable>
      <SheetActions onCancel={onClose} cancelLabel={t.close}>
        <ShadowButton label={contact ? t.contactWrite : t.readMore} size="md" onPress={write} testID="contact-write" />
      </SheetActions>
    </Sheet>
  );
}

const styles = StyleSheet.create({
  address: {
    marginTop: 14,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    paddingHorizontal: 14,
    paddingVertical: 14,
  },
  addressText: { fontSize: 15.5, textAlign: 'center' },
  more: { alignSelf: 'center', marginTop: 12 },
  moreText: { fontSize: 13, color: colors.muted, textDecorationLine: 'underline' },
});
