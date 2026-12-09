// Foldpad popup: the switch of the pad in this tab, and the person's own touch settings.
// The settings live in the extension's storage: every open page follows them at once.
// One API only (Safari exposes both browser and chrome: using both would send every message twice).
const api = globalThis.browser ?? globalThis.chrome;
const usesPromises = typeof globalThis.browser !== 'undefined';
const $ = id => document.getElementById(id);

const STRINGS = {
  en: { ownKeyboard: 'Full-width keyboard', on: 'Turn on the trackpad', off: 'Hide the trackpad', touch: 'Touch', cursor: 'Pointer speed', scroll: 'Scrolling speed', natural: 'Natural scrolling', momentum: 'Keep gliding after a flick', pinch: 'Pinch to zoom', dbl: 'Double-click delay', long: 'Long press (right-click)', pad: 'Trackpad', stay: 'Stay open from page to page', effects: 'Light under the fingers', haptics: 'Haptic feedback', wide: 'Full width · front screen', wideSite: '… on this site', beta: 'beta', reset: 'Restore defaults', cant: 'Foldpad can’t run on this page.' },
  fr: { ownKeyboard: 'Clavier pleine largeur', on: 'Activer le pavé', off: 'Masquer le pavé', touch: 'Toucher', cursor: 'Vitesse du curseur', scroll: 'Vitesse de défilement', natural: 'Défilement naturel', momentum: 'Élan après un geste rapide', pinch: 'Pincer pour zoomer', dbl: 'Délai du double-clic', long: 'Appui long (clic droit)', pad: 'Pavé', stay: 'Rester ouvert d’une page à l’autre', effects: 'Lumière sous les doigts', haptics: 'Retour haptique', wide: 'Pleine largeur · écran avant', wideSite: '… sur ce site', beta: 'bêta', reset: 'Réglages d’origine', cant: 'Foldpad ne peut pas s’exécuter sur cette page.' },
  de: { ownKeyboard: 'Tastatur in voller Breite', on: 'Trackpad einschalten', off: 'Trackpad ausblenden', touch: 'Berührung', cursor: 'Zeigertempo', scroll: 'Scrolltempo', natural: 'Natürliches Scrollen', momentum: 'Nach dem Wischen weitergleiten', pinch: 'Zum Zoomen auseinanderziehen', dbl: 'Doppelklick-Intervall', long: 'Langes Drücken (Rechtsklick)', pad: 'Trackpad', stay: 'Von Seite zu Seite geöffnet bleiben', effects: 'Licht unter den Fingern', haptics: 'Haptisches Feedback', wide: 'Volle Breite · Frontdisplay', wideSite: '… auf dieser Website', beta: 'Beta', reset: 'Standard wiederherstellen', cant: 'Foldpad kann auf dieser Seite nicht ausgeführt werden.' },
  es: { ownKeyboard: 'Teclado a todo lo ancho', on: 'Activar el trackpad', off: 'Ocultar el trackpad', touch: 'Tacto', cursor: 'Velocidad del puntero', scroll: 'Velocidad de desplazamiento', natural: 'Desplazamiento natural', momentum: 'Seguir deslizando tras un gesto rápido', pinch: 'Pellizcar para ampliar', dbl: 'Intervalo del doble clic', long: 'Pulsación larga (clic derecho)', pad: 'Trackpad', stay: 'Seguir abierto de una página a otra', effects: 'Luz bajo los dedos', haptics: 'Respuesta háptica', wide: 'Ancho completo · pantalla frontal', wideSite: '… en este sitio', beta: 'beta', reset: 'Restaurar ajustes', cant: 'Foldpad no puede ejecutarse en esta página.' },
  it: { ownKeyboard: 'Tastiera a larghezza piena', on: 'Attiva il trackpad', off: 'Nascondi il trackpad', touch: 'Tocco', cursor: 'Velocità del puntatore', scroll: 'Velocità di scorrimento', natural: 'Scorrimento naturale', momentum: 'Continua a scorrere dopo un gesto rapido', pinch: 'Pizzica per ingrandire', dbl: 'Intervallo del doppio clic', long: 'Pressione prolungata (clic destro)', pad: 'Trackpad', stay: 'Resta aperto da una pagina all’altra', effects: 'Luce sotto le dita', haptics: 'Feedback aptico', wide: 'Larghezza piena · schermo frontale', wideSite: '… su questo sito', beta: 'beta', reset: 'Ripristina impostazioni', cant: 'Foldpad non può essere eseguito su questa pagina.' },
  nl: { ownKeyboard: 'Toetsenbord over de volle breedte', on: 'Zet trackpad aan', off: 'Verberg trackpad', touch: 'Aanraken', cursor: 'Aanwijzersnelheid', scroll: 'Scrolsnelheid', natural: 'Natuurlijk scrollen', momentum: 'Doorglijden na een snelle veeg', pinch: 'Knijp om te zoomen', dbl: 'Interval dubbelklik', long: 'Lang drukken (rechtsklik)', pad: 'Trackpad', stay: 'Open blijven van pagina tot pagina', effects: 'Licht onder de vingers', haptics: 'Haptische feedback', wide: 'Volle breedte · voorscherm', wideSite: '… op deze site', beta: 'bèta', reset: 'Herstel standaard', cant: 'Foldpad kan niet op deze pagina worden uitgevoerd.' },
  pt: { ownKeyboard: 'Teclado em largura total', on: 'Ativar o trackpad', off: 'Ocultar o trackpad', touch: 'Toque', cursor: 'Velocidade do cursor', scroll: 'Velocidade de rolagem', natural: 'Rolagem natural', momentum: 'Continuar deslizando após um gesto rápido', pinch: 'Pinçar para ampliar', dbl: 'Intervalo do clique duplo', long: 'Toque longo (clique direito)', pad: 'Trackpad', stay: 'Permanecer aberto de uma página para outra', effects: 'Luz sob os dedos', haptics: 'Resposta tátil', wide: 'Largura total · tela frontal', wideSite: '… neste site', beta: 'beta', reset: 'Restaurar padrões', cant: 'O Foldpad não pode ser executado nesta página.' },
  ja: { ownKeyboard: '全幅キーボード', on: 'トラックパッドをオン', off: 'トラックパッドを隠す', touch: 'タッチ', cursor: 'ポインタの速度', scroll: 'スクロールの速さ', natural: 'ナチュラルなスクロール', momentum: 'スワイプ後も慣性でスクロール', pinch: 'ピンチでズーム', dbl: 'ダブルクリックの間隔', long: '長押し（右クリック）', pad: 'トラックパッド', stay: 'ページを移動しても開いたままにする', effects: '指の下の光', haptics: '触覚フィードバック', wide: '全幅表示・前面ディスプレイ', wideSite: '…このサイトで', beta: 'ベータ', reset: 'デフォルトに戻す', cant: 'このページではFoldpadを実行できません。' },
  ko: { ownKeyboard: '전체 너비 키보드', on: '트랙패드 켜기', off: '트랙패드 숨기기', touch: '터치', cursor: '포인터 속도', scroll: '스크롤 속도', natural: '자연스러운 스크롤', momentum: '빠르게 쓸어넘긴 후 계속 이동', pinch: '핀치하여 확대/축소', dbl: '이중 클릭 간격', long: '길게 누르기(오른쪽 클릭)', pad: '트랙패드', stay: '페이지를 이동해도 열어 두기', effects: '손가락 아래의 빛', haptics: '햅틱 피드백', wide: '전체 너비 · 전면 디스플레이', wideSite: '… 이 사이트에서', beta: '베타', reset: '기본값으로 복원', cant: '이 페이지에서는 Foldpad를 실행할 수 없습니다.' },
  'zh-Hans': { ownKeyboard: '全宽键盘', on: '打开触控板', off: '隐藏触控板', touch: '触控', cursor: '指针速度', scroll: '滚动速度', natural: '自然滚动', momentum: '快速轻扫后继续滑动', pinch: '双指捏合缩放', dbl: '连按间隔', long: '长按（右键）', pad: '触控板', stay: '切换页面时保持打开', effects: '手指下的光', haptics: '触感反馈', wide: '全宽 · 外屏', wideSite: '…在此网站', beta: '测试版', reset: '恢复默认设置', cant: 'Foldpad 无法在此页面上运行。' },
  'zh-Hant': { ownKeyboard: '全寬鍵盤', on: '開啟觸控式軌跡板', off: '隱藏觸控式軌跡板', touch: '觸控', cursor: '指標速度', scroll: '捲動速度', natural: '自然捲動', momentum: '快速滑動後繼續滑行', pinch: '雙指開合縮放', dbl: '按兩下間隔', long: '長按（右鍵）', pad: '觸控式軌跡板', stay: '切換頁面時保持開啟', effects: '手指下的光', haptics: '觸覺回饋', wide: '全寬 · 外螢幕', wideSite: '…在此網站', beta: 'Beta 版', reset: '回復預設值', cant: 'Foldpad 無法在此頁面上執行。' },
};
const LANG = (() => {
  for (const l of navigator.languages || [navigator.language || 'en']) {
    const s = String(l).toLowerCase();
    if (s.startsWith('zh')) return /hant|tw|hk|mo/.test(s) ? 'zh-Hant' : 'zh-Hans';
    const base = s.split('-')[0];
    if (STRINGS[base]) return base;
  }
  return 'en';
})();
const t = key => (STRINGS[LANG] && STRINGS[LANG][key]) || STRINGS.en[key] || key;
document.documentElement.lang = LANG;
for (const el of document.querySelectorAll('[data-t]')) el.textContent = t(el.dataset.t);

