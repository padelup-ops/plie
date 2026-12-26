// Petits outils pour construire l'interface sans bibliothèque.

const SVG_NS = 'http://www.w3.org/2000/svg';

function fill(el, props, children) {
  for (const [k, v] of Object.entries(props || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k === 'class') el.setAttribute('class', v);
    else if (k === 'text') el.textContent = v;
    else if (k === 'html') el.innerHTML = v;                       // réservé aux icônes du code, jamais aux données
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
    else if (k === 'value' || k === 'checked' || k === 'disabled' || k === 'selected') el[k] = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const c of children.flat(Infinity)) {
    if (c === null || c === undefined || c === false) continue;
    el.append(c.nodeType ? c : document.createTextNode(String(c)));
  }
  return el;
}

export const h = (tag, props, ...children) => fill(document.createElement(tag), props, children);
export const s = (tag, props, ...children) => fill(document.createElementNS(SVG_NS, tag), props, children);

export function clear(el) { while (el.firstChild) el.firstChild.remove(); return el; }

// Remplace le contenu d'un élément ; les valeurs vides (null, false) sont ignorées.
export function put(el, ...children) {
  clear(el);
  for (const c of children.flat(Infinity)) if (c !== null && c !== undefined && c !== false) el.append(c);
  return el;
}

const P = {
  today: '<path d="M4 11.5 12 4l8 7.5"/><path d="M6 10v9h12v-9"/><path d="M10 19v-5h4v5"/>',
  plan: '<rect x="4" y="5" width="16" height="15" rx="2.5"/><path d="M4 10h16M8.5 3v4M15.5 3v4"/>',
  library: '<path d="M3 12h2.5M18.5 12H21M6 7.5v9M9 9.5v5M15 9.5v5M18 7.5v9M9 12h6"/>',
  progress: '<path d="M4 19V5"/><path d="M4 19h16"/><path d="m7.5 14.5 3.5-4 3 2.5 5-6.5"/>',
  food: '<path d="M7 3v7a2.5 2.5 0 0 0 5 0V3M9.500 3v18M17 3c-1.800 1.600-2.500 4-2.500 7 0 1.500.900 2.500 2.500 2.500V21"/>',
  gear: '<path d="M4 7h9M17 7h3M4 12h3M11 12h9M4 17h11M19 17h1"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="17" cy="17" r="2"/>',
  more: '<circle cx="5.500" cy="12" r="1.300"/><circle cx="12" cy="12" r="1.300"/><circle cx="18.500" cy="12" r="1.300"/>',
  close: '<path d="M6 6l12 12M18 6 6 18"/>',
  back: '<path d="M14.500 5 7.500 12l7 7"/>',
  next: '<path d="M9.500 5l7 7-7 7"/>',
  check: '<path d="M5 12.500 10 17.500 19 7"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  swap: '<path d="M4 8h13l-3.500-3.500M20 16H7l3.500 3.500"/>',
  trash: '<path d="M5 7h14M10 7V4.500h4V7M7 7l.800 12.500h8.400L17 7"/>',
  timer: '<circle cx="12" cy="13.500" r="7"/><path d="M12 13.500V9.500M9.500 3h5"/>',
  info: '<circle cx="12" cy="12" r="8.500"/><path d="M12 11v5.500M12 7.700v.100"/>',
  lock: '<rect x="5.500" y="10.500" width="13" height="9.500" rx="2"/><path d="M8.500 10.500V8a3.500 3.500 0 0 1 7 0v2.500"/>',
  up: '<path d="M12 19V5M6 11l6-6 6 6"/>',
  down: '<path d="M12 5v14M6 13l6 6 6-6"/>',
  star: '<path d="m12 4 2.400 5 5.400.700-4 3.800 1 5.400L12 16.300 7.200 18.900l1-5.400-4-3.800 5.400-.700z"/>',
  search: '<circle cx="11" cy="11" r="6.500"/><path d="m16 16 4.500 4.500"/>',
  play: '<path d="M8 5.500v13l10.500-6.500z"/>',
  list: '<path d="M8.500 7h11M8.500 12h11M8.500 17h11M4.500 7h.100M4.500 12h.100M4.500 17h.100"/>',
  copy: '<rect x="8.500" y="8.500" width="11" height="11" rx="2"/><path d="M15.500 8.500V6a1.500 1.500 0 0 0-1.500-1.500H6A1.500 1.500 0 0 0 4.500 6v8A1.500 1.500 0 0 0 6 15.500h2.500"/>',
  moon: '<path d="M19 14.500A7.500 7.500 0 0 1 9.500 5a7.500 7.500 0 1 0 9.500 9.500z"/>',
  flame: '<path d="M12 3c.500 3.500 4.500 5 4.500 10a4.500 4.500 0 0 1-9 0c0-2 1-3.200 2-4.200.300 1.500 1 2.200 1.800 2.500C11 9 10.500 6 12 3z"/>',
  skip: '<path d="M6 5.500v13l9-6.500zM18 5.500v13"/>'
};

// Icône au trait, dessinée dans le code de l'app.
export function icon(name, size = 22) {
  const el = s('svg', { viewBox: '0 0 24 24', width: size, height: size, fill: 'none', stroke: 'currentColor',
    'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true', class: 'icon' });
  el.innerHTML = P[name] || '';
  return el;
}

// Bouton : icône facultative, libellé, action.
export function button(label, onclick, opts = {}) {
  return h('button', { type: 'button', class: `btn ${opts.kind || 'ghost'} ${opts.class || ''}`.trim(), onclick,
    id: opts.id, disabled: opts.disabled, 'aria-label': opts.aria || null, 'data-act': opts.act || null },
    opts.icon ? icon(opts.icon, opts.iconSize || 20) : null, label ? h('span', { text: label }) : null);
}

export function iconButton(name, label, onclick, opts = {}) {
  return h('button', { type: 'button', class: `icon-btn ${opts.class || ''}`.trim(), onclick, 'aria-label': label, title: label,
    id: opts.id, 'data-act': opts.act || null }, icon(name, opts.size || 22));
}

// Choix parmi quelques valeurs, présenté en boutons accolés.
export function segmented(options, value, onchange, opts = {}) {
  const wrap = h('div', { class: `seg ${opts.class || ''}`.trim(), role: 'radiogroup', 'aria-label': opts.label || null, id: opts.id || null });
  for (const o of options) {
    wrap.append(h('button', { type: 'button', role: 'radio', 'aria-checked': String(o.value === value),
      class: o.value === value ? 'on' : '', 'data-v': String(o.value),
      onclick: () => { if (o.value !== value) onchange(o.value); } }, o.label));
  }
  return wrap;
}

export function chip(label, on, onclick, opts = {}) {
  return h('button', { type: 'button', class: `chip ${on ? 'on' : ''} ${opts.class || ''}`.trim(), 'aria-pressed': String(!!on),
    onclick, 'data-v': opts.value ?? null }, label);
}
