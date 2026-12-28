// La page : la langue, le téléphone en 3D, le doigt ou la souris, le bouton Déplier, le lien vers l'App Store.
import { Ecran, SIZE } from './ecran.js';

const APP = { id: '6853209364', live: false };         // live : passer à true une fois l'app publiée (voir README)

const TEXT = {
  fr: { title: 'Rosace : agenda, tâches et notes pour iPhone Duo', h1: 'Tout votre agenda, sous le pouce.',
    soon: 'Bientôt sur l’App Store', live: 'Télécharger sur l’App Store',
    wheel: 'La rosace', pad: 'Le pavé virtuel', open: 'Déplier', close: 'Refermer', help: 'Assistance', privacy: 'Confidentialité',
    stage: 'Démo de Rosace sur un iPhone Duo',
    say: { debut: 'Essayez : touchez le bouton rond.', 'mois-o': 'Ouvert : touchez le 28, la journée s’affiche à droite.', 'liste-o': 'Ouvert : touchez un rendez-vous, son détail s’affiche à droite.', 'accueil-o': 'Ouvert : touchez un rendez-vous, son détail s’affiche à droite.', 'jour-o': 'Le mois à gauche, la journée à droite.', mois: 'Le mois entier, plein écran jusqu’à l’appareil photo.', rosace: 'Choisissez un secteur. Encore un appui sur le bouton : le pavé virtuel.',
      pave: 'Glissez sur le pavé : le pointeur va là où le pouce n’arrive pas. Touchez pour cliquer.', liste: 'Itinéraire, lien et billet, sans ouvrir le rendez-vous.',
      semaine: 'La semaine, jour par jour.', tags: 'Une couleur par personne.', accueil: 'La journée d’un coup d’œil.', boite: 'Ce qui attend d’être rangé.',
      taches: 'Les tâches, avec ou sans date.', notes: 'Des notes libres.', echeances: 'Les abonnements et papiers à renouveler.', reglages: 'Les réglages, dont le bouton à gauche.',
      detail: 'Tout le rendez-vous sur une page.', 'detail-o': 'La liste à gauche, le détail à droite.', jour: 'La journée du 28 décembre.', image: 'Le billet, prêt à être scanné.',
      saisie: 'Écrivez « dentiste demain 15h », et c’est noté.', scan: 'Photographiez un billet : la date est repérée.', nouveau: 'Un nouveau rendez-vous.', 'nouvelle-tache': 'Une nouvelle tâche.', 'nouvelle-note': 'Une nouvelle note.',
      'pave-dates': 'Le mois et l’année, sans quitter le bas de l’écran.', itineraire: 'Dans l’app, l’itinéraire s’ouvre dans Plans.', lien: 'Dans l’app, le site de réservation s’ouvre.', app: 'Ce bouton marche dans l’app, pas dans cette démo.', jour28: 'Dans cette démo, c’est le 28 décembre qui s’ouvre.' } },
  en: { title: 'Rosace: planner, to-dos and notes for iPhone Duo', h1: 'Your whole day, under your thumb.',
    soon: 'Coming soon to the App Store', live: 'Download on the App Store',
    wheel: 'The wheel', pad: 'The virtual pad', open: 'Unfold', close: 'Fold', help: 'Support', privacy: 'Privacy',
    stage: 'Rosace demo on an iPhone Duo',
    say: { debut: 'Try it: tap the round button.', 'mois-o': 'Unfolded: tap the 28th and its day appears on the right.', 'liste-o': 'Unfolded: tap an event and its details appear on the right.', 'accueil-o': 'Unfolded: tap an event and its details appear on the right.', 'jour-o': 'The month on the left, the day on the right.', mois: 'The whole month, edge to edge, right up to the camera.', rosace: 'Pick a sector. Tap the button again for the virtual pad.',
      pave: 'Slide on the pad: the pointer goes where your thumb can’t. Tap to click.', liste: 'Route, link and ticket, without opening the event.',
      semaine: 'The week, day by day.', tags: 'One colour per person.', accueil: 'Your day at a glance.', boite: 'Whatever still needs sorting.',
      taches: 'To-dos, with or without a date.', notes: 'Free-form notes.', echeances: 'Subscriptions and papers to renew.', reglages: 'Settings, including a left-handed button.',
      detail: 'The whole event on one page.', 'detail-o': 'The list on the left, the details on the right.', jour: 'The day of December 28.', image: 'The ticket, ready to scan.',
      saisie: 'Type “dentist tomorrow 3pm” and it’s in.', scan: 'Photograph a ticket and the date is picked out.', nouveau: 'A new event.', 'nouvelle-tache': 'A new to-do.', 'nouvelle-note': 'A new note.',
      'pave-dates': 'Month and year, without leaving the bottom of the screen.', itineraire: 'In the app, the route opens in Apple Maps.', lien: 'In the app, the booking site opens.', app: 'This one works in the app, not in this demo.', jour28: 'In this demo, December 28 is the day that opens.' } },
  ja: { title: 'Rosace：iPhone Duoのための予定・ToDo・メモ', h1: 'ぜんぶ、親指の下に。',
    soon: 'App Storeで近日公開', live: 'App Storeからダウンロード',
    wheel: 'ホイール', pad: '仮想パッド', open: '開く', close: '閉じる', help: 'サポート', privacy: 'プライバシー',
    stage: 'iPhone DuoでのRosaceデモ',
    say: { debut: '丸いボタンをタップしてみてください。', 'mois-o': '開いた状態：28日をタップすると、右に一日の予定が出ます。', 'liste-o': '開いた状態：予定をタップすると、右に詳細が出ます。', 'accueil-o': '開いた状態：予定をタップすると、右に詳細が出ます。', 'jour-o': '左にひと月、右に一日。', mois: 'ひと月まるごと、カメラのきわまで全画面。', rosace: 'セクターを選択。ボタンをもう一度押すと仮想パッド。',
      pave: 'パッドをなぞるとポインタが動きます。タップでクリック。', liste: '経路もリンクもチケットも、一覧からすぐに。',
      semaine: '一週間を一日ずつ。', tags: '家族ごとに色分け。', accueil: '今日の予定をひと目で。', boite: 'まだ整理していないもの。',
      taches: '日付あり・なしのToDo。', notes: '自由なメモ。', echeances: '更新が必要な契約や書類。', reglages: '設定。ボタンは左側にも置けます。',
      detail: '予定のすべてを1ページに。', 'detail-o': '左に一覧、右に詳細。', jour: '12月28日の一日。', image: 'チケットをそのまま提示。',
      saisie: '「明日15時 歯医者」と書くだけ。', scan: 'チケットを撮ると日付を読み取ります。', nouveau: '新しい予定。', 'nouvelle-tache': '新しいToDo。', 'nouvelle-note': '新しいメモ。',
      'pave-dates': '画面の下で年月を選択。', itineraire: 'アプリではAppleマップで経路が開きます。', lien: 'アプリでは予約サイトが開きます。', app: 'この操作はアプリでお試しください。', jour28: 'このデモで開けるのは12月28日です。' } },
};

