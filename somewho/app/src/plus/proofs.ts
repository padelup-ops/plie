import { useSyncExternalStore } from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';

/**
 * Somewho Plus on the phone: the proofs of purchase Apple gave the app (signed transactions),
 * kept so they can be shown to the server at each connection. The server is the one that checks
 * them; here they are only read to know until when the options should be on.
 */
export const MONTHLY = 'com.padelup.somewhoapp.plus.monthly';
export const PASS = 'com.padelup.somewhoapp.plus.pass24';
/** How long a pass lasts; the server uses the same figure. */
const PASS_MS = 24 * 3600_000;
const KEY = 'somewho.plus.proofs';

let proofs: string[] = [];
let until = 0;
let timer: ReturnType<typeof setTimeout> | null = null;
const listeners = new Set<() => void>();

function payloadOf(jws: string): Record<string, unknown> | null {
  try {
    const part = jws.split('.')[1];
    return JSON.parse(globalThis.atob(part.replace(/-/g, '+').replace(/_/g, '/')));
  } catch {
    return null;
  }
}

/** Until when a purchase gives the options (ms since 1970), 0 if it gives none. */
export function untilOf(jws: string): number {
  const p = payloadOf(jws);
  if (!p || p.revocationDate) return 0;
  if (p.productId === MONTHLY) return Number(p.expiresDate) || 0;
  if (p.productId === PASS) return (Number(p.purchaseDate) || 0) + PASS_MS;
  return 0;
}

function settle() {
  const now = Date.now();
  proofs = proofs.filter((jws) => untilOf(jws) > now);
  until = proofs.reduce((max, jws) => Math.max(max, untilOf(jws)), 0);
  if (timer) clearTimeout(timer);
  // Come back when the last purchase runs out, so the screens lock the options again.
  timer = until > now ? setTimeout(settle, Math.min(until - now + 1000, 2 ** 31 - 1)) : null;
  for (const l of listeners) l();
}

/** Read the purchases kept on the phone. Call once at launch. */
export async function loadProofs() {
  try {
    const stored = JSON.parse((await AsyncStorage.getItem(KEY)) ?? '[]');
    if (Array.isArray(stored)) proofs = [...new Set([...proofs, ...stored.filter((x) => typeof x === 'string')])];
  } catch {
    // Nothing stored, or storage unavailable.
  }
  settle();
}

/** Keep a purchase Apple just handed over. */
export async function remember(jws: string) {
  if (proofs.includes(jws) || untilOf(jws) <= Date.now()) return;
  proofs = [...proofs, jws];
  settle();
  try {
    await AsyncStorage.setItem(KEY, JSON.stringify(proofs));
  } catch {
    // Kept for this launch only.
  }
}

/** The purchases still running, to show to the server. */
export function currentProofs(): string[] {
  const now = Date.now();
  return proofs.filter((jws) => untilOf(jws) > now);
}

export const isPlusNow = () => until > Date.now();

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};

/** Until when the options are on (0: they are not); screens re-render when it changes. */
export function usePlusUntil(): number {
  const value = useSyncExternalStore(subscribe, () => until, () => 0);
  return value > Date.now() ? value : 0;
}
