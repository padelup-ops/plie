// Foldpad popup: the switch of the pad in this tab, and the person's own touch settings.
// The settings live in the extension's storage: every open page follows them at once.
// One API only (Safari exposes both browser and chrome: using both would send every message twice).
const api = globalThis.browser ?? globalThis.chrome;
const usesPromises = typeof globalThis.browser !== 'undefined';
const $ = id => document.getElementById(id);

const STRINGS = {
  en: { forDevice: 'For iPhone Duo', title: 'Your *trackpad*.', proTitle: 'Pro adds *the rest*, once.', proLine: 'Adds full width on the front screen of iPhone Duo: pages use the whole screen, right under Safari’s buttons. Also tabs and search in the pad, the full-width keyboard, the fine settings, the pointer’s size and color, dragging and middle click. One purchase, made in the Foldboard app.', proBuy: 'Unlock Foldboard Pro', proThanks: 'Foldboard Pro is unlocked. Thank you!', proOff: 'Test build: behave as without Pro', padSize: 'Trackpad size', pointerSize: 'Pointer size', pointerColor: 'Pointer color', searchEngine: 'Search engine', ownKeyboard: 'Full-width keyboard', on: 'Turn on the trackpad', off: 'Hide the trackpad', touch: 'Touch', cursor: 'Pointer speed', scroll: 'Scrolling speed', natural: 'Natural scrolling', momentum: 'Keep gliding after a flick', pinch: 'Pinch to zoom', dbl: 'Double-click delay', long: 'Long press (right-click)', pad: 'Trackpad', stay: 'Stay open from page to page', effects: 'Light under the fingers', haptics: 'Haptic feedback', wide: 'Full width · front screen', wideSite: '… on this site', beta: 'beta', reset: 'Restore defaults', foldTip: 'To make it open by itself when you fold, at the size of the lower screen: Settings › Apps › Safari › Advanced › Feature Flags, turn on Device Posture API and Viewport Segments API.', cant: 'Foldpad can’t run on this page.' },
  fr: { forDevice: 'Pour iPhone Duo', title: 'Votre *pavé*.', proTitle: 'Pro ajoute *le reste*, une seule fois.', proLine: 'Ajoute la pleine largeur sur l’écran avant de l’iPhone Duo : les pages prennent tout l’écran, jusque sous les boutons de Safari. Et aussi les onglets et la recherche dans le pavé, le clavier pleine largeur, les réglages fins, la taille et la couleur du curseur, le glisser et le clic du milieu. Un seul achat, dans l’app Foldboard.', proBuy: 'Débloquer Foldboard Pro', proThanks: 'Foldboard Pro est débloqué. Merci !', proOff: 'Version de test : faire comme sans Pro', padSize: 'Taille du pavé', pointerSize: 'Taille du curseur', pointerColor: 'Couleur du curseur', searchEngine: 'Moteur de recherche', ownKeyboard: 'Clavier pleine largeur', on: 'Activer le pavé', off: 'Masquer le pavé', touch: 'Toucher', cursor: 'Vitesse du curseur', scroll: 'Vitesse de défilement', natural: 'Défilement naturel', momentum: 'Élan après un geste rapide', pinch: 'Pincer pour zoomer', dbl: 'Délai du double-clic', long: 'Appui long (clic droit)', pad: 'Pavé', stay: 'Rester ouvert d’une page à l’autre', effects: 'Lumière sous les doigts', haptics: 'Retour haptique', wide: 'Pleine largeur · écran avant', wideSite: '… sur ce site', beta: 'bêta', reset: 'Réglages d’origine', foldTip: 'Pour qu’il s’ouvre tout seul au pliage, à la taille de l’écran du bas : Réglages › Apps › Safari › Avancé › Feature Flags, activez Device Posture API et Viewport Segments API.', cant: 'Foldpad ne peut pas s’exécuter sur cette page.' },
  de: { forDevice: 'Für iPhone Duo', title: 'Dein *Trackpad*.', proTitle: 'Pro bringt *den Rest*, ein einziges Mal.', proLine: 'Bringt die volle Breite auf dem Frontdisplay des iPhone Duo: Seiten nutzen den ganzen Bildschirm, bis unter die Tasten von Safari. Dazu Tabs und Suche im Trackpad, die Tastatur in voller Breite, die feinen Einstellungen, Größe und Farbe des Zeigers, das Ziehen und den Mittelklick. Ein einziger Kauf, in der Foldboard-App.', proBuy: 'Foldboard Pro freischalten', proThanks: 'Foldboard Pro ist freigeschaltet. Danke!', proOff: 'Testversion: wie ohne Pro verhalten', padSize: 'Größe des Trackpads', pointerSize: 'Zeigergröße', pointerColor: 'Zeigerfarbe', searchEngine: 'Suchmaschine', ownKeyboard: 'Tastatur in voller Breite', on: 'Trackpad einschalten', off: 'Trackpad ausblenden', touch: 'Berührung', cursor: 'Zeigertempo', scroll: 'Scrolltempo', natural: 'Natürliches Scrollen', momentum: 'Nach dem Wischen weitergleiten', pinch: 'Zum Zoomen auseinanderziehen', dbl: 'Doppelklick-Intervall', long: 'Langes Drücken (Rechtsklick)', pad: 'Trackpad', stay: 'Von Seite zu Seite geöffnet bleiben', effects: 'Licht unter den Fingern', haptics: 'Haptisches Feedback', wide: 'Volle Breite · Frontdisplay', wideSite: '… auf dieser Website', beta: 'Beta', reset: 'Standard wiederherstellen', foldTip: 'Damit es sich beim Falten von selbst öffnet, so groß wie der untere Bildschirm: Einstellungen › Apps › Safari › Erweitert › Feature Flags, „Device Posture API“ und „Viewport Segments API“ einschalten.', cant: 'Foldpad kann auf dieser Seite nicht ausgeführt werden.' },
  es: { forDevice: 'Para iPhone Duo', title: 'Tu *trackpad*.', proTitle: 'Pro añade *el resto*, una sola vez.', proLine: 'Añade el ancho completo en la pantalla frontal del iPhone Duo: las páginas ocupan toda la pantalla, hasta debajo de los botones de Safari. Y también las pestañas y la búsqueda en el trackpad, el teclado de ancho completo, los ajustes finos, el tamaño y el color del puntero, arrastrar y el clic central. Una sola compra, en la app Foldboard.', proBuy: 'Desbloquear Foldboard Pro', proThanks: 'Foldboard Pro está desbloqueado. ¡Gracias!', proOff: 'Versión de prueba: actuar como sin Pro', padSize: 'Tamaño del trackpad', pointerSize: 'Tamaño del puntero', pointerColor: 'Color del puntero', searchEngine: 'Motor de búsqueda', ownKeyboard: 'Teclado a todo lo ancho', on: 'Activar el trackpad', off: 'Ocultar el trackpad', touch: 'Tacto', cursor: 'Velocidad del puntero', scroll: 'Velocidad de desplazamiento', natural: 'Desplazamiento natural', momentum: 'Seguir deslizando tras un gesto rápido', pinch: 'Pellizcar para ampliar', dbl: 'Intervalo del doble clic', long: 'Pulsación larga (clic derecho)', pad: 'Trackpad', stay: 'Seguir abierto de una página a otra', effects: 'Luz bajo los dedos', haptics: 'Respuesta háptica', wide: 'Ancho completo · pantalla frontal', wideSite: '… en este sitio', beta: 'beta', reset: 'Restaurar ajustes', foldTip: 'Para que se abra solo al plegar, del tamaño de la pantalla inferior: Ajustes › Apps › Safari › Avanzado › Feature Flags, activa Device Posture API y Viewport Segments API.', cant: 'Foldpad no puede ejecutarse en esta página.' },
  it: { forDevice: 'Per iPhone Duo', title: 'Il tuo *trackpad*.', proTitle: 'Pro aggiunge *il resto*, una volta sola.', proLine: 'Aggiunge la larghezza piena sullo schermo frontale di iPhone Duo: le pagine occupano tutto lo schermo, fin sotto i pulsanti di Safari. E inoltre pannelli e ricerca nel trackpad, la tastiera a tutta larghezza, le impostazioni fini, dimensioni e colore del puntatore, il trascinamento e il clic centrale. Un solo acquisto, nell’app Foldboard.', proBuy: 'Sblocca Foldboard Pro', proThanks: 'Foldboard Pro è sbloccato. Grazie!', proOff: 'Versione di prova: comportarsi come senza Pro', padSize: 'Dimensioni del trackpad', pointerSize: 'Dimensioni puntatore', pointerColor: 'Colore puntatore', searchEngine: 'Motore di ricerca', ownKeyboard: 'Tastiera a larghezza piena', on: 'Attiva il trackpad', off: 'Nascondi il trackpad', touch: 'Tocco', cursor: 'Velocità del puntatore', scroll: 'Velocità di scorrimento', natural: 'Scorrimento naturale', momentum: 'Continua a scorrere dopo un gesto rapido', pinch: 'Pizzica per ingrandire', dbl: 'Intervallo del doppio clic', long: 'Pressione prolungata (clic destro)', pad: 'Trackpad', stay: 'Resta aperto da una pagina all’altra', effects: 'Luce sotto le dita', haptics: 'Feedback aptico', wide: 'Larghezza piena · schermo frontale', wideSite: '… su questo sito', beta: 'beta', reset: 'Ripristina impostazioni', foldTip: 'Perché si apra da solo quando pieghi il telefono, grande come lo schermo inferiore: Impostazioni › App › Safari › Avanzate › Feature Flags, attiva Device Posture API e Viewport Segments API.', cant: 'Foldpad non può essere eseguito su questa pagina.' },
  nl: { forDevice: 'Voor iPhone Duo', title: 'Je *trackpad*.', proTitle: 'Pro voegt *de rest* toe, één keer.', proLine: 'Voegt de volle breedte op het voorscherm van iPhone Duo toe: pagina’s gebruiken het hele scherm, tot onder de knoppen van Safari. En ook tabbladen en zoeken in het trackpad, het toetsenbord over de volle breedte, de fijne instellingen, grootte en kleur van de aanwijzer, slepen en middelklik. Eén aankoop, in de Foldboard-app.', proBuy: 'Ontgrendel Foldboard Pro', proThanks: 'Foldboard Pro is ontgrendeld. Bedankt!', proOff: 'Testversie: doen alsof Pro niet is gekocht', padSize: 'Grootte van het trackpad', pointerSize: 'Grootte aanwijzer', pointerColor: 'Kleur aanwijzer', searchEngine: 'Zoekmachine', ownKeyboard: 'Toetsenbord over de volle breedte', on: 'Zet trackpad aan', off: 'Verberg trackpad', touch: 'Aanraken', cursor: 'Aanwijzersnelheid', scroll: 'Scrolsnelheid', natural: 'Natuurlijk scrollen', momentum: 'Doorglijden na een snelle veeg', pinch: 'Knijp om te zoomen', dbl: 'Interval dubbelklik', long: 'Lang drukken (rechtsklik)', pad: 'Trackpad', stay: 'Open blijven van pagina tot pagina', effects: 'Licht onder de vingers', haptics: 'Haptische feedback', wide: 'Volle breedte · voorscherm', wideSite: '… op deze site', beta: 'bèta', reset: 'Herstel standaard', foldTip: 'Om het vanzelf te openen als je vouwt, zo groot als het onderste scherm: Instellingen › Apps › Safari › Geavanceerd › Feature Flags, zet Device Posture API en Viewport Segments API aan.', cant: 'Foldpad kan niet op deze pagina worden uitgevoerd.' },
  pt: { forDevice: 'Para iPhone Duo', title: 'Seu *trackpad*.', proTitle: 'O Pro acrescenta *o resto*, uma única vez.', proLine: 'Adiciona a largura total na tela frontal do iPhone Duo: as páginas usam a tela inteira, até embaixo dos botões do Safari. E também abas e busca no trackpad, o teclado de largura total, os ajustes finos, o tamanho e a cor do cursor, arrastar e o clique do meio. Uma única compra, no app Foldboard.', proBuy: 'Desbloquear o Foldboard Pro', proThanks: 'O Foldboard Pro está desbloqueado. Obrigado!', proOff: 'Versão de teste: agir como sem o Pro', padSize: 'Tamanho do trackpad', pointerSize: 'Tamanho do cursor', pointerColor: 'Cor do cursor', searchEngine: 'Buscador', ownKeyboard: 'Teclado em largura total', on: 'Ativar o trackpad', off: 'Ocultar o trackpad', touch: 'Toque', cursor: 'Velocidade do cursor', scroll: 'Velocidade de rolagem', natural: 'Rolagem natural', momentum: 'Continuar deslizando após um gesto rápido', pinch: 'Pinçar para ampliar', dbl: 'Intervalo do clique duplo', long: 'Toque longo (clique direito)', pad: 'Trackpad', stay: 'Permanecer aberto de uma página para outra', effects: 'Luz sob os dedos', haptics: 'Resposta tátil', wide: 'Largura total · tela frontal', wideSite: '… neste site', beta: 'beta', reset: 'Restaurar padrões', foldTip: 'Para abrir sozinho quando você dobra, do tamanho da tela de baixo: Ajustes › Apps › Safari › Avançado › Feature Flags, ative Device Posture API e Viewport Segments API.', cant: 'O Foldpad não pode ser executado nesta página.' },
  ja: { forDevice: 'iPhone Duo 用', title: 'あなたの*トラックパッド*。', proTitle: 'Pro で*残りの機能*を、一度の購入で。', proLine: 'iPhone Duo の前面ディスプレイの全幅表示：ページが Safari のボタンの下まで画面全体に広がります。さらに、トラックパッド内のタブと検索、全幅キーボード、細かな設定、ポインタのサイズとカラー、ドラッグ、中クリックも使えます。Foldboard アプリで一度購入するだけです。', proBuy: 'Foldboard Pro を入手', proThanks: 'Foldboard Pro が有効になりました。ありがとうございます。', proOff: 'テスト版：Pro なしとして動作', padSize: 'トラックパッドのサイズ', pointerSize: 'ポインタのサイズ', pointerColor: 'ポインタのカラー', searchEngine: '検索エンジン', ownKeyboard: '全幅キーボード', on: 'トラックパッドをオン', off: 'トラックパッドを隠す', touch: 'タッチ', cursor: 'ポインタの速度', scroll: 'スクロールの速さ', natural: 'ナチュラルなスクロール', momentum: 'スワイプ後も慣性でスクロール', pinch: 'ピンチでズーム', dbl: 'ダブルクリックの間隔', long: '長押し（右クリック）', pad: 'トラックパッド', stay: 'ページを移動しても開いたままにする', effects: '指の下の光', haptics: '触覚フィードバック', wide: '全幅表示・前面ディスプレイ', wideSite: '…このサイトで', beta: 'ベータ', reset: 'デフォルトに戻す', foldTip: '折りたたむと自動で開き、下の画面にぴったり合うようにするには：設定 › アプリ › Safari › 詳細 › Feature Flags で「Device Posture API」と「Viewport Segments API」をオンにします。', cant: 'このページではFoldpadを実行できません。' },
  ko: { forDevice: 'iPhone Duo용', title: '나의 *트랙패드*.', proTitle: 'Pro는 *나머지*를 한 번의 구입으로.', proLine: 'iPhone Duo 전면 디스플레이 전체 너비: 페이지가 Safari 버튼 아래까지 화면 전체를 사용합니다. 또한 트랙패드 안의 탭과 검색, 전체 너비 키보드, 세부 설정, 포인터 크기와 색상, 드래그, 가운데 클릭이 추가됩니다. Foldboard 앱에서 한 번만 구입하세요.', proBuy: 'Foldboard Pro 잠금 해제', proThanks: 'Foldboard Pro가 잠금 해제되었습니다. 감사합니다!', proOff: '테스트 버전: Pro 없이 작동', padSize: '트랙패드 크기', pointerSize: '포인터 크기', pointerColor: '포인터 색상', searchEngine: '검색 엔진', ownKeyboard: '전체 너비 키보드', on: '트랙패드 켜기', off: '트랙패드 숨기기', touch: '터치', cursor: '포인터 속도', scroll: '스크롤 속도', natural: '자연스러운 스크롤', momentum: '빠르게 쓸어넘긴 후 계속 이동', pinch: '핀치하여 확대/축소', dbl: '이중 클릭 간격', long: '길게 누르기(오른쪽 클릭)', pad: '트랙패드', stay: '페이지를 이동해도 열어 두기', effects: '손가락 아래의 빛', haptics: '햅틱 피드백', wide: '전체 너비 · 전면 디스플레이', wideSite: '… 이 사이트에서', beta: '베타', reset: '기본값으로 복원', foldTip: '접으면 저절로 열리고 아래 화면 크기에 맞추려면: 설정 › 앱 › Safari › 고급 › Feature Flags에서 Device Posture API와 Viewport Segments API를 켜세요.', cant: '이 페이지에서는 Foldpad를 실행할 수 없습니다.' },
  'zh-Hans': { forDevice: '适用于 iPhone Duo', title: '你的*触控板*。', proTitle: 'Pro 一次购买，补全*其余功能*。', proLine: 'iPhone Duo 外屏全宽显示：网页占满整个屏幕，一直延伸到 Safari 按钮下方。另有触控板中的标签页与搜索、全宽键盘、精细设置、指针大小与颜色、拖移和中键单击。在 Foldboard App 中一次购买即可。', proBuy: '解锁 Foldboard Pro', proThanks: 'Foldboard Pro 已解锁。谢谢！', proOff: '测试版：按未购买 Pro 运行', padSize: '触控板大小', pointerSize: '指针大小', pointerColor: '指针颜色', searchEngine: '搜索引擎', ownKeyboard: '全宽键盘', on: '打开触控板', off: '隐藏触控板', touch: '触控', cursor: '指针速度', scroll: '滚动速度', natural: '自然滚动', momentum: '快速轻扫后继续滑动', pinch: '双指捏合缩放', dbl: '连按间隔', long: '长按（右键）', pad: '触控板', stay: '切换页面时保持打开', effects: '手指下的光', haptics: '触感反馈', wide: '全宽 · 外屏', wideSite: '…在此网站', beta: '测试版', reset: '恢复默认设置', foldTip: '要在折叠时自动打开并与下方屏幕大小一致：设置 › App › Safari 浏览器 › 高级 › Feature Flags，打开 Device Posture API 和 Viewport Segments API。', cant: 'Foldpad 无法在此页面上运行。' },
  'zh-Hant': { forDevice: '適用於 iPhone Duo', title: '你的*觸控式軌跡板*。', proTitle: 'Pro 一次購買，補齊*其餘功能*。', proLine: 'iPhone Duo 外螢幕全寬顯示：網頁佔滿整個螢幕，一直延伸到 Safari 按鈕下方。另有觸控式軌跡板中的分頁與搜尋、全寬鍵盤、精細設定、指標大小與顏色、拖移和中鍵按一下。在 Foldboard App 中購買一次即可。', proBuy: '解鎖 Foldboard Pro', proThanks: 'Foldboard Pro 已解鎖。謝謝！', proOff: '測試版：以未購買 Pro 的方式運作', padSize: '觸控式軌跡板大小', pointerSize: '指標大小', pointerColor: '指標顏色', searchEngine: '搜尋引擎', ownKeyboard: '全寬鍵盤', on: '開啟觸控式軌跡板', off: '隱藏觸控式軌跡板', touch: '觸控', cursor: '指標速度', scroll: '捲動速度', natural: '自然捲動', momentum: '快速滑動後繼續滑行', pinch: '雙指開合縮放', dbl: '按兩下間隔', long: '長按（右鍵）', pad: '觸控式軌跡板', stay: '切換頁面時保持開啟', effects: '手指下的光', haptics: '觸覺回饋', wide: '全寬 · 外螢幕', wideSite: '…在此網站', beta: 'Beta 版', reset: '回復預設值', foldTip: '若要在摺疊時自動開啟並與下方螢幕大小一致：設定 › App › Safari › 進階 › Feature Flags，開啟 Device Posture API 與 Viewport Segments API。', cant: 'Foldpad 無法在此頁面上執行。' },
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
// Headlines in serif, as on the site: the *words between stars* in italics.
function setLine(el, text) {
  el.textContent = '';
  text.split('*').forEach((part, i) => {
    if (!part) return;
    if (i % 2) { const em = document.createElement('em'); em.textContent = part; el.appendChild(em); }
    else el.appendChild(document.createTextNode(part));
  });
}
setLine($('title'), t('title'));
setLine($('proTitle'), t('proTitle'));

// Same defaults as the pad (foldpad.js, PREF_DEFAULTS).
const DEFAULTS = { speed: 1.5, scrollRate: 0.6, naturalScroll: true, momentum: true, pinchZoom: true, doubleClickMs: 300, longPressMs: 450, effects: true, stayOpen: true, ownKeyboard: true, cursorSize: 1, cursorColor: 'blue', searchEngine: 'google', padSize: 1 };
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
  scrollRate: v => `${Number(v).toFixed(1)}×`,
  doubleClickMs: v => `${v} ms`,
  longPressMs: v => `${v} ms`,
  cursorSize: v => `${v}×`,
  padSize: v => `${Math.round(v * 100)} %`,
};

