import { useState } from 'react';
import { Linking, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { Logo } from '../components/Logo';
import { RulesList } from '../components/RulesList';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import { LEGAL_URL } from '../config';
import { t } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';

/** First launch: the rules, and the confirmation that the person is an adult. */
export function Onboarding({ onAccept }: { onAccept: () => void }) {
  const [checked, setChecked] = useState(false);
  return (
    <Screen>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <View style={styles.inner}>
          <View style={styles.brand}>
            <Logo size={34} />
            <Txt bold style={styles.brandName}>
              {APP_NAME}
            </Txt>
          </View>
          <Txt bold style={styles.title}>
            {t.rulesTitle}
          </Txt>
          <RulesList />
          <Pressable onPress={() => Linking.openURL(LEGAL_URL)} hitSlop={8} style={styles.more}>
            <Txt bold style={styles.moreText}>
              {t.readMore}
            </Txt>
          </Pressable>

          <Pressable
            onPress={() => setChecked((v) => !v)}
            accessibilityRole="checkbox"
            accessibilityState={{ checked }}
            testID="accept-rules"
            style={styles.check}
          >
            <View style={[styles.box, checked && styles.boxOn]}>
              {checked && (
                <Txt bold style={styles.tick}>
                  ✓
                </Txt>
              )}
            </View>
            <Txt bold style={styles.checkLabel}>
              {t.accept}
            </Txt>
          </Pressable>
          <ShadowButton label={t.continue} onPress={onAccept} disabled={!checked} testID="continue" />
        </View>
      </ScrollView>
    </Screen>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 28 },
  inner: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 10, marginBottom: 26 },
  brandName: { fontSize: 15, letterSpacing: -0.2 },
  title: { fontSize: 30, lineHeight: 33, letterSpacing: -1, marginBottom: 18 },
  more: { alignSelf: 'flex-start', marginTop: 12 },
  moreText: { fontSize: 12.5, textDecorationLine: 'underline', color: colors.ink },
  check: { flexDirection: 'row', alignItems: 'center', gap: 12, marginTop: 26, marginBottom: 20 },
  box: {
    width: 24,
    height: 24,
    borderRadius: 7,
    borderWidth: 2,
    borderColor: colors.ink,
    backgroundColor: colors.card,
    alignItems: 'center',
    justifyContent: 'center',
  },
  boxOn: { backgroundColor: colors.yellow },
  tick: { fontSize: 14, lineHeight: 17 },
  checkLabel: { flex: 1, fontSize: 14, lineHeight: 20 },
});
