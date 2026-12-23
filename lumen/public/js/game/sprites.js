// Dessin vectoriel des ennemis du mode Invasion. Aucun fichier image :
// tout est tracé à la volée, d'où une application de quelques centaines de Ko.
// Style : silhouettes sombres semi-opaques + contour lumineux, lisibles sur
// n'importe quel décor filmé.
const TAU = Math.PI * 2;
const INK = 'rgba(8,10,16,.82)';

function glow(ctx, color, blur, eco) { if (!eco) { ctx.shadowColor = color; ctx.shadowBlur = blur; } }

// e : { type, charge (0..1), flash (0..1), hpFrac, seed, lunge }
// (repli 2D, utilisé seulement quand le rendu 3D n'est pas disponible)
export function drawEnemy(ctx, e, x, y, r, t, eco) {
  ctx.save();
  ctx.translate(x, y);
  ctx.lineJoin = 'round'; ctx.lineCap = 'round';
  (DRAW[e.type] ?? DRAW.drone)(ctx, e, r, t, eco);
  ctx.restore();
}

// Barre de vie au-dessus d'un ennemi blessé.
export function drawHpBar(ctx, e, x, y, r) {
  if (e.hpFrac >= 1 || e.type === 'bolt' || e.type === 'orb') return;
  const w = Math.max(26, Math.min(110, r * 1.5)), bx = x - w / 2, by = Math.max(96, y - r * 1.25 - 10);
  ctx.fillStyle = 'rgba(0,0,0,.6)'; ctx.beginPath(); ctx.roundRect(bx - 2, by - 2, w + 4, 9, 4.5); ctx.fill();
  ctx.fillStyle = e.type === 'boss' ? '#ff5a4a' : '#ffd23f'; ctx.beginPath(); ctx.roundRect(bx, by, Math.max(5, w * Math.max(0, e.hpFrac)), 5, 2.5); ctx.fill();
}

