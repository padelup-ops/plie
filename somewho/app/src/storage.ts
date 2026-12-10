import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';

const DEVICE_KEY = 'somewho.device';
const RULES_KEY = 'somewho.rules.v1';
const SIZE_KEY = 'somewho.size';

export type Boot = { device: string; rulesAccepted: boolean; size: 2 | 3 | 4 };

/** Read what the app needs at launch, creating the anonymous device id on first run. */
export async function loadBoot(): Promise<Boot> {
  let device: string | null = null;
  let rulesAccepted = false;
  let size: Boot['size'] = 2;
  try {
    [device, rulesAccepted, size] = await Promise.all([
      AsyncStorage.getItem(DEVICE_KEY),
      AsyncStorage.getItem(RULES_KEY).then((v) => v === '1'),
      AsyncStorage.getItem(SIZE_KEY).then((v): Boot['size'] => (v === '3' ? 3 : v === '4' ? 4 : 2)),
    ]);
  } catch {
    // Storage unavailable: carry on with a device id for this launch only.
  }
  if (!device) {
    device = Crypto.randomUUID();
    AsyncStorage.setItem(DEVICE_KEY, device).catch(() => {});
  }
  return { device, rulesAccepted, size };
}

export function saveRulesAccepted() {
  AsyncStorage.setItem(RULES_KEY, '1').catch(() => {});
}

/** Remember the group size picked on the home screen. */
export function saveSize(size: Boot['size']) {
  AsyncStorage.setItem(SIZE_KEY, String(size)).catch(() => {});
}
