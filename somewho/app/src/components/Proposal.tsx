import { useEffect, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import type { ChatState, Member } from '../chat/client';
import { t } from '../i18n';
import { colors, MAX_WIDTH } from '../theme';
import { PersonCard } from './PersonCard';
import { ShadowButton } from './ShadowButton';
import { Txt } from './Txt';

type Props = {
  members: Member[];
  proposal: NonNullable<ChatState['proposal']>;
  onAccept: () => void;
  onPass: () => void;
};

/** The share of the answering time that is left, from 1 down to 0, refreshed a few times a second. */
function useTimeLeft(until: number, total: number) {
  const [left, setLeft] = useState(() => Math.max(0, until - Date.now()));
  useEffect(() => {
    setLeft(Math.max(0, until - Date.now()));
    const timer = setInterval(() => setLeft(Math.max(0, until - Date.now())), 250);
    return () => clearInterval(timer);
  }, [until]);
  return total > 0 ? Math.min(1, left / total) : 0;
}

/**
 * What stands between finding people and talking to them: their cards, and a choice. The chat only
 * opens when everyone shown here has accepted; passing looks for someone else.
 */
export function Proposal({ members, proposal, onAccept, onPass }: Props) {
  const left = useTimeLeft(proposal.until, proposal.total);
  const group = members.length > 1;
  const need = members.length + 1;
  return (
    <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false} testID="proposal">
      <View style={styles.inner}>
        <Txt bold style={styles.ask} testID="proposal-ask">
          {group ? t.proposal.askGroup : t.proposal.ask(members[0]?.name ?? '')}
        </Txt>
        <View style={styles.cards}>
          {members.map((m) => (
            <PersonCard key={m.i} name={m.name} country={m.country} tags={m.tags} tint={m.i} compact={group} testID={`proposal-card-${m.i}`} />
          ))}
        </View>
        <View style={styles.track}>
          <View style={[styles.fill, { width: `${Math.round(left * 100)}%` }]} />
        </View>
        <View style={styles.actions}>
          <Pressable onPress={onPass} accessibilityRole="button" testID="proposal-pass" style={({ pressed }) => [styles.pass, pressed && styles.passPressed]}>
            <Txt bold style={styles.passText}>
              {t.skip}
            </Txt>
          </Pressable>
          <ShadowButton label={t.proposal.accept} onPress={onAccept} disabled={proposal.accepted} style={styles.accept} testID="proposal-accept" />
        </View>
        <Txt style={styles.status} testID="proposal-status">
          {group
            ? t.proposal.accepts(proposal.have, need)
            : proposal.accepted
              ? t.proposal.waitingFor(members[0]?.name ?? '')
              : ' '}
        </Txt>
      </View>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 18 },
  inner: { width: '100%', maxWidth: Math.min(MAX_WIDTH, 420), alignSelf: 'center', alignItems: 'center' },
  ask: { fontSize: 21, lineHeight: 26, letterSpacing: -0.5, textAlign: 'center', marginBottom: 16 },
  cards: { alignSelf: 'stretch', gap: 8 },
  track: { alignSelf: 'stretch', height: 4, marginTop: 16, borderRadius: 2, backgroundColor: colors.line, overflow: 'hidden' },
  fill: { height: 4, borderRadius: 2, backgroundColor: colors.ink },
  actions: { alignSelf: 'stretch', flexDirection: 'row', alignItems: 'stretch', gap: 10, marginTop: 16 },
  pass: {
    flex: 1,
    minHeight: 50,
    marginBottom: 3,
    borderWidth: 2,
    borderColor: colors.ink,
    borderRadius: 11,
    backgroundColor: colors.bg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  passPressed: { backgroundColor: colors.line },
  passText: { fontSize: 15 },
  accept: { flex: 1.4 },
  status: { minHeight: 20, marginTop: 12, fontSize: 12.5, lineHeight: 18, color: colors.muted, textAlign: 'center' },
});
