import { useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Linking, Modal, Pressable, ScrollView, StyleSheet, TextInput, useWindowDimensions, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { legalUrl, TERMS_URL } from '../config';
import { COUNTRY_NAMES } from '../countries';
import { flagOf, formatDateTime, lang, LANGUAGE_NAMES, t, type Lang } from '../i18n';
import { usePlusUntil } from '../plus/proofs';
import { buy, canPurchase, loadOffers, manage, restore, type Offer } from '../plus/purchases';
import { colors, fonts, MAX_WIDTH } from '../theme';
import { ShadowButton } from './ShadowButton';
import { Txt } from './Txt';

const LANGS = Object.keys(LANGUAGE_NAMES) as Lang[];

type Props = {
  visible: boolean;
  onClose: () => void;
  /** Called once a purchase (or a restored one) has switched the options on. */
  onBought?: () => void;
  /** The choices the options open, shown once they are on. Left out where there is nothing to choose (in a chat). */
  choices?: {
    lang: string | null;
    country: string | null;
    onChange: (lang: string | null, country: string | null) => void;
  };
};

/** Bottom sheet of Somewho Plus: what it gives and how to get it, then, once on, the choices it opens. */
export function PlusSheet({ visible, onClose, onBought, choices }: Props) {
  const insets = useSafeAreaInsets();
  const { height } = useWindowDimensions();
  const until = usePlusUntil();
  const [offers, setOffers] = useState<Offer[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [query, setQuery] = useState('');

  useEffect(() => {
    if (!visible) return;
    setMessage(null);
    setQuery('');
    if (until || !canPurchase) return;
    let alive = true;
    setOffers(null);
    loadOffers().then((list) => alive && setOffers(list));
    return () => {
      alive = false;
    };
  }, [visible, until]);

  const countries = useMemo(() => {
    const names = COUNTRY_NAMES[lang] ?? {};
    const needle = query.trim().toLocaleLowerCase();
    return Object.entries(names)
      .filter(([, name]) => !needle || name.toLocaleLowerCase().includes(needle))
      .sort((a, b) => a[1].localeCompare(b[1], lang));
  }, [query]);

  const purchase = async (offer: Offer) => {
    if (busy) return;
    setBusy(true);
    setMessage(null);
    try {
      if (await buy(offer)) onBought?.();
    } catch {
      setMessage(t.plus.failed);
    }
    setBusy(false);
  };

  const restorePurchases = async () => {
    if (busy) return;
    setBusy(true);
    setMessage(null);
    if (await restore()) onBought?.();
    else setMessage(t.plus.nothingToRestore);
    setBusy(false);
  };

  const sub = offers?.find((o) => o.kind === 'sub');
  const pass = offers?.find((o) => o.kind === 'pass');
  const chosenLang = choices?.lang ?? lang;

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={onClose} statusBarTranslucent>
      <Pressable style={styles.backdrop} onPress={onClose} accessibilityLabel={t.plus.close} />
      <View style={styles.anchor} pointerEvents="box-none">
        <View style={[styles.sheet, { maxHeight: height - insets.top - 24 }]}>
          <ScrollView
            contentContainerStyle={{ paddingBottom: Math.max(insets.bottom, 16) + 8 }}
            keyboardShouldPersistTaps="handled"
            showsVerticalScrollIndicator={false}
          >
            <View style={styles.head}>
              <Txt bold style={styles.badge}>
                ✦ {t.plus.open}
              </Txt>
              <Pressable onPress={onClose} hitSlop={10} testID="plus-close">
                <Txt bold style={styles.close}>
                  {t.plus.close}
                </Txt>
              </Pressable>
            </View>

            {until ? (
              <>
                <Txt bold style={styles.title} testID="plus-active">
                  {t.plus.activeTitle}
                </Txt>
                <Txt style={styles.sub}>{t.plus.activeUntil(formatDateTime(until))}</Txt>

                {choices && (
                  <>
                    <Txt bold style={styles.label}>
                      {t.plus.language}
                    </Txt>
                    <View style={styles.chips} accessibilityRole="radiogroup">
                      {LANGS.map((code) => {
                        const selected = code === chosenLang;
                        return (
                          <Pressable
                            key={code}
                            onPress={() => choices.onChange(code === lang ? null : code, choices.country)}
                            accessibilityRole="radio"
                            accessibilityState={{ selected }}
                            testID={`plus-lang-${code}`}
                            style={[styles.chip, selected && styles.chipOn]}
                          >
                            <Txt bold style={[styles.chipText, !selected && styles.chipTextOff]}>
                              {LANGUAGE_NAMES[code]}
                            </Txt>
                          </Pressable>
                        );
                      })}
                    </View>

                    <Txt bold style={styles.label}>
                      {t.plus.country}
                    </Txt>
                    <TextInput
                      value={query}
                      onChangeText={setQuery}
                      placeholder={t.plus.countrySearch}
                      placeholderTextColor={colors.placeholder}
                      autoCorrect={false}
                      style={styles.search}
                      testID="plus-country-search"
                    />
                    <View style={styles.list}>
                      <ScrollView nestedScrollEnabled keyboardShouldPersistTaps="handled" style={styles.listScroll}>
                        {[[null, t.plus.countryAny] as const, ...countries].map(([code, name], i) => {
                          const selected = (choices.country ?? null) === code;
                          return (
                            <Pressable
                              key={code ?? 'any'}
                              onPress={() => choices.onChange(choices.lang, code)}
                              accessibilityRole="radio"
                              accessibilityState={{ selected }}
                              testID={`plus-country-${code ?? 'any'}`}
                              style={[styles.row, i > 0 && styles.divider, selected && styles.rowOn]}
                            >
                              <Txt bold={selected} numberOfLines={1} style={styles.rowText}>
                                {code ? `${flagOf(code)}  ${name}` : `🌍  ${name}`}
                              </Txt>
                            </Pressable>
                          );
                        })}
                      </ScrollView>
                    </View>
                    {choices.country && <Txt style={styles.note}>{t.plus.countryHint}</Txt>}
                  </>
                )}

                {canPurchase && (
                  <Pressable onPress={manage} hitSlop={8} style={styles.linkRow} testID="plus-manage">
                    <Txt bold style={styles.link}>
                      {t.plus.manage}
                    </Txt>
                  </Pressable>
                )}
              </>
            ) : (
              <>
                <Txt bold style={styles.title}>
                  {t.plus.title}
                </Txt>
                <View style={styles.perks}>
                  {t.plus.perks.map(([name, text]) => (
                    <View key={name} style={styles.perk}>
                      <View style={styles.tick}>
                        <Txt bold style={styles.tickText}>
                          ✓
                        </Txt>
                      </View>
                      <View style={styles.perkBody}>
                        <Txt bold style={styles.perkName}>
                          {name}
                        </Txt>
                        <Txt style={styles.perkText}>{text}</Txt>
                      </View>
                    </View>
                  ))}
                </View>

                {!canPurchase ? (
                  <Txt style={styles.notice} testID="plus-only-app">
                    {t.plus.onlyApp}
                  </Txt>
                ) : offers === null ? (
                  <ActivityIndicator color={colors.ink} style={styles.loading} />
                ) : offers.length === 0 ? (
                  <Txt style={styles.notice}>{t.plus.unavailable}</Txt>
                ) : (
                  <View style={styles.offers}>
                    {sub && (
                      <View>
                        <ShadowButton
                          label={`${t.plus.subscribe} · ${sub.intro ? t.plus.intro(sub.intro) : t.plus.monthly(sub.price)}`}
                          onPress={() => purchase(sub)}
                          disabled={busy}
                          testID="plus-subscribe"
                        />
                        <Txt style={styles.offerNote} testID="plus-subscribe-note">
                          {sub.intro ? t.plus.introNote(sub.price) : t.plus.monthlyNote}
                        </Txt>
                      </View>
                    )}
                    {pass && (
                      <View>
                        <Pressable
                          onPress={() => purchase(pass)}
                          disabled={busy}
                          accessibilityRole="button"
                          testID="plus-pass"
                          style={[styles.passButton, busy && styles.disabled]}
                        >
                          <Txt bold style={styles.passText}>
                            {t.plus.pass(pass.price)}
                          </Txt>
                        </Pressable>
                        <Txt style={styles.offerNote}>{t.plus.passNote}</Txt>
                      </View>
                    )}
                  </View>
                )}

                {message && (
                  <Txt bold style={styles.message}>
                    {message}
                  </Txt>
                )}
                {canPurchase && <Txt style={styles.legal}>{sub?.intro ? t.plus.legalIntro(sub.price) : t.plus.legal}</Txt>}
                <View style={styles.links}>
                  {canPurchase && (
                    <Pressable onPress={restorePurchases} hitSlop={8} disabled={busy} testID="plus-restore">
                      <Txt bold style={styles.link}>
                        {t.plus.restore}
                      </Txt>
                    </Pressable>
                  )}
                  <Pressable onPress={() => Linking.openURL(TERMS_URL)} hitSlop={8}>
                    <Txt bold style={styles.link}>
                      {t.plus.terms}
                    </Txt>
                  </Pressable>
                  <Pressable onPress={() => Linking.openURL(legalUrl(lang))} hitSlop={8}>
                    <Txt bold style={styles.link}>
                      {t.plus.privacy}
                    </Txt>
                  </Pressable>
                </View>
              </>
            )}
          </ScrollView>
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
    paddingTop: 16,
  },
  head: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  badge: {
    fontSize: 13,
    backgroundColor: colors.yellow,
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderRadius: 9,
    paddingHorizontal: 10,
    paddingVertical: 5,
    overflow: 'hidden',
  },
  close: { fontSize: 13.5, color: colors.muted },
  title: { marginTop: 14, fontSize: 23, lineHeight: 27, letterSpacing: -0.7 },
  sub: { marginTop: 4, fontSize: 13.5, color: colors.muted },
  perks: { marginTop: 14, gap: 11 },
  perk: { flexDirection: 'row', gap: 11 },
  tick: {
    width: 22,
    height: 22,
    borderRadius: 11,
    borderWidth: 1.5,
    borderColor: colors.ink,
    backgroundColor: colors.yellow,
    alignItems: 'center',
    justifyContent: 'center',
    marginTop: 1,
  },
  tickText: { fontSize: 12 },
  perkBody: { flex: 1 },
  perkName: { fontSize: 14.5 },
  perkText: { marginTop: 1, fontSize: 12.5, lineHeight: 17, color: colors.muted },
  offers: { marginTop: 18, gap: 12 },
  offerNote: { marginTop: 6, fontSize: 11.5, textAlign: 'center', color: colors.muted },
  passButton: {
    height: 46,
    borderRadius: 11,
    borderWidth: 2,
    borderColor: colors.ink,
    backgroundColor: colors.card,
    alignItems: 'center',
    justifyContent: 'center',
  },
  passText: { fontSize: 14.5 },
  disabled: { opacity: 0.45 },
  loading: { marginTop: 22, marginBottom: 6 },
  notice: { marginTop: 18, fontSize: 13.5, lineHeight: 19, textAlign: 'center', color: colors.muted },
  message: { marginTop: 12, fontSize: 13, textAlign: 'center', color: colors.danger },
  legal: { marginTop: 14, fontSize: 10.5, lineHeight: 15, color: colors.inkSoft },
  links: { marginTop: 12, flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', columnGap: 18, rowGap: 10 },
  linkRow: { marginTop: 18, alignItems: 'center' },
  link: { fontSize: 12.5, textDecorationLine: 'underline' },
  label: { marginTop: 18, marginBottom: 8, fontSize: 13 },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  chip: {
    paddingHorizontal: 11,
    paddingVertical: 7,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
  },
  chipOn: { borderColor: colors.ink, backgroundColor: colors.yellow },
  chipText: { fontSize: 13 },
  chipTextOff: { color: colors.muted },
  search: {
    height: 40,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
    paddingHorizontal: 12,
    fontFamily: fonts.medium,
    fontSize: 14,
    color: colors.ink,
  },
  list: {
    marginTop: 8,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 12,
    backgroundColor: colors.card,
    overflow: 'hidden',
  },
  listScroll: { maxHeight: 208 },
  row: { paddingHorizontal: 14, minHeight: 40, justifyContent: 'center' },
  rowOn: { backgroundColor: '#fdf0c8' },
  divider: { borderTopWidth: 1, borderTopColor: colors.line },
  rowText: { fontSize: 14 },
  note: { marginTop: 8, fontSize: 12, lineHeight: 17, color: colors.muted },
});
