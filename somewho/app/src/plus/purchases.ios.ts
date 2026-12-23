import { Linking } from 'react-native';
import {
  deepLinkToSubscriptions,
  fetchProducts,
  finishTransaction,
  getAvailablePurchases,
  initConnection,
  isEligibleForIntroOfferIOS,
  isUserCancelledError,
  purchaseErrorListener,
  purchaseUpdatedListener,
  requestPurchase,
  restorePurchases,
  type ProductOrSubscription,
  type Purchase,
} from 'expo-iap';
import { isPlusNow, MONTHLY, PASS, remember } from './proofs';

/** `intro`: the price of the first month, when Apple offers this person a cheaper first month. */
export type Offer = { id: string; kind: 'sub' | 'pass'; price: string; intro?: string };

export const canPurchase = true;

let connection: Promise<boolean> | null = null;
let listening = false;
/** The purchase the person is making right now, waiting for Apple's answer. */
let pending: { id: string; resolve: (done: boolean) => void; reject: (error: unknown) => void } | null = null;

/** Keep the proof of a purchase of ours, then tell Apple it has been taken into account. */
async function keep(purchase: Purchase) {
  if (purchase.productId !== MONTHLY && purchase.productId !== PASS) return;
  const jws = purchase.purchaseToken;
  // Without its proof (a purchase still awaiting approval) there is nothing to keep yet.
  if (!jws || purchase.purchaseState === 'pending') return;
  await remember(jws);
  try {
    await finishTransaction({ purchase, isConsumable: purchase.productId === PASS });
  } catch {
    // Apple will hand it over again at the next launch.
  }
}

function connect(): Promise<boolean> {
  if (!listening) {
    listening = true;
    purchaseUpdatedListener(async (purchase) => {
      await keep(purchase);
      if (pending?.id !== purchase.productId) return;
      const { resolve } = pending;
      pending = null;
      resolve(purchase.purchaseState !== 'pending');
    });
    purchaseErrorListener((error) => {
      if (!pending) return;
      const { resolve, reject } = pending;
      pending = null;
      if (isUserCancelledError(error)) resolve(false);
      else reject(error);
    });
  }
  connection ??= initConnection()
    .then(Boolean)
    .catch(() => false)
    .then((ok) => {
      if (!ok) connection = null;
      return ok;
    });
  return connection;
}

/**
 * The price of the first month when the subscription has a launch offer ("one month at a lower price") and this
 * person can still have it. Any other kind of offer is left to Apple's own payment sheet, which always states it.
 */
async function firstMonth(product: ProductOrSubscription): Promise<string | undefined> {
  if (product.platform !== 'ios' || product.type !== 'subs') return undefined;
  const mode = product.introductoryPricePaymentModeIOS;
  if (!product.introductoryPriceIOS || (mode !== 'pay-as-you-go' && mode !== 'pay-up-front')) return undefined;
  const oneMonth =
    String(product.introductoryPriceSubscriptionPeriodIOS ?? '').toLowerCase() === 'month' &&
    String(product.introductoryPriceNumberOfPeriodsIOS ?? '') === '1';
  if (!oneMonth || !product.subscriptionGroupIdIOS) return undefined;
  try {
    return (await isEligibleForIntroOfferIOS(product.subscriptionGroupIdIOS)) ? (product.introductoryPriceIOS ?? undefined) : undefined;
  } catch {
    return undefined;
  }
}

/** What can be bought, with the price Apple shows in this person's country. */
export async function loadOffers(): Promise<Offer[]> {
  if (!(await connect())) return [];
  try {
    const products = (await fetchProducts({ skus: [MONTHLY, PASS], type: 'all' })) ?? [];
    const offers: Offer[] = [];
    for (const id of [MONTHLY, PASS]) {
      const product = products.find((p) => p.id === id);
      if (!product) continue;
      if (id === MONTHLY) offers.push({ id, kind: 'sub', price: product.displayPrice, intro: await firstMonth(product) });
      else offers.push({ id, kind: 'pass', price: product.displayPrice });
    }
    return offers;
  } catch {
    return [];
  }
}

/** True when the purchase went through, false when the person changed their mind. Throws when it failed. */
export async function buy(offer: Offer): Promise<boolean> {
  if (!(await connect())) throw new Error('store unavailable');
  return new Promise<boolean>((resolve, reject) => {
    pending = { id: offer.id, resolve, reject };
    const request = { apple: { sku: offer.id } };
    const asked = offer.kind === 'sub' ? requestPurchase({ request, type: 'subs' }) : requestPurchase({ request, type: 'in-app' });
    Promise.resolve(asked).catch((error) => {
      if (pending?.id !== offer.id) return;
      pending = null;
      if (isUserCancelledError(error)) resolve(false);
      else reject(error);
    });
  });
}

/** Fetch from Apple the purchases still running (a renewed subscription, a purchase made on another device). */
export async function refresh(): Promise<void> {
  if (!(await connect())) return;
  try {
    for (const purchase of await getAvailablePurchases({ onlyIncludeActiveItemsIOS: true })) await keep(purchase);
  } catch {
    // No network, or not signed in to the App Store: what is kept on the phone still counts.
  }
}

/** True when a running purchase was found. */
export async function restore(): Promise<boolean> {
  if (!(await connect())) return false;
  try {
    await restorePurchases();
  } catch {
    // Fall through: what Apple already handed over is still read below.
  }
  await refresh();
  return isPlusNow();
}

/** Apple's own screen for cancelling or changing the subscription. */
export function manage() {
  Promise.resolve(deepLinkToSubscriptions()).catch(() => Linking.openURL('https://apps.apple.com/account/subscriptions'));
}
