import { useEffect, useRef, useState, type ComponentRef } from 'react';
import {
  BackHandler,
  FlatList,
  Keyboard,
  KeyboardAvoidingView,
  Pressable,
  StyleSheet,
  TextInput,
  View,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Logo } from '../components/Logo';
import { ContactSheet } from '../components/ContactSheet';
import { PlusSheet } from '../components/PlusSheet';
import { Proposal } from '../components/Proposal';
import { ReportSheet } from '../components/ReportSheet';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { TypingDots } from '../components/TypingDots';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import type { Card } from '../card';
import type { GroupSize, Member, Message, NoticeCode } from '../chat/client';
import { useChat } from '../chat/useChat';
import { MAX_MESSAGE_LENGTH } from '../config';
import { usePlusUntil } from '../plus/proofs';
import { flagOf, formatCount, formatDateTime, placeLabel, t } from '../i18n';
import { Sticker } from '../stickers/Sticker';
import { StickerPicker } from '../stickers/StickerPicker';
import { requestRecordingPermissionsAsync } from 'expo-audio';
import { useVoiceConsent } from '../voice/consent';
import { Mic } from '../voice/Mic';
import { stopVoice } from '../voice/player';
import { VoiceBubble } from '../voice/VoiceBubble';
import { VoiceRecorder } from '../voice/VoiceRecorder';
import { VoiceSheet } from '../voice/VoiceSheet';
import { colors, fonts, tintOf } from '../theme';

const MAX_CHAT_WIDTH = 760;
const NOTICE_TEXT: Record<Exclude<NoticeCode, 'plus'>, string> = {
  rate: t.noticeRate,
  link: t.noticeLink,
  filtered: t.noticeFiltered,
  voiceoff: t.voice.otherOff,
  voicebad: t.voice.notSent,
};
/** What can be said above the writing line: a refusal from the server, or something the app itself noticed. */
type Hint = Exclude<NoticeCode, 'plus'> | 'micDenied' | 'tooShort' | 'voiceError';
const HINT_TEXT: Record<Hint, string> = { ...NOTICE_TEXT, micDenied: t.voice.micDenied, tooShort: t.voice.tooShort, voiceError: t.voice.notSent };

function useKeyboardVisible() {
  const [visible, setVisible] = useState(false);
  useEffect(() => {
    const subs = [
      Keyboard.addListener('keyboardWillShow', () => setVisible(true)),
      Keyboard.addListener('keyboardDidShow', () => setVisible(true)),
      Keyboard.addListener('keyboardWillHide', () => setVisible(false)),
      Keyboard.addListener('keyboardDidHide', () => setVisible(false)),
    ];
    return () => subs.forEach((s) => s.remove());
  }, []);
  return visible;
}

type BubbleProps = {
  message: Message;
  /** More than one other person: bubbles are tinted and signed so people can be told apart. */
  group: boolean;
  members: Member[];
  /** False when the previous bubble is from the same person: the signature is not repeated. */
  showAuthor: boolean;
  /** Open the choice about voice messages (someone would like to exchange them). */
  onVoiceChoice: () => void;
  /** We take voice messages: there is nothing left to choose. */
  voiceOn: boolean;
};

/** The name on someone's card, by their number in the chat. */
const nameOf = (members: Member[], i: number) => members.find((m) => m.i === i)?.name || t.member(i);

