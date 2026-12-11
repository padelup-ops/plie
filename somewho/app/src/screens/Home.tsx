import { useEffect, useState } from 'react';
import { Linking, Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Logo } from '../components/Logo';
import { Rise } from '../components/Rise';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { SizePicker } from '../components/SizePicker';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import type { GroupSize } from '../chat/client';
import { HTTP_URL, legalUrl } from '../config';
import { formatCount, lang, t } from '../i18n';
import { Globe } from '../globe/Globe';
import { colors, MAX_WIDTH } from '../theme';

/** Number of people connected right now, refreshed while the screen is shown. */
function useOnlineCount() {
  const [online, setOnline] = useState<number | null>(null);
  useEffect(() => {
    let alive = true;
    const load = () =>
      fetch(`${HTTP_URL}/stats`)
        .then((r) => r.json())
        .then((body) => alive && typeof body.online === 'number' && setOnline(body.online))
        .catch(() => {});
    load();
    const timer = setInterval(load, 15_000);
    return () => {
      alive = false;
      clearInterval(timer);
    };
  }, []);
  return online;
}

type Props = { size: GroupSize; onSizeChange: (size: GroupSize) => void; onStart: () => void };

export function Home({ size, onSizeChange, onStart }: Props) {
  const online = useOnlineCount();
  const { width, height } = useWindowDimensions();
  // The globe takes what the screen can spare: generous on a tall phone, discreet on a small one.
  const globe = Math.round(Math.max(100, Math.min(width - 150, height * 0.42 - 170, 250)));
  return (
    <Screen>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <View style={styles.hero}>
          <View style={styles.brandRow}>
            <Logo size={28} />
            <Txt bold style={styles.brand}>
              {APP_NAME}
            </Txt>
          </View>
          <Globe size={globe} style={{ marginVertical: Math.round(globe * 0.17) }} />
          <Rise delay={0.55} style={styles.block}>
            <Txt bold style={styles.title}>
              {t.tagline}
            </Txt>
            <Txt style={styles.pitch}>{t.pitch}</Txt>
          </Rise>
          <Rise delay={0.8} style={styles.block}>
            <SizePicker value={size} onChange={onSizeChange} />
            <ShadowButton label={t.start} onPress={onStart} style={styles.cta} testID="start" />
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
      <View style={styles.footer}>
        <Pressable onPress={() => Linking.openURL(legalUrl(lang))} hitSlop={10}>
          <Txt bold style={styles.link}>
            {t.rulesLink}
          </Txt>
        </Pressable>
        <Txt style={styles.footText}>{t.footer}</Txt>
      </View>
    </Screen>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 32 },
  hero: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center', alignItems: 'center' },
  brandRow: { flexDirection: 'row', alignItems: 'center', gap: 9 },
  brand: { fontSize: 15, letterSpacing: -0.2 },
  block: { alignSelf: 'stretch', alignItems: 'center' },
  title: { fontSize: 36, lineHeight: 39, letterSpacing: -1.4, textAlign: 'center', marginBottom: 14 },
  pitch: { maxWidth: 400, fontSize: 14.5, lineHeight: 23, textAlign: 'center', color: colors.muted },
  cta: { alignSelf: 'stretch', maxWidth: 320, width: '100%', marginTop: 26, marginHorizontal: 'auto' },
  onlineRow: { height: 20, marginTop: 18, flexDirection: 'row', alignItems: 'center', gap: 7 },
  onlineDot: { width: 7, height: 7, borderRadius: 4, backgroundColor: '#4f9d57' },
  online: { fontSize: 12.5, color: colors.muted, fontVariant: ['tabular-nums'] },
  footer: {
    borderTopWidth: 1,
    borderTopColor: colors.line,
    paddingVertical: 14,
    paddingHorizontal: 20,
    alignItems: 'center',
    gap: 6,
  },
  link: { fontSize: 12.5, textDecorationLine: 'underline' },
  footText: { fontSize: 11.5, letterSpacing: 0.2, color: colors.inkSoft },
});
