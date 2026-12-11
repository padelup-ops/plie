import { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Linking, Platform, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { Paper } from '../components/Paper';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { ContactSheet } from '../components/ContactSheet';
import { Sheet, SheetActions } from '../components/Sheet';
import { Txt } from '../components/Txt';
import { HTTP_URL, legalUrl } from '../config';
import { flagOf, formatCount, formatDateTime, formatDay, lang, placeName, t } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';
import type { Received, Sent } from './api';
import type { Mailbox } from './useBox';

/** Letters delivered since the service opened, shown once there are enough to mean something. */
function useDeliveredCount() {
  const [count, setCount] = useState<number | null>(null);
  useEffect(() => {
    let alive = true;
    fetch(`${HTTP_URL}/stats`)
      .then((r) => r.json())
      .then((body) => alive && typeof body.letters?.delivered === 'number' && setCount(body.letters.delivered))
      .catch(() => {});
    return () => {
      alive = false;
    };
  }, []);
  return count;
}

/** A small envelope that drifts back and forth while a letter is on its way. */
function Travelling() {
  const drift = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    const loop = Animated.loop(
      Animated.sequence([
        Animated.timing(drift, { toValue: 1, duration: 1100, easing: Easing.inOut(Easing.quad), useNativeDriver: Platform.OS !== 'web' }),
        Animated.timing(drift, { toValue: 0, duration: 1100, easing: Easing.inOut(Easing.quad), useNativeDriver: Platform.OS !== 'web' }),
      ]),
    );
    loop.start();
    return () => loop.stop();
  }, [drift]);
  return (
    <Animated.View
      style={{
        transform: [
          { translateX: drift.interpolate({ inputRange: [0, 1], outputRange: [-3, 3] }) },
          { translateY: drift.interpolate({ inputRange: [0, 1], outputRange: [2, -2] }) },
        ],
      }}
    >
      <Txt style={styles.plane}>✈️</Txt>
    </Animated.View>
  );
}

function Row({ mark, title, date, preview, chip, onPress, testID }: {
  mark: string;
  title: string;
  date: string;
  preview: string;
  chip?: string | null;
  onPress: () => void;
  testID: string;
}) {
  return (
    <Pressable onPress={onPress} accessibilityRole="button" testID={testID} style={({ pressed }) => [styles.row, pressed && styles.rowPressed]}>
      <View style={styles.mark}>
        <Txt style={styles.markText}>{mark}</Txt>
      </View>
      <View style={styles.rowBody}>
        <View style={styles.rowTop}>
          <Txt bold numberOfLines={1} style={styles.rowTitle}>
            {title}
          </Txt>
          <Txt style={styles.rowDate}>{date}</Txt>
        </View>
        <View style={styles.rowTop}>
          <Txt numberOfLines={1} style={styles.rowPreview}>
            {preview}
          </Txt>
          {chip ? (
            <View style={styles.chip}>
              <Txt bold style={styles.chipText}>
                {chip}
              </Txt>
            </View>
          ) : null}
        </View>
      </View>
    </Pressable>
  );
}

const firstLine = (text: string) => text.replace(/\s+/g, ' ').trim();
const SENT_STATE = { waiting: t.letters.stateWaiting, delivered: t.letters.stateDelivered, opened: t.letters.stateOpened, replied: t.letters.stateReplied };

function ReceivedRow({ letter, onPress }: { letter: Received; onPress: () => void }) {
  return (
    <Row
      testID={`received-${letter.id}`}
      mark={letter.team ? '✉️' : flagOf(letter.country)}
      title={letter.team ? t.letters.fromTeam : placeName(letter.country)}
      date={formatDay(letter.at)}
      preview={firstLine(letter.team ? t.letters.welcomeLetter : letter.text)}
      chip={letter.opened ? null : t.letters.isNew}
      onPress={onPress}
    />
  );
}

function SentRow({ letter, onPress }: { letter: Sent; onPress: () => void }) {
  const state = SENT_STATE[letter.state];
  return (
    <Row
      testID={`sent-${letter.id}`}
      mark={letter.state === 'waiting' ? '✈️' : flagOf(letter.country)}
      title={letter.state === 'waiting' ? state : `${state} · ${placeName(letter.country)}`}
      date={formatDay(letter.at)}
      preview={firstLine(letter.text)}
      chip={letter.reply && !letter.reply.seen ? t.letters.isNew : null}
      onPress={onPress}
    />
  );
}

type Props = {
  mailbox: Mailbox;
  onHome: () => void;
  onWrite: () => void;
  onOpenReceived: (id: string) => void;
  onOpenSent: (id: string) => void;
  onErased: () => void;
};

