import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';
import { parseCard, type Card } from './card';

const DEVICE_KEY = 'somewho.device';
const RULES_KEY = 'somewho.rules.v1';
const SIZE_KEY = 'somewho.size';
const LOUNGE_KEY = 'somewho.lounge';
const PLUS_LANG_KEY = 'somewho.plus.lang';
const PLUS_COUNTRY_KEY = 'somewho.plus.country';
const DRAFT_KEY = 'somewho.letters.draft';
const SHARE_KEY = 'somewho.letters.share';
const CARD_KEY = 'somewho.card';

export type Boot = {
  device: string;
  rulesAccepted: boolean;
  /** The card others see before a chat; null until the person has filled it in. */
  card: Card | null;
  size: 2 | 3 | 4;
  /** Meet only people of one language lounge, rather than the whole world. */
  ownLounge: boolean;
  /** Paid options: the language lounge chosen instead of one's own, and the only country to meet. */
  plusLang: string | null;
  plusCountry: string | null;
  /** The letter being written, kept until it is sent. */
  draft: string;
  /** Whether the last letter was written with the permission to share it. */
  shareLetters: boolean;
};

/** Read what the app needs at launch, creating the anonymous device id on first run. */
export async function loadBoot(): Promise<Boot> {
  let device: string | null = null;
  let rulesAccepted = false;
  let size: Boot['size'] = 2;
  let ownLounge = false;
  let plusLang: string | null = null;
  let plusCountry: string | null = null;
  let draft = '';
  let shareLetters = false;
  let card: Card | null = null;
  try {
    [device, rulesAccepted, size, ownLounge, plusLang, plusCountry, draft, shareLetters, card] = await Promise.all([
      AsyncStorage.getItem(DEVICE_KEY),
      AsyncStorage.getItem(RULES_KEY).then((v) => v === '1'),
      AsyncStorage.getItem(SIZE_KEY).then((v): Boot['size'] => (v === '3' ? 3 : v === '4' ? 4 : 2)),
      AsyncStorage.getItem(LOUNGE_KEY).then((v) => v === 'own'),
      AsyncStorage.getItem(PLUS_LANG_KEY),
      AsyncStorage.getItem(PLUS_COUNTRY_KEY),
      AsyncStorage.getItem(DRAFT_KEY).then((v) => v ?? ''),
      AsyncStorage.getItem(SHARE_KEY).then((v) => v === '1'),
      AsyncStorage.getItem(CARD_KEY).then(readCard),
    ]);
  } catch {
    // Storage unavailable: carry on with a device id for this launch only.
  }
  if (!device) {
    device = Crypto.randomUUID();
    AsyncStorage.setItem(DEVICE_KEY, device).catch(() => {});
  }
  return { device, rulesAccepted, card, size, ownLounge, plusLang, plusCountry, draft, shareLetters };
}

function readCard(stored: string | null): Card | null {
  try {
    return stored ? parseCard(JSON.parse(stored)) : null;
  } catch {
    return null;
  }
}

/** Keep the card on the phone: the server only holds it while the app is connected. */
export function saveCard(card: Card) {
  AsyncStorage.setItem(CARD_KEY, JSON.stringify(card)).catch(() => {});
}

export function saveRulesAccepted() {
  AsyncStorage.setItem(RULES_KEY, '1').catch(() => {});
}

/** Remember the group size picked on the home screen. */
export function saveSize(size: Boot['size']) {
  AsyncStorage.setItem(SIZE_KEY, String(size)).catch(() => {});
}

/** Remember the lounge picked on the home screen. */
export function saveLounge(own: boolean) {
  AsyncStorage.setItem(LOUNGE_KEY, own ? 'own' : 'world').catch(() => {});
}

/** Remember the choices made with the paid options; null clears one. */
export function savePlusChoices(plusLang: string | null, plusCountry: string | null) {
  for (const [key, value] of [[PLUS_LANG_KEY, plusLang], [PLUS_COUNTRY_KEY, plusCountry]] as const) {
    (value ? AsyncStorage.setItem(key, value) : AsyncStorage.removeItem(key)).catch(() => {});
  }
}

/** Keep the letter being written; an empty text forgets it. */
export function saveDraft(text: string) {
  (text ? AsyncStorage.setItem(DRAFT_KEY, text) : AsyncStorage.removeItem(DRAFT_KEY)).catch(() => {});
}

/** Remember whether letters are written with the permission to share them. */
export function saveShareLetters(share: boolean) {
  AsyncStorage.setItem(SHARE_KEY, share ? '1' : '0').catch(() => {});
}
