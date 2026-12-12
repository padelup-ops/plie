import { useEffect, useState } from 'react';
import { Linking, Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Logo } from '../components/Logo';
import { LoungePicker } from '../components/LoungePicker';
import { ContactSheet } from '../components/ContactSheet';
import { VoiceSheet } from '../voice/VoiceSheet';
import { PlusSheet } from '../components/PlusSheet';
import { Rise } from '../components/Rise';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { SizePicker } from '../components/SizePicker';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import type { GroupSize } from '../chat/client';
import { HTTP_URL, legalUrl } from '../config';
import { flagOf, formatCount, lang, LANGUAGE_NAMES, t, type Lang } from '../i18n';
import { COUNTRY_NAMES } from '../countries';
import { usePlusUntil } from '../plus/proofs';
import { Globe } from '../globe/Globe';
import { colors, MAX_WIDTH } from '../theme';

type Presence = { online: number | null; lounges: Record<string, number> };

/** People connected right now, in all and in each lounge, refreshed while the screen is shown. */
function usePresence(): Presence {
  const [presence, setPresence] = useState<Presence>({ online: null, lounges: {} });
  useEffect(() => {
    let alive = true;
    const load = () =>
      fetch(`${HTTP_URL}/stats`)
        .then((r) => r.json())
        .then((body) => {
          if (!alive || typeof body.online !== 'number') return;
          setPresence({ online: body.online, lounges: body.lounges && typeof body.lounges === 'object' ? body.lounges : {} });
        })
        .catch(() => {});
    load();
    const timer = setInterval(load, 15_000);
    return () => {
      alive = false;
      clearInterval(timer);
    };
  }, []);
  return presence;
}

type Props = {
  size: GroupSize;
  onSizeChange: (size: GroupSize) => void;
  /** Whether the lounge of the app's language is chosen, rather than the whole world. */
  ownLounge: boolean;
  onLoungeChange: (own: boolean) => void;
  /** Choices of the paid options: another language lounge than one's own, and a single country. */
  plusLang: string | null;
  plusCountry: string | null;
  onPlusChange: (lang: string | null, country: string | null) => void;
  onStart: () => void;
  /** The name on the person's card, and the way to change the card. */
  cardName: string;
  onCard: () => void;
  /** Letters and replies waiting to be read, shown on the way to the mailbox. */
  unread: number;
  onLetters: () => void;
};

