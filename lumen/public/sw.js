// Service worker : le jeu (et tout le mode Solo) reste utilisable hors ligne
// après la première visite. Stratégie : réseau d'abord pour le code (mises à
// jour immédiates), cache en secours ; cache d'abord pour les gros fichiers
// de détection, qui ne changent pas.
const VERSION = 'lumen-v10';
const SHELL = [
  '/', '/css/app.css', '/manifest.webmanifest', '/icons/icon.svg',
  '/js/main.js', '/js/settings.js', '/js/i18n.js', '/js/layout.js', '/js/orient.js', '/js/camera.js',
  '/js/vision.js', '/js/net.js', '/js/sfx.js', '/js/music.js', '/js/watch.js', '/js/lang/fr.js', '/js/career.js', '/js/pass.js', '/js/ar.js', '/js/boot.js', '/js/game/tracks.js',
  '/js/game/stage.js', '/js/game/gun.js', '/js/game/hud.js', '/js/game/solo.js', '/js/game/versus.js', '/js/game/sprites.js',
  '/shared/config.js', '/vendor/qrcode.mjs', '/js/game/gfx3d.js', '/vendor/three/three.min.mjs',
  '/vendor/fonts/oswald-latin-wght-normal.woff2', '/vendor/fonts/oswald-latin-ext-wght-normal.woff2', '/vendor/fonts/oswald-cyrillic-wght-normal.woff2', '/privacy.html',
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(VERSION).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin || url.pathname === '/ws' || url.pathname === '/healthz') return;
  const heavy = url.pathname.startsWith('/vendor/mediapipe/');
  e.respondWith((async () => {
    const cache = await caches.open(VERSION);
    const key = url.pathname === '/' || !url.pathname.includes('.') ? '/' : e.request;
    if (heavy) {
      const hit = await cache.match(key);
      if (hit) return hit;
    }
    try {
      const res = await fetch(e.request);
      if (res.ok) cache.put(key, res.clone());
      return res;
    } catch {
      return (await cache.match(key)) ?? new Response('offline', { status: 503 });
    }
  })());
});
