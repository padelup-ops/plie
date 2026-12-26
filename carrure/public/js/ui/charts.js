// Graphiques de l'app, dessinés en SVG. Une seule série à la fois, donc pas de légende :
// le titre dit ce qui est tracé. Trait de 2 px, aire en lavis, dernier point marqué et chiffré,
// grille discrète, valeur sous le doigt, et un tableau des valeurs pour qui préfère lire.

import { h, s } from './dom.js';
import { t } from '../i18n.js';

// Graduations « rondes » couvrant [min, max].
export function niceTicks(min, max, count = 3) {
  if (min === max) { min -= 1; max += 1; }
  const span = max - min;
  const raw = span / count;
  const mag = 10 ** Math.floor(Math.log10(raw));
  const step = [1, 2, 2.5, 5, 10].map(m => m * mag).find(x => x >= raw) || raw;
  const lo = Math.floor(min / step) * step;
  const hi = Math.ceil(max / step) * step;
  const ticks = [];
  for (let v = lo; v <= hi + step / 1000; v += step) ticks.push(Math.round(v * 1000) / 1000);
  return ticks;
}

function tableView(rows, head) {
  const table = h('table', { class: 'data-table' },
    h('thead', {}, h('tr', {}, h('th', { text: head[0] }), h('th', { text: head[1] }))),
    h('tbody', {}, rows.map(r => h('tr', {}, h('td', { text: r[0] }), h('td', { text: r[1] })))));
  return h('details', { class: 'table-view' }, h('summary', { text: t('chart.table') }), table);
}

function tooltip() {
  return h('div', { class: 'tip', role: 'status', 'aria-live': 'polite' });
}

// Courbe d'une valeur dans le temps. points : [{ t, v }] ; opts.fmt(v), opts.fmtX(t), opts.head = [colonne x, colonne y].
export function lineChart(points, opts) {
  const W = 340, H = 170, pad = { l: 40, r: 46, t: 14, b: 24 };
  const wrap = h('div', { class: 'chart' });
  if (points.length < 2) {
    wrap.append(h('p', { class: 'chart-empty', text: opts.empty || t('chart.need_two') }));
    return wrap;
  }
  const xs = points.map(p => p.t), ys = points.map(p => p.v);
  const ticks = niceTicks(Math.min(...ys), Math.max(...ys));
  const y0 = ticks[0], y1 = ticks[ticks.length - 1];
  const x0 = Math.min(...xs), x1 = Math.max(...xs);
  const X = v => pad.l + ((v - x0) / (x1 - x0 || 1)) * (W - pad.l - pad.r);
  const Y = v => H - pad.b - ((v - y0) / (y1 - y0 || 1)) * (H - pad.t - pad.b);

  const svg = s('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': opts.label || '' });
  for (const v of ticks) {
    svg.append(s('line', { x1: pad.l, x2: W - pad.r, y1: Y(v), y2: Y(v), class: 'grid' }));
    svg.append(s('text', { x: pad.l - 6, y: Y(v) + 3.5, class: 'tick', 'text-anchor': 'end' }, opts.fmtTick ? opts.fmtTick(v) : String(v)));
  }
  const d = points.map((p, i) => `${i ? 'L' : 'M'}${X(p.t).toFixed(1)} ${Y(p.v).toFixed(1)}`).join(' ');
  svg.append(s('path', { d: `${d} L${X(x1).toFixed(1)} ${H - pad.b} L${X(x0).toFixed(1)} ${H - pad.b} Z`, class: 'area' }));
  svg.append(s('path', { d, class: 'line' }));
  svg.append(s('text', { x: pad.l, y: H - 6, class: 'tick' }, opts.fmtX(x0)));
  svg.append(s('text', { x: W - pad.r, y: H - 6, class: 'tick', 'text-anchor': 'end' }, opts.fmtX(x1)));
  const last = points[points.length - 1];
  svg.append(s('circle', { cx: X(last.t), cy: Y(last.v), r: 4.5, class: 'dot' }));
  svg.append(s('text', { x: X(last.t) + 8, y: Y(last.v) + 4, class: 'end-label' }, opts.fmt(last.v)));

  // Repère vertical : il s'accroche au point le plus proche du doigt.
  const cross = s('line', { y1: pad.t, y2: H - pad.b, class: 'cross', visibility: 'hidden' });
  const mark = s('circle', { r: 4.5, class: 'dot', visibility: 'hidden' });
  svg.append(cross, mark);
  const tip = tooltip();
  const show = clientX => {
    const box = svg.getBoundingClientRect();
    const px = ((clientX - box.left) / box.width) * W;
    let best = points[0];
    for (const p of points) if (Math.abs(X(p.t) - px) < Math.abs(X(best.t) - px)) best = p;
    cross.setAttribute('x1', X(best.t)); cross.setAttribute('x2', X(best.t)); cross.setAttribute('visibility', 'visible');
    mark.setAttribute('cx', X(best.t)); mark.setAttribute('cy', Y(best.v)); mark.setAttribute('visibility', 'visible');
    tip.replaceChildren(h('strong', { text: opts.fmt(best.v) }), h('span', { text: opts.fmtX(best.t) }));
    tip.style.left = `${(X(best.t) / W) * 100}%`;
    tip.classList.add('on');
  };
  const hide = () => { cross.setAttribute('visibility', 'hidden'); mark.setAttribute('visibility', 'hidden'); tip.classList.remove('on'); };
  svg.addEventListener('pointermove', e => show(e.clientX));
  svg.addEventListener('pointerdown', e => show(e.clientX));
  svg.addEventListener('pointerleave', hide);

  wrap.append(h('div', { class: 'plot' }, svg, tip));
  wrap.append(tableView([...points].reverse().map(p => [opts.fmtX(p.t), opts.fmt(p.v)]), opts.head));
  return wrap;
}