export function Home({ size, onSizeChange, ownLounge, onLoungeChange, plusLang, plusCountry, onPlusChange, onStart, cardName, onCard, unread, onLetters }: Props) {
  const plusOn = usePlusUntil() > 0;
  const [plusOpen, setPlusOpen] = useState(false);
  const [contactOpen, setContactOpen] = useState(false);
  const [voiceOpen, setVoiceOpen] = useState(false);
  // Without the options the choices they opened no longer apply.
  const loungeLang = (plusOn && plusLang && plusLang in LANGUAGE_NAMES ? plusLang : lang) as Lang;
  const country = plusOn ? plusCountry : null;
  const countryLabel = country ? `${flagOf(country)} ${COUNTRY_NAMES[lang]?.[country] ?? country}` : null;
  const ownHint = [loungeLang === lang ? t.loungeHintOwn : `${t.plus.language} · ${LANGUAGE_NAMES[loungeLang]}`, countryLabel].filter(Boolean).join(' · ');
  const { online, lounges } = usePresence();
  const { width, height } = useWindowDimensions();
  const insets = useSafeAreaInsets();
  // What is left between the notch and the home bar decides how much is shown: the two choices and the
  // button always, the pitch and the captions only where there is room for them.
  const usable = height - insets.top - insets.bottom;
  const roomy = usable >= 880 || (width >= 600 && usable >= 820);
  const tight = usable < 720;
  // The globe takes what the screen can spare: generous on a tall phone, discreet on a small one.
  const globe = Math.round(Math.max(tight ? 76 : 80, Math.min(width - 150, usable * 0.42 - 235, 250)));
  return (
    <Screen>
      <ScrollView contentContainerStyle={[styles.scroll, !roomy && styles.scrollSnug]} showsVerticalScrollIndicator={false}>
        <View style={styles.hero}>
          <View style={styles.brandRow}>
            <Logo size={28} />
            <Txt bold style={styles.brand}>
              {APP_NAME}
            </Txt>
          </View>
          <Globe size={globe} style={{ marginVertical: Math.round(globe * 0.17) }} />
          <Rise delay={0.55} style={styles.block}>
            <Txt bold style={[styles.title, tight && styles.titleTight, !roomy && styles.titleAlone]}>
              {t.tagline}
            </Txt>
            {roomy && <Txt style={styles.pitch}>{t.pitch}</Txt>}
          </Rise>
          <Rise delay={0.8} style={styles.block}>
            <LoungePicker own={ownLounge} onChange={onLoungeChange} counts={{ world: lounges.world ?? 0, own: lounges[loungeLang] ?? 0 }}
              compact={tight}
              ownLabel={LANGUAGE_NAMES[loungeLang]}
              ownHint={ownHint}
            />
            <SizePicker value={size} onChange={onSizeChange} compact={tight} />
            <ShadowButton label={t.start} onPress={onStart} style={styles.cta} testID="start" />
            <Pressable
              onPress={onLetters}
              accessibilityRole="button"
              testID="letters-open"
              style={({ pressed }) => [styles.letters, tight && styles.lettersTight, pressed && styles.lettersPressed]}
            >
              <Txt style={styles.lettersMark}>✉️</Txt>
              <View style={styles.lettersWords}>
                <Txt bold style={styles.lettersLabel}>
                  {t.letters.entry}
                </Txt>
                {roomy && (
                  <Txt numberOfLines={1} style={styles.lettersHint}>
                    {t.letters.entryHint}
                  </Txt>
                )}
              </View>
              {unread > 0 ? (
                <View style={styles.lettersBadge} testID="letters-unread">
                  <Txt bold style={styles.lettersBadgeText}>
                    {unread}
                  </Txt>
                </View>
              ) : (
                <Txt bold style={styles.lettersArrow}>
                  ›
                </Txt>
              )}
            </Pressable>
          </Rise>
          <View style={styles.onlineRow}>
            {online !== null && online > 0 && (
              <>
                <View style={styles.onlineDot} />
                <Txt bold style={styles.online}>
                  {t.online(formatCount(online))}
                </Txt>
              </>
            )}
          </View>
        </View>
      </ScrollView>
      <Pressable
        onPress={() => setPlusOpen(true)}
        accessibilityRole="button"
        testID="plus-open"
        style={[styles.plus, plusOn && styles.plusOn, { top: insets.top + 12 }]}
      >
        <Txt bold style={styles.plusText}>
          ✦ Plus{countryLabel ? ` · ${flagOf(country)}` : ''}
        </Txt>
      </Pressable>
      <Pressable
        onPress={onCard}
        accessibilityRole="button"
        accessibilityLabel={t.card.edit}
        testID="card-open"
        style={[styles.plus, styles.me, { top: insets.top + 12, maxWidth: Math.max(84, Math.min(150, width / 2 - 76)) }]}
      >
        <Txt bold numberOfLines={1} style={styles.plusText}>
          👤 {cardName}
        </Txt>
      </Pressable>
      <PlusSheet
        visible={plusOpen}
        onClose={() => setPlusOpen(false)}
        choices={{ lang: plusLang, country: plusCountry, onChange: onPlusChange }}
      />
      <View style={styles.footer}>
        <View style={styles.links}>
          <Pressable onPress={() => Linking.openURL(legalUrl(lang))} hitSlop={8}>
            <Txt bold style={styles.link}>
              {t.rulesLink}
            </Txt>
          </Pressable>
          <Pressable onPress={() => setContactOpen(true)} hitSlop={8} testID="contact-open">
            <Txt bold style={styles.link}>
              {t.letters.menuHelp}
            </Txt>
          </Pressable>
          <Pressable onPress={() => setVoiceOpen(true)} hitSlop={8} testID="voice-open">
            <Txt bold style={styles.link}>
              {t.voice.title}
            </Txt>
          </Pressable>
        </View>
        <Txt style={styles.footText}>{t.footer}</Txt>
      </View>
      <ContactSheet visible={contactOpen} onClose={() => setContactOpen(false)} />
      {/* The choice about voice messages can be made, or taken back, from here at any time. */}
      <VoiceSheet visible={voiceOpen} onClose={() => setVoiceOpen(false)} />
    </Screen>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 32 },
  hero: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center', alignItems: 'center' },
  brandRow: { flexDirection: 'row', alignItems: 'center', gap: 9 },
  brand: { fontSize: 15, letterSpacing: -0.2 },
  block: { alignSelf: 'stretch', alignItems: 'center' },
  scrollSnug: { paddingVertical: 14 },
  title: { fontSize: 36, lineHeight: 39, letterSpacing: -1.4, textAlign: 'center', marginBottom: 14 },
  titleTight: { fontSize: 30, lineHeight: 33, letterSpacing: -1.1 },
  titleAlone: { marginBottom: 0 },
  pitch: { maxWidth: 400, fontSize: 14.5, lineHeight: 23, textAlign: 'center', color: colors.muted },
  cta: { alignSelf: 'stretch', maxWidth: 320, width: '100%', marginTop: 26, marginHorizontal: 'auto' },
  letters: {
    alignSelf: 'stretch',
    maxWidth: 320,
    width: '100%',
    marginTop: 12,
    marginHorizontal: 'auto',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 11,
    paddingVertical: 8,
    paddingHorizontal: 13,
    borderRadius: 11,
    borderWidth: 1.5,
    borderColor: colors.ink,
    backgroundColor: colors.card,
  },
  lettersTight: { marginTop: 10, paddingVertical: 5 },
  lettersPressed: { backgroundColor: colors.line },
  lettersMark: { fontSize: 18, lineHeight: 23 },
  lettersWords: { flex: 1 },
  lettersLabel: { fontSize: 14, lineHeight: 19 },
  lettersHint: { fontSize: 12, lineHeight: 17, color: colors.muted },
  lettersArrow: { fontSize: 17, lineHeight: 21, color: colors.inkSoft },
  lettersBadge: { minWidth: 21, height: 21, paddingHorizontal: 6, borderRadius: 11, backgroundColor: colors.yellow, borderWidth: 1.5, borderColor: colors.ink, alignItems: 'center', justifyContent: 'center' },
  lettersBadgeText: { fontSize: 11.5, lineHeight: 15, fontVariant: ['tabular-nums'] },
  onlineRow: { height: 20, marginTop: 18, flexDirection: 'row', alignItems: 'center', gap: 7 },
  onlineDot: { width: 7, height: 7, borderRadius: 4, backgroundColor: '#4f9d57' },
  online: { fontSize: 12.5, color: colors.muted, fontVariant: ['tabular-nums'] },
  plus: {
    position: 'absolute',
    right: 14,
    paddingHorizontal: 10,
    paddingVertical: 6,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.ink,
    backgroundColor: colors.card,
  },
  plusOn: { backgroundColor: colors.yellow },
  me: { right: 'auto', left: 14 },
  plusText: { fontSize: 12.5 },
  footer: {
    borderTopWidth: 1,
    borderTopColor: colors.line,
    paddingVertical: 14,
    paddingHorizontal: 20,
    alignItems: 'center',
    gap: 6,
  },
  links: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', columnGap: 16, rowGap: 4 },
  link: { fontSize: 12.5, textDecorationLine: 'underline' },
  footText: { fontSize: 11.5, letterSpacing: 0.2, color: colors.inkSoft },
});