/** The mailbox: what came, what was sent, and the way to write. */
export function Letters({ mailbox, onHome, onWrite, onOpenReceived, onOpenSent, onErased }: Props) {
  const { box, offline } = mailbox;
  const delivered = useDeliveredCount();
  const [tab, setTab] = useState<'received' | 'sent'>('received');
  const [menu, setMenu] = useState<'closed' | 'menu' | 'erase' | 'contact'>('closed');

  const received = box?.received ?? [];
  const sent = box?.sent ?? [];
  const unread = received.filter((l) => !l.opened).length;
  const unseen = sent.filter((l) => l.reply && !l.reply.seen).length;
  const banned = box && box.banned > Date.now() ? box.banned : 0;
  const list = tab === 'received' ? received : sent;

  return (
    <Screen>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <View style={styles.page}>
          <View style={styles.header}>
            <Pressable onPress={onHome} hitSlop={10} accessibilityRole="button" testID="letters-home">
              <Txt bold style={styles.back}>
                ‹ {t.home}
              </Txt>
            </Pressable>
            <Txt bold style={styles.brand}>
              {t.letters.entry}
            </Txt>
            <Pressable onPress={() => setMenu('menu')} hitSlop={10} accessibilityRole="button" accessibilityLabel={t.letters.menuRules} testID="menu" style={styles.menuButton}>
              <View style={styles.dot} />
              <View style={styles.dot} />
              <View style={styles.dot} />
            </Pressable>
          </View>

          <Paper style={styles.hero}>
            <Txt bold style={styles.title}>
              {t.letters.tagline}
            </Txt>
            <Txt style={styles.pitch}>{t.letters.pitch}</Txt>
            <ShadowButton label={t.letters.write} onPress={onWrite} disabled={!box || banned > 0} style={styles.cta} testID="write" />
          </Paper>

          {offline && (
            <View style={styles.notice} testID="offline">
              <Txt bold style={styles.noticeText}>
                {t.letters.errors.offline}
              </Txt>
              <Pressable onPress={() => mailbox.refresh()} hitSlop={8}>
                <Txt bold style={styles.noticeLink}>
                  {t.retry}
                </Txt>
              </Pressable>
            </View>
          )}
          {banned > 0 && (
            <View style={styles.notice} testID="banned">
              <Txt bold style={styles.noticeText}>
                {t.letters.errors.banned(formatDateTime(banned))}
              </Txt>
            </View>
          )}
          {box && box.owed > 0 && banned === 0 && (
            <View style={styles.way} testID="on-its-way">
              <Travelling />
              <View style={styles.wayWords}>
                <Txt bold style={styles.wayTitle}>
                  {box.owed > 1 ? t.letters.onItsWayMany(box.owed) : t.letters.onItsWay}
                </Txt>
                <Txt style={styles.wayHint}>{t.letters.onItsWayHint}</Txt>
              </View>
            </View>
          )}

          <View style={styles.tabs} accessibilityRole="tablist">
            {(['received', 'sent'] as const).map((key) => {
              const on = tab === key;
              const badge = key === 'received' ? unread : unseen;
              return (
                <Pressable key={key} onPress={() => setTab(key)} accessibilityRole="tab" accessibilityState={{ selected: on }} testID={`tab-${key}`} style={[styles.tab, on && styles.tabOn]}>
                  <Txt bold style={[styles.tabText, on && styles.tabTextOn]}>
                    {key === 'received' ? t.letters.tabReceived : t.letters.tabSent}
                  </Txt>
                  {badge > 0 && (
                    <View style={styles.badge}>
                      <Txt bold style={styles.badgeText}>
                        {badge}
                      </Txt>
                    </View>
                  )}
                </Pressable>
              );
            })}
          </View>

          <View style={styles.list}>
            {tab === 'received'
              ? received.map((letter) => <ReceivedRow key={letter.id} letter={letter} onPress={() => onOpenReceived(letter.id)} />)
              : sent.map((letter) => <SentRow key={letter.id} letter={letter} onPress={() => onOpenSent(letter.id)} />)}
            {box && list.length === 0 && <Txt style={styles.empty}>{tab === 'received' ? t.letters.emptyReceived : t.letters.emptySent}</Txt>}
            {box && tab === 'received' && received.length > 0 && received.every((l) => l.team) && box.owed === 0 && (
              <Txt style={styles.empty}>{t.letters.emptyReceived}</Txt>
            )}
          </View>

          {delivered !== null && delivered >= 100 && <Txt style={styles.stats}>{t.letters.delivered(formatCount(delivered))}</Txt>}
        </View>
      </ScrollView>

      <Sheet visible={menu === 'menu'} title={t.letters.entry} onClose={() => setMenu('closed')}>
        <View style={styles.menuList}>
          <Pressable onPress={() => Linking.openURL(legalUrl(lang))} style={styles.menuRow} testID="menu-rules">
            <Txt bold style={styles.menuText}>
              {t.letters.menuRules}
            </Txt>
          </Pressable>
          <Pressable onPress={() => setMenu('contact')} style={[styles.menuRow, styles.menuDivider]} testID="menu-help">
            <Txt bold style={styles.menuText}>
              {t.letters.menuHelp}
            </Txt>
          </Pressable>
          <Pressable onPress={() => setMenu('erase')} style={[styles.menuRow, styles.menuDivider]} testID="menu-erase">
            <Txt bold style={[styles.menuText, { color: colors.danger }]}>
              {t.letters.menuErase}
            </Txt>
          </Pressable>
        </View>
        <SheetActions onCancel={() => setMenu('closed')} cancelLabel={t.close} />
      </Sheet>
      <ContactSheet visible={menu === 'contact'} onClose={() => setMenu('closed')} />
      <Sheet visible={menu === 'erase'} title={t.letters.menuErase} text={t.letters.eraseText} onClose={() => setMenu('closed')}>
        <SheetActions onCancel={() => setMenu('closed')}>
          <ShadowButton
            label={t.letters.eraseConfirm}
            size="md"
            testID="erase-confirm"
            onPress={() => {
              setMenu('closed');
              mailbox.erase().then((result) => result.ok && onErased());
            }}
          />
        </SheetActions>
      </Sheet>
    </Screen>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, paddingHorizontal: 20, paddingTop: 14, paddingBottom: 90 },
  page: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  header: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  back: { fontSize: 13.5, paddingVertical: 8 },
  brand: { position: 'absolute', left: 90, right: 90, textAlign: 'center', fontSize: 14.5, letterSpacing: -0.1 },
  menuButton: { flexDirection: 'row', gap: 3.5, padding: 8 },
  dot: { width: 4.5, height: 4.5, borderRadius: 3, backgroundColor: colors.ink },
  hero: { marginTop: 18 },
  title: { fontSize: 27, lineHeight: 31, letterSpacing: -0.9, marginTop: 4, marginBottom: 8 },
  pitch: { fontSize: 14.5, lineHeight: 22, color: colors.muted },
  cta: { alignSelf: 'flex-start', marginTop: 18 },

  notice: {
    marginTop: 20,
    paddingVertical: 12,
    paddingHorizontal: 14,
    borderRadius: 12,
    borderWidth: 1.5,
    borderColor: colors.danger,
    backgroundColor: '#fdebe6',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
  noticeText: { flex: 1, fontSize: 13, lineHeight: 19, color: colors.danger },
  noticeLink: { fontSize: 13, textDecorationLine: 'underline', color: colors.danger },

  way: {
    marginTop: 22,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 13,
    paddingVertical: 13,
    paddingHorizontal: 15,
    borderRadius: 12,
    borderWidth: 1.5,
    borderStyle: 'dashed',
    borderColor: colors.inkSoft,
    backgroundColor: colors.card,
  },
  plane: { fontSize: 22, lineHeight: 28 },
  wayWords: { flex: 1 },
  wayTitle: { fontSize: 14, lineHeight: 19 },
  wayHint: { marginTop: 2, fontSize: 12.5, lineHeight: 18, color: colors.muted },

  tabs: { flexDirection: 'row', gap: 8, marginTop: 28 },
  tab: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 7,
    paddingVertical: 8,
    paddingHorizontal: 14,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.line,
  },
  tabOn: { borderColor: colors.ink, backgroundColor: colors.card },
  tabText: { fontSize: 13.5, color: colors.muted },
  tabTextOn: { color: colors.ink },
  badge: { minWidth: 18, height: 18, paddingHorizontal: 5, borderRadius: 9, backgroundColor: colors.yellow, alignItems: 'center', justifyContent: 'center' },
  badgeText: { fontSize: 11, lineHeight: 14, fontVariant: ['tabular-nums'] },

  list: { marginTop: 12, gap: 8 },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingVertical: 12,
    paddingHorizontal: 13,
    borderRadius: 12,
    borderWidth: 1.5,
    borderColor: colors.line,
    backgroundColor: colors.card,
  },
  rowPressed: { borderColor: colors.ink },
  mark: { width: 38, height: 38, borderRadius: 19, borderWidth: 1.5, borderStyle: 'dashed', borderColor: colors.inkSoft, alignItems: 'center', justifyContent: 'center' },
  markText: { fontSize: 18, lineHeight: 23 },
  rowBody: { flex: 1, gap: 2 },
  rowTop: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  rowTitle: { flex: 1, fontSize: 14 },
  rowDate: { fontSize: 11.5, color: colors.inkSoft },
  rowPreview: { flex: 1, fontSize: 13, lineHeight: 19, color: colors.muted },
  chip: { paddingHorizontal: 7, paddingVertical: 2, borderRadius: 6, backgroundColor: colors.yellow },
  chipText: { fontSize: 10.5, lineHeight: 14, letterSpacing: 0.2 },
  empty: { paddingVertical: 18, paddingHorizontal: 12, fontSize: 13.5, lineHeight: 20, textAlign: 'center', color: colors.inkSoft },
  stats: { marginTop: 26, fontSize: 12, textAlign: 'center', color: colors.inkSoft, fontVariant: ['tabular-nums'] },

  menuList: { marginTop: 14, borderWidth: 1.5, borderColor: colors.line, borderRadius: 12, backgroundColor: colors.card, overflow: 'hidden' },
  menuRow: { paddingHorizontal: 14, minHeight: 48, justifyContent: 'center' },
  menuDivider: { borderTopWidth: 1, borderTopColor: colors.line },
  menuText: { fontSize: 14.5 },
});