function showPrefs() {
  for (const [k, v] of Object.entries(prefs)) {
    const el = $(k);
    if (!el) continue;
    if (el.classList.contains('swatches')) { for (const b of el.children) b.setAttribute('aria-checked', String(b.dataset.c === v)); continue; }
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
  if (el.classList.contains('swatches')) {
    for (const b of el.children) { b.setAttribute('role', 'radio'); b.onclick = () => { if (!pro) return; prefs[k] = b.dataset.c; showPrefs(); savePrefs(); }; }
  } else if (el.localName === 'select') {
    el.onchange = () => { prefs[k] = el.value; savePrefs(); };
  } else if (el.type === 'checkbox') {
    el.onchange = () => { prefs[k] = el.checked; savePrefs(); };
  } else {
    // The value shows while sliding; the pad takes it when the finger lets go (and as it slides, for the speeds).
    el.oninput = () => { prefs[k] = Number(el.value); if (SHOW[k]) $(k + 'Val').textContent = SHOW[k](prefs[k]); if (/speed|scrollRate|padSize/i.test(k)) savePrefs(); };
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
    const state = await send({ type: 'status' });
    render(state);
    // Safari tells pages about the fold only with two of its feature flags on: without them the pad does not open by
    // itself and guesses the height of the lower screen.
    note.textContent = state && state.foldApi === false ? t('foldTip') : '';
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
  wideSiteRow.style.display = state.on && wideSite && pro ? 'flex' : 'none';
}

async function saveWide() {
  const key = 'wide:off:' + wideSite;
  await storeSet({ wide: wideInput.checked });
  if (wideSite) {
    if (wideSiteInput.checked) await call(store.remove.bind(store), key);
    else await storeSet({ [key]: true });
  }
  try { renderWide(await send({ type: 'wide-settings' })); } catch { wideSiteRow.style.display = wideInput.checked && wideSite && pro ? 'flex' : 'none'; }
}
wideInput.onchange = saveWide;
wideSiteInput.onchange = saveWide;
(async () => {
  try { renderWide(await send({ type: 'wide-state' })); }
  catch { try { const v = await storeGet('wide'); wideInput.checked = !(v && v.wide === false); } catch {} }
})();

// ── Foldpad Pro ───────────────────────────────────────────────────────────
// Bought in the Foldpad app. The background script asks the app and keeps the answer in storage (see background.js).
// Without it, the rows of Pro are shown, greyed, with a tag; touching one points at the card that unlocks them.
const proCard = $('proCard');
const proBuy = $('proBuy');
const proOffInput = $('proOff');
let pro = false;
proBuy.textContent = t('proBuy');
for (const label of document.querySelectorAll('.row.pro > label')) {
  const tag = document.createElement('span');
  tag.className = 'tag'; tag.textContent = 'PRO';
  label.appendChild(tag);
}
for (const row of document.querySelectorAll('.row.pro')) {
  row.addEventListener('click', (e) => {
    if (pro) return;
    e.preventDefault();
    proCard.classList.add('flash');
    proCard.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    setTimeout(() => proCard.classList.remove('flash'), 800);
  }, true);
}

function renderPro(v) {
  if (!v) return;
  pro = v.pro === true;
  document.body.classList.toggle('pro', pro);
  document.body.classList.toggle('test', v.test === true);
  proOffInput.checked = v.off === true;
  proBuy.textContent = t('proBuy') + (v.price ? ` · ${v.price}` : '');
  for (const el of document.querySelectorAll('.row.pro input, .row.pro select, .row.pro .swatches button')) el.disabled = !pro;
  if (!pro) wideSiteRow.style.display = 'none';
  else if (wideInput.checked && wideSite) wideSiteRow.style.display = 'flex';
}

const askPro = () => call(api.runtime.sendMessage.bind(api.runtime), { type: 'pro?', force: true });

// The purchase is made in the app: Safari offers to open it on its Foldpad Pro card.
proBuy.onclick = async () => {
  const url = 'foldboard://pro';
  try { const tab = await activeTab(); await call(api.tabs.update.bind(api.tabs), tab.id, { url }); }
  catch { try { await call(api.tabs.create.bind(api.tabs), { url }); } catch { location.href = url; } }
  window.close();
};

proOffInput.onchange = async () => {
  try { await storeSet({ proOff: proOffInput.checked }); renderPro(await askPro()); } catch {}
};

(async () => {
  try {
    const v = await storeGet(['pro', 'proTest', 'proPrice', 'proOff']);
    renderPro({ pro: v.pro === true, test: v.proTest === true, price: v.proPrice || '', off: v.proOff === true });
  } catch { renderPro({ pro: false }); }
  try { renderPro(await askPro()); } catch {}
})();

refresh();
