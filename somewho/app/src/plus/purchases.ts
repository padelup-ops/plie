// Purchases only exist in the iPhone app (see purchases.ios.ts). Elsewhere there is nothing to buy.
export type Offer = { id: string; kind: 'sub' | 'pass'; price: string; intro?: string };

export const canPurchase = false;

export async function loadOffers(): Promise<Offer[]> {
  return [];
}

/** True when the purchase went through, false when the person changed their mind. */
export async function buy(_offer: Offer): Promise<boolean> {
  return false;
}

/** True when a running purchase was found. */
export async function restore(): Promise<boolean> {
  return false;
}

export async function refresh(): Promise<void> {}

export function manage() {}
