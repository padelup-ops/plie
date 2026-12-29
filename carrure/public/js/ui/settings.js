// Les réglages : langue, unités, apparence, couleurs (Pass), le détail gratuit / payant, et ses données.

import { h, put, icon, button, segmented } from './dom.js';
import { openSheet, confirmDialog, toast } from './shell.js';
import { t, lang } from '../i18n.js';
import { state, update, exportData, importData, resetAll } from '../store.js';
import { can, app } from '../app.js';
import { inApp, priceLabel } from '../native.js';
import { openPass, openPricing, passTag } from './pass.js';

export const THEMES = ['gold', 'ember', 'steel', 'mint', 'rose'];

// Dans l'app iPhone, un lien vers une page locale ne s'ouvre nulle part : on lit la page et on l'affiche dans un panneau.
// Sur le web, le lien s'ouvre normalement dans un nouvel onglet.
async function openPrivacy(event) {
  if (!inApp()) return;
  event.preventDefault();
  let nodes = [];
  try {
    const page = new DOMParser().parseFromString(await (await fetch('privacy.html')).text(), 'text/html');
    const own = lang() === 'en' ? '[lang="en"]' : ':not([lang]):not(hr)';
    nodes = [...page.querySelectorAll(`main > ${own}`)].filter(n => n.tagName !== 'H1').map(n => document.importNode(n, true));
  } catch { /* page illisible : le panneau garde la phrase ci-dessous */ }
  openSheet({
    title: t('settings.privacy'), id: 'privacy',
    build: () => h('div', { class: 'prose' }, ...(nodes.length ? nodes : [h('p', { text: t('settings.privacy.d') })]))
  });
}

export function applyLook() {
  const root = document.documentElement;
  if (state.appearance === 'auto') root.removeAttribute('data-theme');
  else root.setAttribute('data-theme', state.appearance);
  root.setAttribute('data-accent', can('themes') ? state.theme : 'gold');
  root.lang = lang();
}

function dataSheet() {
  openSheet({
    title: t('data.title'), id: 'data',
    build: close => {
      const area = h('textarea', { id: 'data-text', rows: '6', spellcheck: 'false', 'aria-label': t('data.backup'), placeholder: t('data.paste') });
      const file = h('input', { type: 'file', id: 'data-file', accept: 'application/json,.json', class: 'visually-hidden',
        onchange: async e => { const f = e.target.files[0]; if (f) area.value = await f.text(); } });
      return [
        h('p', { class: 'lead', text: t('data.lead') }),
        h('div', { class: 'row-actions' },
          button(t('data.export'), () => { area.value = exportData(); area.select(); }, { icon: 'down', act: 'export' }),
          button(t('data.copy'), async () => {
            if (!area.value) area.value = exportData();
            try { await navigator.clipboard.writeText(area.value); toast(t('common.copied')); } catch { area.select(); toast(t('common.copy_failed')); }
          }, { icon: 'copy', act: 'copy' })),
        area, file,
        h('div', { class: 'row-actions' },
          button(t('data.file'), () => file.click(), { icon: 'up', act: 'file' }),
          button(t('data.import'), async () => {
            if (!area.value.trim()) { toast(t('data.empty')); return; }
            const ok = await confirmDialog({ title: t('data.import_title'), text: t('data.import_text'), yes: t('data.import') });
            if (!ok) return;
            if (importData(area.value)) { toast(t('data.imported')); close(); } else toast(t('data.invalid'));
          }, { kind: 'primary', act: 'import' })),
        h('hr', {}),
        button(t('data.reset'), async () => {
          const ok = await confirmDialog({ title: t('data.reset_title'), text: t('data.reset_text'), yes: t('data.reset'), danger: true });
          if (ok) { resetAll(); close(); app.restart(); }
        }, { kind: 'danger-ghost', icon: 'trash', act: 'reset' })
      ];
    }
  });
}

export function openSettings() {
  openSheet({
    title: t('settings.title'), id: 'settings',
    build: close => {
      const box = h('div', { class: 'form' });
      const redraw = () => { applyLook(); draw(); };
      const draw = () => put(box,
        h('p', { class: 'label', text: t('settings.lang') }),
        segmented([{ value: 'fr', label: 'Français' }, { value: 'en', label: 'English' }], lang(), v => { update(s => { s.lang = v; }); close(); openSettings(); }, { label: t('settings.lang') }),
        h('p', { class: 'label', text: t('settings.units') }),
        segmented([{ value: 'kg', label: 'kg' }, { value: 'lb', label: 'lb' }], state.units, v => { update(s => { s.units = v; }); redraw(); }, { label: t('settings.units') }),
        h('p', { class: 'label', text: t('settings.appearance') }),
        segmented(['auto', 'light', 'dark'].map(v => ({ value: v, label: t(`settings.appearance.${v}`) })), state.appearance, v => { update(s => { s.appearance = v; }); redraw(); }, { label: t('settings.appearance') }),
        h('p', { class: 'label' }, t('settings.theme'), can('themes') ? null : passTag()),
        h('div', { class: 'swatches', role: 'radiogroup', 'aria-label': t('settings.theme') }, THEMES.map(name =>
          h('button', { type: 'button', role: 'radio', class: `swatch ${name} ${(can('themes') ? state.theme : 'gold') === name ? 'on' : ''}`,
            'aria-checked': String((can('themes') ? state.theme : 'gold') === name), 'aria-label': t(`theme.${name}`), title: t(`theme.${name}`), 'data-theme-name': name,
            onclick: () => {
              if (name !== 'gold' && !can('themes')) { openPass('locked_feature'); return; }
              update(s => { s.theme = name; }); redraw();
            } }))),
        h('hr', {}),
        h('div', { class: 'list' },
          h('button', { type: 'button', class: 'row', 'data-act': 'pricing', onclick: openPricing },
            h('span', { class: 'row-main' }, h('strong', { text: t('pricing.title') }), h('span', { class: 'row-sub', text: t('settings.pricing.d') })), icon('next', 18)),
          h('button', { type: 'button', class: 'row', 'data-act': 'pass', onclick: () => openPass('settings') },
            h('span', { class: 'row-main' }, h('strong', { text: t('pass.title') }),
              h('span', { class: 'row-sub', text: state.pass.owned ? t('settings.pass.owned') : t('settings.pass.d', { price: priceLabel(lang()) }) })), icon('next', 18)),
          h('button', { type: 'button', class: 'row', 'data-act': 'data', onclick: dataSheet },
            h('span', { class: 'row-main' }, h('strong', { text: t('data.title') }), h('span', { class: 'row-sub', text: t('settings.data.d') })), icon('next', 18)),
          h('a', { class: 'row', href: 'privacy.html', target: '_blank', rel: 'noopener', 'data-act': 'privacy', onclick: openPrivacy },
            h('span', { class: 'row-main' }, h('strong', { text: t('settings.privacy') }), h('span', { class: 'row-sub', text: t('settings.privacy.d') })), icon('next', 18))),
        // Aperçu web seulement : revenir à l'état sans Pass après l'avoir simulé.
        !inApp() && state.pass.owned ? h('button', { type: 'button', class: 'link preview-toggle', 'data-act': 'preview-pass-off',
          onclick: () => { update(s => { s.pass.owned = false; }); redraw(); } }, t('pass.preview_off')) : null,
        h('p', { class: 'fine', text: t('settings.about', { v: '1.2.1' }) }));
      draw();
      return box;
    }
  });
}
