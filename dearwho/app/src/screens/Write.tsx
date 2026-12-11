import { useEffect, useRef, useState } from 'react';
import { KeyboardAvoidingView, Linking, Platform, Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import type { Refusal } from '../api';
import { Paper } from '../components/Paper';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { Sheet, SheetActions } from '../components/Sheet';
import { TopBar } from '../components/TopBar';
import { Txt } from '../components/Txt';
import { HELPLINES_URL } from '../config';
import { formatDateTime, t } from '../i18n';
import { saveDraft } from '../storage';
import { colors, fonts, MAX_WIDTH } from '../theme';
import type { Mailbox } from '../useBox';

/** The sentence shown when the server turns a text down. */
export function refusalText(error: Refusal, min: number, until?: number): string {
  if (error === 'short') return t.errors.short(min);
  if (error === 'banned') return t.errors.banned(formatDateTime(until ?? Date.now()));
  if (error === 'care') return t.careTitle;
  return t.errors[error];
}

type Props = { mailbox: Mailbox; draft: string; onDraft: (text: string) => void; onBack: () => void; onSent: () => void };

/** Writing a letter: a sheet of paper, a counter, and one button. */
export function Write({ mailbox, draft, onDraft, onBack, onSent }: Props) {
  const limits = mailbox.box?.limits ?? { letter: 300, reply: 300, min: 20 };
  const [text, setText] = useState(draft);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [care, setCare] = useState(false);
  const [idea, setIdea] = useState<number | null>(null);
  const saver = useRef<ReturnType<typeof setTimeout> | null>(null);

  // The draft is saved a moment after the last keystroke, and handed back to the app at once.
  const change = (next: string) => {
    setText(next);
    setError(null);
    onDraft(next);
    if (saver.current) clearTimeout(saver.current);
    saver.current = setTimeout(() => saveDraft(next), 500);
  };
  useEffect(() => () => void (saver.current && clearTimeout(saver.current)), []);

  const length = text.trim().length;
  const missing = limits.min - length;

  const send = async () => {
    if (busy) return;
    setBusy(true);
    const result = await mailbox.send(text);
    setBusy(false);
    if (result.ok) {
      if (saver.current) clearTimeout(saver.current);
      saveDraft('');
      onDraft('');
      // The moment to offer notifications: a letter is now owed to this person.
      mailbox.enablePush(true);
      return onSent();
    }
    if (result.error === 'care') return setCare(true);
    setError(refusalText(result.error, limits.min, result.until));
  };

  return (
    <Screen>
      <TopBar back={t.cancel} onBack={onBack} title={t.writeTitle} />
      <KeyboardAvoidingView style={styles.flex} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <ScrollView contentContainerStyle={styles.scroll} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
          <View style={styles.page}>
            <Paper>
              {idea !== null && (
                <Txt style={styles.idea} testID="idea-text">
                  {t.ideas[idea]}
                </Txt>
              )}
              <TextInput
                value={text}
                onChangeText={change}
                placeholder={t.placeholder}
                placeholderTextColor={colors.placeholder}
                multiline
                autoFocus
                maxLength={limits.letter}
                textAlignVertical="top"
                testID="letter-input"
                style={styles.input}
              />
              <View style={styles.foot}>
                <Pressable onPress={() => setIdea((i) => (i === null ? 0 : (i + 1) % t.ideas.length))} hitSlop={8} testID="idea" style={styles.ideaButton}>
                  <Txt bold style={styles.ideaLabel}>
                    {t.idea}
                  </Txt>
                </Pressable>
                <Txt style={[styles.counter, missing > 0 && length > 0 && styles.counterShort]} testID="counter">
                  {missing > 0 && length > 0 ? t.charsLeft(missing) : `${length} / ${limits.letter}`}
                </Txt>
              </View>
            </Paper>

            {error && (
              <Txt bold style={styles.error} testID="write-error">
                {error}
              </Txt>
            )}
            <Txt style={styles.hint}>{t.writeHint}</Txt>
            <ShadowButton label={t.send} onPress={send} disabled={busy || missing > 0} style={styles.cta} testID="send" />
          </View>
        </ScrollView>
      </KeyboardAvoidingView>

      <Sheet visible={care} title={t.careTitle} text={t.careText} onClose={() => setCare(false)}>
        <Txt bold style={styles.emergency}>
          {t.careEmergency}
        </Txt>
        <SheetActions onCancel={() => setCare(false)} cancelLabel={t.careBack}>
          <ShadowButton label={t.careCta} size="md" testID="care-help" onPress={() => Linking.openURL(HELPLINES_URL)} />
        </SheetActions>
      </Sheet>
    </Screen>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  scroll: { flexGrow: 1, paddingHorizontal: 20, paddingTop: 22, paddingBottom: 30 },
  page: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  idea: { marginBottom: 10, fontSize: 13.5, lineHeight: 20, color: colors.inkSoft, fontStyle: 'italic' },
  input: {
    minHeight: 190,
    padding: 0,
    fontFamily: fonts.medium,
    fontSize: 16.5,
    lineHeight: 26,
    color: colors.ink,
    ...(Platform.OS === 'web' ? { outlineStyle: 'none' as never } : null),
  },
  foot: { marginTop: 10, paddingTop: 12, borderTopWidth: 1, borderTopColor: colors.line, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  ideaButton: { paddingVertical: 5, paddingHorizontal: 10, borderRadius: 8, borderWidth: 1.5, borderColor: colors.line },
  ideaLabel: { fontSize: 12.5, color: colors.muted },
  counter: { fontSize: 12.5, color: colors.inkSoft, fontVariant: ['tabular-nums'] },
  counterShort: { color: colors.muted },
  error: { marginTop: 16, fontSize: 13.5, lineHeight: 20, color: colors.danger },
  hint: { marginTop: 18, fontSize: 13, lineHeight: 19, textAlign: 'center', color: colors.muted },
  cta: { alignSelf: 'stretch', maxWidth: 320, width: '100%', marginTop: 16, marginHorizontal: 'auto' },
  emergency: { marginTop: 14, fontSize: 13.5, lineHeight: 20 },
});
