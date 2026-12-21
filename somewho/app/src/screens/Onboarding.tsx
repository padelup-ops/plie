import { useState } from 'react';
import { Linking, Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import { ContactSheet } from '../components/ContactSheet';
import { Logo } from '../components/Logo';
import { Rise } from '../components/Rise';
import { RulesList } from '../components/RulesList';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { TermsSheet, termsTitle } from '../components/TermsSheet';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import { legalUrl } from '../config';
import { lang, t } from '../i18n';
import { Globe } from '../globe/Globe';
import { colors, MAX_WIDTH } from '../theme';

/** The very first screen: the globe comes alive, then the words, then the way in. */
function Welcome({ onNext }: { onNext: () => void }) {
  const { width, height } = useWindowDimensions();
  const globe = Math.round(Math.max(170, Math.min(width - 110, height * 0.36, 330)));
  return (
    <Screen>
      <View style={styles.welcome}>
        <Rise style={styles.brand}>
          <Logo size={30} />
          <Txt bold style={styles.brandName}>
            {APP_NAME}
          </Txt>
        </Rise>
        <View style={styles.stage}>
          <Globe size={globe} />
        </View>
        <View style={styles.words}>
          <Rise delay={1.15}>
            <Txt bold style={styles.welcomeTitle} testID="welcome-title">
              {t.welcomeTitle}
            </Txt>
          </Rise>
          <Rise delay={1.4}>
            <Txt style={styles.welcomeText}>{t.welcomeText}</Txt>
          </Rise>
          <Rise delay={1.75} style={styles.welcomeCta}>
            <ShadowButton label={t.welcomeCta} onPress={onNext} testID="welcome-next" />
          </Rise>
        </View>
      </View>
    </Screen>
  );
}

/** First launch: a welcome, then the rules and the confirmation that the person is an adult. */
export function Onboarding({ onAccept }: { onAccept: () => void }) {
  const [step, setStep] = useState<'welcome' | 'rules'>('welcome');
  const [checked, setChecked] = useState(false);
  const [contactOpen, setContactOpen] = useState(false);
  const [termsOpen, setTermsOpen] = useState(false);
  if (step === 'welcome') return <Welcome onNext={() => setStep('rules')} />;
  return (
    <Screen>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <Rise style={styles.inner}>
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
          <View style={styles.links}>
            <Pressable onPress={() => setTermsOpen(true)} hitSlop={8} testID="terms">
              <Txt bold style={styles.moreText}>
                {termsTitle()}
              </Txt>
            </Pressable>
            <Pressable onPress={() => Linking.openURL(legalUrl(lang))} hitSlop={8} testID="rules-details">
              <Txt bold style={styles.moreText}>
                {t.rulesLink}
              </Txt>
            </Pressable>
            <Pressable onPress={() => setContactOpen(true)} hitSlop={8} testID="contact-open">
              <Txt bold style={styles.moreText}>
                {t.letters.menuHelp}
              </Txt>
            </Pressable>
          </View>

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
        </Rise>
      </ScrollView>
      <ContactSheet visible={contactOpen} onClose={() => setContactOpen(false)} />
      <TermsSheet visible={termsOpen} onClose={() => setTermsOpen(false)} />
    </Screen>
  );
}

const styles = StyleSheet.create({
  welcome: {
    flex: 1,
    width: '100%',
    maxWidth: MAX_WIDTH,
    alignSelf: 'center',
    paddingHorizontal: 26,
    paddingTop: 18,
    paddingBottom: 22,
  },
  stage: { flex: 1, minHeight: 230, alignItems: 'center', justifyContent: 'center' },
  words: { alignItems: 'center' },
  welcomeTitle: { fontSize: 40, lineHeight: 42, letterSpacing: -1.6, textAlign: 'center' },
  welcomeText: { maxWidth: 340, marginTop: 14, fontSize: 15, lineHeight: 24, textAlign: 'center', color: colors.muted },
  welcomeCta: { alignSelf: 'stretch', maxWidth: 340, width: '100%', marginTop: 26, marginHorizontal: 'auto' },

  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 28 },
  inner: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 10, marginBottom: 26 },
  brandName: { fontSize: 15, letterSpacing: -0.2 },
  title: { fontSize: 30, lineHeight: 33, letterSpacing: -1, marginBottom: 18 },
  links: { flexDirection: 'row', flexWrap: 'wrap', columnGap: 18, rowGap: 10, marginTop: 12 },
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