const $ = id => document.getElementById(id);
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const asked = new URLSearchParams(location.search).get('lang');
const LANG = TEXT[asked] ? asked : (navigator.languages || [navigator.language]).map(l => (l || '').slice(0, 2)).find(l => TEXT[l]) || 'en';
const t = TEXT[LANG];

// ——— Les mots ———
document.documentElement.lang = LANG;
document.title = t.title;
for (const el of document.querySelectorAll('[data-t]')) el.textContent = t[el.dataset.t];
for (const el of document.querySelectorAll('[data-lang]')) if (el.dataset.lang === LANG) el.setAttribute('aria-current', 'true');
$('stage').setAttribute('aria-label', t.stage);
$('help').href = `${LANG}/`; $('privacy').href = `${LANG}/privacy.html`;

// ——— L'App Store : le lien s'active tout seul le jour où Apple publie l'app ———
function publish() {
  const a = $('store');
  a.href = `https://apps.apple.com/app/id${APP.id}`;
  a.removeAttribute('aria-disabled'); a.textContent = t.live;
}
if (APP.live) publish();
else fetch('/app-store.json').then(r => r.json()).then(d => { if (d.resultCount > 0) publish(); }).catch(() => {});

// ——— L'écran de l'app ———
const zones = await (await fetch(`demo/shots/${LANG}/zones.json`)).json();
const loud = $('say');
const ui = new Ecran({ lang: LANG, zones, base: 'demo/shots/', change: () => wake(), say(key) {
  const text = (ui.pose === 'o' && t.say[`${key}-o`]) || t.say[key];
  if (text) loud.textContent = text;
  buttons();
} });
function buttons() {
  $('b-wheel').setAttribute('aria-pressed', ui.open); $('b-pad').setAttribute('aria-pressed', ui.pad);
  $('b-fold').textContent = unfolded ? t.close : t.open;
}
let unfolded = false, played = false;
const act = f => () => { played = true; f(); buttons(); wake(); };
$('b-wheel').onclick = act(() => (ui.open ? ui.act({ close: true }) : ui.openWheel()));
$('b-pad').onclick = act(() => (ui.pad ? ui.act({ padClose: true }) : ui.openPad()));
$('b-fold').onclick = act(() => fold(!unfolded));
addEventListener('keydown', e => { if (e.key === 'Escape') { if (ui.open) ui.act({ close: true }); else if (ui.pad) ui.act({ padClose: true }); else ui.back(); buttons(); } });

