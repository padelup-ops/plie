import { useSyncExternalStore } from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';

/**
 * Voice messages are a choice: nobody receives one, or can send one, before saying yes in their own
 * app. The answer is kept on the phone and told to the server at each connection, which only passes
 * a voice message between people who both said yes.
 * null: never asked. false: said no (and is not asked again by the others). true: said yes.
 */
export type VoiceConsent = boolean | null;

const KEY = 'somewho.voice';
let consent: VoiceConsent = null;
const listeners = new Set<() => void>();

/** Read the answer kept on the phone. Call once at launch. */
export async function loadVoiceConsent() {
  try {
    const stored = await AsyncStorage.getItem(KEY);
    consent = stored === '1' ? true : stored === '0' ? false : null;
  } catch {
    // Storage unavailable: the question is asked again.
  }
  for (const l of listeners) l();
}

export const voiceConsent = () => consent;

export function setVoiceConsent(on: boolean) {
  consent = on;
  AsyncStorage.setItem(KEY, on ? '1' : '0').catch(() => {});
  for (const l of listeners) l();
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};

export function useVoiceConsent(): VoiceConsent {
  return useSyncExternalStore(subscribe, voiceConsent, voiceConsent);
}
