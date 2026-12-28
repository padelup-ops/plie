// L'estampe à garder : l'image de l'arrivée, ses marges de papier, son titre et son sceau.
import { i18n, t } from './i18n.js';

export async function makePrint(picture, { title, sub, stars }) {
  await document.fonts?.ready;
  const w = picture.width; const h = picture.height;
  const m = Math.round(Math.max(w, h) * 0.055);
  const foot = Math.round(m * 1.9);
  const cv = document.createElement('canvas');
  cv.width = w + m * 2; cv.height = h + m + foot;
  const g = cv.getContext('2d');
  g.fillStyle = '#ece3d2'; g.fillRect(0, 0, cv.width, cv.height);
  // fibres du papier
  for (let i = 0; i < 2600; i++) {
    g.strokeStyle = `rgba(110,90,60,${Math.random() * 0.09})`;
    const x = Math.random() * cv.width; const y = Math.random() * cv.height; const a = Math.random() * 6.3;
    g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a) * m * 0.35, y + Math.sin(a) * m * 0.35); g.stroke();
  }
  g.drawImage(picture, m, m);
  g.strokeStyle = '#13202f'; g.lineWidth = Math.max(2, m * 0.035); g.strokeRect(m, m, w, h);
  const base = m + h + foot * 0.5;
  // sceau
  const s = m * 0.95;
  g.fillStyle = '#b5372a'; g.beginPath(); g.roundRect(m, base - s / 2, s, s, s * 0.12); g.fill();
  g.fillStyle = '#fff6e6'; g.beginPath(); g.arc(m + s * 0.5, base - s * 0.14, s * 0.2, 0, 7); g.fill();
  g.strokeStyle = '#fff6e6'; g.lineWidth = s * 0.07; g.lineCap = 'round'; g.beginPath(); g.moveTo(m + s * 0.17, base + s * 0.29); g.quadraticCurveTo(m + s * 0.34, base + s * 0.27, m + s * 0.42, base + s * 0.17); g.quadraticCurveTo(m + s * 0.5, base + s * 0.1, m + s * 0.58, base + s * 0.17); g.quadraticCurveTo(m + s * 0.66, base + s * 0.27, m + s * 0.83, base + s * 0.29); g.stroke();
  g.fillStyle = '#13202f'; g.textBaseline = 'alphabetic'; g.textAlign = 'left';
  const x = m + s * 1.35;
  let size = m * 0.72;
  g.font = `${size}px Federo, sans-serif`;
  const room = w - s * 1.35 - m * 2.4;
  while (g.measureText(title).width > room && size > 10) { size *= 0.94; g.font = `${size}px Federo, sans-serif`; }
  g.fillText(title, x, base + m * 0.02);
  g.font = `500 ${m * 0.4}px "Alegreya Sans", sans-serif`;
  g.fillText(sub, x, base + m * 0.5);
  g.textAlign = 'right';
  g.font = `${m * 0.6}px Federo, sans-serif`;
  g.fillText('Estran', m + w, base + m * 0.02);
  for (let i = 0; i < 3; i++) {
    const cx = m + w - m * 0.24 - (2 - i) * m * 0.52; const cy = base + m * 0.36; const r = m * 0.2;
    g.beginPath(); for (let k = 0; k < 10; k++) { const a = -Math.PI / 2 + (k * Math.PI) / 5; const q = k % 2 ? r * 0.46 : r; g[k ? 'lineTo' : 'moveTo'](cx + Math.cos(a) * q, cy + Math.sin(a) * q); } g.closePath();
    g.fillStyle = '#f2b63c'; if (stars & (1 << i)) g.fill();
    g.strokeStyle = '#13202f'; g.lineWidth = Math.max(1, m * 0.025); g.stroke();
  }
  return new Promise((ok, ko) => cv.toBlob((b) => (b ? ok(b) : ko(new Error('toBlob'))), 'image/png'));
}

export async function savePrint(blob, name) {
  if (window.claude?.use) {
    const d = await window.claude.use('downloads');
    if (!d) throw new Error('indisponible');
    await d.save({ filename: name, data: blob });
    return;
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 4000);
}
export const longDate = (date) => { const [y, m, d] = date.split('-').map(Number); return new Date(y, m - 1, d).toLocaleDateString(i18n.lang === 'fr' ? 'fr-FR' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric' }); };
export const shareTitle = () => t('share');
