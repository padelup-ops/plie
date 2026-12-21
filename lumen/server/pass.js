// Pass Arène : vérification d'un achat fait dans l'app iOS.
//
// L'app envoie la « transaction signée » de StoreKit 2 : un jeton JWS dont l'en-tête contient la chaîne
// de certificats (x5c). On l'accepte seulement si :
//   1. la chaîne remonte au certificat racine d'Apple (Apple Root CA - G3, épinglé ci-dessous) ;
//   2. la signature ES256 du jeton est celle du certificat feuille ;
//   3. le contenu désigne bien cette app et ce produit, et l'achat n'a pas été remboursé.
// Aucun appel réseau : la vérification est locale, donc gratuite et sans dépendance.
import { X509Certificate, verify } from 'node:crypto';
import { PASS } from '../shared/config.js';

// Apple Root CA - G3 (public, https://www.apple.com/certificateauthority/), valable jusqu'en 2039.
// Empreinte SHA-256 : 63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79
export const APPLE_ROOT_G3 = 'MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==';

const b64url = (s) => Buffer.from(String(s).replace(/-/g, '+').replace(/_/g, '/'), 'base64');

// Retourne le contenu de la transaction si le jeton est authentique, sinon null.
export function readSignedTransaction(jws, { root = APPLE_ROOT_G3, now = Date.now() } = {}) {
  try {
    if (typeof jws !== 'string' || jws.length > 12000) return null;
    const [h, p, sig, extra] = jws.split('.');
    if (!h || !p || !sig || extra !== undefined) return null;
    const header = JSON.parse(b64url(h).toString('utf8'));
    if (header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length < 2 || header.x5c.length > 4) return null;
    const chain = header.x5c.map((c) => new X509Certificate(Buffer.from(c, 'base64')));
    const anchor = new X509Certificate(Buffer.from(root, 'base64'));
    // chaque certificat doit être signé par le suivant ; le dernier par la racine épinglée
    for (let i = 0; i < chain.length; i++) {
      const c = chain[i], issuer = chain[i + 1] ?? anchor;
      if (now < Date.parse(c.validFrom) || now > Date.parse(c.validTo)) return null;
      if (c.raw.equals(anchor.raw)) continue; // la racine fournie est la nôtre : rien à vérifier de plus
      if (!c.verify(issuer.publicKey)) return null;
      if (i > 0 && !c.ca) return null; // un intermédiaire doit être une autorité
    }
    const last = chain[chain.length - 1];
    if (!last.raw.equals(anchor.raw) && !last.verify(anchor.publicKey)) return null;
    const ok = verify('sha256', Buffer.from(`${h}.${p}`), { key: chain[0].publicKey, dsaEncoding: 'ieee-p1363' }, b64url(sig));
    if (!ok) return null;
    return JSON.parse(b64url(p).toString('utf8'));
  } catch { return null; }
}

// Fabrique la fonction « ce jeton donne-t-il le Pass ? » utilisée par les parties.
// devToken : jeton de développement accepté tel quel (tests uniquement ; jamais défini en production).
export function makePassCheck({ bundleId = 'com.padelup.lumenclash', productId = PASS.productId, root = APPLE_ROOT_G3, devToken = null, now = Date.now } = {}) {
  const cache = new Map(); // jeton -> { ok, at }
  return (token) => {
    if (typeof token !== 'string' || !token) return false;
    if (devToken && token === devToken) return true;
    const t = now(), hit = cache.get(token);
    if (hit && t - hit.at < 3_600_000) return hit.ok;
    const tx = readSignedTransaction(token, { root, now: t });
    const ok = !!tx && tx.bundleId === bundleId && tx.productId === productId && !tx.revocationDate
      && (tx.environment === 'Production' || tx.environment === 'Sandbox'); // Sandbox = TestFlight
    if (cache.size > 5000) cache.clear();
    cache.set(token, { ok, at: t });
    return ok;
  };
}
