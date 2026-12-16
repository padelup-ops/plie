import crypto from 'node:crypto';

/**
 * Somewho Plus: paid options, bought in the iPhone app from Apple.
 *
 * The app hands over what Apple gave it for a purchase: a signed transaction (a JWS made by
 * StoreKit). It is checked here without calling anyone: the signature, the chain of certificates
 * up to Apple's root, the app it was bought in, the product and the dates. Nothing is stored:
 * the app shows its proof again each time it connects.
 */

/** SHA-256 fingerprint of "Apple Root CA - G3", the root of every App Store transaction. */
export const APPLE_ROOT_G3 = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';
// Markers Apple puts in the two certificates that sign App Store receipts, as they appear in the
// certificate (object identifiers 1.2.840.113635.100.6.11.1 and 1.2.840.113635.100.6.2.1).
const LEAF_MARK = Buffer.from('060a2a864886f76364060b01', 'hex');
const INTERMEDIATE_MARK = Buffer.from('060a2a864886f76364060201', 'hex');
const MAX_JWS = 16_000;

const decode = (part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
const fingerprint = (cert) => cert.fingerprint256.replaceAll(':', '').toLowerCase();

/**
 * @param {object} options
 * @param {string[]} options.bundleIds the apps the purchases may come from (`bundleId` for a single one)
 * @param {string[]} options.subscriptions product ids of the subscriptions
 * @param {Record<string, number>} options.passes product id of each pass, with how long it lasts (ms)
 * @param {string[]} options.roots fingerprints of the trusted root certificates
 * @param {number} options.maxDevices devices that may use the same purchase
 */
export function createPlus({ bundleId, bundleIds = [bundleId], subscriptions, passes, roots, maxDevices }) {
  /** @type {Map<string, Set<string>>} devices seen with each purchase, so that one purchase is not passed around */
  const holders = new Map();

  /** The payload of a transaction signed by Apple for this app, or null. */
  function read(jws, now) {
    if (typeof jws !== 'string' || jws.length > MAX_JWS) return null;
    const parts = jws.split('.');
    if (parts.length !== 3) return null;
    try {
      const header = decode(parts[0]);
      if (header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length !== 3) return null;
      const [leaf, intermediate, root] = header.x5c.map((c) => new crypto.X509Certificate(Buffer.from(c, 'base64')));
      if (!roots.includes(fingerprint(root))) return null;
      if (!leaf.verify(intermediate.publicKey) || !intermediate.verify(root.publicKey)) return null;
      if (!leaf.raw.includes(LEAF_MARK) || !intermediate.raw.includes(INTERMEDIATE_MARK)) return null;
      const signed = crypto.verify(
        'sha256',
        Buffer.from(`${parts[0]}.${parts[1]}`),
        { key: leaf.publicKey, dsaEncoding: 'ieee-p1363' },
        Buffer.from(parts[2], 'base64url'),
      );
      if (!signed) return null;
      const payload = decode(parts[1]);
      // The certificates must have been valid when Apple signed, not necessarily today.
      const at = new Date(Number.isFinite(payload.signedDate) ? payload.signedDate : now);
      for (const cert of [leaf, intermediate, root]) {
        if (at < new Date(cert.validFrom) || at > new Date(cert.validTo)) return null;
      }
      return payload;
    } catch {
      return null;
    }
  }

  /**
   * Until when (ms since 1970) this purchase gives the options to this device; 0 if it gives nothing:
   * not from Apple, another app, refunded, expired, or already used on too many devices.
   */
  function grant(device, jws, now = Date.now()) {
    const tx = read(jws, now);
    if (!tx || !bundleIds.includes(tx.bundleId) || tx.revocationDate) return 0;
    if (tx.environment !== 'Production' && tx.environment !== 'Sandbox') return 0;
    let until = 0;
    let key = null;
    if (subscriptions.includes(tx.productId)) {
      until = Number(tx.expiresDate) || 0;
      key = `s:${tx.originalTransactionId}`;
    } else if (passes[tx.productId]) {
      until = (Number(tx.purchaseDate) || 0) + passes[tx.productId];
      key = `p:${tx.transactionId}`;
    }
    if (until <= now) return 0;
    const devices = holders.get(key) ?? new Set();
    if (!devices.has(device) && devices.size >= maxDevices) return 0;
    devices.add(device);
    holders.set(key, devices);
    return until;
  }

  return { grant };
}
