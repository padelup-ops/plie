import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';

const DEVICE_KEY = 'somewho.device';
const RULES_KEY = 'somewho.rules.v1';

export type Boot = { device: string; rulesAccepted: boolean };

/** Read what the app needs at launch, creating the anonymous device id on first run. */
export async function loadBoot(): Promise<Boot> {
  let device: string | null = null;
  let rulesAccepted = false;
  try {
    [device, rulesAccepted] = await Promise.all([
      AsyncStorage.getItem(DEVICE_KEY),
      AsyncStorage.getItem(RULES_KEY).then((v) => v === '1'),
    ]);
  } catch {
    // Storage unavailable: carry on with a device id for this launch only.
  }
  if (!device) {
    device = Crypto.randomUUID();
    AsyncStorage.setItem(DEVICE_KEY, device).catch(() => {});
  }
  return { device, rulesAccepted };
}

export function saveRulesAccepted() {
  AsyncStorage.setItem(RULES_KEY, '1').catch(() => {});
}
