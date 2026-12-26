// Les couleurs des séances sont celles des disques : rouge, bleu, jaune, vert.
// Une séance garde la sienne partout (aujourd'hui, programme, historique).

import { h } from './dom.js';

// haut du corps et poussée : rouge · tirage : bleu · jambes : jaune · corps entier : vert
export function toneOf(kind) {
  const k = String(kind || '');
  if (k.startsWith('full')) return 'green';
  if (k.startsWith('pull')) return 'blue';
  if (k.startsWith('legs') || k.startsWith('lower')) return 'yellow';
  if (k.startsWith('push') || k.startsWith('upper')) return 'red';
  return 'accent';   // séance libre
}

// Un disque avec son chiffre au centre (durée, numéro de séance). Purement décoratif pour un lecteur d'écran.
export function plate(text, unit = null, { small = false, tone = null } = {}) {
  return h('span', { class: `disc ${small ? 's' : ''} ${tone ? `tone-${tone}` : ''}`.replace(/\s+/g, ' ').trim(), 'aria-hidden': 'true' },
    h('span', {}, String(text), unit ? h('small', { text: unit }) : null));
}
