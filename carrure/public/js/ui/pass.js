// L'argent, dit clairement : la page « Gratuit / Payant » et l'écran du Pass.
//
// Règles tenues ici (voir core/offer.js) :
//  - l'écran du Pass ne s'ouvre que si la personne appuie sur quelque chose qui l'annonce ;
//  - la croix est là dès l'ouverture, « Non merci » aussi, un appui suffit ;
//  - fermer ne déclenche rien : ni contre-offre, ni second écran, ni rappel plus tard ;
//  - le prix est écrit en entier, avec « une seule fois ».

import { h, icon, button } from './dom.js';
import { openSheet, toast } from './shell.js';
import { t, lang } from '../i18n.js';
import { state, update } from '../store.js';
import { mayOpenPass, pricingTable, PAYWALL } from '../core/offer.js';
import { buyPass, restorePass, priceLabel, inApp, store } from '../native.js';

function featureList(ids, kind) {
  return h('ul', { class: `feature-list ${kind}` }, ids.map(id =>
    h('li', {}, icon(kind === 'free' ? 'check' : 'star', 18),
      h('div', {}, h('strong', { text: t(`feat.${id}`) }), h('span', { text: t(`feat.${id}.d`) })))));
}

// La liste complète de ce qui est gratuit et de ce qui est payant. Accessible avant même de commencer.
export function openPricing() {
  const table = pricingTable();
  openSheet({
    title: t('pricing.title'), id: 'pricing',
    build: close => [
      h('p', { class: 'lead', text: t('pricing.lead') }),
      h('h3', { class: 'list-title free', text: t('pricing.free_title') }),
      featureList(table.free, 'free'),
      h('p', { class: 'promise', text: t('pricing.promise') }),
      h('h3', { class: 'list-title pass', text: t('pricing.pass_title', { price: priceLabel(lang()) }) }),
      featureList(table.pass, 'pass'),
      h('p', { class: 'fine', text: t('pricing.fine') }),
      h('div', { class: 'row-actions' },
        button(t('pricing.see_pass'), () => { close(); openPass('pricing'); }, { kind: 'ghost', act: 'see-pass' }),
        button(t('common.understood'), close, { kind: 'primary', act: 'ok' }))
    ]
  });
}

let passOpen = false;

// Ouvre l'écran du Pass. `trigger` dit d'où vient la demande ; tout ce qui n'est pas un geste explicite est refusé.
export function openPass(trigger) {
  if (!mayOpenPass(trigger) || PAYWALL.auto) {
    console.warn(`[carrure] écran du Pass refusé (déclencheur : ${trigger})`);
    return false;
  }
  if (passOpen) return true;
  passOpen = true;
  const table = pricingTable();
  const price = priceLabel(lang());
  openSheet({
    title: t('pass.title'), id: 'pass', kind: 'pass',
    onClose: () => { passOpen = false; },   // rien d'autre : fermer, c'est fermer
    build: close => {
      if (state.pass.owned) {
        return [
          h('p', { class: 'lead', text: t('pass.owned') }),
          featureList(table.pass, 'pass'),
          h('div', { class: 'row-actions' }, button(t('common.close'), close, { kind: 'primary', act: 'ok' }))
        ];
      }
      const status = h('p', { class: 'fine', role: 'status' });
      const buy = button(t('pass.buy', { price }), async () => {
        buy.disabled = true;
        const r = await buyPass();
        buy.disabled = false;
        if (r === 'owned') { toast(t('pass.thanks')); close(); }
        else if (r === 'pending') status.textContent = t('pass.pending');
        else if (r === 'error') status.textContent = t('pass.error');
        // « cancelled » : la personne a changé d'avis, on ne dit rien et on n'insiste pas.
      }, { kind: 'primary', act: 'buy', disabled: !inApp() || !store.canBuy });
      return [
        h('p', { class: 'price-line' }, h('strong', { text: price }), h('span', { text: t('pass.once') })),
        h('p', { class: 'lead', text: t('pass.lead') }),
        featureList(table.pass, 'pass'),
        h('p', { class: 'promise', text: t('pass.not_needed') }),
        !inApp() ? h('p', { class: 'fine', text: t('pass.web') }) : (!store.canBuy ? h('p', { class: 'fine', text: t('pass.unavailable') }) : null),
        status,
        h('div', { class: 'row-actions stack' },
          buy,
          button(t('pass.no_thanks'), close, { kind: 'ghost', act: 'no-thanks' })),
        h('div', { class: 'row-links' },
          inApp() ? h('button', { type: 'button', class: 'link', 'data-act': 'restore', onclick: async () => {
            const r = await restorePass();
            status.textContent = t(r === 'owned' ? 'pass.restored' : r === 'none' ? 'pass.restore_none' : 'pass.error');
            if (r === 'owned') close();
          } }, t('pass.restore')) : null,
          h('button', { type: 'button', class: 'link', 'data-act': 'pricing', onclick: () => { close(); openPricing(); } }, t('pass.see_all'))),
        // Aperçu web seulement : voir les extras sans App Store. Absent de l'app iPhone.
        !inApp() ? h('button', { type: 'button', class: 'link preview-toggle', 'data-act': 'preview-pass',
          onclick: () => { update(s => { s.pass.owned = true; }); toast(t('pass.preview_on')); close(); } }, t('pass.preview')) : null
      ];
    }
  });
  return true;
}

// Petite étiquette posée sur une fonction du Pass. Un appui ouvre l'écran du Pass, rien de plus.
export function passTag() {
  return h('span', { class: 'pass-tag' }, icon('star', 13), t('pass.tag'));
}
