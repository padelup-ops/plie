import geoip from 'geoip-country';

const HEADER_NAMES = ['cf-ipcountry', 'x-vercel-ip-country', 'x-country-code'];

/** Client IP as seen through the hosting proxy. */
export function clientIp(req) {
  const h = req.headers;
  const direct = h['cf-connecting-ip'] || h['x-real-ip'];
  if (typeof direct === 'string' && direct) return direct.trim();
  const fwd = h['x-forwarded-for'];
  if (typeof fwd === 'string' && fwd) return fwd.split(',')[0].trim();
  return req.socket.remoteAddress || '';
}

/** Two-letter country code for the request, or null when unknown. */
export function countryFor(req, ip) {
  for (const name of HEADER_NAMES) {
    const v = req.headers[name];
    if (typeof v === 'string' && /^[A-Za-z]{2}$/.test(v) && v.toUpperCase() !== 'XX') {
      return v.toUpperCase();
    }
  }
  try {
    const hit = geoip.lookup(ip.replace(/^::ffff:/, ''));
    return hit && hit.country ? hit.country : null;
  } catch {
    return null;
  }
}
