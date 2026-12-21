import { Linking, Platform, Pressable, ScrollView, StyleSheet, useWindowDimensions } from 'react-native';
import { APPLE_EULA_URL, legalUrl } from '../config';
import { lang, t } from '../i18n';
import { colors } from '../theme';
import { RulesList } from './RulesList';
import { Sheet, SheetActions } from './Sheet';
import { Txt } from './Txt';

/** The title of the terms, the same wherever they are linked. */
export const termsTitle = () => `${t.plus.terms} (EULA)`;

/**
 * The terms of use, read inside the app: the rules, with the sentence that says nothing objectionable and
 * nobody abusive is tolerated, then the full text on the server and, on the iPhone, Apple's licence agreement.
 */
export function TermsSheet({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const { height } = useWindowDimensions();
  return (
    <Sheet visible={visible} title={termsTitle()} text={t.termsText} onClose={onClose}>
      <ScrollView style={[styles.scroll, { maxHeight: Math.round(height * 0.46) }]} showsVerticalScrollIndicator={false}>
        <RulesList />
        <Pressable onPress={() => Linking.openURL(legalUrl(lang))} hitSlop={8} style={styles.link} testID="terms-full">
          <Txt bold style={styles.linkText}>
            {t.rulesLink}
          </Txt>
        </Pressable>
        {Platform.OS !== 'android' && (
          <Pressable onPress={() => Linking.openURL(APPLE_EULA_URL)} hitSlop={8} style={styles.link} testID="terms-apple">
            <Txt bold style={styles.linkText}>
              {t.termsApple}
            </Txt>
          </Pressable>
        )}
      </ScrollView>
      <SheetActions onCancel={onClose} cancelLabel={t.close} />
    </Sheet>
  );
}

const styles = StyleSheet.create({
  scroll: { marginTop: 14 },
  link: { marginTop: 12 },
  linkText: { fontSize: 13, color: colors.ink, textDecorationLine: 'underline' },
});