// Same defaults as the pad (foldpad.js, PREF_DEFAULTS).
const DEFAULTS = { speed: 1.5, scrollSpeed: 1, naturalScroll: true, momentum: true, pinchZoom: true, doubleClickMs: 300, longPressMs: 450, effects: true, stayOpen: true, ownKeyboard: true };
let prefs = { ...DEFAULTS };

function call(fn, ...args) {
  if (usesPromises) return fn(...args);
  return new Promise((resolve, reject) => fn(...args, r => {
    const err = api.runtime.lastError;
    err ? reject(err) : resolve(r);
  }));
}
const store = api.storage.local;
const storeGet = keys => call(store.get.bind(store), keys);
const storeSet = v => call(store.set.bind(store), v);

async function activeTab() {
  const tabs = await call(api.tabs.query.bind(api.tabs), { active: true, currentWindow: true });
  return tabs && tabs[0];
}

async function send(msg) {
  const tab = await activeTab();
  if (!tab) return null;
  return call(api.tabs.sendMessage.bind(api.tabs), tab.id, msg);
}

// ── The settings ──────────────────────────────────────────────────────────
const SHOW = {
  speed: v => `${v}×`,
  scrollSpeed: v => `${Number(v).toFixed(1)}×`,
  doubleClickMs: v => `${v} ms`,
  longPressMs: v => `${v} ms`,
};

