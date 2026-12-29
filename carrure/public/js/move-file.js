// Le format des mouvements dessinés (public/anim, fabriqués par tools/animations/convertir.py) : lire un fichier,
// en tirer des tracés, les remplir. Rien d'autre que du calcul et du dessin : le film et l'en-tête de la fiche
// App Store s'en servent aussi, tel quel.

export const LAYERS = ['ground', 'body', 'dark', 'deep', 'side', 'main'];
const SHARP = 0.55;                    // au-delà de cet angle (radians), un coin reste un coin ; en dessous, on arrondit

// Lit un fichier : images par seconde, cadre du dessin, et pour chaque image ses contours par couche.
export function readMove(buffer) {
  const b = new Uint8Array(buffer);
  let at = 0;
  const num = () => {
    let n = 0, k = 1, x;
    do { if (at >= b.length) throw new Error('fichier coupé'); x = b[at++]; n += (x & 127) * k; k *= 128; } while (x > 127);
    return n;
  };
  const step = () => { const z = num(); return z % 2 ? -(z + 1) / 2 : z / 2; };
  const [fps, count, x0, y0, x1, y1] = [num(), num(), num(), num(), num(), num()];
  const frames = [];
  for (let f = 0; f < count; f++) {
    frames.push(LAYERS.map(() => Array.from({ length: num() }, () => {
      const pts = new Int16Array(num() * 2);
      let x = 0, y = 0;
      for (let i = 0; i < pts.length; i += 2) { x += step(); y += step(); pts[i] = x; pts[i + 1] = y; }
      return pts;
    })));
  }
  if (at !== b.length) throw new Error('fichier trop long');
  return { fps, box: [x0, y0, x1, y1], frames, duration: count / fps };
}

// Un contour fermé : les petits angles s'arrondissent, les vrais coins restent droits.
function outline(path, p) {
  const n = p.length;
  const at = i => [p[(i + n) % n], p[(i + n + 1) % n]];
  const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  const start = mid(at(0), at(2));
  path.moveTo(start[0], start[1]);
  for (let i = 2; i <= n; i += 2) {
    const a = at(i - 2), c = at(i), d = at(i + 2), m = mid(c, d);
    const turn = Math.abs(Math.atan2((c[0] - a[0]) * (d[1] - c[1]) - (c[1] - a[1]) * (d[0] - c[0]), (c[0] - a[0]) * (d[0] - c[0]) + (c[1] - a[1]) * (d[1] - c[1])));
    if (turn < SHARP) path.quadraticCurveTo(c[0], c[1], m[0], m[1]);
    else { path.lineTo(c[0], c[1]); path.lineTo(m[0], m[1]); }
  }
  path.closePath();
}

export function pathsOf(move, f) {
  move.paths ||= [];
  return (move.paths[f] ||= move.frames[f].map(list => {
    if (!list.length) return null;
    const path = new Path2D();
    for (const p of list) outline(path, p);
    return path;
  }));
}

export const SIZE = 1080;                     // côté de l'image d'origine

// Dessine l'image f dans un repère déjà placé (celui du fichier). `color` donne la couleur d'une couche, « ink » celle du trait.
export function paintMove(g, move, f, color, line) {
  g.save();
  // Au-delà de l'image d'origine il n'y a plus de dessin : le trait ne doit pas en fermer le bord.
  g.beginPath(); g.rect(3, 3, SIZE - 6, SIZE - 6); g.clip();
  const paths = pathsOf(move, f);
  LAYERS.forEach((layer, i) => { if (paths[i]) { g.fillStyle = color(layer); g.fill(paths[i], 'evenodd'); } });
  if (paths[1]) { g.lineJoin = 'round'; g.lineWidth = line; g.strokeStyle = color('ink'); g.stroke(paths[1]); }
  g.restore();
}