const DRAW = {
  // Veilleur : drone hexagonal, œil central qui rougit avant de tirer.
  drone(ctx, e, r, t, eco) {
    const c = e.flash > 0.05 ? '#fff' : '#4cc9ff';
    const bob = Math.sin(t * 2.2 + e.seed) * r * 0.06;
    ctx.translate(0, bob);
    // rotors
    ctx.strokeStyle = c; ctx.lineWidth = Math.max(1.5, r * 0.07); ctx.globalAlpha = 0.7;
    const spin = t * 18 + e.seed;
    for (const sx of [-1, 1]) {
      ctx.beginPath(); ctx.ellipse(sx * r * 1.05, -r * 0.35, r * 0.42 * Math.abs(Math.cos(spin)) + r * 0.08, r * 0.08, 0, 0, TAU); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(sx * r * 0.6, -r * 0.1); ctx.lineTo(sx * r * 1.05, -r * 0.35); ctx.stroke();
    }
    ctx.globalAlpha = 1;
    // coque
    glow(ctx, c, r * 0.5, eco);
    ctx.fillStyle = INK; ctx.strokeStyle = c; ctx.lineWidth = Math.max(2, r * 0.1);
    ctx.beginPath();
    for (let i = 0; i < 6; i++) { const a = i * TAU / 6; ctx[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r * 0.78, Math.sin(a) * r * 0.62); }
    ctx.closePath(); ctx.fill(); ctx.stroke();
    ctx.shadowBlur = 0;
    // œil
    const hot = e.charge;
    const eye = hot > 0 ? `rgb(255,${Math.round(190 - hot * 120)},${Math.round(80 - hot * 60)})` : '#dff6ff';
    glow(ctx, eye, r * (0.4 + hot * 0.9), eco);
    ctx.fillStyle = eye; ctx.beginPath(); ctx.arc(0, 0, r * (0.2 + hot * 0.12), 0, TAU); ctx.fill();
    ctx.shadowBlur = 0;
    ctx.strokeStyle = c; ctx.lineWidth = Math.max(1, r * 0.04);
    ctx.beginPath(); ctx.arc(0, 0, r * 0.38, 0, TAU); ctx.stroke();
  },

  // Rampant : créature voûtée aux longs bras, qui avance vers le joueur.
  crawler(ctx, e, r, t, eco) {
    const c = e.flash > 0.05 ? '#fff' : '#b6ff5a';
    const walk = t * 6 + e.seed, sway = Math.sin(walk) * r * 0.06;
    const lunge = e.lunge || 0;
    ctx.translate(sway, -lunge * r * 0.15);
    ctx.scale(1 + lunge * 0.15, 1 + lunge * 0.15);
    glow(ctx, c, r * 0.35, eco);
    ctx.fillStyle = INK; ctx.strokeStyle = c; ctx.lineWidth = Math.max(2, r * 0.07);
    // jambes
    for (const sx of [-1, 1]) {
      const k = Math.sin(walk + (sx > 0 ? 0 : Math.PI)) * r * 0.14;
      ctx.beginPath(); ctx.moveTo(sx * r * 0.18, r * 0.35); ctx.quadraticCurveTo(sx * r * 0.34, r * 0.62 + k, sx * r * 0.24, r * 0.98); ctx.stroke();
    }
    // torse voûté
    ctx.beginPath();
    ctx.moveTo(-r * 0.3, r * 0.42); ctx.quadraticCurveTo(-r * 0.52, -r * 0.1, -r * 0.24, -r * 0.42);
    ctx.quadraticCurveTo(0, -r * 0.55, r * 0.24, -r * 0.42); ctx.quadraticCurveTo(r * 0.52, -r * 0.1, r * 0.3, r * 0.42);
    ctx.closePath(); ctx.fill(); ctx.stroke();
    // bras longs
    for (const sx of [-1, 1]) {
      const k = Math.sin(walk * 0.5 + sx) * r * 0.1 - lunge * r * 0.3;
      ctx.beginPath(); ctx.moveTo(sx * r * 0.36, -r * 0.22); ctx.quadraticCurveTo(sx * r * 0.78, r * 0.05 + k, sx * r * 0.6, r * 0.55 + k);
      ctx.stroke();
      for (let i = -1; i <= 1; i++) { ctx.beginPath(); ctx.moveTo(sx * r * 0.6, r * 0.55 + k); ctx.lineTo(sx * r * (0.6 + i * 0.08), r * 0.68 + k); ctx.stroke(); }
    }
    // tête
    ctx.beginPath(); ctx.ellipse(0, -r * 0.62, r * 0.3, r * 0.26, 0, 0, TAU); ctx.fill(); ctx.stroke();
    ctx.shadowBlur = 0;
    const eye = '#ff4fd8';
    glow(ctx, eye, r * 0.3, eco);
    ctx.fillStyle = eye;
    for (const sx of [-1, 1]) { ctx.beginPath(); ctx.ellipse(sx * r * 0.12, -r * 0.63, r * 0.07, r * 0.045, sx * 0.4, 0, TAU); ctx.fill(); }
    ctx.shadowBlur = 0;
  },

  // Essaim : petit insecte kamikaze, rapide.
  swarm(ctx, e, r, t, eco) {
    const c = e.flash > 0.05 ? '#fff' : '#ff9d3f';
    const flap = Math.sin(t * 40 + e.seed);
    ctx.rotate(Math.sin(t * 5 + e.seed) * 0.3);
    ctx.strokeStyle = c; ctx.lineWidth = Math.max(1.5, r * 0.12); ctx.globalAlpha = 0.75;
    for (const sx of [-1, 1]) { ctx.beginPath(); ctx.ellipse(sx * r * 0.7, -r * 0.2, r * 0.55, r * 0.22 * (0.4 + Math.abs(flap) * 0.6), sx * -0.5, 0, TAU); ctx.stroke(); }
    ctx.globalAlpha = 1;
    glow(ctx, c, r * 0.8, eco);
    ctx.fillStyle = INK;
    ctx.beginPath(); ctx.moveTo(0, -r * 0.7); ctx.lineTo(r * 0.45, 0); ctx.lineTo(0, r * 0.9); ctx.lineTo(-r * 0.45, 0); ctx.closePath(); ctx.fill(); ctx.stroke();
    ctx.shadowBlur = 0;
    ctx.fillStyle = '#fff2c9'; ctx.beginPath(); ctx.arc(0, -r * 0.1, r * 0.16, 0, TAU); ctx.fill();
  },

  // Colosse : boss blindé, anneaux tournants, œil = point faible.
  boss(ctx, e, r, t, eco) {
    const c = e.flash > 0.05 ? '#fff' : '#ff5a4a';
    glow(ctx, c, r * 0.3, eco);
    ctx.fillStyle = INK; ctx.strokeStyle = c; ctx.lineWidth = Math.max(3, r * 0.05);
    ctx.beginPath(); ctx.arc(0, 0, r * 0.72, 0, TAU); ctx.fill(); ctx.stroke();
    ctx.shadowBlur = 0;
    for (let ring = 0; ring < 2; ring++) {
      const rr = r * (0.86 + ring * 0.14), dir = ring ? -1 : 1, n = 5 + ring * 2;
      ctx.lineWidth = Math.max(3, r * 0.07); ctx.strokeStyle = ring ? '#ffd23f' : c;
      for (let i = 0; i < n; i++) {
        const a = dir * t * (0.7 + ring * 0.4) + i * TAU / n;
        ctx.beginPath(); ctx.arc(0, 0, rr, a, a + (TAU / n) * 0.62); ctx.stroke();
      }
    }
    const hot = e.charge;
    const eye = `rgb(255,${Math.round(220 - hot * 150)},${Math.round(120 - hot * 100)})`;
    glow(ctx, eye, r * (0.3 + hot * 0.5), eco);
    ctx.fillStyle = eye; ctx.beginPath(); ctx.arc(0, 0, r * (0.26 + hot * 0.06), 0, TAU); ctx.fill();
    ctx.shadowBlur = 0;
    ctx.fillStyle = '#16060a'; ctx.beginPath(); ctx.ellipse(0, 0, r * 0.07, r * 0.2, 0, 0, TAU); ctx.fill();
  },

  // Projectile ennemi : on peut le détruire en plein vol.
  bolt(ctx, e, r, t, eco) {
    glow(ctx, '#ff7a3f', r * 1.4, eco);
    ctx.fillStyle = '#ffe2b0'; ctx.beginPath(); ctx.arc(0, 0, r * 0.55, 0, TAU); ctx.fill();
    ctx.shadowBlur = 0;
    ctx.strokeStyle = '#ff7a3f'; ctx.lineWidth = Math.max(2, r * 0.22);
    ctx.beginPath(); ctx.arc(0, 0, r, t * 9, t * 9 + 4.4); ctx.stroke();
  },

  // Capsule de soin : tirer dessus pour la récupérer.
  orb(ctx, e, r, t, eco) {
    const c = '#6dff9a';
    ctx.rotate(Math.sin(t * 2 + e.seed) * 0.2);
    glow(ctx, c, r * 0.9, eco);
    ctx.fillStyle = INK; ctx.strokeStyle = c; ctx.lineWidth = Math.max(2, r * 0.14);
    ctx.beginPath(); ctx.arc(0, 0, r, 0, TAU); ctx.fill(); ctx.stroke();
    ctx.shadowBlur = 0;
    ctx.fillStyle = c; ctx.fillRect(-r * 0.14, -r * 0.5, r * 0.28, r); ctx.fillRect(-r * 0.5, -r * 0.14, r, r * 0.28);
  },
};