function Bubble({ message, group, members, showAuthor, onVoiceChoice, voiceOn }: BubbleProps) {
  if (message.kind === 'system') {
    if (message.code === 'voiceAsk') {
      // Someone would like to exchange voice messages: the choice is one tap away, and stays ours.
      return (
        <View style={styles.ask} testID="voice-ask">
          <Txt style={styles.askText}>{t.voice.asked(nameOf(members, message.from ?? 0))}</Txt>
          {voiceOn ? (
            <Txt style={styles.askText}>{t.voice.isOn}</Txt>
          ) : (
            <Pressable onPress={onVoiceChoice} accessibilityRole="button" testID="voice-ask-open" style={styles.againButton}>
              <Txt bold style={styles.againButtonText}>
                {t.voice.title}
              </Txt>
            </Pressable>
          )}
        </View>
      );
    }
    let text: string;
    if (message.code === 'left') {
      text = t.sysMemberLeft(nameOf(members, message.from ?? members[0]?.i ?? 0));
    } else if (message.code === 'alone') text = t.sysAlone;
    else if (message.code === 'reported') text = t.sysReported;
    else if (message.code === 'blocked') text = t.sysBlocked;
    else if (message.code === 'blockedMember') text = t.sysMemberBlocked(nameOf(members, message.from ?? 0));
    else if (message.code === 'expired') text = t.sysExpired;
    else if (message.code === 'safety') text = t.sysSafety;
    else if (message.code === 'voiceOn') text = t.voice.nowOn(nameOf(members, message.from ?? 0));
    else if (message.code === 'voiceNobody') text = members.length > 1 ? t.voice.nobodyGroup : t.voice.nobodyOne(nameOf(members, members[0]?.i ?? 0));
    else text = t.sysLost;
    return <Txt style={styles.system}>{text}</Txt>;
  }
  const mine = message.kind === 'me';
  const failed = mine && message.failed;
  const author = !mine && group ? message.from : null;
  return (
    <View style={[styles.bubbleWrap, mine ? styles.right : styles.left]}>
      {author !== null && showAuthor && (
        <Txt bold style={styles.author}>
          {nameOf(members, author)} {flagOf(members.find((m) => m.i === author)?.country ?? null)}
        </Txt>
      )}
      {message.voice ? (
        <View style={failed && styles.bubbleFailed}>
          <VoiceBubble id={message.id} uri={message.voice.uri} ms={message.voice.ms} mine={mine} tint={author !== null ? tintOf(author) : undefined} />
        </View>
      ) : message.sticker ? (
        // A sticker stands on its own, without a bubble around it.
        <View style={[styles.sticker, failed && styles.bubbleFailed]} testID={`msg-sticker-${message.sticker}`}>
          <Sticker id={message.sticker} size={100} />
        </View>
      ) : (
        <View
          style={[
            styles.bubble,
            mine ? styles.bubbleMe : styles.bubbleThem,
            author !== null && { backgroundColor: tintOf(author), borderColor: 'transparent' },
            failed && styles.bubbleFailed,
          ]}
        >
          <Txt selectable style={styles.bubbleText}>
            {message.text}
          </Txt>
        </View>
      )}
      {failed && <Txt style={styles.failed}>{t.notSent}</Txt>}
    </View>
  );
}

type Props = {
  device: string;
  /** What the others are shown about this person before they accept a chat. */
  card: Card;
  size: GroupSize;
  /** 'world' or the language whose lounge was chosen. */
  lounge: string;
  /** The only country to meet (a paid option), or null for anyone. */
  country: string | null;
  onHome: () => void;
  /** Go and change the card (the server would not show the name). */
  onEditCard: () => void;
};