// ——— Le téléphone ———
let view = null, wake = () => {}, fold = () => {};
await ui.start();
try { view = await phone(); } catch (error) { console.warn('Sans 3D :', error); flatView(); }
document.body.classList.add('ready');
loud.textContent = t.say.debut;
buttons();
ui.rest();
// Tant que personne n'a touché au téléphone, le bouton rond bat doucement, quelques fois.
let beats = 0;
const beating = setInterval(() => {
  if (played || beats++ > 7) { clearInterval(beating); return; }
  if (!document.hidden && !still) { ui.beat = 0; wake(); }
}, 3400);

async function phone() {
  const THREE = await import('./three.min.mjs');
  const { createDuo, DUO } = await import('./duo.js');
  const canvas = $('gl'), stage = $('stage'), hero = $('hero');
  const renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = THREE.NeutralToneMapping;
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(24, 1, 0.1, 50);

  // La lumière d'un studio blanc : une grande fenêtre en haut à gauche, une bande à droite, le reste très clair.
  const room = new THREE.Scene(), box = (w, h, x, y, z, color, power) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(color).multiplyScalar(power), side: THREE.DoubleSide }));
    m.position.set(x, y, z); m.lookAt(0, 0, 0); room.add(m);
  };
  box(9, 7, -5, 7, 6, 0xffffff, 5); box(2.4, 9, 8, 1, 3, 0xffffff, 4.5); box(14, 14, 0, -9, 1, 0xf2f4f8, 0.9); box(16, 10, 0, 1, -8, 0xffffff, 0.9); box(12, 9, 0, 1, 11, 0xe9ebf0, 0.5);
  const pm = new THREE.PMREMGenerator(renderer);
  scene.environment = pm.fromScene(room, 0.03).texture; pm.dispose();
  const sun = new THREE.DirectionalLight(0xffffff, 1.1); sun.position.set(-2, 3, 4); scene.add(sun);

  const textures = {};
  for (const p of ['f', 'o']) {
    const x = textures[p] = new THREE.Texture(ui.canvas[p]);
    x.colorSpace = THREE.SRGBColorSpace; x.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    x.minFilter = THREE.LinearMipmapLinearFilter; x.generateMipmaps = true;
  }
  const FLOOR = -0.555;
  const duo = createDuo(textures.o, textures.f);
  scene.add(duo.root);

  // L'ombre au sol : une large, très douce, et une plus serrée sous l'appareil.
  const soft = document.createElement('canvas'); soft.width = soft.height = 256;
  const sc = soft.getContext('2d'), fade = sc.createRadialGradient(128, 128, 0, 128, 128, 128);
  for (let i = 0; i <= 16; i++) { const u = i / 16; fade.addColorStop(u, `rgba(22,26,38,${((1 - u * u) ** 2.4).toFixed(4)})`); }
  sc.fillStyle = fade; sc.fillRect(0, 0, 256, 256);
  const shadowMap = new THREE.Texture(soft); shadowMap.needsUpdate = true; shadowMap.colorSpace = THREE.SRGBColorSpace;
  const ground = [[1.5, 0.15, 0.2], [1.06, 0.05, 0.42]].map(([w, h, opacity]) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ map: shadowMap, transparent: true, opacity, depthWrite: false, toneMapped: false }));
    m.position.set(0, FLOOR, -0.5); scene.add(m); return { m, w, h };
  });

  const REST = { x: 0.06, y: -0.42 }, FACE = { x: 0.02, y: -0.05 };
  const s = { k: 0, kTo: 0, rx: still ? REST.x : 0.3, ry: still ? REST.y : -1.15, vx: 0, vy: 0, dragging: false, free: 0, lean: { x: 0, y: 0 }, size: null, d: 0 };
  fold = open => { unfolded = open; s.kTo = open ? 1 : 0; s.free = 0; played = true; ui.setPose(open ? 'o' : 'f'); draw(true); ui.say(ui.sheet || (ui.pad ? 'pave' : ui.screen)); };

  function measure() {
    const h = hero.getBoundingClientRect(), b = stage.getBoundingClientRect();
    s.size = { w: h.width, h: h.height, x: b.left - h.left + b.width / 2, y: b.top - h.top + b.height / 2, bw: b.width, bh: b.height };
    renderer.setPixelRatio(Math.min(2, devicePixelRatio || 1));
    renderer.setSize(h.width, h.height, false);
    wake();
  }
  new ResizeObserver(measure).observe(hero); new ResizeObserver(measure).observe(stage);

  function place() {
    const { w, h, x, y, bw, bh } = s.size, e = s.k;
    // Pixels par unité : fermé, la hauteur tient dans la scène ; ouvert, c'est souvent la largeur qui commande.
    const need = (uw, uh) => Math.min(bw / uw, bh / uh);
    const px = need(DUO.L + 0.04, DUO.H + 0.13) * (1 - e) + need(DUO.L * 2 + 0.04, DUO.H + 0.13) * e;
    camera.aspect = w / h;
    const d = h / (px * 2 * Math.tan(12 * Math.PI / 180));
    camera.position.set(0, 0, d); camera.near = d * 0.3; camera.far = d * 3;
    camera.setViewOffset(w, h, w / 2 - x, h / 2 - y + px * 0.02, w, h);
    camera.updateProjectionMatrix();
    // La largeur vue de l'appareil change quand il tourne, et son ombre avec.
    const wide = DUO.L * (1 + e) * Math.abs(Math.cos(s.ry)) + 0.16 * Math.abs(Math.sin(s.ry));
    for (const { m, w: a, h: b } of ground) m.scale.set(wide * a, b, 1);
  }

  function draw(both = false) {
    for (const p of both ? ['f', 'o'] : [ui.pose]) { ui.draw(p); textures[p].needsUpdate = true; }
  }

  let last = 0, running = false, dirty = true;
  const near = (a, b) => Math.abs(a - b) < 0.0008;
  function frame(now) {
    const dt = Math.min(0.05, Math.max(0, now - last) / 1000); last = now;
    if (document.hidden || !s.size) { running = false; return; }
    const moving = ui.tick(dt, still);
    if (moving || dirty) { draw(); dirty = false; }
    if (s.kTo !== s.seen) { s.seen = s.kTo; s.k0 = s.k; s.u = 0; }
    // Plier : une seconde, départ et arrivée en douceur.
    if (s.k !== s.kTo) {
      if (still) s.k = s.kTo; else { s.u = Math.min(1, (s.u ?? 0) + dt / 0.95); const q = s.u * s.u * (3 - 2 * s.u); s.k = s.k0 + (s.kTo - s.k0) * q; if (s.u === 1) s.k = s.kTo; }
    }
    duo.setFold(s.k);
    // L'orientation : libre tant qu'on la tient, puis retour vers la pose de repos ; de face quand on se sert de l'écran.
    let busy = false;
    if (!s.dragging) {
      if (s.free > 0) {
        s.free -= dt; s.ry += s.vy * dt; s.rx += s.vx * dt; s.vy *= Math.exp(-2.6 * dt); s.vx *= Math.exp(-2.6 * dt); busy = true;
        s.rx = Math.max(-1.1, Math.min(1.1, s.rx));
        if (s.free <= 0) s.ry = Math.atan2(Math.sin(s.ry), Math.cos(s.ry));
      } else {
        const use = ui.open || ui.pad || ui.sheet || s.kTo, to = use ? FACE : REST;
        const tx = to.x + s.lean.x, ty = to.y + s.lean.y, r = still ? 1 : 1 - Math.exp(-4.2 * dt);
        s.rx += (tx - s.rx) * r; s.ry += (ty - s.ry) * r;
        busy = !near(s.rx, tx) || !near(s.ry, ty);
      }
    } else busy = true;
    duo.root.rotation.set(s.rx, s.ry, 0);
    place();
    renderer.render(scene, camera);
    if (moving || busy || s.k !== s.kTo || dirty) requestAnimationFrame(frame); else running = false;
  }
  wake = () => { dirty = true; if (!running) { running = true; last = performance.now(); requestAnimationFrame(frame); } };
  document.addEventListener('visibilitychange', () => wake());

  // ——— Le doigt ou la souris ———
  const ray = new THREE.Raycaster(), v = new THREE.Vector2(), all = [];
  duo.root.traverse(o => { if (o.isMesh) all.push(o); });
  function spot(e) {
    const r = canvas.getBoundingClientRect();
    v.set((e.clientX - r.left) / r.width * 2 - 1, 1 - (e.clientY - r.top) / r.height * 2);
    ray.setFromCamera(v, camera);
    const hit = ray.intersectObjects(all, false)[0];
    if (!hit) return null;
    if (hit.object.name !== ui.pose || s.k !== s.kTo) return { body: true };
    return { x: hit.uv.x * SIZE[ui.pose].w, y: (1 - hit.uv.y) * SIZE[ui.pose].h };
  }
  /** Un point de l'écran même si le doigt en sort : pour finir un geste commencé dessus. */
  const plane = new THREE.Plane(), p3 = new THREE.Vector3(), n3 = new THREE.Vector3();
  function along(e) {
    const direct = spot(e);
    if (direct && !direct.body) return direct;
    const mesh = duo.screens[ui.pose][ui.pose === 'o' ? 1 : 0];
    mesh.updateWorldMatrix(true, false);
    n3.set(0, 0, 1).transformDirection(mesh.matrixWorld); p3.setFromMatrixPosition(mesh.matrixWorld);
    plane.setFromNormalAndCoplanarPoint(n3, p3);
    const q = ray.ray.intersectPlane(plane, new THREE.Vector3());
    if (!q) return null;
    mesh.worldToLocal(q);
    const box = mesh.geometry.boundingBox || (mesh.geometry.computeBoundingBox(), mesh.geometry.boundingBox), { w, h } = SIZE[ui.pose];
    const u = (q.x - box.min.x) / (box.max.x - box.min.x), y = (box.max.y - q.y) / (box.max.y - box.min.y) * h;
    return { x: ui.pose === 'o' ? w / 2 + u * w / 2 : u * w, y };
  }
  let grab = null;
  canvas.addEventListener('pointerdown', e => {
    if (grab || e.button) return;
    const at = spot(e);
    played = true;
    grab = { id: e.pointerId, x: e.clientX, y: e.clientY, t: performance.now(), app: !!at && !at.body };
    canvas.setPointerCapture(e.pointerId);
    if (grab.app) { s.free = 0; const hit = ui.down(at.x, at.y); grab.idle = !hit; if (grab.idle) ui.cancel(); }
    if (!grab.app || grab.idle) { s.dragging = true; s.vx = s.vy = 0; }
    canvas.style.cursor = s.dragging ? 'grabbing' : 'pointer';
    wake();
  });
  canvas.addEventListener('pointermove', e => {
    if (!grab) {
      if (e.pointerType !== 'mouse') return;
      const at = spot(e), app = at && !at.body;
      if (app) ui.hover(at.x, at.y); else if (ui.hot) ui.hover(-1, -1);
      canvas.style.cursor = app && ui.target(at.x, at.y) ? 'pointer' : at ? 'grab' : 'default';
      return;
    }
    if (e.pointerId !== grab.id) return;
    if (s.dragging) {
      const dx = e.clientX - grab.x, dy = e.clientY - grab.y, now = performance.now(), dt = Math.max(8, now - grab.t) / 1000;
      s.ry += dx * 0.008; s.vy = 0.6 * s.vy + 0.4 * dx * 0.008 / dt;
      if (e.pointerType === 'mouse') { s.rx = Math.max(-1.1, Math.min(1.1, s.rx + dy * 0.006)); s.vx = 0.6 * s.vx + 0.4 * dy * 0.006 / dt; }
      Object.assign(grab, { x: e.clientX, y: e.clientY, t: now, turned: true });
      wake();
    } else { const at = along(e); if (at) ui.move(at.x, at.y); }
  });
  const end = lost => e => {
    if (!grab || e.pointerId !== grab.id) return;
    if (s.dragging) {
      s.dragging = false; s.free = grab.turned && !still ? 2.2 : 0;
      if (performance.now() - grab.t > 90) s.vx = s.vy = 0;
      s.vy = Math.max(-7, Math.min(7, s.vy));
    } else if (lost) ui.cancel(); else ui.up();
    grab = null; canvas.style.cursor = ''; buttons(); wake();
  };
  canvas.addEventListener('pointerup', end(false)); canvas.addEventListener('pointercancel', end(true));
  // Sur un écran tactile, un geste commencé sur l'app ne fait pas défiler la page.
  canvas.addEventListener('touchstart', e => { const at = e.touches.length === 1 && spot(e.touches[0]); if (at && !at.body && ui.target(at.x, at.y)) e.preventDefault(); }, { passive: false });
  if (!still) addEventListener('pointermove', e => {
    if (e.pointerType !== 'mouse' || grab) return;
    s.lean = { x: (e.clientY / innerHeight - 0.5) * 0.06, y: (e.clientX / innerWidth - 0.5) * 0.12 };
    if (!running) { running = true; last = performance.now(); requestAnimationFrame(frame); }
  }, { passive: true });

  measure(); draw(true); wake();
  return { s, spot, project(x, y) {                    // où tombe un point de l'écran dans la page (pour les essais)
    const m = duo.screens[ui.pose][ui.pose === 'o' && x > SIZE.o.w / 2 ? 1 : 0], { w, h } = SIZE[ui.pose];
    m.geometry.computeBoundingBox(); const b = m.geometry.boundingBox; let u = x / w;
    if (ui.pose === 'o') u = Math.abs(u - 0.5) * 2;
    const q = new THREE.Vector3(b.min.x + u * (b.max.x - b.min.x), b.max.y - y / h * (b.max.y - b.min.y), 0);
    duo.root.updateMatrixWorld(true); m.localToWorld(q).project(camera); const r = canvas.getBoundingClientRect();
    return { x: r.left + (q.x + 1) / 2 * r.width, y: r.top + (1 - q.y) / 2 * r.height };
  } };
}

