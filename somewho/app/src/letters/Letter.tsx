import { useEffect, useState } from 'react';
import { Keyboard, KeyboardAvoidingView, Platform, Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import { Paper } from '../components/Paper';
import { Postmark } from '../components/Postmark';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { TopBar } from '../components/TopBar';
import { Txt } from '../components/Txt';
import { formatDay, placeLabel, t } from '../i18n';
import { colors, fonts, MAX_WIDTH } from '../theme';
import type { Received, ReportReason, Sent } from './api';
import { LetterReportSheet } from './LetterReportSheet';
import { Sendoff } from './Sendoff';
import { ShareSheet } from './ShareSheet';
import type { Mailbox } from './useBox';
import { refusalText } from './Write';

/** A quiet link that asks "Sure?" before it acts. */
function ConfirmLink({ label, onConfirm, testID }: { label: string; onConfirm: () => void; testID: string }) {
  const [armed, setArmed] = useState(false);
  useEffect(() => {
    if (!armed) return;
    const timer = setTimeout(() => setArmed(false), 3000);
    return () => clearTimeout(timer);
  }, [armed]);
  return (
    <Pressable onPress={() => (armed ? onConfirm() : setArmed(true))} hitSlop={10} testID={testID} style={styles.quiet}>
      <Txt bold style={[styles.quietText, armed && { color: colors.danger }]}>
        {armed ? t.letters.confirm : label}
      </Txt>
    </Pressable>
  );
}

/** The button under a letter that opens its picture, ready to be shared. */
function ShareLink({ onPress }: { onPress: () => void }) {
  return (
    <Pressable onPress={onPress} hitSlop={6} accessibilityRole="button" testID="share" style={({ pressed }) => [styles.shareLink, pressed && styles.shareLinkPressed]}>
      <Txt bold style={styles.shareText}>
        ↗ {t.letters.share}
      </Txt>
    </Pressable>
  );
}

type Common = { mailbox: Mailbox; onBack: () => void; onNews: (message: string) => void };

/** A letter that came to this mailbox, and the one reply it can get. */
export function ReceivedLetter({ letter, mailbox, onBack, onNews }: Common & { letter: Received }) {
  const limits = mailbox.box?.limits ?? { letter: 300, reply: 300, min: 20 };
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [reporting, setReporting] = useState(false);
  const [sharing, setSharing] = useState(false);
  /** The reply has been taken: its envelope is flying away. */
  const [flying, setFlying] = useState(false);

  // Opening the screen is opening the envelope.
  useEffect(() => {
    if (!letter.opened) mailbox.open(letter.id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [letter.id]);

  const reply = async () => {
    if (busy) return;
    setBusy(true);
    const result = await mailbox.reply(letter.id, text);
    setBusy(false);
    if (result.ok) {
      Keyboard.dismiss();
      setFlying(true);
      return setText('');
    }
    if (result.error === 'gone') return onBack();
    setError(refusalText(result.error, 1, result.until));
  };

  const report = async (reason: ReportReason) => {
    setReporting(false);
    const result = await mailbox.report(letter.id, reason);
    if (result.ok) onNews(t.letters.reportedLetterToast);
    onBack();
  };

  return (
    <Screen>
      <TopBar
        back={t.letters.back}
        onBack={onBack}
        title={t.letters.receivedTitle}
        action={letter.team ? undefined : { label: t.report, onPress: () => setReporting(true), testID: 'report' }}
      />
      <KeyboardAvoidingView style={styles.flex} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <ScrollView contentContainerStyle={styles.scroll} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
          <View style={styles.page}>
            <Paper testID="letter">
              <Postmark country={letter.country} at={letter.at} team={letter.team} />
              <Txt selectable style={styles.body} testID="letter-text">
                {letter.team ? t.letters.welcomeLetter : letter.text}
              </Txt>
            </Paper>
            {/* A letter received is shared only if the person who wrote it agreed to that. */}
            {letter.share && !letter.team && <ShareLink onPress={() => setSharing(true)} />}

            {letter.reply ? (
              <View style={styles.replyBlock}>
                <Txt bold style={styles.label}>
                  {t.letters.yourReply} · {formatDay(letter.reply.at)}
                </Txt>
                <Paper airmail={false} testID="my-reply">
                  <Txt selectable style={styles.replyBody}>
                    {letter.reply.text}
                  </Txt>
                </Paper>
              </View>
            ) : letter.team ? null : (
              <View style={styles.replyBlock}>
                <View style={styles.composer}>
                  <TextInput
                    value={text}
                    onChangeText={(next) => {
                      setText(next);
                      setError(null);
                    }}
                    placeholder={t.letters.replyPlaceholder}
                    placeholderTextColor={colors.placeholder}
                    multiline
                    maxLength={limits.reply}
                    textAlignVertical="top"
                    testID="reply-input"
                    style={styles.input}
                  />
                  <Txt style={styles.counter}>
                    {text.trim().length} / {limits.reply}
                  </Txt>
                </View>
                {error && (
                  <Txt bold style={styles.error} testID="reply-error">
                    {error}
                  </Txt>
                )}
                <Txt style={styles.hint}>{t.letters.replyHint}</Txt>
                <ShadowButton label={t.letters.sendReply} onPress={reply} disabled={busy || text.trim().length === 0} style={styles.cta} testID="send-reply" />
              </View>
            )}

            <ConfirmLink
              label={t.letters.remove}
              testID="remove"
              onConfirm={() => {
                mailbox.remove(letter.id);
                onNews(t.letters.removedToast);
                onBack();
              }}
            />
            {!letter.team && (
              <ConfirmLink
                label={t.letters.block}
                testID="block"
                onConfirm={async () => {
                  const result = await mailbox.block(letter.id);
                  if (result.ok) onNews(t.letters.blockedToast);
                  onBack();
                }}
              />
            )}
          </View>
        </ScrollView>
      </KeyboardAvoidingView>
      <LetterReportSheet visible={reporting} kind="letter" onCancel={() => setReporting(false)} onSubmit={report} />
      <ShareSheet visible={sharing} text={letter.text} from={{ country: letter.country, at: letter.at }} onClose={() => setSharing(false)} onNews={onNews} />
      {flying && <Sendoff stays onDone={() => setFlying(false)} />}
    </Screen>
  );
}

const SENT_HINT = { waiting: t.letters.waitingHint, delivered: t.letters.deliveredHint, opened: t.letters.openedHint, replied: '' };

/** A letter written from this mailbox: where it went, and what came back. */
export function SentLetter({ letter, mailbox, onBack, onNews }: Common & { letter: Sent }) {
  const [reporting, setReporting] = useState(false);
  const [sharing, setSharing] = useState(false);

  useEffect(() => {
    if (letter.reply && !letter.reply.seen) mailbox.open(letter.id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [letter.id, letter.reply?.at]);

  const report = async (reason: ReportReason) => {
    setReporting(false);
    const result = await mailbox.report(letter.id, reason);
    if (result.ok) onNews(t.letters.reportedToast);
  };

  return (
    <Screen>
      <TopBar
        back={t.letters.back}
        onBack={onBack}
        title={t.letters.sentTitle}
        action={letter.reply ? { label: t.report, onPress: () => setReporting(true), testID: 'report' } : undefined}
      />
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <View style={styles.page}>
          <Txt bold style={styles.label}>
            {t.letters.sentTitle} · {formatDay(letter.at)}
          </Txt>
          <Paper airmail={false} testID="my-letter">
            <Txt selectable style={styles.replyBody}>
              {letter.text}
            </Txt>
          </Paper>
          {/* One's own letter can always be shared; the reply belongs to the person who wrote it. */}
          <ShareLink onPress={() => setSharing(true)} />

          {letter.reply ? (
            <View style={styles.replyBlock}>
              <Txt bold style={styles.label}>
                {t.letters.theirReply}
              </Txt>
              <Paper testID="their-reply">
                <Postmark country={letter.country} at={letter.reply.at} />
                <Txt selectable style={styles.body} testID="reply-text">
                  {letter.reply.text}
                </Txt>
              </Paper>
            </View>
          ) : (
            <View style={styles.status} testID="sent-status">
              <Txt style={styles.statusMark}>{letter.state === 'waiting' ? '✈️' : '📬'}</Txt>
              <View style={styles.flex}>
                {letter.state !== 'waiting' && (
                  <Txt bold style={styles.statusPlace}>
                    {placeLabel(letter.country)}
                  </Txt>
                )}
                <Txt style={styles.statusText}>{SENT_HINT[letter.state]}</Txt>
              </View>
            </View>
          )}

          <ConfirmLink
            label={letter.state === 'waiting' ? t.letters.withdraw : t.letters.remove}
            testID="remove"
            onConfirm={() => {
              mailbox.remove(letter.id);
              onNews(t.letters.removedToast);
              onBack();
            }}
          />
          {letter.reply && (
            <ConfirmLink
              label={t.letters.block}
              testID="block"
              onConfirm={async () => {
                const result = await mailbox.block(letter.id);
                if (result.ok) onNews(t.letters.blockedToast);
                onBack();
              }}
            />
          )}
        </View>
      </ScrollView>
      <LetterReportSheet visible={reporting} kind="reply" onCancel={() => setReporting(false)} onSubmit={report} />
      <ShareSheet visible={sharing} text={letter.text} from={null} onClose={() => setSharing(false)} onNews={onNews} />
    </Screen>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  scroll: { flexGrow: 1, paddingHorizontal: 20, paddingTop: 22, paddingBottom: 40 },
  page: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  body: { marginTop: 18, fontSize: 16.5, lineHeight: 27 },
  replyBlock: { marginTop: 26 },
  label: { marginBottom: 9, fontSize: 12, letterSpacing: 0.5, textTransform: 'uppercase', color: colors.inkSoft },
  replyBody: { fontSize: 15.5, lineHeight: 25 },
  composer: { borderWidth: 1.5, borderColor: colors.ink, borderRadius: 12, backgroundColor: colors.card, paddingHorizontal: 14, paddingTop: 12, paddingBottom: 8 },
  input: {
    minHeight: 96,
    padding: 0,
    fontFamily: fonts.medium,
    fontSize: 15.5,
    lineHeight: 24,
    color: colors.ink,
    ...(Platform.OS === 'web' ? { outlineStyle: 'none' as never } : null),
  },
  counter: { marginTop: 4, fontSize: 12, textAlign: 'right', color: colors.inkSoft, fontVariant: ['tabular-nums'] },
  error: { marginTop: 12, fontSize: 13.5, lineHeight: 20, color: colors.danger },
  hint: { marginTop: 12, fontSize: 12.5, lineHeight: 18, textAlign: 'center', color: colors.muted },
  cta: { alignSelf: 'stretch', maxWidth: 320, width: '100%', marginTop: 14, marginHorizontal: 'auto' },
  status: {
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
  },
  statusMark: { fontSize: 22, lineHeight: 28 },
  statusPlace: { fontSize: 14, marginBottom: 2 },
  statusText: { fontSize: 13, lineHeight: 19, color: colors.muted },
  shareLink: { alignSelf: 'flex-start', marginTop: 12, paddingVertical: 7, paddingHorizontal: 13, borderRadius: 10, borderWidth: 1.5, borderColor: colors.ink, backgroundColor: colors.card },
  shareLinkPressed: { backgroundColor: colors.yellow },
  shareText: { fontSize: 13 },
  quiet: { alignSelf: 'center', marginTop: 34, paddingVertical: 6 },
  quietText: { fontSize: 12.5, textDecorationLine: 'underline', color: colors.inkSoft },
});
