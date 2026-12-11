import { useState } from 'react';
import { Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import { Logo } from '../components/Logo';
import { PersonCard } from '../components/PersonCard';
import { Rise } from '../components/Rise';
import { Screen } from '../components/Screen';
import { ShadowButton } from '../components/ShadowButton';
import { Txt } from '../components/Txt';
import { APP_NAME } from '../brand';
import { MAX_TAGS, NAME_MAX, nameOk, TAG_EMOJI, TAGS, tidyName, type Card, type Tag } from '../card';
import { t } from '../i18n';
import { colors, fonts, MAX_WIDTH } from '../theme';

type Props = {
  /** The card to change, or null when it is being filled in for the first time. */
  card: Card | null;
  /** The server would not show the name: say so until it is changed. */
  refused?: boolean;
  onSave: (card: Card) => void;
  /** A way back without saving; absent the first time, when the card is needed to go on. */
  onBack?: () => void;
};

/**
 * Where someone writes their card. Nobody is put in a chat with a person they know nothing about:
 * the card is what the others are shown, with the country, before they accept.
 */
export function CardScreen({ card, refused = false, onSave, onBack }: Props) {
  const [name, setName] = useState(card?.name ?? '');
  const [tags, setTags] = useState<Tag[]>(card?.tags ?? []);
  const [focused, setFocused] = useState(false);
  const changed = tidyName(name) !== (card?.name ?? '');
  const ready = nameOk(name) && tags.length >= 1 && !(refused && !changed);
  const toggle = (tag: Tag) =>
    setTags((now) => (now.includes(tag) ? now.filter((x) => x !== tag) : now.length < MAX_TAGS ? [...now, tag] : now));
  return (
    <Screen>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled">
        <Rise style={styles.inner}>
          <View style={styles.top}>
            <View style={styles.brand}>
              <Logo size={30} />
              <Txt bold style={styles.brandName}>
                {APP_NAME}
              </Txt>
            </View>
            {onBack && (
              <Pressable onPress={onBack} hitSlop={8} accessibilityRole="button" testID="card-back">
                <Txt bold style={styles.back}>
                  {t.close}
                </Txt>
              </Pressable>
            )}
          </View>
          <Txt bold style={styles.title}>
            {t.card.title}
          </Txt>
          <Txt style={styles.intro}>{t.card.intro}</Txt>

          <PersonCard name={tidyName(name) || '…'} tags={TAGS.filter((tag) => tags.includes(tag))} testID="card-preview" />
          <Txt style={styles.note}>{t.card.place}</Txt>

          <Txt bold style={styles.label}>
            {t.card.nameLabel}
          </Txt>
          <TextInput
            value={name}
            onChangeText={setName}
            onFocus={() => setFocused(true)}
            onBlur={() => setFocused(false)}
            maxLength={NAME_MAX}
            placeholder={t.card.namePlaceholder}
            placeholderTextColor={colors.placeholder}
            autoCapitalize="words"
            autoCorrect={false}
            returnKeyType="done"
            testID="card-name"
            style={[styles.input, focused && styles.inputFocused]}
          />
          <Txt style={[styles.hint, refused && !changed && styles.hintRefused]} testID="card-hint">
            {refused && !changed ? t.card.refused : t.card.nameHint}
          </Txt>

          <View style={styles.labelRow}>
            <Txt bold style={styles.label}>
              {t.card.tagsLabel}
            </Txt>
            <Txt style={styles.count}>{t.card.tagsHint}</Txt>
          </View>
          <View style={styles.tags}>
            {TAGS.map((tag) => {
              const on = tags.includes(tag);
              return (
                <Pressable
                  key={tag}
                  onPress={() => toggle(tag)}
                  accessibilityRole="checkbox"
                  accessibilityState={{ checked: on }}
                  testID={`tag-${tag}`}
                  style={[styles.tag, on && styles.tagOn, !on && tags.length >= MAX_TAGS && styles.tagOff]}
                >
                  <Txt bold={on} style={styles.tagText}>
                    {TAG_EMOJI[tag]} {t.card.tags[tag]}
                  </Txt>
                </Pressable>
              );
            })}
          </View>

          <ShadowButton
            label={t.card.save}
            onPress={() => onSave({ name: tidyName(name), tags: TAGS.filter((tag) => tags.includes(tag)) })}
            disabled={!ready}
            style={styles.save}
            testID="card-save"
          />
        </Rise>
      </ScrollView>
    </Screen>
  );
}

const styles = StyleSheet.create({
  scroll: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 22, paddingVertical: 24 },
  inner: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center' },
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginBottom: 20 },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  brandName: { fontSize: 15, letterSpacing: -0.2 },
  back: { fontSize: 13.5, color: colors.muted },
  title: { fontSize: 30, lineHeight: 33, letterSpacing: -1 },
  intro: { marginTop: 8, marginBottom: 18, fontSize: 14, lineHeight: 21, color: colors.muted },
  note: { marginTop: 7, fontSize: 12, lineHeight: 17, color: colors.inkSoft, textAlign: 'center' },
  labelRow: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', justifyContent: 'space-between', columnGap: 10 },
  label: { marginTop: 20, marginBottom: 8, fontSize: 13.5 },
  count: { fontSize: 12, color: colors.muted },
  input: {
    height: 48,
    paddingHorizontal: 14,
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
  hint: { marginTop: 7, fontSize: 12, lineHeight: 17, color: colors.muted },
  hintRefused: { color: colors.danger },
  tags: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  tag: { paddingVertical: 8, paddingHorizontal: 12, borderRadius: 11, borderWidth: 1.5, borderColor: colors.line, backgroundColor: colors.card },
  tagOn: { borderColor: colors.ink, backgroundColor: colors.yellow },
  tagOff: { opacity: 0.45 },
  tagText: { fontSize: 13.5, lineHeight: 18 },
  save: { marginTop: 26 },
});
