import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';

const DEVICE_KEY = 'dearwho.device';
const RULES_KEY = 'dearwho.rules.v1';
const DRAFT_KEY = 'dearwho.draft';

export type Boot = { device: string; rulesAccepted: boolean; draft: string };

/** Read what the app needs at launch, creating the anonymous device id on first run. */
export async function loadBoot(): Promise<Boot> {
  let device: string | null = null;
  let rulesAccepted = false;
  let draft = '';
  try {
    [device, rulesAccepted, draft] = await Promise.all([
      AsyncStorage.getItem(DEVICE_KEY),
      AsyncStorage.getItem(RULES_KEY).then((v) => v === '1'),
      AsyncStorage.getItem(DRAFT_KEY).then((v) => v ?? ''),
    ]);
  } catch {
    // Storage unavailable: carry on with a device id for this launch only.
  }
  if (!device) {
    device = Crypto.randomUUID();
    AsyncStorage.setItem(DEVICE_KEY, device).catch(() => {});
  }
  return { device, rulesAccepted, draft };
}

export function saveRulesAccepted() {
  AsyncStorage.setItem(RULES_KEY, '1').catch(() => {});
}

/** The letter being written is kept, so that leaving the app does not lose it. */
export function saveDraft(text: string) {
  (text ? AsyncStorage.setItem(DRAFT_KEY, text) : AsyncStorage.removeItem(DRAFT_KEY)).catch(() => {});
}