export function Chat({ device, card, size, lounge, country, onHome, onEditCard }: Props) {
  const { client, state } = useChat(device, card, size, lounge, country);
  const plusUntil = usePlusUntil();
  const [plusOpen, setPlusOpen] = useState(false);
  const { phase, messages, members } = state;
  const group = members.length > 1;
  const insets = useSafeAreaInsets();
  const keyboardVisible = useKeyboardVisible();

  const [draft, setDraft] = useState('');
  const [focused, setFocused] = useState(false);
  const [confirmSkip, setConfirmSkip] = useState(false);
  const [reportOpen, setReportOpen] = useState(false);
  const [stickersOpen, setStickersOpen] = useState(false);
  const [contactOpen, setContactOpen] = useState(false);
  const [notice, setNotice] = useState<Hint | null>(null);
  const voiceOn = useVoiceConsent() === true;
  const [voiceSheet, setVoiceSheet] = useState(false);
  const [recording, setRecording] = useState(false);
  /** The choice about voice messages was opened from the microphone: saying yes goes on to recording. */
  const recordAfterChoice = useRef(false);
  const listRef = useRef<FlatList<Message>>(null);
  const inputRef = useRef<ComponentRef<typeof TextInput>>(null);

  const live = phase === 'chatting';
  /** The chat is open and the link to the server is up: messages can be sent. */
  const canWrite = live && !state.reconnecting;
  const away = live ? members.filter((m) => m.away && !m.left) : [];
  let awayText: string | null = null;
  if (away.length === 1) awayText = t.awayMember(nameOf(members, away[0].i)); else if (away.length > 1) awayText = t.awayMany(away.length);

  // A refusal from the server is shown for a few seconds above the composer.
  useEffect(() => {
    if (!state.notice) return;
    // Something that needs the paid options was asked: show what they are instead of a refusal.
    if (state.notice.code === 'plus') return setPlusOpen(true);
    setNotice(state.notice.code);
  }, [state.notice]);

  // Whatever is said above the writing line goes away on its own.
  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(null), notice === 'micDenied' ? 6000 : 3500);
    return () => clearTimeout(timer);
  }, [notice]);

  // Nothing goes on playing or recording once the chat is over or the screen is left.
  useEffect(() => {
    if (!live) {
      setRecording(false);
      stopVoice();
    }
  }, [live]);
  useEffect(() => stopVoice, []);

  /**
   * The microphone button. Voice messages are a choice on both sides: someone who has not made it is
   * asked first; when nobody else here takes them, they are told we would like to; otherwise the
   * phone is asked for its microphone and the recording starts.
   */
  const startVoice = async (allowed = voiceOn) => {
    if (!allowed) {
      recordAfterChoice.current = true;
      return setVoiceSheet(true);
    }
    if (!client.canVoice()) return client.askVoice();
    const permission = await requestRecordingPermissionsAsync().catch(() => null);
    if (!permission?.granted) return setNotice('micDenied');
    Keyboard.dismiss();
    setStickersOpen(false);
    setRecording(true);
  };

  // "Skip" asks for a second tap; the question times out on its own.
  useEffect(() => {
    if (!confirmSkip) return;
    const timer = setTimeout(() => setConfirmSkip(false), 3000);
    return () => clearTimeout(timer);
  }, [confirmSkip]);

  useEffect(() => {
    if (live) {
      inputRef.current?.focus();
    } else {
      setConfirmSkip(false);
      setDraft('');
    }
  }, [live]);

  useEffect(() => {
    if (!state.canReport) setReportOpen(false);
  }, [state.canReport]);

  useEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      onHome();
      return true;
    });
    return () => sub.remove();
  }, [onHome]);

  const submit = () => {
    if (client.send(draft)) setDraft('');
  };

  const onAction = () => {
    if (live && !confirmSkip) {
      setConfirmSkip(true);
      return;
    }
    setConfirmSkip(false);
    client.next();
  };

  const actionDisabled = phase === 'connecting' || phase === 'searching' || phase === 'proposal' || phase === 'card' || phase === 'full' || phase === 'banned';
  const actionLabel = live ? (confirmSkip ? t.skipConfirm : t.skip) : t.next;

  // Centre-screen status while there is no conversation to show.
  let hint: { text: string; sub?: string; note?: string; button?: { label: string; onPress: () => void } } | null = null;
  if (messages.length === 0) {
    if (phase === 'connecting') hint = { text: t.connecting };
    else if (phase === 'searching') {
      // After a proposal that fell through because of someone else, say so: the search goes on.
      hint = { text: state.passed ? t.proposal.passedOther : size === 2 ? t.searching : t.searchingGroup(size - 1) };
      if (state.queue && state.queue.need > 2) hint.sub = t.queueProgress(state.queue.have, state.queue.need);
      if (state.canNotify) hint.note = t.keepSearch(state.keepMinutes);
    }
    else if (phase === 'missed') hint = { text: t.proposal.missed, button: { label: t.proposal.searchAgain, onPress: () => client.next() } };
    else if (phase === 'card') hint = { text: t.card.refused, button: { label: t.card.edit, onPress: onEditCard } };
    else if (phase === 'offline') hint = { text: t.offline, button: { label: t.retry, onPress: () => client.next() } };
    else if (phase === 'full') hint = { text: t.full, button: { label: t.retry, onPress: () => client.start() } };
    else if (phase === 'banned') {
      const when = state.bannedUntil ? formatDateTime(state.bannedUntil) : '—';
      hint = {
        text:
          state.bannedWhy === 'age'
            ? t.bannedAge
            : state.bannedWhy === 'mod'
              ? t.bannedForGood
              : state.bannedWhy === 'review'
                ? t.bannedReview(when)
                : t.banned(when),
        button: { label: t.home, onPress: onHome },
      };
    }
  }

  return (
    <Screen bottomInset={false}>
      <KeyboardAvoidingView style={styles.flex} behavior="padding">
        <View style={styles.topbar}>
          <View style={styles.topbarInner}>
            <Pressable onPress={onHome} style={styles.brand} hitSlop={8} accessibilityRole="button" testID="home">
              <Logo size={28} />
              <Txt bold style={styles.brandName}>
                {APP_NAME}
              </Txt>
            </Pressable>
            <View style={styles.topRight}>
              {state.online !== null && (
                <Txt bold style={styles.online}>
                  {t.online(formatCount(state.online))}
                </Txt>
              )}
              {state.canReport && (
                <Pressable
                  onPress={() => setReportOpen(true)}
                  style={styles.reportBtn}
                  hitSlop={6}
                  accessibilityRole="button"
                  testID="report"
                >
                  <Txt bold style={styles.reportText}>
                    {t.report}
                  </Txt>
                </Pressable>
              )}
            </View>
          </View>
        </View>

        <View style={styles.bar}>
          {(live || phase === 'ended') && (
            <Txt bold numberOfLines={1} style={styles.peer} testID="peer">
              {group
                ? t.groupOf(members.length + 1, members.map((m) => flagOf(m.country)).join(' '))
                : t.chattingWith(members[0]?.name ?? '', placeLabel(members[0]?.country ?? null))}
            </Txt>
          )}
        </View>

        {phase === 'proposal' && state.proposal ? (
          <View style={styles.flex}>
            <Proposal members={members} proposal={state.proposal} onAccept={() => client.accept()} onPass={() => client.pass()} />
          </View>
        ) : (
          <View style={styles.flex}>
            <FlatList
              ref={listRef}
              data={messages}
              extraData={voiceOn}
              keyExtractor={(m) => String(m.id)}
              renderItem={({ item, index }) => {
                const before = messages[index - 1];
                const sameAuthor = item.kind === 'them' && before?.kind === 'them' && before.from === item.from;
                return (
                  <Bubble
                    message={item}
                    group={group}
                    members={members}
                    showAuthor={!sameAuthor}
                    voiceOn={voiceOn}
                    onVoiceChoice={() => {
                      recordAfterChoice.current = false;
                      setVoiceSheet(true);
                    }}
                  />
                );
              }}
              style={styles.list}
              contentContainerStyle={styles.listContent}
              keyboardShouldPersistTaps="handled"
              onContentSizeChange={() => listRef.current?.scrollToEnd({ animated: true })}
            />
            {hint && (
              <View style={styles.hint} pointerEvents="box-none">
                <Txt style={styles.hintText}>{hint.text}</Txt>
                {hint.sub && (
                  <Txt bold style={styles.hintSub} testID="queue">
                    {hint.sub}
                  </Txt>
                )}
                {hint.note && (
                  <Txt style={styles.hintNote} testID="keep">
                    {hint.note}
                  </Txt>
                )}
                {hint.button && (
                  <ShadowButton size="md" label={hint.button.label} onPress={hint.button.onPress} testID="hint-action" />
                )}
              </View>
            )}
          </View>
        )}

        {state.again && (
          <View style={styles.again} testID="again">
            {state.again === 'offer' ? (
              <Pressable
                onPress={() => (plusUntil ? client.again() : setPlusOpen(true))}
                accessibilityRole="button"
                testID="again-ask"
                style={styles.againButton}
              >
                <Txt bold style={styles.againButtonText}>
                  ✦ {t.plus.again}
                </Txt>
              </Pressable>
            ) : state.again === 'invited' ? (
              <>
                <Txt bold style={styles.againText}>
                  {t.plus.againInvited}
                </Txt>
                <Pressable onPress={() => client.again()} accessibilityRole="button" testID="again-accept" style={styles.againButton}>
                  <Txt bold style={styles.againButtonText}>
                    {t.plus.againAccept}
                  </Txt>
                </Pressable>
              </>
            ) : (
              <Txt style={styles.againText}>{state.again === 'asked' ? t.plus.againAsked : t.plus.againGone}</Txt>
            )}
          </View>
        )}

        {/* While cards are on screen there is nothing to write yet: the choice has the screen to itself. */}
        {phase !== 'proposal' && (
          <>
            <View style={styles.status}>
              {notice ? (
                <Txt bold numberOfLines={2} style={styles.notice} testID="notice">
                  {HINT_TEXT[notice]}
                </Txt>
              ) : state.reconnecting ? (
                <Txt bold numberOfLines={1} style={styles.typing} testID="reconnecting">
                  {t.reconnecting}
                </Txt>
              ) : state.typing.length > 0 ? (
                <>
                  <Txt style={styles.typing}>
                    {state.typing.length === 1 ? t.typingOne(nameOf(members, state.typing[0])) : t.typingMany}
                  </Txt>
                  <TypingDots />
                </>
              ) : awayText ? (
                <Txt numberOfLines={1} style={styles.typing} testID="away">
                  {awayText}
                </Txt>
              ) : live && state.canNotify ? (
                <Txt numberOfLines={1} style={styles.typing} testID="keep">
                  {t.keepChat}
                </Txt>
              ) : null}
            </View>

            {stickersOpen && canWrite && !recording && (
              <StickerPicker
                onPick={(id) => {
                  client.sendSticker(id);
                  setStickersOpen(false);
                }}
              />
            )}

            <View style={styles.composer}>
              <View style={[styles.composerInner, { paddingBottom: 10 + (keyboardVisible ? 0 : insets.bottom) }]}>
                {recording && canWrite ? (
                  <VoiceRecorder
                    onSend={(uri, ms) => {
                      setRecording(false);
                      if (!client.sendVoice(uri, ms)) setNotice('voiceError');
                    }}
                    onCancel={(why) => {
                      setRecording(false);
                      if (why) setNotice(why === 'short' ? 'tooShort' : 'voiceError');
                    }}
                  />
                ) : (
                  <>
                <Pressable
                  onPress={onAction}
                  disabled={actionDisabled}
                  accessibilityRole="button"
                  testID="action"
                  style={({ pressed }) => [
                    styles.action,
                    confirmSkip && styles.actionConfirm,
                    actionDisabled && styles.disabled,
                    pressed && { transform: [{ translateX: 1 }, { translateY: 1 }] },
                  ]}
                >
                  <Txt bold style={[styles.actionText, confirmSkip && { color: colors.bg }]}>
                    {actionLabel}
                  </Txt>
                </Pressable>
                <TextInput
                  ref={inputRef}
                  value={draft}
                  onChangeText={(text) => {
                    setDraft(text);
                    client.notifyInput(text.trim().length > 0);
                  }}
                  onSubmitEditing={submit}
                  onFocus={() => {
                    setFocused(true);
                    setStickersOpen(false);
                  }}
                  onBlur={() => {
                    setFocused(false);
                    client.notifyInput(false);
                  }}
                  editable={canWrite}
                  maxLength={MAX_MESSAGE_LENGTH}
                  placeholder={t.placeholder}
                  placeholderTextColor={colors.placeholder}
                  returnKeyType="send"
                  submitBehavior="submit"
                  autoCorrect
                  testID="input"
                  style={[styles.input, focused && styles.inputFocused, !canWrite && styles.inputDisabled]}
                />
                {/* While something is being typed the input takes the room: stickers are for an empty line. */}
                {draft.length === 0 && (
                  <Pressable
                    onPress={() => {
                      // The panel takes the place of the keyboard.
                      if (!stickersOpen) Keyboard.dismiss();
                      setStickersOpen(!stickersOpen);
                    }}
                    disabled={!canWrite}
                    accessibilityRole="button"
                    accessibilityLabel={t.stickers}
                    testID="stickers"
                    style={[styles.stickerBtn, stickersOpen && styles.stickerBtnOn, !canWrite && styles.disabled]}
                  >
                    <Sticker id="hello" size={30} />
                  </Pressable>
                )}
                {/* An empty line offers the microphone where "Send" goes as soon as something is typed. */}
                {draft.length === 0 ? (
                  <Pressable
                    onPress={() => startVoice()}
                    disabled={!canWrite}
                    accessibilityRole="button"
                    accessibilityLabel={t.voice.record}
                    testID="voice"
                    style={[styles.stickerBtn, !canWrite && styles.disabled]}
                  >
                    <Mic />
                  </Pressable>
                ) : (
                  <ShadowButton size="sm" label={t.send} onPress={submit} disabled={!canWrite} style={styles.send} testID="send" />
                )}
                  </>
                )}
              </View>
            </View>
          </>
        )}
      </KeyboardAvoidingView>

      <PlusSheet
        visible={plusOpen}
        onClose={() => setPlusOpen(false)}
        onBought={() => {
          setPlusOpen(false);
          client.showProofs();
          if (state.again === 'offer') client.again();
        }}
      />
      <ReportSheet
        visible={reportOpen}
        onCancel={() => setReportOpen(false)}
        targets={members.filter((m) => !m.blocked).map((m) => ({ i: m.i, label: `${nameOf(members, m.i)} ${flagOf(m.country)}` }))}
        onSubmit={(reason, target) => {
          setReportOpen(false);
          client.report(reason, target);
        }}
        onBlock={(target) => {
          setReportOpen(false);
          client.block(target);
        }}
        onContact={() => {
          setReportOpen(false);
          setContactOpen(true);
        }}
      />
      <ContactSheet visible={contactOpen} onClose={() => setContactOpen(false)} />
      <VoiceSheet
        visible={voiceSheet}
        onClose={() => setVoiceSheet(false)}
        onChange={(on) => {
          client.setVoice(on);
          const record = on && recordAfterChoice.current;
          recordAfterChoice.current = false;
          if (record) startVoice(true);
        }}
      />
    </Screen>
  );
}

