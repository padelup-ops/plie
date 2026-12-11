import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';

const DEVICE_KEY = 'somewho.device';
const RULES_KEY = 'somewho.rules.v1';
const SIZE_KEY = 'somewho.size';
const LOUNGE_KEY = 'somewho.lounge';
const PLUS_LANG_KEY = 'somewho.plus.lang';
const PLUS_COUNTRY_KEY = 'somewho.plus.country';

export type Boot = {
  device: string;
  rulesAccepted: boolean;
  size: 2 | 3 | 4;
  /** Meet only people of one language lounge, rather than the whole world. */
  ownLounge: boolean;
  /** Paid options: the language lounge chosen instead of one's own, and the only country to meet. */
  plusLang: string | null;
  plusCountry: string | null;
};

/** Read what the app needs at launch, creating the anonymous device id on first run. */
export async function loadBoot(): Promise<Boot> {
  let device: string | null = null;
  let rulesAccepted = false;
  let size: Boot['size'] = 2;
  let ownLounge = false;
  let plusLang: string | null = null;
  let plusCountry: string | null = null;
  try {
    [device, rulesAccepted, size, ownLounge, plusLang, plusCountry] = await Promise.all([
      AsyncStorage.getItem(DEVICE_KEY),
      AsyncStorage.getItem(RULES_KEY).then((v) => v === '1'),
      AsyncStorage.getItem(SIZE_KEY).then((v): Boot['size'] => (v === '3' ? 3 : v === '4' ? 4 : 2)),
      AsyncStorage.getItem(LOUNGE_KEY).then((v) => v === 'own'),
      AsyncStorage.getItem(PLUS_LANG_KEY),
      AsyncStorage.getItem(PLUS_COUNTRY_KEY),
    ]);
  } catch {
    // Storage unavailable: carry on with a device id for this launch only.
  }
  if (!device) {
    device = Crypto.randomUUID();
    AsyncStorage.setItem(DEVICE_KEY, device).catch(() => {});
  }
  return { device, rulesAccepted, size, ownLounge, plusLang, plusCountry };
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