function showPrefs() {
  for (const [k, v] of Object.entries(prefs)) {
    const el = $(k);
    if (!el) continue;
    if (el.type === 'checkbox') el.checked = !!v; else el.value = v;
    if (SHOW[k]) $(k + 'Val').textContent = SHOW[k](v);
  }
}

async function savePrefs() {
  try { await storeSet({ prefs: { ...prefs } }); }
  catch { send({ type: 'prefs', value: { ...prefs } }).catch(() => {}); }
}

for (const k of Object.keys(DEFAULTS)) {
  const el = $(k);
  if (!el) continue;
  if (el.type === 'checkbox') {
    el.onchange = () => { prefs[k] = el.checked; savePrefs(); };
  } else {
    // The value shows while sliding; the pad takes it when the finger lets go (and as it slides, for the speeds).
    el.oninput = () => { prefs[k] = Number(el.value); if (SHOW[k]) $(k + 'Val').textContent = SHOW[k](prefs[k]); if (/speed/i.test(k)) savePrefs(); };
    el.onchange = () => { prefs[k] = Number(el.value); savePrefs(); };
  }
}

$('reset').onclick = () => { prefs = { ...DEFAULTS }; showPrefs(); savePrefs(); };

(async () => {
  try { const v = await storeGet('prefs'); if (v && v.prefs) prefs = { ...DEFAULTS, ...v.prefs }; } catch {}
  showPrefs();
})();

// ── The pad in this tab ───────────────────────────────────────────────────
const toggleBtn = $('toggle');
const note = $('note');
const hapticsInput = $('haptics');
const hapticsRow = $('hapticsRow');

function render(state) {
  const on = !!(state && state.enabled);
  toggleBtn.classList.toggle('on', on);
  toggleBtn.textContent = t(on ? 'off' : 'on');
  if (state && state.prefs) { prefs = { ...DEFAULTS, ...state.prefs }; showPrefs(); }
  if (state && typeof state.haptics === 'boolean') {
    hapticsInput.checked = state.haptics;
    hapticsRow.style.display = state.hapticsAvailable === false ? 'none' : '';
  }
}

hapticsInput.onchange = async () => {
  try { render(await send({ type: 'haptics', value: hapticsInput.checked })); }
  catch { try { await storeSet({ haptics: hapticsInput.checked }); } catch {} }
};

async function refresh() {
  try {
    render(await send({ type: 'status' }));
    note.textContent = '';
  } catch {
    toggleBtn.disabled = true;
    note.textContent = t('cant');
  }
}

toggleBtn.onclick = async () => {
  try { render(await send({ type: 'toggle' })); } catch {}
  window.close();
};

// ── Full width on the front screen of iPhone Duo ──────────────────────────
// One switch for every site, and an exception per site.
const wideInput = $('wide');
const wideSiteInput = $('wideSite');
const wideSiteRow = $('wideSiteRow');
let wideSite = '';

function renderWide(state) {
  if (!state) return;
  wideSite = state.site || '';
  wideInput.checked = !!state.on;
  wideSiteInput.checked = !state.siteOff;
  wideSiteRow.style.display = state.on && wideSite ? 'flex' : 'none';
}

async function saveWide() {
  const key = 'wide:off:' + wideSite;
  await storeSet({ wide: wideInput.checked });
  if (wideSite) {
    if (wideSiteInput.checked) await call(store.remove.bind(store), key);
    else await storeSet({ [key]: true });
  }
  try { renderWide(await send({ type: 'wide-settings' })); } catch { wideSiteRow.style.display = wideInput.checked && wideSite ? 'flex' : 'none'; }
}
wideInput.onchange = saveWide;
wideSiteInput.onchange = saveWide;
(async () => {
  try { renderWide(await send({ type: 'wide-state' })); }
  catch { try { const v = await storeGet('wide'); wideInput.checked = !!(v && v.wide); } catch {} }
})();

refresh();