// Point faible : l'œil du drone et du boss (au centre), la tête du rampant. Rayon « r » relatif au rayon de l'ennemi.
// Rampant : en 3D, la tête du modèle est en (0 ; 0,79 ; 0,2) dans le corps, lui-même penché vers le joueur
// (« lean » rad, plus « lunge » quand il frappe) : solo.js en déduit sa vraie place à l'écran. Le dessin 2D de
// secours, lui, a la tête à 0,62 rayon au-dessus du centre.
export const WEAK = {
  drone: { r: 0.25 },
  crawler: { r: 0.25, head: [0.79, 0.2], lean: 0.12, lunge: 0.35, bob: 0.02, up2d: 0.62, r2d: 0.3 },
  boss: { r: 0.3 },
};

export const ENEMY_COLOR = { drone: '#4cc9ff', crawler: '#b6ff5a', swarm: '#ff9d3f', boss: '#ff5a4a', bolt: '#ff7a3f', orb: '#6dff9a' };

// Radar vu de dessus : le haut = là où regarde le joueur.
export function drawRadar(canvas, things, viewYaw, { range = 11 } = {}) {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const size = canvas.clientWidth || 96;
  if (!size) return;
  if (canvas.width !== Math.round(size * dpr)) { canvas.width = canvas.height = Math.round(size * dpr); }
  const ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, size, size);
  const c = size / 2, R = c - 3;
  ctx.fillStyle = 'rgba(8,10,16,.55)'; ctx.beginPath(); ctx.arc(c, c, R, 0, TAU); ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,.22)'; ctx.lineWidth = 1;
  for (const k of [1, 0.55]) { ctx.beginPath(); ctx.arc(c, c, R * k, 0, TAU); ctx.stroke(); }
  // cône de vision
  ctx.fillStyle = 'rgba(255,210,63,.16)';
  ctx.beginPath(); ctx.moveTo(c, c); ctx.arc(c, c, R, -Math.PI / 2 - 0.5, -Math.PI / 2 + 0.5); ctx.closePath(); ctx.fill();
  for (const e of things) {
    let a = e.yaw - viewYaw;
    const d = Math.min(1, e.dist / range) * (R - 5);
    const x = c + Math.sin(a) * d, y = c - Math.cos(a) * d;
    ctx.fillStyle = ENEMY_COLOR[e.type] ?? '#fff';
    const s = e.type === 'boss' ? 5 : e.type === 'swarm' || e.type === 'bolt' ? 2 : 3.2;
    ctx.beginPath(); ctx.arc(x, y, s, 0, TAU); ctx.fill();
    if (e.charge > 0) { ctx.strokeStyle = '#ff5a4a'; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(x, y, s + 3, 0, TAU); ctx.stroke(); }
  }
  ctx.fillStyle = '#ffd23f'; ctx.beginPath(); ctx.moveTo(c, c - 6); ctx.lineTo(c + 4.5, c + 4); ctx.lineTo(c - 4.5, c + 4); ctx.closePath(); ctx.fill();
}
