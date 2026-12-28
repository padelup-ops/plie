// Petits dessins et raccourcis d'interface.
export const $ = (id) => document.getElementById(id);
export const el = (tag, props = {}, ...kids) => {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (k === 'class') n.className = v;
    else if (k === 'html') n.innerHTML = v; // seulement nos propres dessins, jamais un texte reçu
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else if (k in n && k !== 'style') n[k] = v;
    else n.setAttribute(k, v);
  }
  n.append(...kids.filter((k) => k != null));
  return n;
};
const STAR = 'M12 1.8l3 6.6 7.2.8-5.4 4.9 1.5 7.1L12 17.6l-6.3 3.6 1.5-7.1L1.8 9.2 9 8.4z';
export const star = (cls = '') => `<svg class="star ${cls}" viewBox="0 0 24 24"><path d="${STAR}"/></svg>`;
export const mini = (on) => `<svg viewBox="0 0 24 24"><path d="${STAR}" fill="${on ? '#ffd98a' : 'none'}" stroke="${on ? '#7c4a1e' : 'currentColor'}" stroke-width="1.6"/></svg>`;
const line = (d) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="${d}"/></svg>`;
export const ICONS = {
  back: line('M14.5 5l-7 7 7 7'),
  menu: line('M14.5 5l-7 7 7 7'),
  retry: line('M19 12a7 7 0 1 1-2.2-5.1M19 3.5v4.2h-4.2'),
};

/** Disque de lune avec sa phase. signed : fraction éclairée, négative si elle décroît. */
export function moonSvg(signed, cls = '') {
  const k = Math.abs(signed);
  const right = signed >= 0 ? 1 : 0;
  const rx = Math.abs(1 - 2 * k) * 46;
  const bulge = k > 0.5 ? right : 1 - right;
  const lit = `M50 4 A46 46 0 0 ${right} 50 96 A${rx.toFixed(2)} 46 0 0 ${bulge} 50 4z`;
  return `<svg class="${cls}" viewBox="0 0 100 100"><circle cx="50" cy="50" r="46" fill="#3b5573"/><path d="${lit}" fill="#fff4d6"/><g fill="#7b6a3c" opacity=".16"><circle cx="38" cy="36" r="10"/><circle cx="58" cy="58" r="14"/><circle cx="66" cy="30" r="6"/><circle cx="34" cy="66" r="6"/></g><circle cx="50" cy="50" r="46" fill="none" stroke="#0d1c30" stroke-width="2"/></svg>`;
}

let timer;
export function toast(text) {
  const t = $('toast');
  t.textContent = text;
  t.classList.add('on');
  clearTimeout(timer);
  timer = setTimeout(() => t.classList.remove('on'), 2400);
}

export async function copy(text) {
  try { await navigator.clipboard.writeText(text); return true; } catch { /* on tente l'ancienne méthode */ }
  const a = el('textarea', { value: text });
  a.style.cssText = 'position:fixed;opacity:0';
  document.body.append(a);
  a.select();
  let ok = false;
  try { ok = document.execCommand('copy'); } catch { ok = false; }
  a.remove();
  return ok;
}