const centered = { width: '100%', maxWidth: MAX_CHAT_WIDTH, alignSelf: 'center' } as const;

const styles = StyleSheet.create({
  flex: { flex: 1 },

  topbar: { borderBottomWidth: 1, borderBottomColor: colors.line },
  topbarInner: {
    ...centered,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: 12,
    paddingHorizontal: 12,
    paddingVertical: 8,
  },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 9 },
  brandName: { fontSize: 14, letterSpacing: -0.15 },
  topRight: { flexDirection: 'row', alignItems: 'center', gap: 12 },
  online: { fontSize: 12.5, color: colors.muted, fontVariant: ['tabular-nums'] },
  reportBtn: {
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderRadius: 8,
    paddingHorizontal: 10,
    paddingVertical: 5,
  },
  reportText: { fontSize: 12 },

  bar: { minHeight: 32, justifyContent: 'center', paddingHorizontal: 14, paddingTop: 6, paddingBottom: 2 },
  peer: { fontSize: 13, letterSpacing: 0.1, textAlign: 'center' },

  list: { flex: 1 },
  listContent: { ...centered, flexGrow: 1, paddingHorizontal: 12, paddingVertical: 14, gap: 8 },
  bubbleWrap: { maxWidth: '84%' },
  left: { alignSelf: 'flex-start', alignItems: 'flex-start' },
  right: { alignSelf: 'flex-end', alignItems: 'flex-end' },
  bubble: { paddingVertical: 9, paddingHorizontal: 13, borderRadius: 13 },
  bubbleMe: {
    backgroundColor: colors.yellow,
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderBottomRightRadius: 4,
  },
  bubbleThem: {
    backgroundColor: colors.card,
    borderWidth: 1,
    borderColor: colors.line,
    borderBottomLeftRadius: 4,
  },
  bubbleFailed: { opacity: 0.5 },
  author: { marginBottom: 3, marginLeft: 4, fontSize: 11.5, color: colors.muted },
  bubbleText: { fontSize: 14.5, lineHeight: 21 },
  failed: { marginTop: 3, fontSize: 11, color: colors.danger },
  system: { alignSelf: 'center', marginTop: 6, fontSize: 12, color: colors.muted, textAlign: 'center' },

  hint: {
    ...StyleSheet.absoluteFill,
    alignItems: 'center',
    justifyContent: 'center',
    gap: 14,
    padding: 24,
  },
  hintNote: { maxWidth: 300, fontSize: 12, lineHeight: 18, color: colors.inkSoft, textAlign: 'center' },
  hintSub: { marginTop: -6, fontSize: 12.5, color: colors.ink },
  hintText: { maxWidth: 300, fontSize: 14, lineHeight: 21, color: colors.muted, textAlign: 'center' },

  again: {
    ...centered,
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    justifyContent: 'center',
    columnGap: 12,
    rowGap: 6,
    paddingHorizontal: 14,
    paddingBottom: 6,
  },
  againText: { fontSize: 12.5, lineHeight: 18, color: colors.muted, textAlign: 'center' },
  againButton: {
    paddingHorizontal: 12,
    paddingVertical: 7,
    borderRadius: 10,
    borderWidth: 1.5,
    borderColor: colors.ink,
    backgroundColor: colors.yellow,
  },
  againButtonText: { fontSize: 12.5 },
  status: { ...centered, minHeight: 20, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 14 },
  typing: { fontSize: 11.5, lineHeight: 20, color: colors.muted },
  notice: { flex: 1, fontSize: 11.5, lineHeight: 17, paddingVertical: 1.5, color: colors.danger },
  ask: { alignSelf: 'center', alignItems: 'center', gap: 8, marginTop: 6, maxWidth: 300 },
  askText: { fontSize: 12.5, lineHeight: 18, color: colors.muted, textAlign: 'center' },

  composer: { borderTopWidth: 1, borderTopColor: colors.line },
  composerInner: { ...centered, flexDirection: 'row', alignItems: 'stretch', gap: 6, paddingHorizontal: 12, paddingTop: 10 },
  action: {
    height: 44,
    minWidth: 68,
    paddingHorizontal: 12,
    borderWidth: 1.5,
    borderColor: colors.ink,
    borderRadius: 11,
    backgroundColor: colors.bg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  actionConfirm: { backgroundColor: colors.ink },
  actionText: { fontSize: 13 },
  disabled: { opacity: 0.4 },
  input: {
    flex: 1,
    minWidth: 0,
    height: 44,
    paddingHorizontal: 12,
    paddingVertical: 0,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 11,
    backgroundColor: colors.card,
    color: colors.ink,
    fontFamily: fonts.medium,
    fontSize: 16,
  },
  inputFocused: { borderColor: colors.ink },
  inputDisabled: { opacity: 0.55 },
  send: { height: 46 },
  sticker: { paddingVertical: 2 },
  stickerBtn: {
    width: 44,
    height: 44,
    borderWidth: 1.5,
    borderColor: colors.line,
    borderRadius: 11,
    backgroundColor: colors.card,
    alignItems: 'center',
    justifyContent: 'center',
  },
  stickerBtnOn: { borderColor: colors.ink, backgroundColor: colors.yellow },
});