// Sans WebGL : l'écran de l'app, à plat, qui réagit pareil.
function flatView() {
  document.body.classList.add('flat');
  const stage = $('stage'), show = () => stage.replaceChildren(ui.canvas[ui.pose]);
  let running = false, last = 0;
  const frame = now => { const more = ui.tick(Math.min(0.05, Math.max(0, now - last) / 1000), still); last = now; ui.draw(); if (more) requestAnimationFrame(frame); else running = false; };
  wake = () => { if (!running) { running = true; last = performance.now(); requestAnimationFrame(frame); } };
  fold = open => { unfolded = open; ui.setPose(open ? 'o' : 'f'); show(); ui.say(ui.sheet || ui.screen); wake(); };
  const at = (e, c = ui.canvas[ui.pose], r = c.getBoundingClientRect()) => [(e.clientX - r.left) / r.width * SIZE[ui.pose].w, (e.clientY - r.top) / r.height * SIZE[ui.pose].h];
  stage.addEventListener('pointerdown', e => { played = true; stage.setPointerCapture(e.pointerId); ui.down(...at(e)); });
  stage.addEventListener('pointermove', e => ui.move(...at(e)));
  stage.addEventListener('pointerup', () => { ui.up(); buttons(); });
  stage.addEventListener('pointercancel', () => ui.cancel());
  show(); wake();
}

window.rosace = { ui, view };