// Colonnes : une valeur par période. bars : [{ label, v, current? }] ; opts.goal = { value, label } trace un repère.
export function barChart(bars, opts) {
  const W = 340, H = 170, pad = { l: 28, r: 12, t: 16, b: 24 };
  const wrap = h('div', { class: 'chart' });
  const max = Math.max(1, ...bars.map(b => b.v), opts.goal?.value || 0);
  const ticks = niceTicks(0, max, 3);
  const y1 = ticks[ticks.length - 1];
  const band = (W - pad.l - pad.r) / bars.length;
  const bw = Math.min(24, band - 8);
  const Y = v => H - pad.b - (v / y1) * (H - pad.t - pad.b);
  const svg = s('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': opts.label || '' });
  for (const v of ticks) {
    svg.append(s('line', { x1: pad.l, x2: W - pad.r, y1: Y(v), y2: Y(v), class: 'grid' }));
    svg.append(s('text', { x: pad.l - 6, y: Y(v) + 3.5, class: 'tick', 'text-anchor': 'end' }, String(v)));
  }
  const tip = tooltip();
  bars.forEach((b, i) => {
    const cx = pad.l + band * i + band / 2;
    const top = Y(b.v), base = H - pad.b;
    if (b.v > 0) {
      // Bout arrondi côté valeur, pied carré sur la ligne de base.
      const r = Math.min(4, (base - top) / 2);
      const x = cx - bw / 2;
      svg.append(s('path', { class: `bar ${b.current ? 'current' : ''}`,
        d: `M${x} ${base} V${top + r} Q${x} ${top} ${x + r} ${top} H${x + bw - r} Q${x + bw} ${top} ${x + bw} ${top + r} V${base} Z` }));
    }
    if (b.current && b.v > 0) svg.append(s('text', { x: cx, y: top - 5, class: 'end-label', 'text-anchor': 'middle' }, opts.fmt(b.v)));
    const every = bars.length > 6 ? 2 : 1;
    if ((bars.length - 1 - i) % every === 0) svg.append(s('text', { x: cx, y: H - 6, class: 'tick', 'text-anchor': 'middle' }, b.label));
    // Zone tactile plus large que la colonne.
    const hit = s('rect', { x: cx - band / 2, y: pad.t, width: band, height: H - pad.t - pad.b, class: 'hit', tabindex: '0',
      role: 'img', 'aria-label': `${b.long || b.label} : ${opts.fmt(b.v)}` });
    const show = () => {
      tip.replaceChildren(h('strong', { text: opts.fmt(b.v) }), h('span', { text: b.long || b.label }));
      tip.style.left = `${(cx / W) * 100}%`;
      tip.classList.add('on');
    };
    hit.addEventListener('pointerenter', show);
    hit.addEventListener('pointerdown', show);
    hit.addEventListener('focus', show);
    hit.addEventListener('pointerleave', () => tip.classList.remove('on'));
    hit.addEventListener('blur', () => tip.classList.remove('on'));
    svg.append(hit);
  });
  if (opts.goal) {
    const y = Y(opts.goal.value);
    svg.append(s('line', { x1: pad.l, x2: W - pad.r, y1: y, y2: y, class: 'ref' }));
    // À gauche : l'étiquette de la colonne en cours est à droite, les deux se marcheraient dessus dès que l'objectif est atteint.
    svg.append(s('text', { x: pad.l + 4, y: y - 5, class: 'ref-label halo', 'text-anchor': 'start' }, opts.goal.label));
  }
  wrap.append(h('div', { class: 'plot' }, svg, tip));
  wrap.append(tableView([...bars].reverse().map(b => [b.long || b.label, opts.fmt(b.v)]), opts.head));
  return wrap;
}

// Barres horizontales avec une plage visée (équilibre musculaire). rows : [{ label, v }] ; opts.range = [min, max].
export function rangeBars(rows, opts) {
  const max = Math.max(opts.range[1] * 1.25, ...rows.map(r => r.v));
  const wrap = h('div', { class: 'range-bars' });
  for (const r of rows) {
    const state = r.v < opts.range[0] ? 'low' : r.v > opts.range[1] ? 'high' : 'ok';
    wrap.append(h('div', { class: 'range-row' },
      h('span', { class: 'range-name', text: r.label }),
      h('div', { class: 'range-track' },
        h('span', { class: 'range-zone', style: { left: `${(opts.range[0] / max) * 100}%`, width: `${((opts.range[1] - opts.range[0]) / max) * 100}%` } }),
        h('span', { class: 'range-fill', style: { width: `${Math.min(100, (r.v / max) * 100)}%` } })),
      h('span', { class: 'range-value', text: opts.fmt(r.v) }),
      h('span', { class: `range-state ${state}`, text: opts.states[state] })));
  }
  return wrap;
}

// Jauge : consommé / visé.
export function meter(label, value, target, unit) {
  const pct = target ? Math.min(100, Math.round((value / target) * 100)) : 0;
  return h('div', { class: 'meter', role: 'meter', 'aria-label': label, 'aria-valuenow': String(value), 'aria-valuemin': '0', 'aria-valuemax': String(target) },
    h('div', { class: 'meter-top' }, h('span', { class: 'meter-label', text: label }),
      h('span', { class: 'meter-value' }, h('strong', { text: String(value) }), ` / ${target} ${unit}`)),
    h('div', { class: 'meter-track' }, h('span', { class: 'meter-fill', style: { width: `${pct}%` } })));
}
