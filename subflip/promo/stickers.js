/* Subflip — les autocollants et le couteau de la planche, pour la vidéo : le même dessin que dans l'app
 * (lib/sticker.dart), refait avec le kit du site (../site/assets/calendar.js).
 *
 * Un autocollant est dessiné autour de l'origine, à l'échelle 1 : une tuile de 72 points centrée en (0, -34),
 * son étiquette dessous, la pastille du jour en haut à droite.
 */
(function () {
  'use strict';

  const K = window.SubflipKit;
  const TILE = 72, CENTER = -34, INK = '#231815', PRICE = '#85665c', SOON = '#c77f0a';
  const DETAIL = 4; // le corps est dessiné une fois, à cette échelle, puis rejoué
  const BOX = { x: -72, y: -98, w: 144, h: 164 };

  const light = (hex) => {
    const n = parseInt(hex.slice(1), 16);
    const part = (v) => (v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
    return 0.2126 * part((n >> 16) / 255) + 0.7152 * part(((n >> 8) & 255) / 255) + 0.0722 * part((n & 255) / 255);
  };

  function shapes(g, labelW, paint) {
    K.rrect(g, -TILE / 2 - 5, CENTER - TILE / 2 - 5, TILE + 10, TILE + 10, TILE * K.D.tileRadius + 5);
    paint();
    g.beginPath();
    g.rect(-TILE * 0.42, -6, TILE * 0.84, 22);
    paint();
    K.rrect(g, -labelW / 2, 6.5, labelW, 43, 17);
    paint();
    g.beginPath();
    g.arc(35, -66, 18, 0, Math.PI * 2);
    paint();
  }

  function logo(g, service) {
    const size = TILE * 0.58;
    g.save();
    g.translate(0, CENTER - 13.5);
    if (service.mono) {
      const many = service.mono.length > 1;
      K.drawText(g, service.mono, size * (many ? 0.4 : 0.52), 700, service.fg, 0, 0, 0.5, 0);
    } else {
      const s = (size * service.scale) / 24;
      g.scale(s, s);
      g.translate(-12, -12);
      for (const [color, path] of service.layers) {
        g.fillStyle = color;
        g.fill(new Path2D(path));
      }
    }
    g.restore();
  }

  /** o : service, name, price, month (« DEC »), day, soon. */
  function make(o) {
    const canvas = document.createElement('canvas');
    canvas.width = BOX.w * DETAIL;
    canvas.height = BOX.h * DETAIL;
    const g = canvas.getContext('2d');
    g.scale(DETAIL, DETAIL);
    g.translate(-BOX.x, -BOX.y);
    const labelW = Math.min(116, Math.max(72, 26 + Math.max(
      K.textWidth(g, o.name, 12.8, 700, -0.2), K.textWidth(g, o.price, 12, 600, 0))));
    g.save();
    g.fillStyle = '#fff';
    g.shadowColor = 'rgba(89,74,51,0.34)';
    g.shadowBlur = 5 * DETAIL;
    g.shadowOffsetY = 2.6 * DETAIL;
    shapes(g, labelW, () => g.fill());
    g.restore();
    g.fillStyle = '#fff';
    shapes(g, labelW, () => g.fill());
    const pale = light(o.service.bg) > 0.85;
    K.rrect(g, -TILE / 2, CENTER - TILE / 2, TILE, TILE, TILE * K.D.tileRadius);
    g.fillStyle = pale ? '#f4f3f1' : o.service.bg;
    g.fill();
    logo(g, o.service);
    g.beginPath();
    g.arc(35, -66, 18, 0, Math.PI * 2);
    g.fillStyle = '#fff';
    g.fill();
    g.beginPath();
    g.arc(35, -66, 13.8, 0, Math.PI * 2);
    g.lineWidth = o.soon ? 2 : 1.2;
    g.strokeStyle = o.soon ? '#e0930f' : '#d4d2d0';
    g.stroke();
    K.drawText(g, o.month, 6.6, 700, o.soon ? SOON : PRICE, 35, -71.6, 0.5, 0.2);
    K.drawText(g, String(o.day), 12, 700, o.soon ? SOON : INK, 35, -62, 0.5, 0);
    K.drawText(g, o.name, 12.8, 700, INK, 0, 20.5, 0.5, -0.2);
    K.drawText(g, o.price, 12, 600, PRICE, 0, 37, 0.5, 0);
    return { canvas, light: light(o.service.bg) > 0.55, dark: light(o.service.bg) < 0.09 };
  }

  function face(g, art, mood, look, blink) {
    const pen = art.dark ? '#ffffff' : INK, y = -18;
    g.lineWidth = 1.9;
    g.lineCap = g.lineJoin = 'round';
    g.strokeStyle = pen;
    const oval = (cx, cy, w, h, color) => {
      g.beginPath();
      g.ellipse(cx, cy, w / 2, h / 2, 0, 0, Math.PI * 2);
      g.fillStyle = color;
      g.fill();
    };
    for (const side of [-1, 1]) {
      oval(side * 18, y + 8.5, 7, 4.4, 'rgba(244,154,181,0.55)');
      const x = side * 9;
      if (mood === 'wince') {
        g.beginPath();
        g.moveTo(x + side * 3.2, y - 3.2);
        g.lineTo(x - side * 2.6, y);
        g.lineTo(x + side * 3.2, y + 3.2);
        g.stroke();
        continue;
      }
      const open = 1 - blink, wide = mood === 'scared' ? 1.18 : 1;
      if (open < 0.15) {
        g.beginPath();
        g.moveTo(x - 4, y + 0.5);
        g.lineTo(x + 4, y + 0.5);
        g.stroke();
        continue;
      }
      g.save();
      g.translate(x, y);
      g.scale(wide, wide * open);
      if (art.light) {
        const px = look[0] * 1.3, py = look[1] * 1.3;
        oval(px, py, 6.6, 8.6, INK);
        oval(px + 1.1, py - 1.8, 2.3, 2.3, '#fff');
      } else {
        const r = mood === 'scared' ? 2.7 : 3.4, px = look[0] * 2.1, py = look[1] * 2.6;
        oval(0, 0, 11, 13, '#fff');
        oval(px, py, r * 2, r * 2, INK);
        oval(px + 1.1, py - 1.2, r * 0.68, r * 0.68, '#fff');
      }
      g.restore();
    }
    const m = y + 10;
    g.beginPath();
    if (mood === 'scared') {
      oval(0, m + 0.6, 5, 6.4, pen);
    } else if (mood === 'happy') {
      g.moveTo(-5, m - 2);
      g.quadraticCurveTo(0, m + 9, 5, m - 2);
      g.closePath();
      g.fillStyle = pen;
      g.fill();
      g.stroke();
    } else if (mood === 'wince') {
      g.moveTo(-4, m + 1);
      g.quadraticCurveTo(-2, m - 2, 0, m + 0.5);
      g.quadraticCurveTo(2, m + 3, 4, m);
      g.stroke();
    } else {
      g.moveTo(-4.2, m - 1);
      g.quadraticCurveTo(0, m + 5, 4.2, m - 1);
      g.stroke();
    }
  }

  /** o : x, y, scale, tilt (radians), mood, look [-1..1, -1..1], blink, alpha, squash. */
  function paint(g, art, o) {
    g.save();
    g.globalAlpha *= o.alpha == null ? 1 : o.alpha;
    g.translate(o.x, o.y);
    g.rotate(o.tilt || 0);
    const q = o.squash || 0;
    g.translate(0, 49);
    g.scale(o.scale * (1 + q), o.scale * (1 - q));
    g.translate(0, -49 / o.scale);
    if (o.clip) {
      // Une moitié : ce qui est d'un côté de la lame.
      g.rotate(o.clip.angle);
      g.beginPath();
      g.rect(-300, o.clip.upper ? -300 : 0, 600, 300);
      g.clip();
      g.rotate(-o.clip.angle);
    }
    g.drawImage(art.canvas, BOX.x, BOX.y, BOX.w, BOX.h);
    face(g, art, o.mood || 'calm', o.look || [0, 0], o.blink || 0);
    g.restore();
  }

  const bladePath = new Path2D('M6-11L-14-10.5C-30-9.5-41-1-45 10.5L6 10.5Z');
  const shine = new Path2D('M6 3L-39.5 3C-42 5.4-44 8-45 10.5L6 10.5Z');

  /** Le couteau : la lame vers la gauche, le manche vers la droite, l'origine au milieu. */
  function knife(g, x, y, scale, angle, lift) {
    g.save();
    g.translate(x, y);
    g.rotate(angle);
    g.scale(scale, scale);
    const white = () => {
      g.fillStyle = g.strokeStyle = '#fff';
      g.lineWidth = 9;
      g.lineJoin = 'round';
      g.stroke(bladePath);
      K.rrect(g, 4.5, -13.5, 47, 27, 11.5);
      g.fill();
      K.rrect(g, 0, -17, 14.5, 34, 6.6);
      g.fill();
    };
    g.save();
    g.shadowColor = 'rgba(58,48,32,0.32)';
    g.shadowBlur = (6 + 12 * (lift || 0)) * scale;
    g.shadowOffsetY = (3 + 9 * (lift || 0)) * scale;
    white();
    g.restore();
    white();
    g.fillStyle = '#c6d1df';
    g.fill(bladePath);
    g.fillStyle = '#eaf0f8';
    g.fill(shine);
    K.rrect(g, 4, -13, 6.5, 26, 2.6);
    g.fillStyle = '#8c99b3';
    g.fill();
    K.rrect(g, 9, -9, 38, 18, 7);
    g.fillStyle = '#2b3050';
    g.fill();
    for (const rivet of [20, 34]) {
      g.beginPath();
      g.arc(rivet, 0, 2, 0, Math.PI * 2);
      g.fillStyle = '#d5dbe8';
      g.fill();
    }
    g.restore();
  }

  window.SubflipStickers = { make, paint, knife };
})();
