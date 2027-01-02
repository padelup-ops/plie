// Le film de FoldNavy : 27,5 s, 1080 × 1350, 60 images par seconde, en anglais.
//
// Rien n'est imité : c'est la page du jeu (../Web/index.html, en mode film) qui joue une vraie partie, pas à pas, et
// qui la montre sur le modèle 3D de l'iPhone Duo. Chaque moitié de l'écran du modèle reçoit la scène telle que la
// caméra du film la voit, comme le fait l'app avec le regard du joueur : c'est ce qui fait flotter les navires.
// Ce fichier tient la caméra, le téléphone, les coups joués et les textes.
//
// Le jeu tourne dans un cadre (game.html, fait par page.py). Une partie ne se rejoue que dans l'ordre : quand on
// demande une image d'avant, le cadre est rechargé et la partie rejouée jusque-là, à l'identique (hasard semé).
//
// Les affiches de la fiche App Store (../store/make.mjs) sont des images de ce film, à une autre taille (?w=&h=),
// avec leur propre caméra et leur propre texte : window.filmPoster.
(function () {
  'use strict';
  const query = new URLSearchParams(location.search);
  const FPS = 60, W = +query.get('w') || 1080, H = +query.get('h') || 1350, SECONDS = 27.5, FRAMES = FPS * SECONDS;
  const canvas = document.getElementById('film'), box = document.getElementById('game');
  canvas.width = W; canvas.height = H; box.style.width = W + 'px'; box.style.height = H + 'px';
  const g = canvas.getContext('2d', { alpha: false });
  let F, shot, game, gl;                                  // le jeu en cours : son interface de film, sa partie, son image
  // Le lettrage du jeu : des capitales étroites, comme imprimées sur le plateau (Web/fonts, licence OFL) ; la phrase d'une affiche reste en Inter.
  const FONT = '"Barlow Condensed", "DIN Condensed", "Arial Narrow", sans-serif', TEXT = '"Inter Display", Inter, "SF Pro Display", "Helvetica Neue", Arial, sans-serif';
  const RED = ['#e6232a', '#a90f16'], BLUE = ['#2b50ee', '#1832ae'];      // les deux bacs du jeu, et leur bord plus sombre

  /* ---- Le temps du film, en secondes ---- */
  const T = {
    lie: [1.0, 2.1],        // le téléphone fermé se couche
    open: [1.9, 3.3],       // puis s'ouvre à moitié
    deal: 2.7,              // la partie commence : le porte-avions sort de sa réserve, ses quatre chasseurs décollent
    carrier: 6.2,           // il est posé sur la mer bleue, les chasseurs s'en vont
    dice: 7.9,              // le dé pose le reste de la flotte
    fire: [10.8, 13.3],     // deux tirs sur le patrouilleur ennemi : touché, puis coulé (il se montre de 15,7 à 19,0)
    miss: 19.4,             // un tir dans l'eau, et l'ennemi répond
    end: 24.5               // le nom du jeu
  };

  /* ---- Ce que le joueur fait ---- */
  const cellsOf = (s) => Array.from({ length: s.def.len }, (_, k) => (s.h ? [s.x + k, s.y] : [s.x, s.y + k]));
  const patrol = () => cellsOf(game.boards.enemy.ships.find((s) => s.def.id === 'patrol'));
  const water = () => {                                  // une case vide, loin des bords, pour le tir manqué
    const b = game.boards.enemy;
    for (const [i, j] of [[5, 6], [4, 3], [6, 4], [3, 5], [7, 6], [2, 2]]) if (b.grid[j * 10 + i] < 0 && !b.shots[j * 10 + i]) return [i, j];
    return [0, 0];
  };
  const ACTS = [
    [T.deal, () => F.act.restart()],
    [T.carrier, () => F.act.place(2, 6, true)],
    [T.dice, () => F.act.dice()],
    [T.fire[0], () => F.act.shoot.apply(null, patrol()[0])],
    [T.fire[1], () => F.act.shoot.apply(null, patrol()[1])],
    [T.miss, () => F.act.shoot.apply(null, water())]
  ];

  /* ---- La caméra et le téléphone : des valeurs clés, reliées par une courbe douce ---- */
  //            t     az     el    dist   ty    tz
  const CAM = [[0.0,  0.00, 0.06, 46.0, 9.0, 0.0],
               [1.0, -0.05, 0.08, 44.0, 9.0, 0.0],
               [2.3, -0.10, 0.48, 45.0, 5.4, 0.6],
               [3.6, -0.20, 0.52, 43.0, 5.0, 1.0],
               [5.0, -0.10, 0.50, 42.0, 5.4, 0.8],        // les chasseurs tournent autour du porte-avions
               [7.7,  0.02, 0.55, 42.5, 5.0, 1.0],
               [10.5, 0.24, 0.52, 42.5, 4.9, 0.8],
               [13.5, 0.40, 0.47, 41.5, 4.9, 0.6],
               [15.9, 0.06, 0.43, 39.0, 5.0, 0.4],
               [19.1, -0.30, 0.45, 39.5, 5.0, 0.5],
               [21.9, -0.12, 0.56, 43.0, 4.9, 0.9],
               [23.7, 0.00, 0.60, 46.0, 5.6, 0.9],
               [25.1, 0.05, 0.63, 54.0, 7.6, 0.8],
               [27.5, 0.12, 0.65, 57.0, 8.0, 0.7]];
  function curve(keys, col, t) {                          // Catmull-Rom : la vitesse ne casse pas aux clés
    let k = 0; while (k < keys.length - 2 && keys[k + 1][0] <= t) k++;
    const a = keys[Math.max(0, k - 1)], b = keys[k], c = keys[k + 1], d = keys[Math.min(keys.length - 1, k + 2)];
    const u = Math.min(1, Math.max(0, (t - b[0]) / (c[0] - b[0]))), span = c[0] - b[0];
    const m1 = (c[col] - a[col]) / (c[0] - a[0]) * span, m2 = (d[col] - b[col]) / (d[0] - b[0]) * span;
    const u2 = u * u, u3 = u2 * u;
    return (2 * u3 - 3 * u2 + 1) * b[col] + (u3 - 2 * u2 + u) * m1 + (-2 * u3 + 3 * u2) * c[col] + (u3 - u2) * m2;
  }
  const ramp = (a, b, t) => { const k = Math.min(1, Math.max(0, (t - a) / (b - a))); return k * k * (3 - 2 * k); };
  function pose(t, cam) {                                 // cam : la caméra d'une affiche, à la place de celle du film
    shot.az = curve(CAM, 1, t); shot.el = curve(CAM, 2, t); shot.dist = curve(CAM, 3, t); shot.ty = curve(CAM, 4, t); shot.tz = curve(CAM, 5, t);
    shot.lay = ramp(T.lie[0], T.lie[1], t);
    shot.open = 105 * ramp(T.open[0], T.open[1], t);
    shot.yaw = -0.5 + 0.42 * ramp(0, 1.4, t);            // fermé, il tourne un peu sur lui-même
    shot.outer = 1 - ramp(1.5, 2.3, t);                   // l'écran extérieur s'éteint quand il se couche
    shot.lit = ramp(2.45, 3.05, t);                       // l'écran intérieur s'allume en s'ouvrant
    shot.game = shot.lit > 0 ? 1 : 0; shot.fleet = 0; shot.holo = 0;
    shot.glow = t > T.end ? 0xffc24a : 0x4aa8ff;
    if (cam) Object.assign(shot, cam);
    const s = F.shake;                                    // les explosions secouent la caméra
    if (s > 0.002) { shot.az += 0.012 * s * Math.sin(t * 38); shot.el += 0.012 * s * Math.sin(t * 31 + 1); }   // un seul balancement, pas un tremblement
  }

  /* ---- Les textes ---- */
  const LINES = [
    [0.35, 3.9, ['Fold your iPhone Duo', 'halfway.']],
    [4.3, 7.6, ['Jets circle your carrier,', 'above the screen.']],
    [8.0, 10.4, ['Roll the dice', 'to deploy your fleet.']],
    [10.7, 15.1, ['Missiles arc', 'over the fold.']],
    [15.4, 19.1, ['Sink a ship. Watch it', 'rise and blow up.']],
    [19.5, 23.7, ['Then the enemy', 'fires back.']]
  ];
  function spaced(text, x, y, gap) {                      // des capitales un peu espacées, à partir de x
    let px = x;
    for (const ch of text) { g.fillText(ch, px, y); px += g.measureText(ch).width + gap; }
  }
  function fitted(lines, size, room) {                    // la taille à laquelle la plus longue ligne tient dans `room`
    g.font = '800 ' + size + 'px ' + FONT;
    const wide = Math.max.apply(null, lines.map((line) => g.measureText(line).width));
    return wide > room ? Math.floor(size * room / wide) : size;
  }
  const M = 64;                                           // la marge du film
  function words(t) {
    const top = g.createLinearGradient(0, 0, 0, 440);     // un voile en haut, pour que le texte se lise
    top.addColorStop(0, 'rgba(3,6,14,.8)'); top.addColorStop(1, 'rgba(3,6,14,0)');
    g.fillStyle = top; g.fillRect(0, 0, W, 440);
    g.textAlign = 'left'; g.textBaseline = 'alphabetic'; g.fillStyle = '#fff';
    const mark = 1 - ramp(T.end - 0.3, T.end + 0.2, t);
    if (mark > 0) { g.globalAlpha = mark * ramp(0.1, 0.7, t); g.font = '800 40px ' + FONT; g.fillText('FOLDNAVY', M, 96); }
    for (const [a, b, lines] of LINES) {
      const k = ramp(a, a + 0.45, t) * (1 - ramp(b - 0.35, b, t));
      if (k <= 0) continue;
      const caps = lines.map((line) => line.toUpperCase()), size = fitted(caps, 104, W - 2 * M);
      g.globalAlpha = k; g.font = '800 ' + size + 'px ' + FONT;
      g.shadowColor = 'rgba(0,0,0,.55)'; g.shadowBlur = 24;
      caps.forEach((line, n) => g.fillText(line, M, 212 + n * size * 0.93 + 16 * (1 - ramp(a, a + 0.45, t))));
      g.shadowBlur = 0;
    }
    const e = ramp(T.end + 0.2, T.end + 1.0, t);          // la fin : le nom du jeu, sur deux lignes comme à l'écran des modes
    if (e > 0) {
      g.globalAlpha = e; g.font = '800 236px ' + FONT;
      g.shadowColor = 'rgba(0,0,0,.6)'; g.shadowBlur = 30;
      g.fillText('FOLD', M - 6, 248 + 18 * (1 - e)); g.fillText('NAVY', M - 6, 436 + 18 * (1 - e));
      g.shadowBlur = 0;
      g.globalAlpha = ramp(T.end + 0.6, T.end + 1.3, t); g.font = '600 40px ' + FONT;
      spaced('3D BATTLESHIP FOR IPHONE DUO', M, 500, 3.6);
      g.globalAlpha = 0.9 * ramp(T.end + 1.2, T.end + 1.9, t); g.font = '600 40px ' + FONT;
      spaced('COMING SOON TO THE APP STORE', M, H - 92, 3.6);
    }
    g.globalAlpha = 1;
  }

  /* ---- Une affiche : un bac du jeu en haut (rouge ou bleu), qui porte un titre et une phrase ; le téléphone dessous ---- */
  function placard(p) {                                   // p : { top, title, text, lines, sub, tone, all }, en pixels de l'affiche
    const m = Math.round(W * 0.07), room = W - 2 * m, caps = p.lines.map((line) => line.toUpperCase());
    // un seul corps pour toute la série : celui auquel tient le plus long titre (p.all : les titres de toutes les affiches)
    const full = Math.round(p.title * 1.62), size = fitted((p.all || p.lines).map((line) => line.toUpperCase()), full, room), step = Math.round(size * 0.9);
    const lip = Math.max(8, Math.round(p.title * 0.09));
    const band = Math.round(p.top + p.title * 0.5 + 2 * step + p.text * 3.1) + lip;        // toujours la place de deux lignes de titre
    const tone = p.tone === 'blue' ? BLUE : RED;
    g.globalAlpha = 1; g.fillStyle = tone[0]; g.fillRect(0, 0, W, band);
    g.fillStyle = tone[1]; g.fillRect(0, band - lip, W, lip);
    const shade = g.createLinearGradient(0, band, 0, band + p.title * 0.7);               // l'ombre du bac sur la scène
    shade.addColorStop(0, 'rgba(0,0,0,.42)'); shade.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = shade; g.fillRect(0, band, W, p.title * 0.7);
    g.textAlign = 'left'; g.textBaseline = 'alphabetic'; g.fillStyle = '#fff';
    g.font = '800 ' + Math.round(p.text * 1.25) + 'px ' + FONT; g.fillText('FOLDNAVY', m, p.top);
    const ySub = band - lip - Math.round(p.text * 1.25);
    g.font = '800 ' + size + 'px ' + FONT;
    let y = ySub - Math.round(p.text * 1.75) - (caps.length - 1) * step, wide = 0;
    for (const line of caps) { g.fillText(line, m - size * 0.02, y); wide = Math.max(wide, g.measureText(line).width); y += step; }
    g.globalAlpha = 0.92; g.font = '500 ' + p.text + 'px ' + TEXT;
    g.fillText(p.sub, m, ySub);
    g.globalAlpha = 1;
    return Math.round(Math.max(wide, g.measureText(p.sub).width));
  }

  /* ---- Une image : la partie avance jusqu'à elle, puis elle est dessinée ---- */
  let at = -1, next = 0, shown = -1, loads = 0;           // la dernière image jouée, le prochain geste, l'image affichée
  const pause = (ms) => new Promise((done) => setTimeout(done, ms));
  function boot() {                                       // (re)charge le jeu : une partie neuve, le modèle 3D chargé
    return new Promise((done, fail) => {
      box.onload = async () => {
        const w = box.contentWindow;
        const there = () => w.__dn && w.__dn.film && w.__dn.film.ready;
        for (let n = 0; n < 2400 && !there(); n++) await pause(25);
        if (!there()) return fail(new Error('Le modèle 3D ne s’est pas chargé (models/duo.glb).'));
        F = w.__dn.film; shot = F.shot; game = w.__dn.game; gl = w.document.getElementById('c');
        F.reseed(); at = -1; next = 0;
        done();
      };
      box.src = 'game.html?run=' + (++loads) + '&w=' + W + '&h=' + H + (query.get('seed') ? '&seed=' + encodeURIComponent(query.get('seed')) : '');
    });
  }
  const faces = document.fonts ? Promise.all(['800 100px "Barlow Condensed"', '600 40px "Barlow Condensed"'].map((f) => document.fonts.load(f))).catch(() => {}) : Promise.resolve();
  let line = faces.then(boot);                            // le lettrage d'abord, puis une demande à la fois, dans l'ordre où elles arrivent
  function run(index, paint, poster) {                    // poster : { cam, texts }, une affiche par texte, rendue dans poster.out
    const want = Math.max(0, Math.min(FRAMES - 1, Math.round(index)));
    line = line.then(async () => {
      if (paint && want === shown && !poster) return;
      if (want <= at) await boot();                       // une image d'avant : la partie recommence et se rejoue jusque-là
      while (at < want) {
        at++;
        const t = at / FPS, last = paint && at === want;
        while (next < ACTS.length && ACTS[next][0] <= t + 1e-6) ACTS[next++][1]();
        pose(t, last && poster ? poster.cam : null);
        F.step(1 / FPS, last);
        if (last && poster) {
          poster.out = poster.texts.map((text) => { g.globalAlpha = 1; g.drawImage(gl, 0, 0, W, H); const wide = placard(text); return { wide, image: canvas.toDataURL('image/jpeg', 0.93) }; });
          shown = -1;
        } else if (last) { g.globalAlpha = 1; g.drawImage(gl, 0, 0, W, H); words(t); shown = at; }
        await pause(0);                                   // laisse la partie enchaîner ses gestes
      }
    });
    return line;
  }
  window.filmPoster = async (seconds, cam, texts) => { const poster = { cam, texts, out: [] }; await run(seconds * FPS, true, poster); return poster.out; };
  const draw = (time, index) => run(index == null ? time : index, true);

  window.cinetic = { canvas, fps: FPS, frames: FRAMES, cuts: [], ready: line, draw };
  window.filmCues = async () => { await run(FRAMES - 1, false); return F.cues.slice(); };     // tout ce qui sonne dans le film, pour sound.py
  // Ouverte dans un navigateur (servie en local, après page.py), la page montre l'image ?t=<secondes>.
  if (query.get('cinetic') !== 'render' && !query.has('poster')) draw(Math.round(Number(query.get('t') || 0) * FPS));
})();
