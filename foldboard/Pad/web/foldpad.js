/* Foldpad — virtual touchpad for foldable iPhone (iPhone Duo, clamshell, horizontal hinge)
 * When half-folded: top half = web page with cursor, bottom half = frosted trackpad.
 * Exposes window.__foldpad = { enable(), disable(), toggle(), isEnabled() }.
 * Idempotent: re-running the script toggles instead of double-injecting.
 */
(() => {
  'use strict';

  // ── Idempotent guard ──────────────────────────────────────────────────────
  if (window.__foldpad) {
    window.__foldpad.toggle();
    return;
  }

  // ── Configuration & State ─────────────────────────────────────────────────
  const CONFIG = {
    panelHeightRatio: 0.45,
    panelMinHeight: 180,
    topBarHeight: 52,
    cursorSize: 22,
    dotSpacing: 15,
    dotBaseRadius: 0.85,
    dotBaseAlpha: 0.5,
    sigma: 50,
    lensMaxDisplacement: 7,
    reducedMotion: false,
    speedDefault: 1.5,
    speedSteps: [1, 1.5, 2, 3],
    tapMaxMs: 200,
    tapMaxPx: 8,
    doubleTapWindowMs: 300,
    doubleTapMaxPx: 30,
    longPressMs: 450,
    longPressMaxPx: 8,
    threeFingerHoldMs: 250,
    swipeThresholdPx: 60,
    edgeSwipeThresholdPx: 80,
    edgeStartZonePx: 24,
    pinchThresholdRatio: 0.08,
    rotateThresholdDeg: 15,
    scrollLockThresholdPx: 12,
    scrollLockRatio: 2,
    edgeScrollZonePx: 30,
    edgeScrollMaxPxPerFrame: 12,
    // The glide after a flick, timed in milliseconds (the same at 60 and 120 frames a second): the speed falls by
    // e every momentumTauMs, so the page travels speed × momentumTauMs after the fingers leave (iOS: about 500).
    momentumTauMs: 250,
    momentumMaxSpeed: 2.5,        // px per ms
    momentumMinSpeed: 0.12,       // px per ms: slower than this on release, no glide
    momentumStopSpeed: 0.02,      // px per ms: the glide ends here
    // Fingers that stopped before leaving the glass mean "stay here": no glide if the last movement is older than this.
    momentumStaleMs: 60,
    accelCap: 3,
    accelFactor: 0.8,
    zoomMin: 0.5,
    zoomMax: 3,
    zoomStep: 0.6,
    smartZoomLevel: 1.6,
    doubleTap2FingerWindowMs: 350,
    hintDurationMs: 700,
  };

  // Gesture configuration object - exposed for user tweaking
  const GESTURES = {
    // 1-finger gestures
    tap: { maxDuration: 250, maxDistance: 8 },
    doubleTap: { windowMs: 300, maxDistance: 30 },
    tripleTap: { windowMs: 300, maxDistance: 30 },
    longPress: { minDuration: 450, maxDistance: 8 },
    dragTapHold: { windowMs: 350, maxDistance: 120 },

    // 2-finger gestures
    twoFingerTap: { maxDuration: 300, maxDistance: 10 },
    twoFingerDoubleTap: { windowMs: 350, maxDistance: 30 },
    scroll: { lockThresholdPx: 12, lockRatio: 2 },
    // A pinch needs the gap between the fingers to change by this much, and more than the pair has travelled.
    // With one finger still, the gap must change more: a finger that lands or starts a little late is not a pinch.
    pinch: { minSpreadPx: 18, oneFingerSpreadPx: 32 },
    // A rotation must be clear: the fingers draw an arc this long and turn this far.
    rotate: { thresholdDeg: 20, minArcPx: 20 },
    edgeSwipe: { startZonePx: 24, triggerDistancePx: 80 },

    // 3-finger gestures
    threeFingerTap: { maxDuration: 200, maxDistance: 8 },
    threeFingerSwipe: { thresholdPx: 60 },
    // A finger lying still on the glass this long before another lands rests (a thumb holding the phone): it takes
    // no part in the gesture, as on a laptop's trackpad.
    rest: { minMs: 300 },
    threeFingerDrag: { holdMs: 250 },

    // 4-finger gestures
    fourFingerTap: { maxDuration: 200, maxDistance: 8 },
    fourFingerSwipeDown: { thresholdPx: 60 },

    // Drag behaviors
    drag: {
      edgeScrollZonePx: 30,
      edgeScrollMaxPxPerFrame: 12,
      textSelection: true,
      html5DragAndDrop: true,
    },

    // Zoom
    zoom: { min: 0.5, max: 3, smartZoomLevel: 1.6 },

    // Hints
    hints: { durationMs: 700, enabled: true },
  };

  // Expose GESTURES for external tweaking
  window.__foldpad_gestures_config = GESTURES;

  let state = {
    enabled: false,
    autoEnabled: false,
    speed: CONFIG.speedDefault,
    cursorX: 0,
    cursorY: 0,
    panelHeight: 0,
    panelRect: null,
    cursorElement: null,
    touches: new Map(),
    momentum: { vx: 0, vy: 0, rafId: null, targetEl: null, lastScrollTop: 0, lastScrollLeft: 0 },
    dragMode: false,
    dragElement: null,
    dragStartTarget: null,
    dragStartX: 0,
    dragStartY: 0,
    dragIsTextSelection: false,
    dragIsHtml5Drag: false,
    dragDataTransfer: null,
    dragLastDropTarget: null,
    hoverChain: [],
    lastTap: null,
    tapHistory: [],
    lastTapTime: 0,
    lastTapX: 0,
    lastTapY: 0,
    lastTapDetail: 0,
    tapCount: 0,
    savedPaddingBottom: '',
    host: null,
    shadow: null,
    panel: null,
    topBar: null,
    speedBtn: null,
    keyboardBtn: null,
    backBtn: null,
    forwardBtn: null,
    closeBtn: null,
    hostnamePill: null,
    toggleBtn: null,
    reloadBtn: null,
    resizeHandler: null,
    orientationHandler: null,
    postureHandler: null,
    mediaQueryListeners: [],
    visualViewportHandler: null,
    gesture: null,
    // FX system
    fxCanvas: null,
    fxCtx: null,
    fxWidth: 0,
    fxHeight: 0,
    fxDpr: 1,
    fxResizeObserver: null,
    // Hints
    hintElement: null,
    hintTimeout: null,
    // Zoom
    zoom: 1,
    // Edge swipe indicator
    edgeSwipeIndicator: null,
  };

  // ── Helpers ───────────────────────────────────────────────────────────────
  const $ = (html) => {
    const t = document.createElement('template');
    t.innerHTML = html.trim();
    return t.content.firstElementChild;
  };

  const clamp = (v, min, max) => Math.max(min, Math.min(max, v));

  // ── Settings ──────────────────────────────────────────────────────────────
  // The person's own touch settings. One set for every site: they live in the extension's storage (and in
  // localStorage where the script runs without the extension: userscript, bookmarklet). The popup writes them,
  // every open page follows at once.
  const PREF_DEFAULTS = {
    speed: CONFIG.speedDefault, // cursor speed
    // Two-finger scrolling, × the movement of the fingers. At 1 the page ran as far as the fingers, which felt far too
    // fast on a trackpad below the page; the old setting (scrollSpeed, 1 for nearly everyone) is set aside.
    scrollRate: 0.6,
    naturalScroll: true,        // the content follows the fingers, as on iPhone and Mac
    momentum: true,             // the page glides on after a flick
    pinchZoom: true,            // two fingers apart / together zoom the page
    doubleClickMs: 300,         // time allowed between the taps of a double click
    longPressMs: 450,           // hold that makes a right click, or picks up for a drag
    effects: true,              // the dots light up under the finger
    stayOpen: true,             // the pad stays open from one page to the next
    ownKeyboard: true,          // a text field brings the full-width Foldpad keyboard instead of the iOS one
    cursorSize: 1,              // × the size of the pointer
    cursorColor: 'blue',        // the colour of the pointer (CURSOR_COLORS)
    searchEngine: 'google',     // where the pad's address field searches (SEARCH)
    padSize: 1,                 // × the height of the pad (folded: the lower screen)
  };
  const PREF_RANGES = { speed: [0.5, 4], scrollRate: [0.2, 3], doubleClickMs: [180, 800], longPressMs: [250, 1200], cursorSize: [0.75, 2], padSize: [0.6, 1.6] };
  // The pointer: its fill and its outline.
  const CURSOR_COLORS = { blue: ['#0a84ff', '#ffffff'], white: ['#ffffff', '#1c1c1e'], black: ['#1c1c1e', '#ffffff'], orange: ['#ff9f0a', '#ffffff'], pink: ['#ff375f', '#ffffff'], green: ['#30d158', '#ffffff'] };
  const SEARCH = {
    google: 'https://www.google.com/search?q=%s', duckduckgo: 'https://duckduckgo.com/?q=%s', bing: 'https://www.bing.com/search?q=%s',
    ecosia: 'https://www.ecosia.org/search?q=%s', qwant: 'https://www.qwant.com/?q=%s',
  };
  const PREF_CHOICES = { cursorColor: Object.keys(CURSOR_COLORS), searchEngine: Object.keys(SEARCH) };
  // Foldboard Pro. The pad is free; one purchase in the Foldpad app adds the full-width keyboard, the fine settings
  // below and the advanced gestures (dragging, three-finger drag, middle click). The extension's background script
  // asks the app and keeps the answer in the extension's storage, under `pro`. Without Pro these settings work as
  // on a new install, whatever was chosen; the choices are kept for the day Pro comes.
  const PRO_PREFS = { naturalScroll: true, momentum: true, doubleClickMs: 300, longPressMs: 450, ownKeyboard: false, cursorSize: 1, cursorColor: 'blue', searchEngine: 'google' };
  const isPro = () => state.pro === true || globalThis.__foldpadForcePro === true;
  const chosen = { ...PREF_DEFAULTS }; // what the person chose
  const prefs = { ...PREF_DEFAULTS };  // what the pad does: the choices, less what needs Pro
  const extApi = globalThis.browser ?? globalThis.chrome;
  const extStore = (() => { try { return extApi?.storage?.local || null; } catch { return null; } })();

  /** Takes in a set of settings (from storage, the popup or the pad itself), checked one by one. */
  function takePrefs(v) {
    if (!v || typeof v !== 'object') return false;
    let changed = false;
    for (const k of Object.keys(PREF_DEFAULTS)) {
      if (!(k in v)) continue;
      let x = v[k];
      if (typeof PREF_DEFAULTS[k] === 'boolean') { if (typeof x !== 'boolean') continue; }
      else if (PREF_CHOICES[k]) { if (!PREF_CHOICES[k].includes(x)) continue; }
      else { x = Number(x); if (!Number.isFinite(x)) continue; const r = PREF_RANGES[k]; if (r) x = clamp(x, r[0], r[1]); }
      if (chosen[k] !== x) { chosen[k] = x; changed = true; }
    }
    if (changed) applyPrefs();
    return changed;
  }

  /** Pro bought (or not): from the extension's storage. */
  function takePro(v) {
    const on = v === true;
    if (state.pro === on) return;
    state.pro = on;
    applyPrefs();
  }

  function applyPrefs() {
    Object.assign(prefs, chosen, isPro() ? null : PRO_PREFS);
    GESTURES.doubleTap.windowMs = GESTURES.tripleTap.windowMs = prefs.doubleClickMs;
    GESTURES.dragTapHold.windowMs = Math.max(prefs.doubleClickMs + 50, 350);
    GESTURES.longPress.minDuration = prefs.longPressMs;
    state.speed = prefs.speed;
    if (state.speedBtn) updateSpeedButton();
    if (state.shadow) {
      fx.effects(prefs.effects);
      paintCursor();
      if (!prefs.ownKeyboard) { kbdHide(); restoreInputModes(null); }
      if (state.enabled && !state.resizing) updatePanelGeometry(false);
    }
  }

  function savePrefs(patch) {
    if (!takePrefs(patch)) return;
    try { localStorage.setItem('foldpad:prefs', JSON.stringify(chosen)); } catch {}
    try { extStore?.set({ prefs: { ...chosen } }); } catch {}
  }

  // Before the extension's storage answers, the last settings seen on this site (or the old per-site speed).
  try {
    const kept = JSON.parse(localStorage.getItem('foldpad:prefs') || 'null');
    if (kept) takePrefs(kept);
    else { const s = parseFloat(localStorage.getItem('foldpad:speed')); if (s) takePrefs({ speed: s }); }
  } catch {}
  applyPrefs();

  const getSpeed = () => prefs.speed;
  const setSpeed = (v) => savePrefs({ speed: v });

  const cycleSpeed = () => {
    const idx = CONFIG.speedSteps.indexOf(state.speed);
    const next = CONFIG.speedSteps[(idx + 1) % CONFIG.speedSteps.length];
    setSpeed(next);
  };

  // ── SVG Icons ─────────────────────────────────────────────────────────────
  const Icons = {
    chevronLeft: `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 16L6 9L11 2"/></svg>`,
    chevronRight: `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 16L12 9L7 2"/></svg>`,
    lock: `<svg width="13" height="13" viewBox="0 0 13 13" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="5.5" width="8" height="6" rx="1.5"/><path d="M6.5 5.5V3.5C6.5 2.1 7.6 1 9 1H9C10.4 1 11.5 2.1 11.5 3.5V5.5"/></svg>`,
    reload: `<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/></svg>`,
    keyboard: `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="1" y="4" width="16" height="12" rx="2"/><path d="M3 10h12M3 14h12M7 6h4"/></svg>`,
    close: `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" y1="4" x2="14" y2="14"/><line x1="14" y1="4" x2="4" y2="14"/></svg>`,
    tabs: `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"><rect x="2" y="5.5" width="10.5" height="10.5" rx="2.5"/><path d="M5.5 2.5h7.5a2.5 2.5 0 0 1 2.5 2.5v7.5"/></svg>`,
    plus: `<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M8 2.5v11M2.5 8h11"/></svg>`,
    toggle: `<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="18" height="10" rx="3"/><line x1="4" y1="11" x2="18" y2="11"/></svg>`,
    cursor: `<svg width="22" height="22" viewBox="0 0 22 22"><path d="M1 1 L1 17 L5.5 12.8 L8.6 20 L11.4 18.8 L8.4 11.8 L14.5 11.8 Z" fill="#0a84ff" stroke="#fff" stroke-width="1.5" stroke-linejoin="round"/></svg>`,
  };

  // ── Shadow DOM & Styles ───────────────────────────────────────────────────
  const styles = `
    :host {
      all: initial;
      position: fixed;
      inset: 0;
      z-index: 2147483647;
      pointer-events: none;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
      -webkit-font-smoothing: antialiased;
    }
    * { box-sizing: border-box; }
    button { font: inherit; }

    /* Panel — frosted glass laid over the page. The page goes on under it: just past the fold it still shows,
       softened, as if the screen ran on; further down it melts into the frost. */
    #panel {
      pointer-events: none;
      position: fixed;
      /* It goes on past the bottom of the page's frame: Safari shows the page down to the very edge of the glass
         (by the home bar), and a strip of page would show under the pad. What is under stays empty. */
      left: 0; right: 0; bottom: calc(-1 * var(--panel-under));
      --panel-under: 60px;
      height: calc(var(--panel-height, 0px) + var(--panel-under));
      padding-bottom: var(--panel-under);
      background: linear-gradient(180deg, rgba(128,128,138,.3) 0%, rgba(128,128,138,.44) 40%, rgba(110,110,120,.62) 100%);
      backdrop-filter: blur(12px) saturate(165%);
      -webkit-backdrop-filter: blur(12px) saturate(165%);
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
      border-top-left-radius: 26px;
      border-top-right-radius: 26px;
      overflow: hidden;
      display: flex;
      flex-direction: column;
      transform: translate3d(0, calc(var(--panel-height, 0px) + var(--panel-under)), 0);
      /* Closed, the panel is not drawn at all (its frosted glass costs the GPU even off screen). */
      visibility: hidden;
      transition: transform .38s cubic-bezier(.2,.9,.25,1.05), opacity .25s, visibility 0s .4s;
      box-shadow:
        inset 0 -60px 80px -40px rgba(0,0,0,.3),
        inset 0 1px 0 rgba(255,255,255,.55),
        0 -1px 0 rgba(255,255,255,.6);
    }
    #panel::before {
      content: '';
      position: absolute; top: 0; left: 0; right: 0; height: 1px;
      background: rgba(255,255,255,.6);
      pointer-events: none;
    }
    #panel.visible { pointer-events: auto; transform: translate3d(0, 0, 0); opacity: 1; visibility: visible; transition-delay: 0s; }
    #panel.instant, #panel.resizing { transition: none !important; }
    /* The grip: drag it up or down to make the pad taller or shorter. */
    #grip {
      position: absolute; top: 0; left: 50%; width: 76px; height: 16px; margin-left: -38px; z-index: 3;
      pointer-events: auto; touch-action: none; cursor: ns-resize;
    }
    #grip::after {
      content: ''; position: absolute; top: 4px; left: 50%; width: 36px; height: 4px; margin-left: -18px;
      border-radius: 2px; background: rgba(60,60,67,.38);
    }
    #panel.resizing #grip::after { background: #0a84ff; }
    @media (prefers-color-scheme: dark) { #grip::after { background: rgba(235,235,245,.35); } }

    @media (prefers-color-scheme: dark) {
      #panel {
        background: linear-gradient(180deg, rgba(38,38,44,.12) 0%, rgba(38,38,44,.38) 40%, rgba(30,30,36,.62) 100%);
        box-shadow:
          inset 0 -60px 80px -40px rgba(0,0,0,.5),
          inset 0 1px 0 rgba(255,255,255,.12),
          0 -1px 0 rgba(255,255,255,.15);
      }
      #panel::before { background: rgba(255,255,255,.15); }
    }

    @media (prefers-reduced-motion: reduce) {
      #panel { transition: transform .25s ease-in, opacity .2s, visibility 0s .3s; }
    }

    /* Top Bar — liquid glass capsules */
    #topbar {
      height: ${CONFIG.topBarHeight}px;
      display: flex;
      align-items: center;
      gap: 8px;
      padding: 8px 10px;
      user-select: none;
      -webkit-user-select: none;
    }

    .glass {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      background: rgba(255,255,255,.42);
      /* No blur of its own: the panel under it is already frosted glass, a second blur would only cost. */
      border-radius: 999px;
      box-shadow:
        inset 0 1px 0 rgba(255,255,255,.85),
        inset 0 -1px 0 rgba(0,0,0,.06),
        0 4px 14px rgba(0,0,0,.12);
      color: #1c1c1e;
      height: 36px;
    }
    .glass:focus-visible { outline: 2px solid #0a84ff; outline-offset: 2px; }

    @media (prefers-color-scheme: dark) {
      .glass {
        background: rgba(70,70,78,.45);
        color: #f2f2f7;
        box-shadow:
          inset 0 1px 0 rgba(255,255,255,.25),
          inset 0 -1px 0 rgba(0,0,0,.25),
          0 4px 14px rgba(0,0,0,.35);
      }
    }

    /* Capsule 1: Back/Forward */
    .nav-capsule { gap: 2px; padding: 0 6px; }
    .nav-btn {
      width: 34px; height: 36px;
      display: flex; align-items: center; justify-content: center;
      border: none; background: transparent; color: inherit;
      border-radius: 999px; cursor: pointer;
      -webkit-tap-highlight-color: transparent;
    }
    .nav-btn:active { background: rgba(0,0,0,.08); }
    @media (prefers-color-scheme: dark) { .nav-btn:active { background: rgba(255,255,255,.12); } }

    /* Capsule 2: URL */
    .url-capsule { flex: 1; gap: 6px; padding: 0 12px; min-width: 0; }
    .url-lock { flex-shrink: 0; display: flex; align-items: center; }
    .url-host { flex: 1; font-size: 13.5px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .url-reload { width: 34px; height: 36px; display: flex; align-items: center; justify-content: center;
      border: none; background: transparent; color: inherit; border-radius: 999px; cursor: pointer;
      -webkit-tap-highlight-color: transparent; }
    .url-reload:active { background: rgba(0,0,0,.08); }
    @media (prefers-color-scheme: dark) { .url-reload:active { background: rgba(255,255,255,.12); } }

    /* Capsule 3: Keyboard / Speed */
    .tools-capsule { gap: 2px; padding: 0 6px; }
    .tool-btn {
      width: 34px; height: 36px;
      display: flex; align-items: center; justify-content: center;
      border: none; background: transparent; color: inherit;
      border-radius: 999px; cursor: pointer; font-size: 13.5px; font-weight: 500;
      -webkit-tap-highlight-color: transparent;
    }
    .tool-btn:active { background: rgba(0,0,0,.08); }
    @media (prefers-color-scheme: dark) { .tool-btn:active { background: rgba(255,255,255,.12); } }

    /* Capsule 4: Close */
    .close-capsule { padding: 0 6px; }
    .close-btn {
      width: 34px; height: 36px;
      display: flex; align-items: center; justify-content: center;
      border: none; background: transparent; color: inherit;
      border-radius: 999px; cursor: pointer;
      -webkit-tap-highlight-color: transparent;
    }
    .close-btn:active { background: rgba(0,0,0,.08); }
    @media (prefers-color-scheme: dark) { .close-btn:active { background: rgba(255,255,255,.12); } }

    /* Trackpad area */
    #trackpad {
      flex: 1; position: relative; overflow: hidden;
      touch-action: none;
      -webkit-touch-callout: none;
      -webkit-user-select: none;
      user-select: none;
    }
    #fx-canvas {
      position: absolute; inset: 0; width: 100%; height: 100%;
      display: block;
    }
    /* The invisible label of a native switch, laid over the pad: a tap on it flips the switch, which ticks (see
       Haptics). The switch itself stays out of the finger's way, whole and drawn (invisible), never clipped. */
    #tick, #kbd .kbtick {
      position: absolute; inset: 0; z-index: 2; display: block;
      margin: 0; padding: 0; background: transparent;
      touch-action: none; -webkit-tap-highlight-color: transparent;
      -webkit-touch-callout: none; -webkit-user-select: none; user-select: none;
    }
    #tick input, #kbd .kbtick input {
      position: absolute; left: 0; top: 0; margin: 0; opacity: 0; pointer-events: none;
      -webkit-appearance: auto; appearance: auto;
    }
    #trackpad:not(.ticks) #tick { display: none; }
    /* Parked: a touch that has become a movement, or lasts too long for a tap, must not tick. */
    #tick.parked { transform: translateX(10000px); }

    /* Cursor */
    #cursor {
      pointer-events: none; position: fixed; z-index: 2147483647;
      width: ${CONFIG.cursorSize}px; height: ${CONFIG.cursorSize}px;
      left: 0; top: 0;
      transform: translate3d(0, 0, 0);
      will-change: transform;
    }
    #cursor svg { display: block; transition: transform 90ms ease-out; filter: drop-shadow(0 1px 2px rgba(0,0,0,.35)); }
    #cursor.pointer svg { transform: scale(1.15); }
    #cursor.clicking svg { transition: transform 60ms ease-out; transform: scale(0.85); }

    /* Toggle button (visible when disabled) */
    #toggle-btn {
      pointer-events: auto;
      position: fixed; right: 18px;
      bottom: calc(18px + env(safe-area-inset-bottom, 0px));
      z-index: 2147483648;
      width: 46px; height: 46px; border-radius: 50%;
      background: rgba(255,255,255,.42);
      backdrop-filter: blur(20px) saturate(180%);
      -webkit-backdrop-filter: blur(20px) saturate(180%);
      border: none;
      display: flex; align-items: center; justify-content: center;
      color: #0a84ff;
      box-shadow:
        inset 0 1px 0 rgba(255,255,255,.85),
        inset 0 -1px 0 rgba(0,0,0,.06),
        0 4px 14px rgba(0,0,0,.12);
      cursor: pointer; transition: opacity .25s ease;
      -webkit-tap-highlight-color: transparent;
    }
    #toggle-btn:active { background: rgba(0,0,0,.1); transform: scale(0.96); }
    @media (prefers-color-scheme: dark) {
      #toggle-btn {
        background: rgba(70,70,78,.45);
        color: #0a84ff;
        box-shadow:
          inset 0 1px 0 rgba(255,255,255,.25),
          inset 0 -1px 0 rgba(0,0,0,.25),
          0 4px 14px rgba(0,0,0,.35);
      }
      #toggle-btn:active { background: rgba(255,255,255,.12); }
    }
    #toggle-btn.hidden { opacity: 0; visibility: hidden; pointer-events: none; transform: scale(0.8); transition: all 0.2s; }
    /* While the page scrolls, Safari slides its bars and a fixed button shakes with them: it steps aside. */
    #toggle-btn.scrolling { opacity: 0; pointer-events: none; transition: opacity .12s; }

    /* Keyboard: in place of the trackpad while a text field is chosen */
    #kbd {
      display: none; position: relative; flex: 1; min-height: 0;
      touch-action: none; -webkit-user-select: none; user-select: none;
      -webkit-touch-callout: none; -webkit-tap-highlight-color: transparent;
    }
    #panel.typing #trackpad { display: none; }

    /* Tabs and search (Foldboard Pro): the tabs of the window in place of the pad, the address field in the bar. */
    #tabs {
      display: none; flex: 1; min-height: 0; overflow-y: auto; pointer-events: auto;
      padding: 2px 10px 14px; overscroll-behavior: contain; touch-action: pan-y; -webkit-overflow-scrolling: touch;
    }
    #panel.tabs:not(.typing) #trackpad { display: none; }
    #panel.tabs:not(.typing) #tabs { display: block; }
    #tabs .tab {
      display: flex; align-items: center; gap: 8px; width: 100%; min-height: 54px; margin: 0 0 6px;
      padding: 5px 5px 5px 16px; border: 0; border-radius: 18px; text-align: left; font: inherit; color: inherit;
      background: rgba(255,255,255,.42); box-shadow: inset 0 1px 0 rgba(255,255,255,.85), 0 2px 8px rgba(0,0,0,.06);
      -webkit-tap-highlight-color: transparent;
    }
    #tabs .tab.current { box-shadow: inset 0 0 0 2px #0a84ff, 0 2px 8px rgba(0,0,0,.06); }
    #tabs .tab:active { background: rgba(255,255,255,.62); }
    #tabs .txt { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px; }
    #tabs .ttl { font-size: 15px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    #tabs .hst { font-size: 12px; opacity: .62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    #tabs .x { flex-shrink: 0; width: 40px; height: 40px; border-radius: 50%; display: flex; align-items: center; justify-content: center; opacity: .7; }
    #tabs .x:active { background: rgba(0,0,0,.08); }
    #tabs .x svg { width: 14px; height: 14px; }
    #tabs .new { justify-content: center; gap: 8px; padding-left: 5px; color: #0a84ff; font-size: 15px; font-weight: 600; }
    @media (prefers-color-scheme: dark) {
      #tabs .tab { background: rgba(70,70,78,.45); color: #f2f2f7; box-shadow: inset 0 1px 0 rgba(255,255,255,.2), 0 2px 8px rgba(0,0,0,.25); }
      #tabs .tab.current { box-shadow: inset 0 0 0 2px #0a84ff; }
      #tabs .tab:active { background: rgba(90,90,98,.6); }
      #tabs .new { color: #5eaeff; }
    }
    #addr, .url-cancel { display: none; }
    #addr {
      flex: 1; min-width: 0; height: 34px; margin: 0; padding: 0 2px; border: 0; outline: none; background: transparent;
      color: inherit; font: 500 16px/1.2 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
      -webkit-appearance: none; appearance: none; pointer-events: auto; -webkit-user-select: text; user-select: text;
    }
    #addr::-webkit-search-cancel-button { -webkit-appearance: none; }
    #addr::placeholder { color: currentColor; opacity: .5; }
    .url-cancel { flex-shrink: 0; height: 34px; padding: 0 4px 0 8px; border: 0; background: none; font: 600 14px -apple-system, system-ui, sans-serif; color: #0a84ff; }
    #panel.addr #addr, #panel.addr .url-cancel { display: block; }
    #panel.addr .url-host, #panel.addr .url-lock, #panel.addr .url-reload { display: none !important; }
    /* Typing an address: the field takes the whole bar, as Safari's does. */
    #panel.addr .nav-capsule, #panel.addr .tools-capsule, #panel.addr .close-capsule { display: none; }
    #panel.tabs .tools-capsule .tool-btn:nth-child(2) { color: #0a84ff; background: rgba(10,132,255,.14); }
    #panel.typing #kbd { display: block; }
    #kbd .rows { position: absolute; inset: 2px 5px calc(8px + env(safe-area-inset-bottom, 0px)); display: flex; flex-direction: column; gap: 9px; }
    #kbd .row { flex: 1 1 0; display: flex; gap: 6px; min-height: 0; }
    #kbd .gap { flex: 0 0 0; }
    #kbd .k {
      flex: 1 1 0; min-width: 0;
      display: flex; align-items: center; justify-content: center;
      border-radius: 8px;
      background: rgba(255,255,255,.92); color: #111;
      font-size: clamp(17px, 5vw, 25px); line-height: 1;
      box-shadow: 0 1px 0 rgba(0,0,0,.28);
    }
    #kbd .k.fn { background: rgba(174,179,190,.92); font-size: 15px; }
    #kbd .k.space { font-size: 14px; color: rgba(0,0,0,.45); }
    #kbd .k.fn.blue { background: #0a84ff; color: #fff; }
    #kbd .k.lit { background: #fff; }
    #kbd .k.on { background: rgba(188,192,200,.96); }
    #kbd .k.fn.on { background: #fff; }
    #kbd .k.fn.blue.on { background: #0864c8; }
    #kbd .pop {
      position: absolute; z-index: 3; display: flex; gap: 2px; padding: 4px;
      border-radius: 11px; background: #fff; pointer-events: none;
      box-shadow: 0 0 0 .5px rgba(0,0,0,.16), 0 8px 24px rgba(0,0,0,.28);
    }
    #kbd .pop span { min-width: 34px; height: 46px; padding: 0 4px; display: flex; align-items: center; justify-content: center; font-size: 25px; color: #111; border-radius: 8px; }
    #kbd .pop span.hot { background: #0a84ff; color: #fff; }
    #kbd:not(.ticks) .kbtick { display: none; }
    .tool-btn.active { color: #0a84ff; background: rgba(10,132,255,.14); }
    @media (prefers-color-scheme: dark) {
      #kbd .k { background: rgba(255,255,255,.24); color: #fff; box-shadow: 0 1px 0 rgba(0,0,0,.55); }
      #kbd .k.fn { background: rgba(255,255,255,.11); }
      #kbd .k.space { color: rgba(255,255,255,.55); }
      #kbd .k.lit { background: rgba(255,255,255,.9); color: #111; }
      #kbd .k.on { background: rgba(255,255,255,.42); }
      #kbd .k.fn.on { background: rgba(255,255,255,.32); }
      #kbd .pop { background: #48484d; }
      #kbd .pop span { color: #fff; }
    }

    /* Context menu */
    #menu {
      display: none;
      position: fixed; z-index: 2147483646;
      pointer-events: auto;
      min-width: 210px; max-width: min(300px, calc(100vw - 16px));
      padding: 5px;
      border-radius: 12px;
      background: rgba(246,246,248,.97);
      color: #1c1c1e;
      font-size: 15px; line-height: 1;
      box-shadow: 0 0 0 .5px rgba(0,0,0,.16), 0 12px 34px rgba(0,0,0,.24);
      user-select: none; -webkit-user-select: none;
      -webkit-tap-highlight-color: transparent;
    }
    #menu.open { display: block; animation: menu-in .12s ease-out; }
    @keyframes menu-in { from { opacity: 0; transform: scale(.97); } }
    .url-capsule.beckon { animation: beckon 1.3s ease-in-out 2; }
    @keyframes beckon { 50% { box-shadow: 0 0 0 2px #0a84ff, 0 0 18px rgba(10,132,255,.55); } }
    #menu .item {
      height: 34px; padding: 0 12px; border-radius: 7px;
      display: flex; align-items: center;
      white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
    }
    #menu .item.hot { background: #0a84ff; color: #fff; }
    #menu .item.off { opacity: .32; }
    #menu .sep { height: 1px; margin: 5px 10px; background: rgba(0,0,0,.1); }
    @media (prefers-color-scheme: dark) {
      #menu { background: rgba(44,44,48,.97); color: #f2f2f7; box-shadow: 0 0 0 .5px rgba(255,255,255,.14), 0 12px 34px rgba(0,0,0,.5); }
      #menu .sep { background: rgba(255,255,255,.12); }
    }

    /* Ripple (for click feedback on cursor) */
    #ripple {
      pointer-events: none; position: fixed; z-index: 2147483646;
      width: 32px; height: 32px; border-radius: 50%;
      background: radial-gradient(circle, rgba(10,132,255,0.4) 0%, transparent 70%);
      left: 0; top: 0;
      transform: translate3d(-50%, -50%, 0) scale(0); opacity: 0;
      transition: transform 0.25s ease-out, opacity 0.25s ease-out;
    }
    #ripple.show { transform: translate3d(-50%, -50%, 0) scale(1); opacity: 1; }
    @media (prefers-reduced-motion: reduce) { #ripple { display: none; } }

    /* Gesture hint label */
    #gesture-hint {
      pointer-events: none;
      position: fixed;
      z-index: 2147483649;
      top: calc(${CONFIG.topBarHeight}px + 12px);
      left: 50%;
      transform: translateX(-50%) translateY(-10px);
      background: rgba(28,28,30,.85);
      backdrop-filter: blur(20px) saturate(180%);
      -webkit-backdrop-filter: blur(20px) saturate(180%);
      color: #fff;
      padding: 6px 16px;
      border-radius: 999px;
      font-size: 13px;
      font-weight: 500;
      white-space: nowrap;
      opacity: 0;
      visibility: hidden;
      transition: opacity 0.2s ease, transform 0.2s ease, visibility 0s .2s;
      box-shadow: 0 4px 16px rgba(0,0,0,.2);
    }
    #gesture-hint.show { opacity: 1; visibility: visible; transition-delay: 0s; transform: translateX(-50%) translateY(0); }
    @media (prefers-color-scheme: dark) {
      #gesture-hint { background: rgba(250,250,255,.9); color: #1c1c1e; }
    }

    /* Edge swipe indicator */
    #edge-swipe-indicator {
      pointer-events: none;
      position: fixed;
      z-index: 2147483649;
      top: 0; bottom: 0;
      width: 40px;
      display: flex;
      align-items: center;
      justify-content: center;
      opacity: 0;
      transition: opacity 0.15s ease;
    }
    #edge-swipe-indicator.left { left: 0; }
    #edge-swipe-indicator.right { right: 0; }
    #edge-swipe-indicator.show { opacity: 1; }
    #edge-swipe-indicator svg { width: 28px; height: 28px; color: rgba(10,132,255,0.9); filter: drop-shadow(0 2px 8px rgba(0,0,0,.3)); }
  `;

  // ── Build Shadow DOM ──────────────────────────────────────────────────────
  function buildShadow() {
    state.host = document.createElement('foldpad-host');
    state.host.setAttribute('data-app', 'foldboard');
    state.host.style.cssText = 'all:initial;position:fixed;inset:0;z-index:2147483647;pointer-events:none;font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif;';
    state.shadow = state.host.attachShadow({ mode: 'closed' });

    const styleEl = document.createElement('style');
    styleEl.textContent = styles;
    state.shadow.appendChild(styleEl);

    // Panel
    state.panel = document.createElement('div');
    state.panel.id = 'panel';
    state.panel.style.setProperty('--panel-height', '0px');

    // Top bar
    state.topBar = document.createElement('div');
    state.topBar.id = 'topbar';

    // Capsule 1: Back/Forward
    const navCapsule = document.createElement('div');
    navCapsule.className = 'glass nav-capsule';
    state.backBtn = $(`<button class="nav-btn" title="${t('back')}" aria-label="${t('back')}">` + Icons.chevronLeft + '</button>');
    state.forwardBtn = $(`<button class="nav-btn" title="${t('forward')}" aria-label="${t('forward')}">` + Icons.chevronRight + '</button>');
    navCapsule.append(state.backBtn, state.forwardBtn);

    // Capsule 2: URL
    const urlCapsule = document.createElement('div');
    urlCapsule.className = 'glass url-capsule';
    const lockIcon = document.createElement('span');
    lockIcon.className = 'url-lock';
    lockIcon.innerHTML = Icons.lock;
    lockIcon.style.display = location.protocol === 'https:' ? 'flex' : 'none';
    state.hostnamePill = document.createElement('span');
    state.hostnamePill.className = 'url-host';
    state.hostnamePill.textContent = location.hostname || 'about:blank';
    state.reloadBtn = $(`<button class="url-reload" title="${t('reload')}" aria-label="${t('reload')}">` + Icons.reload + '</button>');
    // Foldboard Pro: the address field of the pad (Safari's own bar is out of reach), shown in place of the address.
    state.addrField = document.createElement('input');
    Object.assign(state.addrField, { type: 'search', id: 'addr', autocomplete: 'off', spellcheck: false, placeholder: t('searchOrAddress') });
    state.addrField.setAttribute('autocapitalize', 'off'); state.addrField.setAttribute('autocorrect', 'off');
    state.addrField.setAttribute('enterkeyhint', 'go'); state.addrField.setAttribute('aria-label', t('searchOrAddress'));
    state.addrCancel = $(`<button class="url-cancel">${t('cancel')}</button>`);
    urlCapsule.append(lockIcon, state.hostnamePill, state.reloadBtn, state.addrField, state.addrCancel);
    state.urlCapsule = urlCapsule;

    // Capsule 3: Keyboard / Speed
    const toolsCapsule = document.createElement('div');
    toolsCapsule.className = 'glass tools-capsule';
    state.keyboardBtn = $(`<button class="tool-btn" title="${t('keyboard')}" aria-label="${t('showKeyboard')}">` + Icons.keyboard + '</button>');
    state.speedBtn = document.createElement('button');
    state.speedBtn.className = 'tool-btn';
    state.speedBtn.title = t('speed');
    state.speedBtn.setAttribute('aria-label', 'Cursor speed');
    state.tabsBtn = $(`<button class="tool-btn" title="${t('tabs')}" aria-label="${t('tabs')}">` + Icons.tabs + '</button>');
    toolsCapsule.append(state.keyboardBtn, state.tabsBtn, state.speedBtn);

    // Capsule 4: Close
    const closeCapsule = document.createElement('div');
    closeCapsule.className = 'glass close-capsule';
    state.closeBtn = $(`<button class="close-btn" title="${t('close')}" aria-label="${t('closeApp')}">` + Icons.close + '</button>');
    closeCapsule.append(state.closeBtn);

    state.topBar.append(navCapsule, urlCapsule, toolsCapsule, closeCapsule);

    // Trackpad area with canvas
    const trackpad = document.createElement('div');
    trackpad.id = 'trackpad';

    state.fxCanvas = document.createElement('canvas');
    state.fxCanvas.id = 'fx-canvas';
    trackpad.appendChild(state.fxCanvas);

    if (haptics.canTick) {
      const tick = state.tick = makeTick();
      tick.id = 'tick';
      trackpad.appendChild(tick);
      // What the switch does stays inside the pad: the page must not see a click or a change it did not ask for.
      for (const type of ['click', 'mousedown', 'mouseup', 'input', 'change']) trackpad.addEventListener(type, e => e.stopPropagation());
    }
    state.trackpad = trackpad;
    haptics.apply();

    state.panel.append(state.topBar, trackpad);
    gripBuild(state.panel);
    tabsBuild(state.panel, urlCapsule);
    kbdBuild(state.panel);
    // The buttons of the pad are not the page's: their clicks stop at the panel (a page that closes its menus on a
    // click elsewhere must not see one when the keyboard or back button is pressed).
    for (const type of ['click', 'mousedown', 'mouseup']) state.panel.addEventListener(type, e => e.stopPropagation());
    state.shadow.appendChild(state.panel);

    // Cursor
    state.cursorElement = document.createElement('div');
    state.cursorElement.id = 'cursor';
    state.cursorElement.innerHTML = Icons.cursor;
    state.shadow.appendChild(state.cursorElement);
    paintCursor();

    // Ripple
    const ripple = document.createElement('div');
    ripple.id = 'ripple';
    state.shadow.appendChild(ripple);

    // Gesture hint
    const hint = document.createElement('div');
    hint.id = 'gesture-hint';
    state.shadow.appendChild(hint);
    state.hintElement = hint;

    // Edge swipe indicators
    const edgeLeft = document.createElement('div');
    edgeLeft.id = 'edge-swipe-indicator';
    edgeLeft.className = 'left';
    edgeLeft.innerHTML = Icons.chevronLeft;
    state.shadow.appendChild(edgeLeft);

    const edgeRight = document.createElement('div');
    edgeRight.id = 'edge-swipe-indicator';
    edgeRight.className = 'right';
    edgeRight.innerHTML = Icons.chevronRight;
    state.shadow.appendChild(edgeRight);
    state.edgeSwipeIndicator = { left: edgeLeft, right: edgeRight };

    // Toggle button
    state.toggleBtn = document.createElement('div');
    state.toggleBtn.id = 'toggle-btn';
    state.toggleBtn.innerHTML = Icons.toggle;
    state.toggleBtn.title = t('enable');
    state.shadow.appendChild(state.toggleBtn);
    // The round button steps aside while the page scrolls, and comes back once it is still.
    let stillTimer = 0;
    window.addEventListener('scroll', () => {
      if (state.enabled || !state.toggleBtn) return;
      state.toggleBtn.classList.add('scrolling');
      clearTimeout(stillTimer);
      stillTimer = setTimeout(() => state.toggleBtn.classList.remove('scrolling'), 650);
    }, { passive: true, capture: true });

    document.documentElement.appendChild(state.host);

    // Wire events
    state.backBtn.onclick = () => history.back();
    state.forwardBtn.onclick = () => history.forward();
    state.reloadBtn.onclick = () => location.reload();
    state.closeBtn.onclick = () => disable();
    state.keyboardBtn.onclick = kbdToggle;
    state.speedBtn.onclick = cycleSpeed;
    state.tabsBtn.onclick = () => (state.panel.classList.contains('tabs') ? tabsClose() : tabsOpen());
    state.toggleBtn.onclick = toggle;

    trackpad.addEventListener('pointerdown', onPointerDown, { passive: false });
    trackpad.addEventListener('pointermove', onPointerMove, { passive: false });
    trackpad.addEventListener('pointerup', onPointerUp, { passive: false });
    trackpad.addEventListener('pointercancel', onPointerCancel, { passive: false });
    // Every touch, click and pointer event of the pad goes through the shield (see Shield): the page never sees it.
    installShield();
    followTopLayer();
    window.addEventListener('pagehide', () => dropTouches([...state.touches.keys()]));
    document.addEventListener('visibilitychange', () => { if (document.hidden) dropTouches([...state.touches.keys()]); });
    // Prevent browser from handling touches. With the native tick, the touch must reach the switch untouched
    // (cancelling touchstart turns its tracking off): \`touch-action: none\` then keeps the page still by itself.
    const guard = (e) => { if (!haptics.ticking()) e.preventDefault(); };
    trackpad.addEventListener('touchstart', guard, { passive: false });
    trackpad.addEventListener('touchmove', guard, { passive: false });
    trackpad.addEventListener('touchend', guard, { passive: false });
    trackpad.addEventListener('gesturestart', (e) => e.preventDefault(), { passive: false });
    trackpad.addEventListener('gesturechange', (e) => e.preventDefault(), { passive: false });
    trackpad.addEventListener('gestureend', (e) => e.preventDefault(), { passive: false });
    trackpad.addEventListener('contextmenu', (e) => e.preventDefault(), { passive: false });

    // Initialize FX system
    initFX();

    updateSpeedButton();
  }

  // ── Shield ───────────────────────────────────────────────────────────────
  // The pad is not part of the page, as a laptop's trackpad is not part of the window. But its touches are events in
  // the page: a site that closes its menu on a touch elsewhere (pointerdown, touchstart, mousedown, click, often in
  // the capture phase on the document) would close it as soon as the finger lands on the pad, before the cursor
  // could reach the menu. Some sites even stop such events, or lay a layer (a modal dialog, a backdrop) over the
  // whole screen while their menu is open: the pad would go dead.
  // So the pad hears its events first, at the window (shield.js listens there before any script of the page; the
  // bookmarklet listens as soon as it runs), stops them there, and hands a copy to its own elements. A touch that
  // lands on the pad belongs to the pad, whatever the page has laid over it.
  const SHIELD_TYPES = ['pointerdown', 'pointermove', 'pointerup', 'pointercancel', 'pointerover', 'pointerout',
    'pointerenter', 'pointerleave', 'gotpointercapture', 'lostpointercapture', 'touchstart', 'touchmove', 'touchend',
    'touchcancel', 'mousedown', 'mouseup', 'mousemove', 'mouseover', 'mouseout', 'mouseenter', 'mouseleave', 'click',
    'dblclick', 'contextmenu', 'gesturestart', 'gesturechange', 'gestureend', 'keydown', 'keyup', 'keypress', 'input',
    'beforeinput'];
  // Handed to the pad's own elements (the others only stop: nothing inside listens to them).
  const SHIELD_FORWARD = new Set(['pointerdown', 'pointermove', 'pointerup', 'pointercancel', 'touchstart', 'touchmove',
    'touchend', 'touchcancel', 'mousedown', 'mouseup', 'click', 'contextmenu', 'gesturestart', 'gesturechange', 'gestureend',
    'keydown', 'keyup', 'keypress']);
  const shield = { pointers: new Map(), touches: new Map(), lastTouch: null };
  let touchSeq = 0; // counts the pointer events of the pad's touches (see sweepTouches)

  function installShield() {
    let hook = globalThis.__foldpadShield;
    if (!hook) {
      hook = globalThis.__foldpadShield = { handle: null };
      // touchmove stays passive, as in shield.js: never cancelled (the pad has touch-action: none), it never makes the
      // page wait before it scrolls.
      for (const type of SHIELD_TYPES) window.addEventListener(type, (e) => { if (hook.handle) hook.handle(e); }, { capture: true, passive: type === 'touchmove' });
    }
    hook.handle = shieldEvent;
  }

  function shieldEvent(e) {
    const type = e.type;
    if (type === 'touchstart' || type === 'touchend' || type === 'touchcancel') noteLiveTouches(e);
    if (!state.host || !state.shadow) return;
    const fromHost = e.target === state.host;
    // The pad's own clicks on the page (the cursor may stand at the very edge of the pad): never a touch of the pad.
    if (!e.isTrusted && !fromHost) return;
    // Typing in the pad's own field (the address): the page must not take the keys for its shortcuts.
    if (type.startsWith('key') || type === 'input' || type === 'beforeinput') {
      if (!fromHost) return;
      e.stopImmediatePropagation();
      const f = state.shadow.activeElement;
      if (f && SHIELD_FORWARD.has(type)) forwardEvent(e, f);
      return;
    }
    let part = null, covered = false;
    if (type === 'pointerdown' || type === 'touchstart') {
      const p = type === 'touchstart' ? e.changedTouches && e.changedTouches[0] : e;
      if (!p) return;
      if (!fromHost) {
        // Something of the page is over the pad (a layer, a dialog that makes the rest of the page inert): the
        // finger is on the pad all the same.
        if (!onPad(p.clientX, p.clientY)) return;
        covered = true;
      }
      part = partAt(p.clientX, p.clientY, fromHost) || state.panel;
      if (type === 'pointerdown') shield.pointers.set(e.pointerId, part);
      else for (const t of e.changedTouches) shield.touches.set(t.identifier, part);
    } else if (type.startsWith('pointer') || type.endsWith('pointercapture')) {
      part = shield.pointers.get(e.pointerId) || null;
      if (!part && !fromHost) return;
      covered = !fromHost;
      if (type === 'pointerup' || type === 'pointercancel') shield.pointers.delete(e.pointerId);
    } else if (type.startsWith('touch')) {
      for (const t of e.changedTouches || []) part = part || shield.touches.get(t.identifier) || null;
      if (!part && !fromHost) return;
      covered = !fromHost;
      if (type !== 'touchmove') {
        for (const t of e.changedTouches || []) shield.touches.delete(t.identifier);
        const t = e.changedTouches && e.changedTouches[0];
        if (t) shield.lastTouch = { at: performance.now(), x: t.clientX, y: t.clientY };
      }
    } else if (!fromHost) {
      // The mouse events and the click that a browser makes after a touch on the pad, landing on what covers it.
      const lt = shield.lastTouch;
      if (!lt || performance.now() - lt.at > 800 || !('clientX' in e) || Math.hypot(e.clientX - lt.x, e.clientY - lt.y) > 40) return;
      e.stopImmediatePropagation();
      if (e.cancelable) e.preventDefault();
      return;
    }
    e.stopImmediatePropagation();
    // Under something of the page, the touch must not scroll it, zoom it or click it (a cancelled touchstart is
    // enough for the whole touch: touchmove is passive).
    if (covered && e.cancelable && type !== 'touchmove') e.preventDefault();
    if (!SHIELD_FORWARD.has(type)) return;
    if (!part && 'clientX' in e) part = partAt(e.clientX, e.clientY, true);
    // A tap on the pad never takes the focus from the page (the text field being typed in), unless it is on a text
    // field of the pad. Only the mousedown is cancelled: the tap still clicks.
    if (type === 'mousedown' && e.cancelable && !(part && isTypeable(part))) e.preventDefault();
    if (!part) return;
    // The click of the native switch has already flipped it (that is the tick): a copy would flip it back.
    if ((type === 'click' || type.startsWith('mouse')) && (part.localName === 'input' || part.localName === 'label')) return;
    forwardEvent(e, part);
  }

  /** Is (x, y) on the pad, or on the round Foldpad button? */
  function onPad(x, y) {
    const inside = (el) => { if (!el) return false; const r = el.getBoundingClientRect(); return r.width > 0 && x >= r.left && x <= r.right && y >= r.top && y <= r.bottom; };
    if (state.enabled && state.panel.classList.contains('visible') && inside(state.panel)) return true;
    return !state.enabled && !state.toggleBtn.classList.contains('hidden') && inside(state.toggleBtn);
  }

  /** The element of the pad under (x, y): the one the browser would pick if nothing covers it, else by geometry. */
  function partAt(x, y, trustHit) {
    if (trustHit) {
      try {
        const hit = state.shadow.elementFromPoint(x, y);
        if (hit && hit !== state.host && state.shadow.contains(hit)) return hit;
      } catch {}
    }
    let best = null, bestArea = Infinity;
    for (const el of state.shadow.querySelectorAll('button, .item, #kbd, #trackpad, #topbar, #panel, #toggle-btn, #menu')) {
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height || x < r.left || x > r.right || y < r.top || y > r.bottom) continue;
      const cs = getComputedStyle(el);
      if (cs.visibility === 'hidden' || cs.pointerEvents === 'none') continue;
      const area = r.width * r.height;
      if (area < bestArea) { best = el; bestArea = area; }
    }
    return best;
  }

  /** The same event, for the pad's elements only: not composed, it never leaves the pad's shadow root. */
  function forwardEvent(e, part) {
    let copy;
    try {
      const base = { bubbles: e.bubbles, cancelable: e.cancelable, composed: false };
      const mouse = () => ({ ...base, view: e.view, detail: e.detail, screenX: e.screenX, screenY: e.screenY,
        clientX: e.clientX, clientY: e.clientY, ctrlKey: e.ctrlKey, shiftKey: e.shiftKey, altKey: e.altKey,
        metaKey: e.metaKey, button: e.button, buttons: e.buttons });
      if (typeof PointerEvent === 'function' && e instanceof PointerEvent) {
        copy = new PointerEvent(e.type, { ...mouse(), pointerId: e.pointerId, width: e.width, height: e.height,
          pressure: e.pressure, tiltX: e.tiltX, tiltY: e.tiltY, pointerType: e.pointerType, isPrimary: e.isPrimary });
      } else if (e instanceof MouseEvent) {
        copy = new MouseEvent(e.type, mouse());
      } else if (typeof KeyboardEvent === 'function' && e instanceof KeyboardEvent) {
        copy = new KeyboardEvent(e.type, { ...base, key: e.key, code: e.code, location: e.location, repeat: e.repeat,
          isComposing: e.isComposing, ctrlKey: e.ctrlKey, shiftKey: e.shiftKey, altKey: e.altKey, metaKey: e.metaKey });
      } else {
        // Touch and gesture events (Safari cannot build a TouchEvent): a plain event that carries the same fingers.
        copy = new Event(e.type, base);
        for (const k of ['touches', 'targetTouches', 'changedTouches', 'scale', 'rotation', 'clientX', 'clientY'])
          if (k in e) Object.defineProperty(copy, k, { value: e[k] });
      }
    } catch { return; }
    part.dispatchEvent(copy);
    if (copy.defaultPrevented && e.cancelable && e.type !== 'touchmove') e.preventDefault();
  }

  // ── Top layer ────────────────────────────────────────────────────────────
  // A menu or a dialog of the page can open in the browser's top layer (popover, showModal), above everything else,
  // the pad and its cursor included: the cursor would slide under the menu it is meant to choose from. A modal dialog
  // also makes the rest of the page inert, the pad with it, and a popover menu closes itself ("light dismiss") on any
  // touch outside it, which a touch on the pad is.
  // So while such a layer is open, the pad goes inside it, as a popover of its own: in the top layer above it (drawn
  // over the whole screen whatever the layer's own styles), and, for the browser, part of the layer: alive in a modal
  // dialog, and a touch on it is a touch inside the menu, which stays open.
  const layers = { open: [], observer: null, watch: null, styled: false };

  function followTopLayer() {
    if (layers.observer) return;
    document.addEventListener('toggle', (e) => {
      const el = e.target;
      if (!el || el === state.host || !(el instanceof Element)) return;
      if (e.newState === 'open') { if (isLayer(el)) noteLayer(el); } else dropLayer(el);
    }, true);
    // Closing: the pad leaves before the layer disappears, and itself with it.
    document.addEventListener('beforetoggle', (e) => {
      if (e.newState === 'closed' && e.target !== state.host && layers.open.includes(e.target)) dropLayer(e.target);
    }, true);
    // Dialogs: showModal sets "open" at once.
    layers.observer = new MutationObserver((records) => {
      for (const r of records) {
        const el = r.target;
        if (el.localName !== 'dialog') continue;
        if (el.open && isLayer(el)) noteLayer(el); else dropLayer(el);
      }
    });
    layers.observer.observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: ['open'] });
    // While the pad is inside a layer: the page may take the layer out without closing it (a menu unmounted).
    layers.watch = new MutationObserver(() => {
      if (layers.open.some(el => !el.isConnected) || (state.host && !state.host.isConnected)) {
        layers.open = layers.open.filter(el => el.isConnected);
        placePad();
      }
    });
    // Already open when the pad arrives.
    for (const el of document.querySelectorAll('dialog[open], [popover]')) if (isLayer(el)) layers.open.push(el);
    if (layers.open.length) placePad();
  }

  /** A modal dialog, or a popover that closes on a touch elsewhere (a menu, a picker): not a toast or a tooltip. */
  function isLayer(el) {
    try { if (el.matches('dialog:modal')) return true; } catch {}
    try { return el.popover === 'auto' && el.matches(':popover-open'); } catch { return false; }
  }

  function noteLayer(el) {
    layers.open = layers.open.filter(x => x !== el && x.isConnected);
    layers.open.push(el);
    placePad();
  }

  function dropLayer(el) {
    if (!layers.open.includes(el)) return;
    layers.open = layers.open.filter(x => x !== el);
    placePad();
  }

  /** Puts the pad where it is seen and heard: in the topmost open layer of the page, above it, or back at the root. */
  function placePad() {
    const host = state.host;
    if (!host) return;
    const home = layers.open[layers.open.length - 1] || null;
    const root = document.documentElement;
    layers.watch.disconnect();
    lift(false);
    if (!home) {
      if (host.parentNode !== root) root.appendChild(host);
      return;
    }
    layers.watch.observe(root, { subtree: true, childList: true });
    if (host.parentNode !== home) home.appendChild(host);
    lift(true);
  }

  /** The pad as a popover of its own ("manual": it never closes the page's menus, nor is closed by them), shown
   *  last, so above everything else in the top layer. */
  function lift(on) {
    const host = state.host;
    try {
      if (on) {
        if (!layers.styled) {
          // Its backdrop, if the page styles every backdrop: never seen, never in the way.
          const st = document.createElement('style');
          st.textContent = 'foldpad-host::backdrop{display:none!important;pointer-events:none!important}';
          (document.head || document.documentElement).appendChild(st);
          layers.styled = true;
        }
        host.setAttribute('popover', 'manual');
        host.showPopover();
      } else if (host.hasAttribute('popover')) {
        if (host.matches(':popover-open')) host.hidePopover();
        host.removeAttribute('popover');
      }
    } catch {}
  }

  /** Safari sometimes never sends the lift of a finger (a system gesture took the touch, the page went away…).
   *  The touch events say which fingers are really on the glass: any other one is let go. */
  function noteLiveTouches(e) {
    if (!state.touches.size) return;
    // Looked at once the pointer events of this same touch have been handled.
    const live = Array.from(e.touches || [], t => [t.clientX, t.clientY]), at = touchSeq;
    setTimeout(() => sweepTouches(live, at), 0);
  }

  // ── Haptics ──────────────────────────────────────────────────────────────
  // A web page cannot make an iPhone vibrate: Safari has no Vibration API. What it does have is the tick of its
  // native switch control, and (since iOS 26.5) only when a real finger flips it. So the pad lays the invisible
  // label of a switch under the finger: a tap on the label flips the switch and the phone ticks, exactly like a
  // switch in Settings. A touch that turns into a movement parks the label aside, so that sliding stays silent.
  // Nothing of the pad may cancel the tap meanwhile (see quiet): no click, no flip, no tick.
  // Where the Vibration API exists (Android browsers), it marks the clicks instead.
  const haptics = {
    on: (() => { try { return localStorage.getItem('foldpad:haptics') !== '0'; } catch { return true; } })(),
    canVibrate: typeof navigator.vibrate === 'function',
    canTick: (() => {
      if (window.__foldpadForceTick) return true; // tests
      try { if ('switch' in HTMLInputElement.prototype) return true; } catch {}
      const ua = navigator.userAgent || '';
      return navigator.maxTouchPoints > 0 && /AppleWebKit/.test(ua) && !/Chrome|Chromium|Android/.test(ua);
    })(),
    get available() { return this.canTick || this.canVibrate; },
    ticking() { return this.on && this.canTick; },
    apply() {
      if (state.trackpad) state.trackpad.classList.toggle('ticks', this.ticking());
      this.unpark();
    },
    set(on, remember = true) {
      this.on = !!on;
      if (remember) {
        try { localStorage.setItem('foldpad:haptics', this.on ? '1' : '0'); } catch {}
        try { (globalThis.browser ?? globalThis.chrome)?.storage?.local?.set({ haptics: this.on }); } catch {}
      }
      this.apply();
    },
    /** A touch begins: it may tick for as long as it can still be a tap. */
    arm() {
      clearTimeout(this.timer);
      if (state.tick) this.timer = setTimeout(() => this.park(), GESTURES.tap.maxDuration);
    },
    /** The finger has started to move, or has stayed too long to be a tap: no tick for this touch. */
    park() { clearTimeout(this.timer); if (state.tick && !this.parked) { this.parked = true; state.tick.classList.add('parked'); } },
    unpark() { clearTimeout(this.timer); if (state.tick && this.parked) { this.parked = false; state.tick.classList.remove('parked'); } },
    /** Vibration, where the browser has one. On iPhone the tick comes from the switch itself, at the lift of the finger. */
    pulse(kind) {
      if (!this.on || !this.canVibrate) return;
      try { navigator.vibrate(kind === 'right' ? [8, 46, 8] : kind === 'hold' ? 14 : kind === 'drag' ? 10 : 8); } catch {}
    },
  };

  /** <label><input type=checkbox switch></label>: the label takes the finger, the switch ticks. No tabindex: WebKit
   *  would then focus the switch at each tap, and take the focus from the page's text field. */
  function makeTick() {
    const label = document.createElement('label');
    label.setAttribute('aria-hidden', 'true');
    const sw = document.createElement('input');
    sw.type = 'checkbox'; sw.setAttribute('switch', '');
    // Where a browser focuses the switch of a tapped label anyway, the focus goes back where it was.
    sw.addEventListener('focus', (e) => {
      const back = e.relatedTarget;
      sw.blur();
      if (back && typeof back.focus === 'function' && isTypeable(back)) try { back.focus({ preventScroll: true }); } catch {}
    });
    label.appendChild(sw);
    return label;
  }

  /** A pad event that the browser must not act on. Not while the tick is on: on iPhone a cancelled pointer event
   *  cancels the click of the tap, so the switch would never flip (and never tick). `touch-action: none` keeps the
   *  page still all the same. */
  function quiet(e) { if (!haptics.ticking()) e.preventDefault(); }

  // ── FX: the surface of the pad ─────────────────────────────────────────────
  // There is no vibration on the phone, so the surface itself has to answer the finger. It is a sheet of dots
  // that behaves like something physical:
  //   - each dot has a brightness that rises fast and fades slowly (the afterglow is the trail of the finger);
  //   - each dot hangs on a small spring: it is pushed aside by the finger and by waves, and settles with a wobble;
  //   - a touch presses the sheet (a soft ring, a small wave), a click sends a crisp wave through it;
  //   - two fingers grab the sheet: it slides with a scroll (and keeps gliding with the momentum), stretches with
  //     a pinch, turns with a rotation;
  //   - a long press draws a ring that closes around the finger; a drag tints the light blue.
  // Everything is drawn on one canvas; the loop sleeps as soon as the sheet is at rest.
  const FX = {
    sigma: CONFIG.sigma,          // reach of the light around a finger
    rise: 30, fall: 4.6,          // brightness: per-second rates up and down
    lens: CONFIG.lensMaxDisplacement,
    stiffness: 380, damping: 21,  // the spring each dot hangs on (slightly bouncy)
    waveSpeed: 0.46, waveLife: 760, waveBand: 30,
    grabReach: 150,               // how far a pinch or a rotation pulls the sheet
  };
  const fxs = {
    n: 0, cols: 0, rows: 0, x: null, y: null, e: null, ox: null, oy: null, vx: null, vy: null,
    fingers: new Map(), waves: [], last: { x: 0, y: 0 },
    drift: { x: 0, y: 0 }, grab: { s: 1, a: 0, ts: 1, ta: 0, x: 0, y: 0 },
    tint: 0, tintTo: 0, hold: null, shown: 1, sprites: null, time: 0, raf: null,
  };

  function initFX() {
    const canvas = state.fxCanvas;
    state.fxCtx = canvas.getContext('2d', { alpha: true, desynchronized: true });
    const mq = window.matchMedia('(prefers-reduced-motion: reduce)');
    CONFIG.reducedMotion = mq.matches;
    mq.addEventListener?.('change', (e) => { CONFIG.reducedMotion = e.matches; });
    fxs.sprites = [glowSprite(255, 255, 255), glowSprite(120, 184, 255)];
    if (window.ResizeObserver) {
      state.fxResizeObserver = new ResizeObserver(() => resizeFXCanvas());
      state.fxResizeObserver.observe(state.shadow.getElementById('trackpad'));
    } else {
      window.addEventListener('resize', resizeFXCanvas);
      window.visualViewport?.addEventListener('resize', resizeFXCanvas);
    }
    resizeFXCanvas();
  }

  /** A soft round light, drawn once and stamped under every bright dot. */
  function glowSprite(r, g, b) {
    const c = document.createElement('canvas'); c.width = c.height = 64;
    const k = c.getContext('2d'), grad = k.createRadialGradient(32, 32, 0, 32, 32, 32);
    grad.addColorStop(0, `rgba(${r},${g},${b},.9)`); grad.addColorStop(0.25, `rgba(${r},${g},${b},.42)`);
    grad.addColorStop(0.6, `rgba(${r},${g},${b},.1)`); grad.addColorStop(1, `rgba(${r},${g},${b},0)`);
    k.fillStyle = grad; k.fillRect(0, 0, 64, 64);
    return c;
  }

  function resizeFXCanvas() {
    const trackpad = state.shadow.getElementById('trackpad');
    if (!trackpad) return;
    const rect = state.fxRect = trackpad.getBoundingClientRect();
    // Two device pixels per point are plenty for soft dots, and keep the fill rate low on 3× screens.
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    state.fxDpr = dpr;
    state.fxWidth = rect.width;
    state.fxHeight = rect.height;
    const canvas = state.fxCanvas;
    canvas.width = Math.round(rect.width * dpr);
    canvas.height = Math.round(rect.height * dpr);
    canvas.style.width = rect.width + 'px';
    canvas.style.height = rect.height + 'px';
    state.fxCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    rebuildDotGrid();
    drawFX(performance.now(), 0);
  }

  function rebuildDotGrid() {
    const s = CONFIG.dotSpacing, w = state.fxWidth, h = state.fxHeight;
    if (w <= 0 || h <= 0) { fxs.n = 0; return; }
    // One spare column and row on every side: the sheet can slide by a full step without showing its edge.
    const cols = Math.ceil(w / s) + 2, rows = Math.ceil(h / s) + 2, n = cols * rows;
    const x0 = (w - (cols - 2) * s) / 2 - s / 2, y0 = (h - (rows - 2) * s) / 2 - s / 2;
    fxs.cols = cols; fxs.rows = rows; fxs.n = n;
    fxs.x = new Float32Array(n); fxs.y = new Float32Array(n); fxs.e = new Float32Array(n);
    fxs.ox = new Float32Array(n); fxs.oy = new Float32Array(n); fxs.vx = new Float32Array(n); fxs.vy = new Float32Array(n);
    for (let r = 0, i = 0; r < rows; r++) for (let c = 0; c < cols; c++, i++) { fxs.x[i] = x0 + c * s; fxs.y[i] = y0 + r * s; }
  }

  // Convert client coords to trackpad-local CSS pixels
  function clientToTrackpad(clientX, clientY, fresh = false) {
    if (fresh || !state.fxRect) state.fxRect = state.shadow.getElementById('trackpad').getBoundingClientRect();
    return { x: clientX - state.fxRect.left, y: clientY - state.fxRect.top };
  }

  const fxWave = (x, y, strength, kind = 'ring') => {
    if (CONFIG.reducedMotion || !prefs.effects) return;
    fxs.waves.push({ x, y, t: performance.now(), strength, kind });
    if (fxs.waves.length > 12) fxs.waves.shift();
    ensureRenderLoop();
  };

  // Called from the pointer handlers and the gestures.
  const fx = {
    down(id, clientX, clientY) {
      if (!prefs.effects) return;
      const { x, y } = clientToTrackpad(clientX, clientY, true);
      fxs.fingers.set(id, { x, y, sx: x, sy: y, x0: x, y0: y, vx: 0, vy: 0, on: true, power: 0, press: 0, pressV: 9, t: performance.now() });
      fxs.last.x = x; fxs.last.y = y;
      fxWave(x, y, 0.32);                 // the sheet gives a little under the finger
      ensureRenderLoop();
    },
    move(id, clientX, clientY) {
      const f = fxs.fingers.get(id);
      if (!f) return;
      const { x, y } = clientToTrackpad(clientX, clientY);
      f.x = x; f.y = y; fxs.last.x = x; fxs.last.y = y;
      if (fxs.hold && fxs.hold.id === id && Math.hypot(x - f.x0, y - f.y0) > GESTURES.tap.maxDistance) fxs.hold = null;
      ensureRenderLoop();
    },
    up(id) {
      const f = fxs.fingers.get(id);
      if (f) { f.on = false; f.pressV += 5; }
      if (fxs.hold && fxs.hold.id === id) fxs.hold = null;
      if (![...fxs.fingers.values()].some(k => k.on)) { fxs.grab.ts = 1; fxs.grab.ta = 0; }
      ensureRenderLoop();
    },
    /** A click went through: a crisp wave from where the finger was. `kind`: 'click', 'right' or 'middle'. */
    click(kind = 'click') {
      fxWave(fxs.last.x, fxs.last.y, kind === 'click' ? 1 : 0.8);
      if (kind !== 'click') setTimeout(() => fxWave(fxs.last.x, fxs.last.y, 0.55), 90);
    },
    /** A long press is armed: a ring closes around the finger in `ms`. */
    hold(id, ms) { if (!CONFIG.reducedMotion && prefs.effects) fxs.hold = { id, t: performance.now(), ms }; ensureRenderLoop(); },
    holdDone() { fxs.hold = null; fxWave(fxs.last.x, fxs.last.y, 0.9); },
    /** Two fingers slide the sheet (scroll); the momentum keeps calling this. */
    slide(dx, dy) { fxs.drift.x += dx; fxs.drift.y += dy; ensureRenderLoop(); },
    /** Two fingers stretch (pinch) or turn (rotation) the sheet around the point between them. */
    grab(scale, angle, clientX, clientY) {
      const p = clientToTrackpad(clientX, clientY);
      fxs.grab.x = p.x; fxs.grab.y = p.y;
      fxs.grab.ts = Math.max(0.6, Math.min(1.6, scale)); fxs.grab.ta = Math.max(-0.6, Math.min(0.6, angle));
      ensureRenderLoop();
    },
    /** The light turns blue while something is being dragged. */
    tint(on) { fxs.tintTo = on ? 1 : 0; ensureRenderLoop(); },
    /** The pad appears: the dots come up in a wave that runs down from the fold. */
    appear() {
      fxs.shown = CONFIG.reducedMotion ? 1 : 0;
      fxWave(state.fxWidth / 2, 0, 0.7, 'sweep');
      ensureRenderLoop();
    },
    spawnRippleAt(x, y) { fxWave(x, y, 0.9); },
    /** The person turned the lights under the finger on or off (settings). */
    effects(on) {
      if (on) { fxs.still = false; ensureRenderLoop(); return; }
      if (fxs.raf) { cancelAnimationFrame(fxs.raf); fxs.raf = null; }
      paintStill();
    },
    reset() {
      fxs.fingers.clear(); fxs.waves = []; fxs.hold = null; fxs.tint = fxs.tintTo = 0;
      fxs.grab.s = fxs.grab.ts = 1; fxs.grab.a = fxs.grab.ta = 0;
      if (fxs.n) { fxs.e.fill(0); fxs.ox.fill(0); fxs.oy.fill(0); fxs.vx.fill(0); fxs.vy.fill(0); }
    },
  };

  function ensureRenderLoop() {
    if (fxs.raf) return;
    // Effects off: the dots stay as they are, nothing is drawn while the fingers move.
    if (!prefs.effects) { if (!fxs.still) paintStill(); return; }
    fxs.still = false;
    fxs.time = performance.now();
    fxs.raf = requestAnimationFrame(renderFX);
  }

  function paintStill() {
    fx.reset(); fxs.shown = 1; fxs.drift.x = fxs.drift.y = 0; fxs.still = true;
    try { drawFX(performance.now(), 0.016); } catch {}
  }

  function renderFX(now) {
    const dt = Math.min(0.034, Math.max(0.001, (now - fxs.time) / 1000));
    fxs.time = now;
    // Whatever happens while drawing, the loop must be able to start again at the next touch.
    let more = false;
    try { more = drawFX(now, dt); } catch { more = false; }
    fxs.raf = more ? requestAnimationFrame(renderFX) : null;
  }

  /** One frame: moves the sheet, draws it, and says whether anything is still moving. */
  function drawFX(now, dt) {
    const ctx = state.fxCtx, w = state.fxWidth, h = state.fxHeight, n = fxs.n;
    if (!ctx || !n) return false;
    const calm = CONFIG.reducedMotion, space = CONFIG.dotSpacing;
    let moving = false;

    // The fingers: a touch comes on in a breath and leaves in a quarter of a second.
    const fingers = [];
    for (const [id, f] of fxs.fingers) {
      const k = 1 - Math.exp(-dt * 42);
      const px = f.sx, py = f.sy;
      f.sx += (f.x - f.sx) * k; f.sy += (f.y - f.sy) * k;
      if (dt > 0) { f.vx += ((f.sx - px) / dt - f.vx) * 0.3; f.vy += ((f.sy - py) / dt - f.vy) * 0.3; }
      f.power += ((f.on ? 1 : 0) - f.power) * (1 - Math.exp(-dt * (f.on ? 20 : 7.5)));
      // The ring around the finger sits on its own spring: it pops out on contact and lets go on release.
      f.pressV += ((f.on ? 1 : 0) - f.press) * 300 * dt - f.pressV * 15 * dt; f.press += f.pressV * dt;
      if (!f.on && f.power < 0.012) { fxs.fingers.delete(id); continue; }
      fingers.push(f); moving = true;
    }
    const pair = fingers.length === 2 && fingers[0].on && fingers[1].on ? fingers : null;

    // The waves.
    const waves = [];
    for (let i = fxs.waves.length - 1; i >= 0; i--) {
      const v = fxs.waves[i], age = Math.max(0, now - v.t), life = 1 - age / FX.waveLife; // the frame's clock can lag behind the tap
      if (life <= 0) { fxs.waves.splice(i, 1); continue; }
      waves.push({ x: v.x, y: v.y, r: age * FX.waveSpeed + (v.kind === 'sweep' ? 0 : 6), gain: v.strength * life * life, sweep: v.kind === 'sweep' });
      moving = true;
    }
    if (fxs.shown < 1) { fxs.shown = Math.min(1, fxs.shown + dt * 2.6); moving = true; }

    // The sheet as a whole: stretched or turned by two fingers, tinted by a drag.
    const g = fxs.grab, gk = 1 - Math.exp(-dt * 18);
    g.s += (g.ts - g.s) * gk; g.a += (g.ta - g.a) * gk;
    const grabbed = Math.abs(g.s - 1) > 0.002 || Math.abs(g.a) > 0.002;
    if (grabbed) moving = true;
    fxs.tint += (fxs.tintTo - fxs.tint) * (1 - Math.exp(-dt * 10));
    if (Math.abs(fxs.tintTo - fxs.tint) > 0.004) moving = true; else fxs.tint = fxs.tintTo;
    const tint = fxs.tint;
    const mod = v => ((v % space) + space) % space;
    const driftX = mod(fxs.drift.x + space / 2) - space / 2, driftY = mod(fxs.drift.y + space / 2) - space / 2;

    ctx.clearRect(0, 0, w, h);
    // Under each finger the sheet sinks a little: a soft shadow around the touch, so that the lit dots stand out,
    // and a pool of light in the middle. Both are stretched along the movement.
    for (const f of fingers) {
      const speed = Math.hypot(f.vx, f.vy), long = calm ? 1 : 1 + Math.min(0.55, speed / 2200);
      ctx.save(); ctx.translate(f.sx, f.sy); ctx.rotate(Math.atan2(f.vy, f.vx)); ctx.scale(long, 1 / Math.sqrt(long));
      const shade = ctx.createRadialGradient(0, 0, 0, 0, 0, 150);
      shade.addColorStop(0, `rgba(16,18,30,${0.1 * f.power})`); shade.addColorStop(0.42, `rgba(16,18,30,${0.15 * f.power})`); shade.addColorStop(1, 'rgba(16,18,30,0)');
      ctx.fillStyle = shade; ctx.beginPath(); ctx.arc(0, 0, 150, 0, Math.PI * 2); ctx.fill();
      ctx.globalCompositeOperation = 'lighter';
      const pool = ctx.createRadialGradient(-10 * (long - 1), 0, 0, 0, 0, 78);
      const c = `${Math.round(255 - 110 * tint)},${Math.round(255 - 62 * tint)},255`;
      pool.addColorStop(0, `rgba(${c},${0.3 * f.power})`); pool.addColorStop(0.4, `rgba(${c},${0.12 * f.power})`); pool.addColorStop(1, `rgba(${c},0)`);
      ctx.fillStyle = pool; ctx.beginPath(); ctx.arc(0, 0, 78, 0, Math.PI * 2); ctx.fill();
      ctx.globalCompositeOperation = 'source-over';
      ctx.restore();
    }
    ctx.globalCompositeOperation = 'lighter';
    // Between two fingers, a faint bridge of light: the sheet is held.
    if (pair) {
      ctx.strokeStyle = `rgba(255,255,255,${0.045 * Math.min(pair[0].power, pair[1].power)})`; ctx.lineWidth = 54; ctx.lineCap = 'round';
      ctx.beginPath(); ctx.moveTo(pair[0].sx, pair[0].sy); ctx.lineTo(pair[1].sx, pair[1].sy); ctx.stroke();
    }
    // The crest of each wave, barely visible.
    for (const v of waves) {
      if (v.sweep) continue;
      ctx.strokeStyle = `rgba(255,255,255,${0.2 * v.gain})`; ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.arc(v.x, v.y, v.r, 0, Math.PI * 2); ctx.stroke();
      ctx.strokeStyle = `rgba(255,255,255,${0.05 * v.gain})`; ctx.lineWidth = 9; ctx.stroke();
    }
    ctx.globalCompositeOperation = 'source-over';

    // The dots.
    const twoSigma = 2 * FX.sigma * FX.sigma, reach = 9 * FX.sigma * FX.sigma, twoGrab = 2 * FX.grabReach * FX.grabReach;
    const up = 1 - Math.exp(-dt * FX.rise), down = 1 - Math.exp(-dt * FX.fall);
    const cosA = Math.cos(g.a) - 1, sinA = Math.sin(g.a);
    const base = CONFIG.dotBaseAlpha * fxs.shown, r0 = CONFIG.dotBaseRadius;
    const lit = [];
    ctx.fillStyle = `rgba(255,255,255,${base})`; ctx.beginPath();
    for (let i = 0; i < n; i++) {
      const X = fxs.x[i] + driftX, Y = fxs.y[i] + driftY;
      let te = 0, tx = 0, ty = 0;
      for (const f of fingers) {
        const dx = X - f.sx, dy = Y - f.sy, d2 = dx * dx + dy * dy;
        if (d2 > reach) continue;
        const k = Math.exp(-d2 / twoSigma) * f.power;
        if (k > te) te = k;
        if (!calm && d2 > 0.01) { const d = Math.sqrt(d2), push = FX.lens * k * (1 - k * 0.5); tx += dx / d * push; ty += dy / d * push; }
      }
      if (pair) {
        // The dots between two fingers light up a little: distance to the segment that joins them.
        const ax = pair[0].sx, ay = pair[0].sy, bx = pair[1].sx - ax, by = pair[1].sy - ay, len2 = bx * bx + by * by;
        if (len2 > 1 && len2 < 300 * 300) {
          const t = Math.max(0, Math.min(1, ((X - ax) * bx + (Y - ay) * by) / len2)), qx = X - ax - bx * t, qy = Y - ay - by * t;
          const k = 0.42 * Math.exp(-(qx * qx + qy * qy) / (2 * 26 * 26)) * Math.min(pair[0].power, pair[1].power);
          if (k > te) te = k;
        }
      }
      for (const v of waves) {
        const dx = X - v.x, dy = Y - v.y, d = v.sweep ? Math.abs(dy) : Math.sqrt(dx * dx + dy * dy), off = Math.abs(d - v.r);
        if (off > FX.waveBand) continue;
        const k = 0.5 + 0.5 * Math.cos(Math.PI * off / FX.waveBand), amp = k * v.gain;
        te += 0.85 * amp;
        if (!v.sweep && d > 0.01) { tx += dx / d * 6.5 * amp; ty += dy / d * 6.5 * amp; } else if (v.sweep) ty += 4 * amp;
      }
      if (grabbed) {
        const dx = X - g.x, dy = Y - g.y, fall = Math.exp(-(dx * dx + dy * dy) / twoGrab);
        tx += (dx * (g.s - 1) + dx * cosA - dy * sinA) * fall; ty += (dy * (g.s - 1) + dx * sinA + dy * cosA) * fall;
      }
      if (te > 1) te = 1;
      let e = fxs.e[i]; e += (te - e) * (calm ? 1 : te > e ? up : down); if (e < 0.004 && te === 0) e = 0; fxs.e[i] = e;
      let ox = 0, oy = 0;
      if (!calm) {
        let vx = fxs.vx[i], vy = fxs.vy[i]; ox = fxs.ox[i]; oy = fxs.oy[i];
        if (tx !== 0 || ty !== 0 || ox !== 0 || oy !== 0 || vx !== 0 || vy !== 0) {
          vx += ((tx - ox) * FX.stiffness - vx * FX.damping) * dt; vy += ((ty - oy) * FX.stiffness - vy * FX.damping) * dt;
          ox += vx * dt; oy += vy * dt;
          if (tx === 0 && ty === 0 && Math.abs(ox) + Math.abs(oy) < 0.03 && Math.abs(vx) + Math.abs(vy) < 0.6) { ox = oy = vx = vy = 0; }
          fxs.vx[i] = vx; fxs.vy[i] = vy; fxs.ox[i] = ox; fxs.oy[i] = oy;
        }
      }
      if (e > 0 || ox !== 0 || oy !== 0) moving = true;
      const px = X + ox, py = Y + oy;
      if (px < -3 || py < -3 || px > w + 3 || py > h + 3) continue;
      if (e < 0.02) { ctx.moveTo(px + r0, py); ctx.arc(px, py, r0, 0, 6.2832); } else lit.push(px, py, e);
    }
    ctx.fill();
    const sprite = fxs.sprites[tint > 0.5 ? 1 : 0];
    ctx.globalCompositeOperation = 'lighter';
    for (let i = 0; i < lit.length; i += 3) {
      const e = lit[i + 2];
      if (e < 0.16) continue;
      const size = (7 + 17 * e) * (1 + 0.25 * tint);
      ctx.globalAlpha = Math.min(1, 0.62 * e * e + 0.1 * e); ctx.drawImage(sprite, lit[i] - size / 2, lit[i + 1] - size / 2, size, size);
    }
    ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
    for (let i = 0; i < lit.length; i += 3) {
      const e = lit[i + 2], soft = Math.pow(e, 0.8);
      // White at the heart of the light, an icy blue on its rim.
      const rim = 4 * e * (1 - e), cold = Math.max(rim * 0.55, tint * e);
      ctx.fillStyle = `rgba(${Math.round(255 - 80 * cold)},${Math.round(255 - 34 * cold)},255,${Math.min(1, base + (1 - base) * Math.min(1, e * 1.5))})`;
      ctx.beginPath(); ctx.arc(lit[i], lit[i + 1], r0 + 1.55 * soft, 0, 6.2832); ctx.fill();
    }

    // Around each finger, a fine ring: it pops out on contact, widens and fades on release.
    for (const f of fingers) {
      const r = 21 + 9 * f.press + (f.on ? 0 : 16 * (1 - f.power));
      if (r < 4) continue;
      ctx.strokeStyle = `rgba(${Math.round(255 - 110 * tint)},${Math.round(255 - 62 * tint)},255,${0.46 * f.power})`; ctx.lineWidth = 1.25;
      ctx.beginPath(); ctx.arc(f.sx, f.sy, r, 0, Math.PI * 2); ctx.stroke();
    }
    // The long press: a ring that closes around the finger.
    if (fxs.hold) {
      const f = fxs.fingers.get(fxs.hold.id), start = 140, k = (now - fxs.hold.t - start) / Math.max(1, fxs.hold.ms - start);
      if (!f || !f.on) fxs.hold = null;
      else if (k > 0) {
        ctx.strokeStyle = 'rgba(255,255,255,.92)'; ctx.lineWidth = 2.5; ctx.lineCap = 'round';
        ctx.beginPath(); ctx.arc(f.sx, f.sy, 36, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, k)); ctx.stroke();
      }
      moving = true;
    }
    return moving;
  }

  // ── Panel Geometry ────────────────────────────────────────────────────────
  /** The height of the pad: its natural height (folded, the whole lower screen) times the size chosen. */
  function computePanelHeight(size = prefs.padSize) {
    const vh = window.visualViewport ? window.visualViewport.height : window.innerHeight;
    const base = basePanelHeight();
    if (size === 1) return base;
    return Math.round(clamp(base * size, Math.min(base, CONFIG.topBarHeight + 110), vh * 0.85));
  }

  // The lower screen, measured once for each size of the page's frame. With its Viewport Segments flag on, Safari
  // 27.1 does not keep the lower segment steady while a page scrolls: it grows with the scroll, and the pad grew
  // with it until it covered the page. So the segments are read when the frame changes size (folding, turning the
  // phone, a bar of Safari that comes or goes), never as the page moves, and only if they make sense.
  const lowerScreen = { key: '', h: 0 };
  function basePanelHeight() {
    const vv = window.visualViewport;
    const vh = vv ? vv.height : window.innerHeight;
    const key = `${window.innerWidth}x${Math.round(vh)}`;
    if (lowerScreen.key !== key || !lowerScreen.h) { lowerScreen.key = key; lowerScreen.h = measureLowerScreen(vh); }
    return lowerScreen.h;
  }

  function measureLowerScreen(vh) {
    // The fold is across the middle of the screen and the page runs down to the bottom of the glass, so the lower
    // screen is about half the screen's height. (Safari gives the screen's size upright whichever way it is held.)
    const landscape = window.innerWidth > window.innerHeight;
    const sw = screen.width || 0, sh = screen.height || 0;
    const tall = landscape ? Math.min(sw, sh) : Math.max(sw, sh);
    const half = tall >= vh * 0.9 && tall <= vh * 1.6 ? Math.round(clamp(tall / 2, vh * 0.4, vh * 0.62)) : 0;
    const segs = window.viewport?.segments;
    if (segs?.length === 2) {
      const [a, b] = segs;
      // Two segments that tile the frame from top to bottom, the lower one close to half the screen: the exact size.
      const tiles = a && b && b.height > 0 && Math.abs(a.top) < 2 && b.top >= a.bottom - 1 && b.top + b.height <= vh + 2;
      if (tiles && b.height >= vh * 0.3 && b.height <= vh * 0.7 && (!half || Math.abs(b.height - half) <= half * 0.2)) return Math.round(b.height);
    }
    if (half) return half;
    if (navigator.devicePosture?.type === 'folded') return vh * CONFIG.panelHeightRatio;
    return Math.max(CONFIG.panelMinHeight, Math.min(vh * CONFIG.panelHeightRatio, vh * 0.6));
  }

  function updatePanelGeometry(animate = true) {
    const h = computePanelHeight();
    state.panelHeight = h;
    state.panel.style.setProperty('--panel-height', `${h}px`);
    state.panelRect = state.panel.getBoundingClientRect();

    const maxY = state.panelRect.top - CONFIG.cursorSize / 2;
    state.cursorY = clamp(state.cursorY, CONFIG.cursorSize / 2, maxY);
    state.cursorX = clamp(state.cursorX, CONFIG.cursorSize / 2, pageWidth() - CONFIG.cursorSize / 2);

    updateCursorPosition();

    if (animate) state.panel.classList.add('visible');
    else state.panel.classList.add('visible');

    if (state.enabled) {
      document.documentElement.style.paddingBottom = `${h}px`;
    }
  }

  // ── Cursor ────────────────────────────────────────────────────────────────
  function updateCursorPosition() {
    // Written straight into the transform: the cursor follows the finger within the same frame.
    state.cursorElement.style.transform = `translate3d(${state.cursorX}px,${state.cursorY}px,0)`;
  }

  /** The pointer at the size and in the colour chosen (Foldboard Pro). */
  function paintCursor() {
    const svg = state.cursorElement && state.cursorElement.querySelector('svg');
    if (!svg) return;
    const size = Math.round(CONFIG.cursorSize * prefs.cursorSize), [fill, line] = CURSOR_COLORS[prefs.cursorColor] || CURSOR_COLORS.blue;
    svg.setAttribute('width', size); svg.setAttribute('height', size);
    const path = svg.querySelector('path');
    path.setAttribute('fill', fill); path.setAttribute('stroke', line);
  }

  // How far right the cursor goes. Folded, Safari lays pages out beside the column of its buttons and says the page
  // is that wide; with Foldpad's full width (wide.js marks the page) the page runs on under the column, to the edge of
  // the glass, and the cursor goes there too.
  function pageWidth() {
    const root = document.documentElement;
    if (root && root.hasAttribute('data-foldpad-wide')) return Math.max(window.innerWidth, root.clientWidth);
    return window.innerWidth;
  }

  function showCursor() {
    state.cursorElement.style.display = 'block';
    if (state.panelRect) {
      state.cursorX = window.innerWidth / 2;
      state.cursorY = Math.max(CONFIG.cursorSize / 2, state.panelRect.top / 2);
      updateCursorPosition();
    }
  }

  function hideCursor() {
    state.cursorElement.style.display = 'none';
  }

  function updateCursorStyle(target) {
    if (!target) { state.cursorElement.classList.remove('pointer'); return; }
    const style = getComputedStyle(target);
    const isPointer = style.cursor === 'pointer' ||
      target.tagName === 'A' || target.tagName === 'BUTTON' ||
      target.tagName === 'INPUT' || target.tagName === 'SELECT' ||
      target.tagName === 'TEXTAREA' || target.isContentEditable ||
      target.closest('a,button,input,select,textarea,[contenteditable]');
    state.cursorElement.classList.toggle('pointer', isPointer);
  }

  function triggerCursorClick(kind = 'click') {
    state.cursorElement.classList.add('clicking');
    showRipple();
    fx.click(kind);
    haptics.pulse(kind);
    setTimeout(() => state.cursorElement.classList.remove('clicking'), 120);
  }

  // ── Hover Tracking ────────────────────────────────────────────────────────
  function dispatchHoverEvents(newChain) {
    const oldChain = state.hoverChain;
    const oldSet = new Set(oldChain);
    const newSet = new Set(newChain);

    if (oldChain.length === 0 && newChain.length === 0) return;

    let commonIdx = -1;
    for (let i = 0; i < Math.min(oldChain.length, newChain.length); i++) {
      if (oldChain[i] === newChain[i]) commonIdx = i;
      else break;
    }

    const left = oldChain.slice(commonIdx + 1).reverse();
    const entered = newChain.slice(commonIdx + 1);

    const target = newChain[0] || null;
    const oldTarget = oldChain[0] || null;
    const view = target?.ownerDocument?.defaultView || window;

    if (oldTarget && oldTarget !== target) {
      dispatchSynthetic(oldTarget, 'pointerout', { bubbles: true, relatedTarget: target }, view);
      dispatchSynthetic(oldTarget, 'mouseout', { bubbles: true, relatedTarget: target }, view);
    }

    for (const el of left) {
      dispatchSynthetic(el, 'pointerleave', { bubbles: false }, view);
      dispatchSynthetic(el, 'mouseleave', { bubbles: false }, view);
      el.removeAttribute('data-foldpad-hover');
    }

    if (target && target !== oldTarget) {
      dispatchSynthetic(target, 'pointerover', { bubbles: true, relatedTarget: oldTarget }, view);
      dispatchSynthetic(target, 'mouseover', { bubbles: true, relatedTarget: oldTarget }, view);
    }

    for (const el of entered) {
      el.setAttribute('data-foldpad-hover', '');
      dispatchSynthetic(el, 'pointerenter', { bubbles: false }, view);
      dispatchSynthetic(el, 'mouseenter', { bubbles: false }, view);
    }

    state.hoverChain = newChain;
  }

  function clearHoverChain() {
    const oldChain = state.hoverChain;
    const oldTarget = oldChain[0] || null;
    if (!oldTarget) return;

    dispatchSynthetic(oldTarget, 'pointerout', { bubbles: true, relatedTarget: null });
    dispatchSynthetic(oldTarget, 'mouseout', { bubbles: true, relatedTarget: null });

    for (const el of [...oldChain].reverse()) {
      dispatchSynthetic(el, 'pointerleave', { bubbles: false });
      dispatchSynthetic(el, 'mouseleave', { bubbles: false });
      el.removeAttribute('data-foldpad-hover');
    }
    state.hoverChain = [];
  }

  // ── Synthetic Event Dispatch ──────────────────────────────────────────────
  function createPointerEvent(type, clientX, clientY, overrides = {}, view = window) {
    return new view.PointerEvent(type, {
      bubbles: true, cancelable: true, composed: true,
      pointerType: 'mouse', pointerId: 1, isPrimary: true,
      clientX, clientY,
      screenX: clientX + (view.screenX || 0),
      screenY: clientY + (view.screenY || 0),
      view,
      buttons: overrides.buttons || 0,
      button: overrides.button || 0,
      ...overrides
    });
  }

  function createMouseEvent(type, clientX, clientY, overrides = {}, view = window) {
    return new view.MouseEvent(type, {
      bubbles: true, cancelable: true, composed: true,
      clientX, clientY,
      screenX: clientX + (view.screenX || 0),
      screenY: clientY + (view.screenY || 0),
      view,
      buttons: overrides.buttons || 0,
      button: overrides.button || 0,
      detail: overrides.detail || 0,
      ...overrides
    });
  }

  function dispatchSynthetic(target, type, opts = {}, view = window) {
    if (!target) return null;
    try {
      let evt;
      if (type.startsWith('pointer')) {
        evt = createPointerEvent(type, opts.clientX ?? state.cursorX, opts.clientY ?? state.cursorY, opts, view);
      } else {
        evt = createMouseEvent(type, opts.clientX ?? state.cursorX, opts.clientY ?? state.cursorY, opts, view);
      }
      target.dispatchEvent(evt);
      return evt;
    } catch { return null; }
  }

  // ── Click / Interaction ───────────────────────────────────────────────────
  function performClick(target, chain, view, detail = 1, isRightClick = false, isMiddleClick = false) {
    const btn = isRightClick ? 2 : (isMiddleClick ? 1 : 0);
    const buttons = isRightClick ? 2 : (isMiddleClick ? 4 : 1);

    dispatchSynthetic(target, 'pointerdown', { buttons, button: btn }, view);
    dispatchSynthetic(target, 'mousedown', { buttons, button: btn }, view);

    if (!isRightClick && !isMiddleClick) clickFocus(target);

    dispatchSynthetic(target, 'pointerup', { buttons: 0, button: btn }, view);
    dispatchSynthetic(target, 'mouseup', { buttons: 0, button: btn }, view);

    if (isRightClick) {
      const evt = dispatchSynthetic(target, 'contextmenu', { buttons: 0, button: 2, bubbles: true, cancelable: true }, view);
      // The page did not take the right click for itself: the pad shows its own menu, as a computer would.
      if (!evt || !evt.defaultPrevented) openMenu(target);
      return;
    }

    if (isMiddleClick) {
      dispatchSynthetic(target, 'auxclick', { buttons: 0, button: 1, bubbles: true, cancelable: true, detail }, view);
      return;
    }

    const clickEvt = createMouseEvent('click', state.cursorX, state.cursorY, {
      buttons: 0, button: 0, detail, bubbles: true, cancelable: true, composed: true
    }, view);
    target.dispatchEvent(clickEvt);

    if (detail === 2) {
      // Dispatch dblclick after click for double tap
      const dblClickEvt = createMouseEvent('dblclick', state.cursorX, state.cursorY, {
        buttons: 0, button: 0, detail: 2, bubbles: true, cancelable: true, composed: true
      }, view);
      target.dispatchEvent(dblClickEvt);
    }

    const tag = target.tagName.toLowerCase();
    if (tag === 'select') {
      try { target.showPicker(); } catch {}
    } else if (isTypeable(target)) {
      if (state.enabled && prefs.ownKeyboard && target !== KB.ios) quietIosKeyboard(target);
      try { target.focus({ preventScroll: true, focusVisible: false }); } catch {}
    }

    triggerCursorClick(isRightClick ? 'right' : isMiddleClick ? 'middle' : 'click');
  }

  // Safari draws its focus ring around every element a script focuses, which a click with a mouse never does: each
  // link and button clicked with the pad came out ringed, page after page. So the pad focuses as Safari on a Mac
  // does on a click: a text field (or a list) takes the focus; a link, a button, a box to tick do not, and the text
  // field being typed in is left, as a real click there would leave it; any other element that takes the focus
  // (tabindex: menus, custom widgets) gets it without the ring.
  function clickFocus(target) {
    const focusable = findFocusableAncestor(target);
    if (!focusable) return;
    if (isTypeable(focusable) || focusable.localName === 'select') {
      if (state.enabled && prefs.ownKeyboard && isTypeable(focusable) && focusable !== KB.ios) quietIosKeyboard(focusable);
      try { focusable.focus({ preventScroll: true, focusVisible: false }); } catch {}
      return;
    }
    if (/^(a|button|input|summary|label)$/.test(focusable.localName) || focusable.getAttribute('role') === 'button' || focusable.getAttribute('role') === 'link') {
      const a = deepActive();
      if (a && a !== focusable && isTypeable(a) && !focusable.contains(a)) try { a.blur(); } catch {}
      return;
    }
    try { focusable.focus({ preventScroll: true, focusVisible: false }); } catch {}
  }

  // ── Context menu ──────────────────────────────────────────────────────────
  // What a right click opens on a computer: the actions that fit what is under the cursor (a link, a picture, a
  // text field, selected text), then back / forward / reload. It is driven like the rest of the page: the cursor
  // lights an item, a tap on the pad chooses it. A finger straight on the menu works too.
  const menu = { el: null, items: [], hot: -1, snap: null };

  function isTextField(el) {
    if (!el || !el.tagName) return false;
    const tag = el.tagName.toLowerCase();
    if (tag === 'textarea') return true;
    if (tag !== 'input') return false;
    return /^(text|search|url|tel|email|password|number|)$/i.test(el.type || '');
  }

  /** The editing place under the cursor and what is selected there, kept now: choosing an item comes later. */
  function snapshotSelection(target) {
    const field = target && target.closest ? target.closest('input, textarea') : null;
    if (field && isTextField(field)) {
      let start = 0, end = 0;
      try { start = field.selectionStart ?? 0; end = field.selectionEnd ?? 0; } catch {}
      if (document.activeElement !== field) { start = end = (field.value || '').length; }
      return { field, start, end, text: (field.value || '').slice(start, end), editable: !field.readOnly && !field.disabled };
    }
    const host = target && target.isContentEditable ? target : null;
    const sel = window.getSelection();
    const range = sel && sel.rangeCount ? sel.getRangeAt(0).cloneRange() : null;
    return { host, range, text: sel ? sel.toString() : '', editable: !!host };
  }

  function restoreSelection(snap) {
    try {
      if (snap.field) {
        snap.field.focus({ preventScroll: true });
        snap.field.setSelectionRange(snap.start, snap.end);
      } else if (snap.range) {
        if (snap.host) snap.host.focus({ preventScroll: true });
        const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(snap.range);
      }
    } catch {}
  }

  function writeClipboard(text, snap) {
    const done = () => showGestureHint(t('copied'));
    // The selection itself first (keeps the formatting), then the plain text.
    if (snap) { restoreSelection(snap); try { if (document.execCommand('copy')) { done(); return; } } catch {} }
    try { navigator.clipboard.writeText(text).then(done, () => {}); } catch {}
  }

  function insertText(snap, text) {
    restoreSelection(snap);
    let ok = false;
    try { ok = document.execCommand('insertText', false, text); } catch {}
    if (ok || !snap.field) return;
    const f = snap.field;
    f.setRangeText(text, snap.start, snap.end, 'end');
    f.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: text ? 'insertFromPaste' : 'deleteByCut', data: text || null }));
  }

  function menuItems(target) {
    const snap = menu.snap = snapshotSelection(target);
    const items = [];
    const link = target.closest && target.closest('a[href]');
    const img = target.closest && target.closest('img');
    const src = img && (img.currentSrc || img.src);
    if (link && link.href && !/^javascript:/i.test(link.getAttribute('href') || '')) {
      items.push(
        { label: t('openLink'), run: () => performClick(link, [link], window) },
        { label: t('openLinkTab'), run: () => { try { window.open(link.href, '_blank', 'noopener'); } catch {} } },
        { label: t('copyLink'), run: () => writeClipboard(link.href) },
        null);
    }
    if (src && !/^data:/i.test(src)) {
      items.push(
        { label: t('openImage'), run: () => { try { window.open(src, '_blank', 'noopener'); } catch {} } },
        { label: t('copyImage'), run: () => writeClipboard(src) },
        null);
    }
    const editable = snap.field || snap.host;
    if (editable) {
      const has = !!snap.text;
      items.push(
        { label: t('cut'), off: !has || !snap.editable, run: () => { writeClipboard(snap.text, snap); insertText(snap, ''); } },
        { label: t('copy'), off: !has, run: () => writeClipboard(snap.text, snap) },
        { label: t('paste'), off: !snap.editable, run: () => pasteInto(snap) },
        { label: t('selectAll'), run: () => {
          try {
            if (snap.field) { snap.field.focus({ preventScroll: true }); snap.field.select(); }
            else { snap.host.focus({ preventScroll: true }); const r = document.createRange(); r.selectNodeContents(snap.host); const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r); }
          } catch {}
        } },
        null);
    } else if (snap.text && snap.text.trim()) {
      items.push({ label: t('copy'), run: () => writeClipboard(snap.text, snap) }, null);
    }
    items.push(
      { label: t('back'), off: history.length < 2, run: () => history.back() },
      { label: t('forward'), run: () => history.forward() },
      { label: t('reload'), run: () => location.reload() });
    return items;
  }

  async function pasteInto(snap) {
    let text = null;
    // Safari asks the person first (a small Paste bubble): the text only comes once they allow it.
    try { text = await navigator.clipboard.readText(); } catch {}
    if (!text) { showGestureHint(t('noPaste')); return; }
    insertText(snap, text);
  }

  function openMenu(target) {
    if (!state.shadow) return;
    closeMenu();
    const items = menuItems(target);
    const el = menu.el || (menu.el = buildMenuElement());
    el.textContent = '';
    menu.items = [];
    for (const it of items) {
      if (!it) { if (el.lastChild && !el.lastChild.classList.contains('sep')) el.appendChild(Object.assign(document.createElement('div'), { className: 'sep' })); continue; }
      const row = document.createElement('div');
      row.className = 'item' + (it.off ? ' off' : '');
      row.setAttribute('role', 'menuitem');
      row.textContent = it.label;
      row.dataset.i = String(menu.items.length);
      menu.items.push({ ...it, row });
      el.appendChild(row);
    }
    if (el.lastChild && el.lastChild.classList.contains('sep')) el.lastChild.remove();
    el.classList.add('open');
    // At the cursor, kept inside the page: it opens upwards or to the left when there is no room.
    const w = el.offsetWidth, h = el.offsetHeight, m = 8;
    const bottom = (state.panelRect ? state.panelRect.top : window.innerHeight) - m;
    let x = state.cursorX + 4, y = state.cursorY + 4;
    if (x + w > pageWidth() - m) x = Math.max(m, state.cursorX - w - 4);
    if (y + h > bottom) y = Math.max(m, state.cursorY - h - 4);
    el.style.left = x + 'px'; el.style.top = y + 'px';
    for (const it of menu.items) it.rect = it.row.getBoundingClientRect();
    menu.box = el.getBoundingClientRect();
    menu.hot = -1;
    hoverMenu();
    state.menuOpen = true;
  }

  function closeMenu() {
    if (!state.menuOpen) return;
    state.menuOpen = false;
    menu.el.classList.remove('open');
    menu.items = []; menu.hot = -1;
  }

  /** The item under the cursor, or -1. */
  function menuItemAt(x, y) {
    for (let i = 0; i < menu.items.length; i++) {
      const r = menu.items[i].rect;
      if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) return i;
    }
    return -1;
  }

  function hoverMenu() {
    const i = menuItemAt(state.cursorX, state.cursorY);
    if (i === menu.hot) return;
    if (menu.hot >= 0 && menu.items[menu.hot]) menu.items[menu.hot].row.classList.remove('hot');
    menu.hot = i;
    if (i >= 0 && !menu.items[i].off) menu.items[i].row.classList.add('hot');
  }

  function chooseMenuItem(i) {
    const it = menu.items[i];
    if (!it || it.off) return false;
    closeMenu();
    try { it.run(); } catch {}
    return true;
  }

  /** A tap on the pad while the menu is open: it chooses the item under the cursor, or closes the menu. */
  function tapWithMenuOpen() {
    const inside = menu.box && state.cursorX >= menu.box.left && state.cursorX <= menu.box.right && state.cursorY >= menu.box.top && state.cursorY <= menu.box.bottom;
    const i = menuItemAt(state.cursorX, state.cursorY);
    if (i >= 0) { if (chooseMenuItem(i)) triggerCursorClick('click'); return; }
    if (!inside) closeMenu();
  }

  function buildMenuElement() {
    const el = document.createElement('div');
    el.id = 'menu';
    el.setAttribute('role', 'menu');
    // A finger straight on the menu: the page keeps its focus and its selection, the item runs on the lift.
    const stop = (e) => { e.preventDefault(); e.stopPropagation(); };
    el.addEventListener('pointerdown', stop);
    el.addEventListener('mousedown', stop);
    el.addEventListener('touchstart', stop, { passive: false });
    el.addEventListener('click', stop);
    el.addEventListener('pointerup', (e) => {
      stop(e);
      const row = e.target.closest && e.target.closest('.item');
      if (row) chooseMenuItem(Number(row.dataset.i));
    });
    state.shadow.appendChild(el);
    // Anything else closes it: a touch on the page, a key, the page moving.
    // (Seen from the page, a touch on the pad or on the menu comes from our host: the shadow root is closed.)
    document.addEventListener('pointerdown', (e) => { if (state.menuOpen && !e.composedPath().includes(state.host)) closeMenu(); }, true);
    document.addEventListener('keydown', (e) => { if (state.menuOpen && e.key === 'Escape') closeMenu(); }, true);
    window.addEventListener('scroll', () => { if (state.menuOpen) closeMenu(); }, { capture: true, passive: true });
    window.addEventListener('resize', () => { if (state.menuOpen) closeMenu(); });
    return el;
  }

  function findFocusableAncestor(el) {
    while (el) {
      const tag = el.tagName.toLowerCase();
      if (['input', 'textarea', 'select', 'button', 'a'].includes(tag) || el.isContentEditable) {
        return el;
      }
      if (el.tabIndex >= 0) return el;
      el = el.parentElement;
    }
    return null;
  }

  function showRipple() {
    if (CONFIG.reducedMotion) return;
    const ripple = state.shadow.getElementById('ripple');
    ripple.style.left = `${state.cursorX}px`;
    ripple.style.top = `${state.cursorY}px`;
    ripple.classList.remove('show');
    ripple.offsetWidth;
    ripple.classList.add('show');
    setTimeout(() => ripple.classList.remove('show'), 250);
  }

  function showKeyboard() {
    const { target } = hitTest(state.cursorX, state.cursorY);
    // Only a text field: a link or a button under the cursor would only come out ringed (see clickFocus).
    const focusable = findFocusableAncestor(target);
    const quiet = (el) => { if (state.enabled && prefs.ownKeyboard && isTypeable(el)) quietIosKeyboard(el); };
    if (focusable && isTypeable(focusable)) {
      quiet(focusable);
      try { focusable.focus({ preventScroll: true, focusVisible: false }); } catch {}
    } else {
      const inputs = document.querySelectorAll('input, textarea, [contenteditable]');
      for (const input of inputs) {
        const rect = input.getBoundingClientRect();
        if (isTypeable(input) && rect.width > 0 && rect.height > 0 &&
            rect.top >= 0 && rect.left >= 0 &&
            rect.bottom <= window.innerHeight &&
            rect.right <= window.innerWidth) {
          quiet(input);
          try { input.focus({ preventScroll: true, focusVisible: false }); } catch {}
          break;
        }
      }
    }
  }

  // ── Keyboard ──────────────────────────────────────────────────────────────
  // iOS keeps its own keyboard at the width it chooses, and a web extension cannot change that. So when a text
  // field is chosen, the pad turns into a keyboard as wide as the lower screen, like the deck of a laptop. The
  // globe key hands over to the iOS keyboard (dictation, emoji, other alphabets) for that field.
  const KB = { el: null, rows: null, keys: [], layer: 'abc', shift: 0, field: null, ios: null, open: false,
    down: new Map(), lastSpace: 0, lastShift: 0, modes: new Map(), pop: null, tick: null };
  const KB_ROWS = {
    qwerty: ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'],
    azerty: ['azertyuiop', 'qsdfghjklm', "wxcvbn'"],
    qwertz: ['qwertzuiopü', 'asdfghjklöä', 'yxcvbnm'],
    es: ['qwertyuiop', 'asdfghjklñ', 'zxcvbnm'],
  };
  // (Read when the keyboard is drawn: the language of the page is only known further down.)
  const kbLetters = () => KB_ROWS[{ fr: 'azerty', de: 'qwertz', es: 'es' }[LANG] || 'qwerty'];
  const kbNum = () => ['1234567890', `-/:;()${{ fr: '€', de: '€', es: '€', it: '€', nl: '€', ja: '¥', 'zh-Hans': '¥', ko: '₩' }[LANG] || '$'}&@"`, ".,?!'"];
  const KB_SYM = ['[]{}#%^*+=', '_\\|~<>$£¥•', ".,?!'"];
  // Held down, a key offers its variants (the first is the key itself).
  const KB_MORE = { a: 'aàâáäæãå', e: 'eéèêëē', i: 'iîïíì', o: 'oôöóòœõø', u: 'uùûüú', c: 'cçć', n: 'nñń', s: 'sßś', y: 'yÿ', z: 'zžź',
    "'": "'’‘\"«»", '-': '-–—•', '?': '?¿', '!': '!¡', '.': '.…', '$': '$€£¥₩', '€': '€$£¥', '0': '0°', '"': '"“”„«»', '/': '/\\', '&': '&§' };

  const KB_ICONS = {
    shift: '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><path d="M11 3 3 11.5h4.5V18h7v-6.5H19z"/></svg>',
    shiftOn: '<svg width="22" height="22" viewBox="0 0 22 22" fill="currentColor" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><path d="M11 3 3 11.5h4.5V18h7v-6.5H19z"/></svg>',
    lock: '<svg width="22" height="22" viewBox="0 0 22 22" fill="currentColor" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><path d="M11 2 3 10.5h4.5V15h7v-4.5H19z"/><path d="M7.5 18.5h7" stroke-linecap="round"/></svg>',
    back: '<svg width="24" height="22" viewBox="0 0 24 22" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><path d="M8 4h13v14H8l-6-7z"/><path d="m11.5 8 6 6m0-6-6 6"/></svg>',
    enter: '<svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M18 4v7a2 2 0 0 1-2 2H5"/><path d="m9 9-4 4 4 4"/></svg>',
    globe: '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="10" cy="10" r="8"/><path d="M2 10h16M10 2c-3 3.2-3 12.8 0 16m0-16c3 3.2 3 12.8 0 16"/></svg>',
    left: '<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 4 6 9l5 5"/></svg>',
    right: '<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 4 5 5-5 5"/></svg>',
  };

  /** A field the keyboard can type into. */
  function isTypeable(el) {
    if (!el || el.nodeType !== 1 || el === state.host) return false;
    if (el.disabled || el.readOnly) return false;
    const tag = el.localName;
    if (tag === 'textarea') return true;
    if (tag === 'input') return /^(text|search|url|tel|email|password|number|)$/i.test(el.type || '');
    return !!el.isContentEditable;
  }

  /** The focused element, inside open shadow roots and same-site frames too. */
  function deepActive() {
    let a = document.activeElement;
    for (let i = 0; i < 8 && a; i++) {
      if (a === state.host && state.shadow && state.shadow.activeElement) { a = state.shadow.activeElement; continue; }
      if (a.shadowRoot && a.shadowRoot.activeElement) { a = a.shadowRoot.activeElement; continue; }
      if (a.localName === 'iframe') { try { const d = a.contentDocument; if (d && d.activeElement && d.activeElement !== d.body) { a = d.activeElement; continue; } } catch {} }
      break;
    }
    return a;
  }

  /** Asks iOS not to show its own keyboard for this field (put back when the field is left). */
  function quietIosKeyboard(el) {
    if (KB.modes.has(el)) return;
    KB.modes.set(el, el.getAttribute('inputmode'));
    el.setAttribute('inputmode', 'none');
  }
  function restoreInputModes(keep) {
    for (const [el, v] of KB.modes) {
      if (el === keep) continue;
      if (v === null) el.removeAttribute('inputmode'); else el.setAttribute('inputmode', v);
      KB.modes.delete(el);
    }
  }

  function kbdBuild(panel) {
    const el = KB.el = document.createElement('div');
    el.id = 'kbd';
    el.setAttribute('role', 'group');
    KB.rows = document.createElement('div'); KB.rows.className = 'rows';
    el.appendChild(KB.rows);
    if (haptics.canTick) {
      const tick = KB.tick = makeTick();
      tick.className = 'kbtick';
      el.appendChild(tick);
    }
    for (const type of ['click', 'mousedown', 'mouseup', 'input', 'change']) el.addEventListener(type, e => e.stopPropagation());
    el.addEventListener('pointerdown', kbdDown, { passive: false });
    el.addEventListener('pointermove', kbdMove, { passive: false });
    el.addEventListener('pointerup', kbdUp, { passive: false });
    el.addEventListener('pointercancel', kbdCancel, { passive: false });
    const guard = (e) => { if (!haptics.ticking()) e.preventDefault(); };
    el.addEventListener('touchstart', guard, { passive: false });
    el.addEventListener('touchmove', guard, { passive: false });
    // The globe key works on the lift of the finger, in touchend: iOS only brings its keyboard up from a real touch.
    el.addEventListener('touchend', (e) => {
      const tch = e.changedTouches && e.changedTouches[0];
      const k = tch && kbdKeyAt(tch.clientX, tch.clientY);
      if (k && k.id === 'globe' && !KB.pop) useIosKeyboard();
      guard(e);
    }, { passive: false });
    panel.appendChild(el);

    // Choosing a text field (with the pad, or a finger on the page) brings the keyboard; leaving it takes it away.
    document.addEventListener('focusin', () => {
      if (!state.enabled || !prefs.ownKeyboard) return;
      const a = deepActive();
      if (!isTypeable(a) || a === KB.ios) return;
      quietIosKeyboard(a);
      kbdShow(a);
    }, true);
    document.addEventListener('focusout', () => {
      setTimeout(() => {
        const a = deepActive();
        if (KB.ios && a !== KB.ios) KB.ios = null;
        restoreInputModes(KB.open ? a : null);
        if (!KB.open || a === KB.field) return;
        if (state.enabled && prefs.ownKeyboard && isTypeable(a) && a !== KB.ios) { quietIosKeyboard(a); kbdShow(a); }
        else kbdHide();
      }, 0);
    }, true);
  }

  function kbdShow(field) {
    if (!state.enabled || !KB.el) return;
    KB.field = field;
    const numeric = field.localName === 'input' && /^(number|tel)$/i.test(field.type) || /^(numeric|decimal|tel)$/i.test(KB.modes.get(field) || '');
    if (!KB.open) {
      KB.layer = numeric ? 'num' : 'abc';
      KB.open = true;
      dropTouches([...state.touches.keys()]);
      state.panel.classList.add('typing');
      state.keyboardBtn?.classList.add('active');
      KB.el.classList.toggle('ticks', haptics.ticking());
    }
    KB.shift = kbdWantsCap() ? 1 : 0;
    kbdRender();
  }

  function kbdHide() {
    if (!KB.open) return;
    KB.open = false;
    kbdClosePop();
    for (const d of KB.down.values()) clearTimeout(d.timer), clearInterval(d.repeat);
    KB.down.clear();
    state.panel.classList.remove('typing');
    state.keyboardBtn?.classList.remove('active');
  }

  /** The keyboard button and the four-finger tap: the keyboard comes and goes. */
  function kbdToggle() {
    if (KB.open) { kbdHide(); return; }
    const a = deepActive();
    if (prefs.ownKeyboard && isTypeable(a)) { quietIosKeyboard(a); kbdShow(a); return; }
    showKeyboard();
    if (!isPro()) proHint(null, t('wideKeyboard'));
  }

  function useIosKeyboard() {
    const f = KB.field;
    kbdHide();
    if (!f) return;
    KB.ios = f;
    restoreInputModes(null);
    try { f.blur(); f.focus({ preventScroll: true }); } catch {}
  }

  // ── Tabs and search (Foldboard Pro) ─────────────────────────────────────────
  // Safari's own bar and its tabs belong to Safari: neither a web page nor an extension can reach them, so no cursor
  // can touch them. The pad has its own instead. The tabs button shows the tabs of this window in place of the pad
  // (switch to one, close one, open a new one); a touch on the address at the top of the pad turns it into a field
  // to search or to go to a site, typed with the pad's keyboard. The tabs come from the background script
  // (background.js: browser.tabs); without the extension (bookmarklet), only this page is listed.
  const TABS = { el: null, newTab: false, asked: 0 };

  function tabsBuild(panel, urlCapsule) {
    const el = TABS.el = document.createElement('div');
    el.id = 'tabs';
    el.setAttribute('role', 'list');
    panel.appendChild(el);
    // A touch on the address (not on its reload button) opens the field.
    urlCapsule.addEventListener('click', (e) => {
      if (state.panel.classList.contains('addr') || (e.target.closest && e.target.closest('.url-reload'))) return;
      addrOpen(false);
    });
    state.addrCancel.onclick = (e) => { e.stopPropagation(); addrClose(); };
    const f = state.addrField;
    // The iOS keyboard (Foldpad keyboard off): its return key goes.
    f.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); addrGo(); } });
    f.addEventListener('search', () => addrGo());
    // The field left for something else of the pad or of the page: the address comes back.
    f.addEventListener('blur', () => setTimeout(() => {
      if (state.shadow.activeElement !== f && state.panel.classList.contains('addr')) addrClose(true);
    }, 0));
  }

  /** Asks the background script; null where there is none (bookmarklet, userscript) or it does not answer. */
  function askExtension(msg) {
    const api = globalThis.browser ?? globalThis.chrome;
    if (!api || !api.runtime || !api.runtime.sendMessage || !api.runtime.id) return Promise.resolve(null);
    return new Promise((resolve) => {
      let done = false;
      const end = (v) => { if (!done) { done = true; resolve(v === undefined ? null : v); } };
      setTimeout(() => end(null), 1500);
      try {
        const p = api.runtime.sendMessage(msg, (r) => { void (api.runtime.lastError); end(r); });
        if (p && p.then) p.then(end, () => end(null));
      } catch { end(null); }
    });
  }

  async function tabsOpen() {
    if (!state.enabled) return;
    if (!isPro()) { proHint(null, t('tabsSearch')); return; }
    addrClose(true);
    kbdHide();
    state.panel.classList.add('tabs');
    dropTouches([...state.touches.keys()]);
    tabsRender([{ id: null, title: document.title || location.hostname, url: location.href, active: true }]);
    const at = ++TABS.asked;
    const list = await askExtension({ type: 'tabs?' });
    if (at !== TABS.asked || !state.panel.classList.contains('tabs')) return;
    if (Array.isArray(list) && list.length) tabsRender(list);
  }

  function tabsClose() {
    if (!state.panel) return;
    state.panel.classList.remove('tabs');
    if (TABS.el) TABS.el.textContent = '';
  }

  function tabsRender(list) {
    const el = TABS.el;
    el.textContent = '';
    const hostOf = (u) => { try { const x = new URL(u); return x.hostname || u; } catch { return u || ''; } };
    for (const tab of list) {
      const row = document.createElement('div');
      row.className = 'tab' + (tab.active ? ' current' : '');
      row.setAttribute('role', 'listitem');
      const txt = document.createElement('div'); txt.className = 'txt';
      const ttl = document.createElement('span'); ttl.className = 'ttl'; ttl.textContent = tab.title || hostOf(tab.url) || t('newTab');
      const hst = document.createElement('span'); hst.className = 'hst'; hst.textContent = hostOf(tab.url);
      txt.append(ttl, hst);
      row.appendChild(txt);
      if (tab.id != null) {
        const x = $(`<button class="x" title="${t('closeTab')}" aria-label="${t('closeTab')}">` + Icons.close + '</button>');
        x.onclick = async (e) => {
          e.stopPropagation();
          row.remove();
          await askExtension({ type: 'tab-close', id: tab.id });
          if (!tab.active) tabsOpen();
        };
        row.appendChild(x);
      }
      row.addEventListener('click', () => {
        tabsClose();
        if (!tab.active && tab.id != null) askExtension({ type: 'tab', id: tab.id });
      });
      el.appendChild(row);
    }
    const add = document.createElement('button');
    add.className = 'tab new';
    add.innerHTML = Icons.plus;
    add.appendChild(document.createTextNode(t('newTab')));
    add.onclick = () => addrOpen(true);
    el.appendChild(add);
  }

  /** The address at the top of the pad becomes a field, ready to be typed in. */
  /** Drag the grip: the pad grows or shrinks under the finger; let go, the size is kept (as `padSize`).
   *  A touch that does not move is a touch on what lies under the grip (the address). */
  function gripBuild(panel) {
    const grip = document.createElement('div');
    grip.id = 'grip';
    grip.setAttribute('role', 'separator');
    grip.setAttribute('aria-orientation', 'horizontal');
    grip.setAttribute('aria-label', t('resizePad'));
    panel.appendChild(grip);
    let start = null;
    grip.addEventListener('pointerdown', (e) => {
      e.preventDefault(); e.stopPropagation();
      try { grip.setPointerCapture(e.pointerId); } catch {}
      start = { y: e.clientY, x: e.clientX, h: state.panelHeight, moved: false };
    });
    grip.addEventListener('pointermove', (e) => {
      if (!start) return;
      const dy = e.clientY - start.y;
      if (!start.moved && Math.abs(dy) < 6) return;
      if (!start.moved) { start.moved = true; state.resizing = true; state.panel.classList.add('resizing'); }
      const base = basePanelHeight(), size = clamp((start.h - dy) / base, PREF_RANGES.padSize[0], PREF_RANGES.padSize[1]);
      const h = computePanelHeight(size);
      state.panelHeight = h;
      state.panel.style.setProperty('--panel-height', `${h}px`);
      start.size = size;
    });
    const end = (e) => {
      if (!start) return;
      const s = start; start = null;
      if (s.moved) {
        state.resizing = false;
        state.panel.classList.remove('resizing');
        // Near the natural height, it snaps to it (folded: the lower screen, exactly).
        const size = Math.abs(s.size - 1) < 0.04 ? 1 : Math.round(s.size * 100) / 100;
        savePrefs({ padSize: size });
        updatePanelGeometry(false);
        return;
      }
      if (e.type !== 'pointerup') return;
      grip.style.pointerEvents = 'none';
      const under = state.shadow.elementFromPoint(s.x, s.y);
      grip.style.pointerEvents = '';
      if (under && under !== grip && typeof under.click === 'function') under.click();
    };
    grip.addEventListener('pointerup', end);
    grip.addEventListener('pointercancel', end);
  }

  /** The cursor pushed against the top: the pad's own address lights up, with a word on Safari's bar (once a page). */
  function beckonAddress() {
    state.pushUp = 0;
    if (state.beckoned || !state.urlCapsule || state.panel.classList.contains('addr')) return;
    state.beckoned = true;
    const c = state.urlCapsule;
    c.classList.remove('beckon'); void c.offsetWidth; c.classList.add('beckon');
    setTimeout(() => c.classList.remove('beckon'), 2600);
    showGestureHint(t('safariBar'));
  }

  function addrOpen(newTab) {
    if (!state.enabled) return;
    if (!isPro()) { proHint(null, t('tabsSearch')); return; }
    tabsClose();
    TABS.newTab = !!newTab;
    const f = state.addrField;
    f.placeholder = newTab ? t('newTabSearch') : t('searchOrAddress');
    f.value = newTab ? '' : location.href;
    // With the Foldpad keyboard, iOS must not bring its own as the field takes the focus.
    if (prefs.ownKeyboard) f.setAttribute('inputmode', 'none'); else f.removeAttribute('inputmode');
    state.panel.classList.add('addr');
    try { f.focus({ preventScroll: true }); f.select(); } catch {}
    if (prefs.ownKeyboard) kbdShow(f);
  }

  function addrClose(keepKeyboard) {
    if (!state.panel || !state.panel.classList.contains('addr')) return;
    state.panel.classList.remove('addr');
    const f = state.addrField;
    if (KB.field === f) { if (!keepKeyboard || deepActive() === f) kbdHide(); KB.field = null; }
    if (state.shadow.activeElement === f) try { f.blur(); } catch {}
  }

  function addrGo() {
    if (!state.panel.classList.contains('addr')) return;
    const url = addressFor(state.addrField.value);
    if (!url) return;
    const inNewTab = TABS.newTab;
    addrClose();
    if (inNewTab) {
      askExtension({ type: 'tab-new', url }).then((ok) => { if (!ok) window.open(url, '_blank'); });
    } else location.assign(url);
  }

  /** What was typed, as an address: a site (with or without https://), else a search with the chosen engine. */
  function addressFor(text) {
    const s = String(text || '').trim();
    if (!s) return '';
    if (/^https?:\/\/\S+$/i.test(s)) return s;
    if (!/\s/.test(s) && (/^localhost(:\d+)?(\/\S*)?$/i.test(s) || /^[\w-]+(\.[\w-]+)*\.[a-z]{2,}(:\d+)?([/?#]\S*)?$/i.test(s) || /^\d{1,3}(\.\d{1,3}){3}(:\d+)?([/?#]\S*)?$/.test(s))) return 'https://' + s;
    return (SEARCH[prefs.searchEngine] || SEARCH.google).replace('%s', encodeURIComponent(s));
  }

  // ── Keys ──
  function kbdRows() {
    const L = KB.layer, up = KB.shift > 0;
    const chars = (s) => [...s].map(c => ({ id: 'c', ch: up && L === 'abc' ? c.toUpperCase() : c, more: KB_MORE[c] }));
    const src = L === 'abc' ? kbLetters() : L === 'num' ? kbNum() : KB_SYM;
    const r3 = L === 'abc'
      ? [{ id: 'shift', w: 1.45, fn: true }, ...chars(src[2]), { id: 'back', w: 1.45, fn: true }]
      : [{ id: L === 'num' ? 'sym' : 'num', label: L === 'num' ? '#+=' : '123', w: 1.45, fn: true }, ...chars(src[2]).map(k => ({ ...k, w: 1.3 })), { id: 'back', w: 1.45, fn: true }];
    return [
      chars(src[0]),
      chars(src[1]),
      r3,
      [{ id: L === 'abc' ? 'num' : 'abc', label: L === 'abc' ? '123' : 'ABC', w: 1.4, fn: true },
        { id: 'globe', w: 1.1, fn: true },
        { id: 'space', label: t('space'), w: 5 },
        { id: 'left', w: 1, fn: true }, { id: 'right', w: 1, fn: true },
        { id: 'enter', w: 1.8, fn: true, blue: true }],
    ];
  }

  function kbdRender() {
    if (!KB.el) return;
    const rows = kbdRows(), box = KB.rows;
    box.textContent = '';
    KB.keys = [];
    const widest = Math.max(...rows.slice(0, 2).map(r => r.length));
    rows.forEach((row, ri) => {
      const line = document.createElement('div');
      line.className = 'row';
      // A shorter row of letters sits in the middle, as on a real keyboard.
      const pad = ri < 2 ? (widest - row.length) / 2 : 0;
      if (pad > 0) line.appendChild(Object.assign(document.createElement('span'), { className: 'gap', style: `flex-grow:${pad}` }));
      for (const k of row) {
        const el = document.createElement('div');
        el.className = 'k' + (k.fn ? ' fn' : '') + (k.blue ? ' blue' : '') + (k.id === 'space' ? ' space' : '');
        el.style.flexGrow = String(k.w || 1);
        if (k.id === 'c') el.textContent = k.ch;
        else if (k.id === 'shift') { el.innerHTML = KB.shift === 2 ? KB_ICONS.lock : KB.shift ? KB_ICONS.shiftOn : KB_ICONS.shift; el.classList.toggle('lit', KB.shift > 0); }
        else if (KB_ICONS[k.id]) el.innerHTML = KB_ICONS[k.id];
        else el.textContent = k.label || '';
        line.appendChild(el);
        KB.keys.push({ ...k, el, rect: null });
      }
      if (pad > 0) line.appendChild(Object.assign(document.createElement('span'), { className: 'gap', style: `flex-grow:${pad}` }));
      box.appendChild(line);
    });
    KB.rectsAt = 0;
  }

  /** The key under a point; between keys, the nearest one: there is no dead space on a keyboard. */
  function kbdKeyAt(x, y) {
    if (!KB.rectsAt || performance.now() - KB.rectsAt > 1000) { for (const k of KB.keys) k.rect = k.el.getBoundingClientRect(); KB.rectsAt = performance.now(); }
    let best = null, bd = Infinity;
    for (const k of KB.keys) {
      const r = k.rect, dx = Math.max(r.left - x, 0, x - r.right), dy = Math.max(r.top - y, 0, y - r.bottom), d = dx * dx + dy * dy;
      if (d < bd) { bd = d; best = k; }
    }
    return bd < 40 * 40 ? best : null;
  }

  function kbdDown(e) {
    quiet(e);
    try { KB.el.setPointerCapture(e.pointerId); } catch {}
    const k = kbdKeyAt(e.clientX, e.clientY);
    if (!k) return;
    // A second finger lands before the first one lifted: the first key is typed now, in order.
    for (const [id, d] of KB.down) if (!d.done && d.key.id === 'c') { kbdType(d.key.ch); d.done = true; d.key.el.classList.remove('on'); clearTimeout(d.timer); }
    const d = { key: k, x0: e.clientX, done: false, timer: null, repeat: null };
    KB.down.set(e.pointerId, d);
    k.el.classList.add('on');
    if (!KB.field || !KB.field.isConnected) return;
    const hold = (fn) => { fn(); d.timer = setTimeout(() => { d.repeat = setInterval(fn, 70); }, 420); };
    switch (k.id) {
      case 'back': d.done = true; hold(() => kbdKey('Backspace', 8, () => kbdExec('delete'))); break;
      case 'left': d.done = true; hold(() => kbdArrow(-1)); break;
      case 'right': d.done = true; hold(() => kbdArrow(1)); break;
      case 'shift': {
        d.done = true;
        const now = performance.now();
        KB.shift = KB.shift === 2 ? 0 : now - KB.lastShift < 320 ? 2 : KB.shift ? 0 : 1;
        KB.lastShift = now; kbdRender(); break;
      }
      case 'num': case 'sym': case 'abc': d.done = true; KB.layer = k.id; kbdRender(); break;
      case 'c':
        if (k.more) d.timer = setTimeout(() => kbdOpenPop(d), 380);
        break;
    }
  }

  function kbdMove(e) {
    const d = KB.down.get(e.pointerId);
    if (!d) return;
    quiet(e);
    if (KB.pop && KB.pop.d === d) { kbdPickPop(e.clientX); return; }
    // Sliding to the next key before lifting types that one, as on iPhone.
    if (d.done || d.key.id !== 'c') return;
    const k = kbdKeyAt(e.clientX, e.clientY);
    if (k && k !== d.key && k.id === 'c') { d.key.el.classList.remove('on'); clearTimeout(d.timer); d.key = k; k.el.classList.add('on'); if (k.more) d.timer = setTimeout(() => kbdOpenPop(d), 380); }
  }

  function kbdUp(e) {
    const d = KB.down.get(e.pointerId);
    if (!d) return;
    quiet(e);
    KB.down.delete(e.pointerId);
    clearTimeout(d.timer); clearInterval(d.repeat);
    d.key.el.classList.remove('on');
    if (KB.pop && KB.pop.d === d) { const ch = KB.pop.choice; kbdClosePop(); if (ch) kbdType(ch); return; }
    if (d.done) return;
    switch (d.key.id) {
      case 'c': kbdType(d.key.ch); break;
      case 'space': kbdSpace(); break;
      case 'enter': kbdEnter(); break;
    }
  }

  function kbdCancel(e) {
    const d = KB.down.get(e.pointerId);
    if (!d) return;
    KB.down.delete(e.pointerId);
    clearTimeout(d.timer); clearInterval(d.repeat);
    d.key.el.classList.remove('on');
    if (KB.pop && KB.pop.d === d) kbdClosePop();
  }

  // The variants of a key, above it: the finger slides to one and lifts.
  function kbdOpenPop(d) {
    const up = KB.shift > 0, list = [...d.key.more].map(c => up ? c.toUpperCase() : c);
    const pop = document.createElement('div');
    pop.className = 'pop';
    for (const c of list) pop.appendChild(Object.assign(document.createElement('span'), { textContent: c }));
    KB.el.appendChild(pop);
    const kr = d.key.el.getBoundingClientRect(), br = KB.el.getBoundingClientRect(), pw = pop.offsetWidth, ph = pop.offsetHeight;
    const left = Math.max(4, Math.min(br.width - pw - 4, kr.left - br.left + kr.width / 2 - pw / 2));
    pop.style.left = left + 'px';
    pop.style.top = Math.max(-ph + 8, kr.top - br.top - ph - 6) + 'px';
    KB.pop = { el: pop, d, list, choice: list[0], cells: [...pop.children] };
    kbdPickPop(d.x0);
  }
  function kbdPickPop(x) {
    const p = KB.pop;
    let i = 0, bd = Infinity;
    p.cells.forEach((c, j) => { const r = c.getBoundingClientRect(), dx = Math.abs(x - (r.left + r.width / 2)); if (dx < bd) { bd = dx; i = j; } });
    p.cells.forEach((c, j) => c.classList.toggle('hot', j === i));
    p.choice = p.list[i];
  }
  function kbdClosePop() { if (KB.pop) { KB.pop.el.remove(); KB.pop = null; } }

  // ── Typing into the page ──
  function kbdTarget() {
    const f = KB.field;
    if (!f || !f.isConnected) return null;
    if (deepActive() !== f) { try { f.focus({ preventScroll: true }); } catch {} }
    return f;
  }

  /** A key as the page hears it: keydown (which the page may cancel), the action, keyup. */
  function kbdKey(key, keyCode, action) {
    const f = kbdTarget();
    if (!f) return;
    // The pad's own field: nobody else listens to its keys.
    if (f === state.addrField) { action(); haptics.pulse && haptics.pulse('key'); return; }
    const ev = (type) => {
      const e = new KeyboardEvent(type, { key, code: keyCode >= 65 && keyCode <= 90 ? 'Key' + key.toUpperCase() : key.length === 1 ? '' : key, bubbles: true, cancelable: true, composed: true });
      try { Object.defineProperty(e, 'keyCode', { get: () => keyCode }); Object.defineProperty(e, 'which', { get: () => keyCode }); } catch {}
      f.dispatchEvent(e);
      return e;
    };
    const down = ev('keydown');
    if (!down.defaultPrevented && (key.length === 1 || key === 'Enter')) { if (ev('keypress').defaultPrevented) { ev('keyup'); return; } }
    if (!down.defaultPrevented) action();
    ev('keyup');
    haptics.pulse && haptics.pulse('key');
  }

  function kbdExec(cmd, value) {
    const f = KB.field, doc = f.ownerDocument;
    let ok = false;
    try { ok = doc.execCommand(cmd, false, value); } catch {}
    if (ok || !('setRangeText' in f)) return;
    // Where execCommand does nothing (some fields), the text is changed by hand, and the page told.
    let s = f.selectionStart ?? f.value.length, e = f.selectionEnd ?? s;
    if (cmd === 'delete') { if (s === e) { if (s === 0) return; s -= 1; } f.setRangeText('', s, e, 'end'); }
    else f.setRangeText(value, s, e, 'end');
    f.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: cmd === 'delete' ? 'deleteContentBackward' : 'insertText', data: cmd === 'delete' ? null : value }));
  }

  function kbdType(ch) {
    const code = /^[a-z]$/i.test(ch) ? ch.toUpperCase().charCodeAt(0) : /^[0-9]$/.test(ch) ? ch.charCodeAt(0) : 0;
    kbdKey(ch, code, () => kbdExec('insertText', ch));
    if (KB.shift === 1) KB.shift = 0;
    kbdAfterTyping();
  }

  function kbdSpace() {
    const now = performance.now(), before = kbdTextBefore();
    // Two spaces in a row after a word: a full stop, as on iPhone.
    if (now - KB.lastSpace < 450 && before && /[\p{L}\p{N}] $/u.test(before)) {
      kbdKey('Backspace', 8, () => kbdExec('delete'));
      kbdKey('.', 190, () => kbdExec('insertText', '. '));
      KB.lastSpace = 0;
    } else {
      kbdKey(' ', 32, () => kbdExec('insertText', ' '));
      KB.lastSpace = now;
    }
    if (KB.layer !== 'abc') KB.layer = 'abc';
    kbdAfterTyping(true);
  }

  function kbdEnter() {
    const f = KB.field;
    if (!f) return;
    if (f === state.addrField) { addrGo(); return; }
    kbdKey('Enter', 13, () => {
      if (f.localName === 'input') {
        const form = f.form;
        if (form) { try { form.requestSubmit ? form.requestSubmit() : form.submit(); } catch {} }
      } else if (f.localName === 'textarea') kbdExec('insertText', '\n');
      else kbdExec('insertParagraph');
    });
    kbdAfterTyping(true);
  }

  function kbdArrow(dir) {
    const f = kbdTarget();
    if (!f) return;
    kbdKey(dir < 0 ? 'ArrowLeft' : 'ArrowRight', dir < 0 ? 37 : 39, () => {
      if ('setSelectionRange' in f && f.selectionStart != null) {
        const s = f.selectionStart, e = f.selectionEnd, p = s !== e ? (dir < 0 ? s : e) : Math.max(0, Math.min(f.value.length, s + dir));
        try { f.setSelectionRange(p, p); } catch {}
      } else {
        try { f.ownerDocument.getSelection().modify('move', dir < 0 ? 'backward' : 'forward', 'character'); } catch {}
      }
    });
    kbdAfterTyping(true);
  }

  function kbdTextBefore() {
    const f = KB.field;
    if (!f) return null;
    try {
      if ('selectionStart' in f && f.selectionStart != null) return f.value.slice(Math.max(0, f.selectionStart - 40), f.selectionStart);
      const sel = f.ownerDocument.getSelection();
      if (!sel || !sel.rangeCount) return null;
      const r = f.ownerDocument.createRange(); r.setStart(f, 0); r.setEnd(sel.anchorNode, sel.anchorOffset);
      return r.toString().slice(-40);
    } catch { return null; }
  }

  /** Capital at the start of a sentence, where the field allows it (as iOS does). */
  function kbdWantsCap() {
    const f = KB.field;
    if (!f || KB.layer !== 'abc') return false;
    const ac = (f.getAttribute('autocapitalize') || '').toLowerCase();
    if (ac === 'off' || ac === 'none' || ac === 'characters') return ac === 'characters';
    if (f.localName === 'input' && !/^(text|search|)$/i.test(f.type || '')) return false;
    const before = kbdTextBefore();
    return before !== null && (before === '' || /[.!?…]\s+$/.test(before) || /\n\s*$/.test(before));
  }

  function kbdAfterTyping(keepLayer) {
    if (KB.shift !== 2) KB.shift = kbdWantsCap() ? 1 : 0;
    kbdRender();
  }

  // ── Momentum Scrolling ────────────────────────────────────────────────────
  /** The page glides on after the fingers leave: `vx`, `vy` in px per ms, slowing down exponentially with time. */
  function startMomentum(targetEl, vx, vy, wheelTarget) {
    cancelMomentum();
    const m = state.momentum;
    const cap = CONFIG.momentumMaxSpeed, speed = Math.hypot(vx, vy);
    if (speed > cap) { vx *= cap / speed; vy *= cap / speed; }
    m.targetEl = targetEl; m.wheelTarget = wheelTarget; m.vx = vx; m.vy = vy;
    let last = performance.now(), restX = 0, restY = 0;
    const tau = CONFIG.momentumTauMs;

    function step(now) {
      m.rafId = null;
      if (Math.hypot(m.vx, m.vy) < CONFIG.momentumStopSpeed) { m.targetEl = null; return; }
      const dt = Math.min(48, Math.max(0, now - last)); last = now;
      // Exactly the distance the decaying speed covers in dt: the glide is the same whatever the frame rate.
      const decay = Math.exp(-dt / tau);
      restX += m.vx * tau * (1 - decay); restY += m.vy * tau * (1 - decay);
      m.vx *= decay; m.vy *= decay;
      // Whole pixels only, the rest is kept for the next frame: a slow end of glide still moves, smoothly.
      const sx = Math.trunc(restX), sy = Math.trunc(restY);
      restX -= sx; restY -= sy;
      if (sx || sy) {
        { const k = (prefs.naturalScroll ? 1 : -1) / prefs.scrollRate; fx.slide(-sx * k, -sy * k); }
        const wt = m.wheelTarget && m.wheelTarget.isConnected ? m.wheelTarget : null;
        const moved = scrollPage(m.targetEl, wt, sx, sy, state.cursorX, state.cursorY);
        if (!moved) { m.targetEl = null; m.vx = m.vy = 0; return; } // at the end of the page
      }
      m.rafId = requestAnimationFrame(step);
    }
    m.rafId = requestAnimationFrame(step);
  }

  function cancelMomentum() {
    const m = state.momentum;
    if (m.rafId) cancelAnimationFrame(m.rafId);
    m.rafId = null; m.vx = 0; m.vy = 0; m.targetEl = null;
  }

  /** Scrolls what is under the cursor by (sx, sy): the page's own wheel handler first (maps, carousels…), the
   *  scroller itself otherwise. Returns whether anything moved (or a handler took the wheel). */
  function scrollPage(el, wheelTarget, sx, sy, x, y) {
    const before = scrollPosition(el);
    if (wheelTarget && dispatchWheelEvent(wheelTarget, sx, sy, x, y)) return true;
    // Some pages scroll themselves on a wheel without saying so (no preventDefault): scrolling again would go twice
    // as far, so a scroller that has already moved is left as it is.
    const mid = scrollPosition(el);
    if (mid.x !== before.x || mid.y !== before.y) return true;
    scrollContainerBy(el, sx, sy);
    const after = scrollPosition(el);
    return after.x !== before.x || after.y !== before.y;
  }

  function scrollPosition(el) {
    if (!el || el === document.scrollingElement || el === document.documentElement || el === document.body) return { x: window.scrollX, y: window.scrollY };
    return { x: el.scrollLeft, y: el.scrollTop };
  }

  /** Where a scroll gesture is: what the fingers moved, in the last moments (for the speed on release). */
  function noteScroll(g, sx, sy, now) {
    const list = g.scrollSamples || (g.scrollSamples = []);
    list.push({ t: now, x: sx, y: sy });
    while (list.length > 2 && now - list[0].t > 120) list.shift();
  }

  /** The speed of the fingers as they left the glass, px per ms; zero if they had stopped. */
  function releaseVelocity(g, now) {
    const list = g.scrollSamples;
    if (!list || !list.length) return { vx: 0, vy: 0 };
    const lastT = list[list.length - 1].t;
    const stale = now - lastT;
    if (stale > CONFIG.momentumStaleMs) return { vx: 0, vy: 0 };
    // Movement over the last ~100 ms, divided by the time it took (from the sample before the window).
    let x = 0, y = 0, from = lastT;
    for (let i = list.length - 1; i >= 0 && lastT - list[i].t <= 100; i--) { x += list[i].x; y += list[i].y; from = list[i].t; }
    const prev = list.find(s => s.t < from);
    const span = Math.max(16, lastT - (prev ? prev.t : from - 16));
    // A pause just before the lift lowers the speed: the glide matches what the fingers were doing at the end.
    const fade = stale <= 20 ? 1 : 1 - (stale - 20) / (CONFIG.momentumStaleMs - 20);
    return { vx: x / span * fade, vy: y / span * fade };
  }

  // Dispatch wheel event for momentum too
  function dispatchWheelEvent(target, deltaX, deltaY, clientX, clientY, ctrlKey = false) {
    if (!target) return false;
    try {
      const evt = new WheelEvent('wheel', {
        deltaX, deltaY,
        deltaMode: 0, // pixels
        clientX, clientY,
        bubbles: true, cancelable: true, composed: true,
        ctrlKey,
        view: target.ownerDocument.defaultView || window,
      });
      target.dispatchEvent(evt);
      return evt.defaultPrevented;
    } catch {
      return false;
    }
  }

  // ── Scrollable Element Finding ────────────────────────────────────────────
  function findScrollableAncestor(el) {
    while (el && el !== document.body) {
      const style = getComputedStyle(el);
      const overflowY = style.overflowY;
      const overflowX = style.overflowX;
      const isScrollableY = (overflowY === 'auto' || overflowY === 'scroll') && el.scrollHeight > el.clientHeight;
      const isScrollableX = (overflowX === 'auto' || overflowX === 'scroll') && el.scrollWidth > el.clientWidth;
      if (isScrollableY || isScrollableX) return el;
      el = el.parentElement;
    }
    return document.scrollingElement;
  }

  // ── Text Selection Helpers ────────────────────────────────────────────────
  function getCaretRangeFromPoint(x, y) {
    const doc = document;
    if (doc.caretRangeFromPoint) {
      return doc.caretRangeFromPoint(x, y);
    }
    if (doc.caretPositionFromPoint) {
      const pos = doc.caretPositionFromPoint(x, y);
      if (pos) {
        const range = doc.createRange();
        range.setStart(pos.offsetNode, pos.offset);
        range.collapse(true);
        return range;
      }
    }
    return null;
  }

  function isTextNode(node) {
    return node && node.nodeType === Node.TEXT_NODE;
  }

  function isEditableElement(el) {
    if (!el) return false;
    const tag = el.tagName.toLowerCase();
    return tag === 'input' || tag === 'textarea' || tag === 'select' || el.isContentEditable;
  }

  function selectWordAtCaret(range) {
    try {
      const sel = window.getSelection();
      if (!sel || range.collapsed === false) return false;
      sel.removeAllRanges();
      sel.addRange(range);
      // Use Selection.modify to select word
      const success = sel.modify('move', 'backward', 'word') && sel.modify('extend', 'forward', 'word');
      if (!success) {
        // Fallback: manually expand range to word boundaries
        const textNode = range.startContainer;
        if (isTextNode(textNode)) {
          const text = textNode.textContent;
          let start = range.startOffset;
          let end = range.startOffset;
          // Expand backward
          while (start > 0 && /\w/.test(text[start - 1])) start--;
          // Expand forward
          while (end < text.length && /\w/.test(text[end])) end++;
          if (start !== end) {
            range.setStart(textNode, start);
            range.setEnd(textNode, end);
            sel.removeAllRanges();
            sel.addRange(range);
            return true;
          }
        }
      }
      return true;
    } catch {
      return false;
    }
  }

  function selectParagraphAtCaret(range) {
    try {
      const sel = window.getSelection();
      if (!sel) return false;
      // Find the block element containing the caret
      let node = range.startContainer;
      if (isTextNode(node)) node = node.parentElement;
      while (node && node !== document.body) {
        const tag = node.tagName.toLowerCase();
        if (['p', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'td', 'div'].includes(tag)) {
          const hasText = node.textContent.trim().length > 0;
          if (hasText) {
            sel.removeAllRanges();
            const newRange = document.createRange();
            newRange.selectNodeContents(node);
            sel.addRange(newRange);
            return true;
          }
        }
        node = node.parentElement;
      }
      return false;
    } catch {
      return false;
    }
  }

  function updateTextSelection(startX, startY, currentX, currentY) {
    const startRange = state.dragStartRange || getCaretRangeFromPoint(startX, startY);
    const endRange = getCaretRangeFromPoint(currentX, currentY);
    if (!startRange || !endRange) return false;
    try {
      const sel = window.getSelection();
      sel.removeAllRanges();
      // setBaseAndExtent uses the start/end nodes and offsets
      sel.setBaseAndExtent(
        startRange.startContainer, startRange.startOffset,
        endRange.startContainer, endRange.startOffset
      );
      return true;
    } catch {
      return false;
    }
  }

  // ── Gesture Hint ──────────────────────────────────────────────────────────
  // ── Translations (11 languages, picked from the device language) ─────────
  const STRINGS = {"en":{"click":"Click","doubleClick":"Double-click","tripleClick":"Triple-click","rightClick":"Right-click","middleClick":"Middle click","drag":"Drag","drag3":"Three-finger drag","longPress":"Long press","scroll":"Scroll","back":"Back","forward":"Forward","top":"Top of page","bottom":"Bottom of page","keyboard":"Keyboard","hide":"Hide","zoom":"Zoom","rotate":"Rotate","reload":"Reload","speed":"Speed","close":"Close","enable":"Turn on Foldpad","showKeyboard":"Show keyboard","closeApp":"Close Foldpad","openLink":"Open Link","openLinkTab":"Open Link in New Tab","copyLink":"Copy Link","openImage":"Open Image in New Tab","copyImage":"Copy Image Address","cut":"Cut","copy":"Copy","paste":"Paste","selectAll":"Select All","copied":"Copied","noPaste":"Nothing to paste","space":"space","wideKeyboard":"Full-width keyboard","tabs":"Tabs","searchOrAddress":"Search or enter website","newTab":"New Tab","cancel":"Cancel","closeTab":"Close Tab","tabsSearch":"Tabs and search","newTabSearch":"New tab: search or enter website","safariBar":"Safari’s bar is out of reach: tap the address on the trackpad","resizePad":"Drag to resize the trackpad"},"fr":{"click":"Clic","doubleClick":"Double-clic","tripleClick":"Triple-clic","rightClick":"Clic droit","middleClick":"Clic milieu","drag":"Glisser","drag3":"Glisser à 3 doigts","longPress":"Appui long","scroll":"Défilement","back":"Précédent","forward":"Suivant","top":"Haut de page","bottom":"Bas de page","keyboard":"Clavier","hide":"Masquer","zoom":"Zoom","rotate":"Rotation","reload":"Recharger","speed":"Vitesse","close":"Fermer","enable":"Activer Foldpad","showKeyboard":"Afficher le clavier","closeApp":"Fermer Foldpad","openLink":"Ouvrir le lien","openLinkTab":"Ouvrir dans un nouvel onglet","copyLink":"Copier le lien","openImage":"Ouvrir l’image dans un nouvel onglet","copyImage":"Copier l’adresse de l’image","cut":"Couper","copy":"Copier","paste":"Coller","selectAll":"Tout sélectionner","copied":"Copié","noPaste":"Rien à coller","space":"espace","wideKeyboard":"Clavier pleine largeur","tabs":"Onglets","searchOrAddress":"Rechercher ou saisir un site web","newTab":"Nouvel onglet","cancel":"Annuler","closeTab":"Fermer l’onglet","tabsSearch":"Onglets et recherche","newTabSearch":"Nouvel onglet : rechercher ou saisir un site","safariBar":"La barre de Safari est hors d’atteinte : touchez l’adresse du pavé","resizePad":"Glisser pour changer la taille du pavé"},"de":{"click":"Klick","doubleClick":"Doppelklick","tripleClick":"Dreifachklick","rightClick":"Rechtsklick","middleClick":"Mittelklick","drag":"Ziehen","drag3":"Mit drei Fingern ziehen","longPress":"Langes Drücken","scroll":"Scrollen","back":"Zurück","forward":"Vorwärts","top":"Seitenanfang","bottom":"Seitenende","keyboard":"Tastatur","hide":"Ausblenden","zoom":"Zoom","rotate":"Drehen","reload":"Neu laden","speed":"Tempo","close":"Schließen","enable":"Foldpad aktivieren","showKeyboard":"Tastatur einblenden","closeApp":"Foldpad schließen","openLink":"Link öffnen","openLinkTab":"Link in neuem Tab öffnen","copyLink":"Link kopieren","openImage":"Bild in neuem Tab öffnen","copyImage":"Bildadresse kopieren","cut":"Ausschneiden","copy":"Kopieren","paste":"Einsetzen","selectAll":"Alles auswählen","copied":"Kopiert","noPaste":"Nichts zum Einsetzen","space":"Leerzeichen","wideKeyboard":"Tastatur in voller Breite","tabs":"Tabs","searchOrAddress":"Suchbegriff oder Website","newTab":"Neuer Tab","cancel":"Abbrechen","closeTab":"Tab schließen","tabsSearch":"Tabs und Suche","newTabSearch":"Neuer Tab: Suchbegriff oder Website","safariBar":"Die Leiste von Safari ist nicht erreichbar: Tippe auf die Adresse im Trackpad","resizePad":"Ziehen, um die Größe des Trackpads zu ändern"},"es":{"click":"Clic","doubleClick":"Doble clic","tripleClick":"Triple clic","rightClick":"Clic derecho","middleClick":"Clic central","drag":"Arrastrar","drag3":"Arrastrar con tres dedos","longPress":"Pulsación larga","scroll":"Desplazar","back":"Atrás","forward":"Adelante","top":"Inicio de la página","bottom":"Final de la página","keyboard":"Teclado","hide":"Ocultar","zoom":"Zoom","rotate":"Girar","reload":"Recargar","speed":"Velocidad","close":"Cerrar","enable":"Activar Foldpad","showKeyboard":"Mostrar teclado","closeApp":"Cerrar Foldpad","openLink":"Abrir enlace","openLinkTab":"Abrir enlace en una pestaña nueva","copyLink":"Copiar enlace","openImage":"Abrir imagen en una pestaña nueva","copyImage":"Copiar dirección de la imagen","cut":"Cortar","copy":"Copiar","paste":"Pegar","selectAll":"Seleccionar todo","copied":"Copiado","noPaste":"Nada que pegar","space":"espacio","wideKeyboard":"Teclado de ancho completo","tabs":"Pestañas","searchOrAddress":"Buscar o introducir sitio web","newTab":"Nueva pestaña","cancel":"Cancelar","closeTab":"Cerrar pestaña","tabsSearch":"Pestañas y búsqueda","newTabSearch":"Nueva pestaña: buscar o introducir sitio web","safariBar":"La barra de Safari queda fuera de alcance: toca la dirección del trackpad","resizePad":"Arrastra para cambiar el tamaño del trackpad"},"it":{"click":"Clic","doubleClick":"Doppio clic","tripleClick":"Triplo clic","rightClick":"Clic destro","middleClick":"Clic centrale","drag":"Trascina","drag3":"Trascina con tre dita","longPress":"Pressione prolungata","scroll":"Scorri","back":"Indietro","forward":"Avanti","top":"Inizio pagina","bottom":"Fine pagina","keyboard":"Tastiera","hide":"Nascondi","zoom":"Zoom","rotate":"Ruota","reload":"Ricarica","speed":"Velocità","close":"Chiudi","enable":"Attiva Foldpad","showKeyboard":"Mostra tastiera","closeApp":"Chiudi Foldpad","openLink":"Apri link","openLinkTab":"Apri link in un nuovo pannello","copyLink":"Copia link","openImage":"Apri immagine in un nuovo pannello","copyImage":"Copia indirizzo immagine","cut":"Taglia","copy":"Copia","paste":"Incolla","selectAll":"Seleziona tutto","copied":"Copiato","noPaste":"Niente da incollare","space":"spazio","wideKeyboard":"Tastiera a tutta larghezza","tabs":"Pannelli","searchOrAddress":"Cerca o inserisci sito web","newTab":"Nuovo pannello","cancel":"Annulla","closeTab":"Chiudi pannello","tabsSearch":"Pannelli e ricerca","newTabSearch":"Nuovo pannello: cerca o inserisci sito web","safariBar":"La barra di Safari è fuori portata: tocca l’indirizzo nel trackpad","resizePad":"Trascina per ridimensionare il trackpad"},"ja":{"click":"クリック","doubleClick":"ダブルクリック","tripleClick":"トリプルクリック","rightClick":"右クリック","middleClick":"中クリック","drag":"ドラッグ","drag3":"3本指ドラッグ","longPress":"長押し","scroll":"スクロール","back":"戻る","forward":"進む","top":"ページの先頭","bottom":"ページの末尾","keyboard":"キーボード","hide":"隠す","zoom":"ズーム","rotate":"回転","reload":"再読み込み","speed":"速度","close":"閉じる","enable":"Foldpadをオン","showKeyboard":"キーボードを表示","closeApp":"Foldpadを閉じる","openLink":"リンクを開く","openLinkTab":"リンクを新規タブで開く","copyLink":"リンクをコピー","openImage":"イメージを新規タブで開く","copyImage":"イメージのアドレスをコピー","cut":"カット","copy":"コピー","paste":"ペースト","selectAll":"すべてを選択","copied":"コピーしました","noPaste":"ペーストする内容がありません","space":"空白","wideKeyboard":"全幅キーボード","tabs":"タブ","searchOrAddress":"検索/Webサイト名入力","newTab":"新規タブ","cancel":"キャンセル","closeTab":"タブを閉じる","tabsSearch":"タブと検索","newTabSearch":"新規タブ：検索/Webサイト名入力","safariBar":"Safari のバーには届きません。トラックパッドのアドレスをタップしてください","resizePad":"ドラッグしてトラックパッドのサイズを変更"},"ko":{"click":"클릭","doubleClick":"더블 클릭","tripleClick":"트리플 클릭","rightClick":"오른쪽 클릭","middleClick":"가운데 클릭","drag":"드래그","drag3":"세 손가락 드래그","longPress":"길게 누르기","scroll":"스크롤","back":"뒤로","forward":"앞으로","top":"페이지 맨 위","bottom":"페이지 맨 아래","keyboard":"키보드","hide":"숨기기","zoom":"확대/축소","rotate":"회전","reload":"새로 고침","speed":"속도","close":"닫기","enable":"Foldpad 켜기","showKeyboard":"키보드 보기","closeApp":"Foldpad 닫기","openLink":"링크 열기","openLinkTab":"새로운 탭에서 링크 열기","copyLink":"링크 복사","openImage":"새로운 탭에서 이미지 열기","copyImage":"이미지 주소 복사","cut":"오려두기","copy":"복사하기","paste":"붙여넣기","selectAll":"전체 선택","copied":"복사됨","noPaste":"붙여넣을 내용 없음","space":"스페이스","wideKeyboard":"전체 너비 키보드","tabs":"탭","searchOrAddress":"검색 또는 웹 사이트 이름 입력","newTab":"새로운 탭","cancel":"취소","closeTab":"탭 닫기","tabsSearch":"탭과 검색","newTabSearch":"새로운 탭: 검색 또는 웹 사이트 이름 입력","safariBar":"Safari 막대에는 닿을 수 없습니다. 트랙패드의 주소를 탭하세요","resizePad":"드래그하여 트랙패드 크기 조절"},"zh-Hans":{"click":"单击","doubleClick":"双击","tripleClick":"三击","rightClick":"右键单击","middleClick":"中键单击","drag":"拖移","drag3":"三指拖移","longPress":"长按","scroll":"滚动","back":"后退","forward":"前进","top":"页面顶部","bottom":"页面底部","keyboard":"键盘","hide":"隐藏","zoom":"缩放","rotate":"旋转","reload":"重新载入","speed":"速度","close":"关闭","enable":"开启 Foldpad","showKeyboard":"显示键盘","closeApp":"关闭 Foldpad","openLink":"打开链接","openLinkTab":"在新标签页中打开链接","copyLink":"拷贝链接","openImage":"在新标签页中打开图像","copyImage":"拷贝图像地址","cut":"剪切","copy":"拷贝","paste":"粘贴","selectAll":"全选","copied":"已拷贝","noPaste":"没有可粘贴的内容","space":"空格","wideKeyboard":"全宽键盘","tabs":"标签页","searchOrAddress":"搜索或输入网站名称","newTab":"新建标签页","cancel":"取消","closeTab":"关闭标签页","tabsSearch":"标签页与搜索","newTabSearch":"新建标签页：搜索或输入网站名称","safariBar":"Safari 的地址栏无法触及：请轻点触控板上的地址","resizePad":"拖移以调整触控板大小"},"zh-Hant":{"click":"按一下","doubleClick":"按兩下","tripleClick":"按三下","rightClick":"右鍵按一下","middleClick":"中鍵按一下","drag":"拖移","drag3":"三指拖移","longPress":"長按","scroll":"捲動","back":"上一頁","forward":"下一頁","top":"頁面頂端","bottom":"頁面底部","keyboard":"鍵盤","hide":"隱藏","zoom":"縮放","rotate":"旋轉","reload":"重新載入","speed":"速度","close":"關閉","enable":"開啟 Foldpad","showKeyboard":"顯示鍵盤","closeApp":"關閉 Foldpad","openLink":"打開連結","openLinkTab":"在新分頁中打開連結","copyLink":"拷貝連結","openImage":"在新分頁中打開影像","copyImage":"拷貝影像位址","cut":"剪下","copy":"拷貝","paste":"貼上","selectAll":"全選","copied":"已拷貝","noPaste":"沒有可貼上的內容","space":"空格","wideKeyboard":"全寬鍵盤","tabs":"分頁","searchOrAddress":"搜尋或輸入網站名稱","newTab":"新增分頁","cancel":"取消","closeTab":"關閉分頁","tabsSearch":"分頁與搜尋","newTabSearch":"新增分頁：搜尋或輸入網站名稱","safariBar":"無法觸及 Safari 的列：請點一下觸控式軌跡板上的位址","resizePad":"拖移以調整觸控式軌跡板大小"},"pt":{"click":"Clique","doubleClick":"Clique duplo","tripleClick":"Clique triplo","rightClick":"Clique direito","middleClick":"Clique do meio","drag":"Arrastar","drag3":"Arrastar com três dedos","longPress":"Toque longo","scroll":"Rolar","back":"Voltar","forward":"Avançar","top":"Topo da página","bottom":"Fim da página","keyboard":"Teclado","hide":"Ocultar","zoom":"Zoom","rotate":"Girar","reload":"Recarregar","speed":"Velocidade","close":"Fechar","enable":"Ativar Foldpad","showKeyboard":"Mostrar teclado","closeApp":"Fechar Foldpad","openLink":"Abrir link","openLinkTab":"Abrir link em nova aba","copyLink":"Copiar link","openImage":"Abrir imagem em nova aba","copyImage":"Copiar endereço da imagem","cut":"Recortar","copy":"Copiar","paste":"Colar","selectAll":"Selecionar tudo","copied":"Copiado","noPaste":"Nada para colar","space":"espaço","wideKeyboard":"Teclado de largura total","tabs":"Abas","searchOrAddress":"Buscar ou digitar site","newTab":"Nova aba","cancel":"Cancelar","closeTab":"Fechar aba","tabsSearch":"Abas e busca","newTabSearch":"Nova aba: buscar ou digitar site","safariBar":"A barra do Safari está fora de alcance: toque no endereço do trackpad","resizePad":"Arraste para mudar o tamanho do trackpad"},"nl":{"click":"Klik","doubleClick":"Dubbelklik","tripleClick":"Driedubbele klik","rightClick":"Rechtsklik","middleClick":"Middelklik","drag":"Slepen","drag3":"Slepen met drie vingers","longPress":"Lang drukken","scroll":"Scrollen","back":"Terug","forward":"Vooruit","top":"Bovenaan pagina","bottom":"Onderaan pagina","keyboard":"Toetsenbord","hide":"Verberg","zoom":"Zoom","rotate":"Draai","reload":"Herlaad","speed":"Snelheid","close":"Sluit","enable":"Zet Foldpad aan","showKeyboard":"Toon toetsenbord","closeApp":"Sluit Foldpad","openLink":"Open link","openLinkTab":"Open link in nieuw tabblad","copyLink":"Kopieer link","openImage":"Open afbeelding in nieuw tabblad","copyImage":"Kopieer afbeeldingsadres","cut":"Knip","copy":"Kopieer","paste":"Plak","selectAll":"Selecteer alles","copied":"Gekopieerd","noPaste":"Niets om te plakken","space":"spatie","wideKeyboard":"Toetsenbord over de volle breedte","tabs":"Tabbladen","searchOrAddress":"Zoek of voer website in","newTab":"Nieuw tabblad","cancel":"Annuleer","closeTab":"Sluit tabblad","tabsSearch":"Tabbladen en zoeken","newTabSearch":"Nieuw tabblad: zoek of voer website in","safariBar":"De balk van Safari is buiten bereik: tik op het adres in het trackpad","resizePad":"Sleep om het trackpad groter of kleiner te maken"}};
  const LANG = (() => {
    for (const l of (navigator.languages || [navigator.language || 'en'])) {
      const t = String(l).toLowerCase();
      if (t.startsWith('zh')) return /hant|tw|hk|mo/.test(t) ? 'zh-Hant' : 'zh-Hans';
      const base = t.split('-')[0];
      if (STRINGS[base]) return base;
    }
    return 'en';
  })();
  const t = key => (STRINGS[LANG] && STRINGS[LANG][key]) || STRINGS.en[key] || key;

  function showGestureHint(text) {
    if (!GESTURES.hints.enabled) return;
    try { if (localStorage.getItem('foldpad:hints') === '0') return; } catch {}
    const hint = state.hintElement;
    if (!hint) return;
    hint.textContent = text;
    hint.classList.add('show');
    if (state.hintTimeout) clearTimeout(state.hintTimeout);
    state.hintTimeout = setTimeout(() => {
      hint.classList.remove('show');
    }, GESTURES.hints.durationMs);
  }

  /** A gesture of Foldboard Pro, without Pro: says so, once per gesture, and nothing else happens. */
  function proHint(g, what) {
    if (g) { if (g.proHinted) return; g.proHinted = true; }
    showGestureHint(`${what} · Foldboard Pro`);
  }

  function hideGestureHint() {
    if (state.hintElement) state.hintElement.classList.remove('show');
    if (state.hintTimeout) clearTimeout(state.hintTimeout);
  }

  // ── Edge Swipe Indicator ──────────────────────────────────────────────────
  function showEdgeSwipeIndicator(side, progress) {
    const indicator = state.edgeSwipeIndicator[side];
    if (!indicator) return;
    indicator.classList.add('show');
    // Scale arrow based on progress (0 to 1)
    const scale = 0.5 + 0.5 * Math.min(1, progress);
    indicator.querySelector('svg').style.transform = `scale(${scale})`;
  }

  function hideEdgeSwipeIndicators() {
    state.edgeSwipeIndicator.left.classList.remove('show');
    state.edgeSwipeIndicator.right.classList.remove('show');
  }

  // ── Zoom Management ───────────────────────────────────────────────────────
  function applyZoom(newZoom, centerX, centerY) {
    newZoom = clamp(newZoom, GESTURES.zoom.min, GESTURES.zoom.max);
    if (newZoom === state.zoom) return;

    const oldZoom = state.zoom;
    state.zoom = newZoom;

    // Apply CSS zoom to body (WebKit/Blink). While zoomed, clip horizontal
    // overflow on <html>: otherwise mobile browsers widen the layout viewport
    // and the fixed panel slides off-screen. Programmatic scrolling (our
    // two-finger pan) still works on overflow:hidden.
    const root = document.documentElement;
    if (newZoom !== 1 && state.savedOverflowX === undefined) {
      state.savedOverflowX = [root.style.overflowX, document.body.style.overflowX];
      root.style.overflowX = 'hidden';
      document.body.style.overflowX = 'hidden';
    }
    document.body.style.zoom = newZoom === 1 ? state.savedBodyZoom || '' : String(newZoom);
    if (newZoom === 1 && state.savedOverflowX !== undefined) {
      root.style.overflowX = state.savedOverflowX[0];
      document.body.style.overflowX = state.savedOverflowX[1];
      state.savedOverflowX = undefined;
    }

    // Keep the point under cursor fixed by adjusting scroll
    if (oldZoom !== newZoom) {
      const scrollX = window.scrollX;
      const scrollY = window.scrollY;
      const ratio = newZoom / oldZoom;
      window.scrollTo(
        centerX * ratio - centerX + scrollX,
        centerY * ratio - centerY + scrollY
      );
    }
  }

  function resetZoom() {
    if (state.zoom !== 1) {
      applyZoom(1, window.innerWidth / 2, window.innerHeight / 2);
    }
  }

  function toggleSmartZoom(centerX, centerY) {
    if (state.zoom === 1) {
      applyZoom(GESTURES.zoom.smartZoomLevel, centerX, centerY);
      showGestureHint(t('zoom') + ' 1.6×');
    } else {
      applyZoom(1, centerX, centerY);
      showGestureHint(t('zoom') + ' 1×');
    }
  }

  // ── HTML5 Drag and Drop ───────────────────────────────────────────────────
  function findDraggableAncestor(el) {
    while (el && el !== document.body) {
      if (el.draggable === true || el.getAttribute('draggable') === 'true') {
        return el;
      }
      el = el.parentElement;
    }
    return null;
  }

  function dispatchDragStart(sourceEl, clientX, clientY) {
    try {
      const dt = new DataTransfer();
      state.dragDataTransfer = dt;
      const evt = new DragEvent('dragstart', {
        bubbles: true, cancelable: true, composed: true,
        clientX, clientY, dataTransfer: dt,
        view: sourceEl.ownerDocument.defaultView || window,
      });
      sourceEl.dispatchEvent(evt);
      return !evt.defaultPrevented;
    } catch {
      return false;
    }
  }

  function dispatchDragEnter(targetEl, clientX, clientY) {
    try {
      const evt = new DragEvent('dragenter', {
        bubbles: true, cancelable: true, composed: true,
        clientX, clientY, dataTransfer: state.dragDataTransfer,
        view: targetEl.ownerDocument.defaultView || window,
      });
      targetEl.dispatchEvent(evt);
      return evt.defaultPrevented;
    } catch {
      return false;
    }
  }

  function dispatchDragOver(targetEl, clientX, clientY) {
    try {
      const evt = new DragEvent('dragover', {
        bubbles: true, cancelable: true, composed: true,
        clientX, clientY, dataTransfer: state.dragDataTransfer,
        view: targetEl.ownerDocument.defaultView || window,
      });
      targetEl.dispatchEvent(evt);
      return evt.defaultPrevented;
    } catch {
      return false;
    }
  }

  function dispatchDrop(targetEl, clientX, clientY) {
    try {
      const evt = new DragEvent('drop', {
        bubbles: true, cancelable: true, composed: true,
        clientX, clientY, dataTransfer: state.dragDataTransfer,
        view: targetEl.ownerDocument.defaultView || window,
      });
      targetEl.dispatchEvent(evt);
      return !evt.defaultPrevented;
    } catch {
      return false;
    }
  }

  function dispatchDragEnd(sourceEl, clientX, clientY) {
    try {
      const evt = new DragEvent('dragend', {
        bubbles: true, cancelable: true, composed: true,
        clientX, clientY, dataTransfer: state.dragDataTransfer,
        view: sourceEl.ownerDocument.defaultView || window,
      });
      sourceEl.dispatchEvent(evt);
    } catch {}
    state.dragDataTransfer = null;
  }

  // ── Gesture Management ────────────────────────────────────────────────────
  // One gesture = from the first finger down to the last finger up.
  // A "phase" restarts every time the number of fingers changes, so deltas
  // never jump when a finger is added or lifted.

  /** The fingers that take part in the gesture: all those on the glass but the resting ones. */
  function touchList() { return Array.from(state.touches.values()).filter(t => !t.resting); }
  function activeCount() { let n = 0; for (const t of state.touches.values()) if (!t.resting) n++; return n; }

  /** A new finger lands: any other that has lain still on the glass for a while (a thumb holding the phone, the side
   *  of the hand) rests from now on, and what it had begun alone (a long press) is dropped. */
  function restStillFingers(newId, now) {
    const g = state.gesture;
    if (state.dragMode || (g && (g.mode === 'drag' || g.mode === 'drag3'))) return false;
    let rested = false;
    for (const [id, t] of state.touches) {
      if (id === newId || t.resting || t.moved || now - t.downAt < GESTURES.rest.minMs) continue;
      t.resting = true; rested = true; fx.up(id);
    }
    if (rested && g) { clearGestureTimers(g); state.gesture = null; }
    return rested;
  }

  function centroidOf(list) {
    let x = 0, y = 0;
    for (const t of list) { x += t.lastX; y += t.lastY; }
    return { x: x / list.length, y: y / list.length };
  }

  function pairMetrics(list) {
    if (list.length < 2) return { dist: 0, angle: 0 };
    const dx = list[1].lastX - list[0].lastX;
    const dy = list[1].lastY - list[0].lastY;
    return { dist: Math.hypot(dx, dy), angle: Math.atan2(dy, dx) * 180 / Math.PI };
  }

  function normAngle(a) { while (a > 180) a -= 360; while (a < -180) a += 360; return a; }

  function startGesture(now) {
    state.gesture = {
      startTime: now,
      maxTouches: 1,
      moved: false,
      mode: null,          // null | drag | drag3 | scroll | pinch | rotate | edge | swipe3 | swipe4 | done
      longPress: false,
      longPressTimer: null,
      holdTimer: null,
      threeHoldReady: false,
      phase: null,
      axis: null,
      scrollEl: null,
      edgeSide: null,
      edgeDist: 0,
      rotation: 0,
    };
    resetPhase(state.gesture, now);
  }

  // Called whenever the number of fingers changes
  function resetPhase(g, now) {
    const list = touchList();
    const c = centroidOf(list);
    const m = pairMetrics(list);
    for (const t of list) { t.phaseX = t.lastX; t.phaseY = t.lastY; }
    g.phase = {
      n: list.length, time: now,
      startX: c.x, startY: c.y, prevX: c.x, prevY: c.y,
      startDist: m.dist, prevDist: m.dist,
      startAngle: m.angle,
      minStartX: Math.min(...list.map(t => t.lastX)),
      maxStartX: Math.max(...list.map(t => t.lastX)),
    };
  }

  function clearGestureTimers(g) {
    if (!g) return;
    if (g.longPressTimer) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
    if (g.holdTimer) { clearTimeout(g.holdTimer); g.holdTimer = null; }
  }

  function beginDragAtCursor(label) {
    closeMenu();
    const { target, chain, view } = hitTest(state.cursorX, state.cursorY);
    if (!target) return false;
    state.dragMode = true;
    state.dragElement = target;
    state.dragStartTarget = target;
    state.dragStartX = state.cursorX;
    state.dragStartY = state.cursorY;
    state.dragIsTextSelection = false;
    state.dragIsHtml5Drag = false;
    startDrag(target, chain, view);
    fx.tint(true);
    showGestureHint(label);
    return true;
  }

  // A page with \`scroll-behavior: smooth\` would turn every step of the fingers into a little animation that lags
  // and overshoots: the pad always scrolls at once ("instant"; where a browser lacks it, the style is set aside).
  let instantScroll = null;
  function scrollInstantly(target, dx, dy) {
    if (instantScroll !== false) {
      try { target.scrollBy({ left: dx, top: dy, behavior: 'instant' }); instantScroll = true; return; }
      catch { instantScroll = false; }
    }
    const el = target === window ? document.scrollingElement || document.documentElement : target;
    const prev = el.style.scrollBehavior;
    el.style.scrollBehavior = 'auto';
    if (target === window) window.scrollBy(dx, dy); else { el.scrollLeft += dx; el.scrollTop += dy; }
    el.style.scrollBehavior = prev;
  }

  function scrollContainerBy(el, dx, dy) {
    if (!el || el === document.scrollingElement || el === document.documentElement || el === document.body) {
      scrollInstantly(window, dx, dy);
      if (state.zoom !== 1 && dx) document.body.scrollLeft += dx; // horizontal pan while zoomed
    } else {
      scrollInstantly(el, dx, dy);
    }
  }

  function scrollContainerTo(el, top) {
    if (!el || el === document.scrollingElement) window.scrollTo({ top, behavior: 'smooth' });
    else el.scrollTo({ top, behavior: 'smooth' });
  }

  function trackpadRect() {
    const tp = state.shadow.getElementById('trackpad');
    return tp ? tp.getBoundingClientRect() : state.panelRect;
  }

  // Consecutive taps with the same number of fingers → click count (1, 2, 3)
  function registerTap(fingers, now, x, y) {
    const win = fingers === 2 ? GESTURES.twoFingerDoubleTap.windowMs : GESTURES.doubleTap.windowMs;
    const maxD = fingers === 2 ? GESTURES.twoFingerDoubleTap.maxDistance : GESTURES.doubleTap.maxDistance;
    const prev = state.tapHistory[state.tapHistory.length - 1];
    if (!prev || prev.fingers !== fingers || now - prev.time > win || Math.hypot(prev.x - x, prev.y - y) > maxD) {
      state.tapHistory = [];
    }
    state.tapHistory.push({ time: now, x, y, fingers });
    return state.tapHistory.length;
  }

  function endGesture(now) {
    const g = state.gesture;
    if (!g) return;
    clearGestureTimers(g);
    hideEdgeSwipeIndicators();
    state.gesture = null;

    const duration = now - g.startTime;
    const n = g.maxTouches;
    const tapMax = n === 1 ? GESTURES.tap.maxDuration : GESTURES.twoFingerTap.maxDuration;
    const isTap = !g.moved && !g.mode && duration < tapMax;

    // Drag modes end on lift
    if (g.mode === 'drag' || g.mode === 'drag3') {
      endDrag();
      return;
    }

    if (g.mode === 'scroll') {
      const v = g.release && now - g.releaseAt < 150 ? g.release : releaseVelocity(g, now);
      if (prefs.momentum && Math.hypot(v.vx, v.vy) > CONFIG.momentumMinSpeed) startMomentum(g.scrollEl, v.vx, v.vy, g.wheelTarget);
      return;
    }
    if (g.mode === 'pinch') { showGestureHint(`${t('zoom')} ${state.zoom.toFixed(1)}×`); return; }
    if (g.mode === 'rotate') { showGestureHint(`${t('rotate')} ${Math.round(g.rotation)}°`); return; }
    if (g.mode === 'edge') {
      if (g.edgeDist > GESTURES.edgeSwipe.triggerDistancePx) {
        if (g.edgeSide === 'left') { showGestureHint(t('back')); history.back(); }
        else { showGestureHint(t('forward')); history.forward(); }
      }
      return;
    }
    if (g.mode === 'swipe4') { disable(); return; }
    if (g.mode) return; // swipe3 / done: already handled

    if (state.menuOpen && isTap) {
      // One finger: the menu takes the tap. More fingers: the menu goes, the tap does what it always does
      // (two fingers: a new right click where the cursor is). Sliding the cursor leaves the menu open.
      if (n === 1) { tapWithMenuOpen(); return; }
      closeMenu();
    }

    const { target, chain, view } = hitTest(state.cursorX, state.cursorY);

    if (isTap) {
      const count = registerTap(n, now, state.cursorX, state.cursorY);
      if (n === 1) {
        state.lastTap = { time: now, x: g.phase.startX, y: g.phase.startY };
        if (!target) return;
        const detail = Math.min(count, 3);
        performClick(target, chain, view, detail);
        if (detail === 2) {
          const r = getCaretRangeFromPoint(state.cursorX, state.cursorY);
          if (r && isTextNode(r.startContainer) && !isEditableElement(target)) selectWordAtCaret(r);
          showGestureHint(t('doubleClick'));
        } else if (detail === 3) {
          const r = getCaretRangeFromPoint(state.cursorX, state.cursorY);
          if (r && !isEditableElement(target)) selectParagraphAtCaret(r);
          showGestureHint(t('tripleClick'));
          state.tapHistory = [];
        } else {
          showGestureHint(t('click'));
        }
      } else if (n === 2) {
        if (count >= 2) {
          toggleSmartZoom(state.cursorX, state.cursorY);
          state.tapHistory = [];
        } else if (target) {
          performClick(target, chain, view, 1, true);
          showGestureHint(t('rightClick'));
        }
      } else if (n === 3) {
        if (!isPro()) { proHint(null, t('middleClick')); return; }
        if (!target) return;
        const evt = dispatchSynthetic(target, 'auxclick', { buttons: 0, button: 1, detail: 1 }, view);
        triggerCursorClick('middle');
        showGestureHint(t('middleClick'));
        const link = target.closest && target.closest('a[href]');
        if (link && evt && !evt.defaultPrevented) {
          try { window.open(link.href, '_blank', 'noopener'); } catch {}
        }
      } else if (n >= 4) {
        const active = deepActive();
        if (active && isEditableElement(active)) { kbdHide(); active.blur(); }
        else showKeyboard();
        showGestureHint(t('keyboard'));
      }
      return;
    }

    // Long press released without moving → right click (like iOS)
    if (n === 1 && g.longPress && !g.moved && target) {
      performClick(target, chain, view, 1, true);
      showGestureHint(t('rightClick'));
    }
  }

  // ── Pointer Event Handlers ────────────────────────────────────────────────
  function onPointerDown(e) {
    quiet(e);
    try { e.target.setPointerCapture?.(e.pointerId); } catch {}
    const now = performance.now();
    const id = e.pointerId;
    cancelMomentum();
    state.touches.set(id, {
      startX: e.clientX, startY: e.clientY, lastX: e.clientX, lastY: e.clientY,
      lastTime: now, downAt: now, moved: false, seq: ++touchSeq,
    });
    fx.down(id, e.clientX, e.clientY);
    restStillFingers(id, now);
    if (activeCount() === 1) haptics.arm();

    if (activeCount() === 1 || !state.gesture) {
      startGesture(now);
      const g = state.gesture;
      const lt = state.lastTap;
      // Tap, then touch again and hold → drag (click-and-drag)
      if (lt && now - lt.time < GESTURES.dragTapHold.windowMs &&
          Math.hypot(e.clientX - lt.x, e.clientY - lt.y) < GESTURES.dragTapHold.maxDistance) {
        // Second touch soon after a tap: a drag if the finger moves,
        // otherwise a double tap (decided on move / lift).
        g.pendingDrag = true;
      } else {
        fx.hold(id, GESTURES.longPress.minDuration);
        g.longPressTimer = setTimeout(() => {
          g.longPressTimer = null;
          if (state.gesture === g && !g.moved && !g.mode && activeCount() === 1) {
            g.longPress = true;
            fx.holdDone();
            haptics.pulse('hold');
            showGestureHint(t('longPress'));
          }
        }, GESTURES.longPress.minDuration);
      }
      return;
    }

    const g = state.gesture;
    g.maxTouches = Math.max(g.maxTouches, activeCount());
    if (g.longPressTimer) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
    resetPhase(g, now);
    if (g.mode === 'drag') return; // extra fingers during a 1-finger drag are ignored
    // A finger of a two-finger scroll that left the glass for a moment and comes back: the scroll goes on.
    if (g.mode === 'done' && g.finalMode === 'scroll' && activeCount() === 2 && now - (g.liftAt || 0) < 400) {
      g.mode = 'scroll'; g.finalMode = null; g.release = null; g.axis = null;
      return;
    }
    g.mode = g.mode === 'done' ? 'done' : null;
    g.axis = null;
    if (activeCount() === 3) {
      g.threeHoldReady = false;
      g.holdTimer = setTimeout(() => {
        g.holdTimer = null;
        const ph = g.phase;
        if (state.gesture === g && !g.mode && activeCount() === 3) {
          const c = centroidOf(touchList());
          if (Math.hypot(c.x - ph.startX, c.y - ph.startY) < GESTURES.tap.maxDistance) g.threeHoldReady = true;
        }
      }, GESTURES.threeFingerDrag.holdMs);
    }
  }

  function onPointerMove(e) {
    const touch = state.touches.get(e.pointerId);
    if (!touch) return;
    quiet(e);
    const now = performance.now();
    touch.lastX = e.clientX; touch.lastY = e.clientY; touch.lastTime = now; touch.seq = ++touchSeq;
    if (touch.resting) return; // a resting finger takes no part in the gesture
    if (!touch.moved && Math.hypot(e.clientX - touch.startX, e.clientY - touch.startY) > GESTURES.tap.maxDistance) {
      touch.moved = true;
      haptics.park();
    }
    fx.move(e.pointerId, e.clientX, e.clientY);

    const g = state.gesture;
    if (!g) return;
    if (touch.moved) g.moved = true;

    const list = touchList();
    const n = list.length;
    const ph = g.phase;
    const c = centroidOf(list);
    const dx = c.x - ph.prevX, dy = c.y - ph.prevY;
    const totX = c.x - ph.startX, totY = c.y - ph.startY;
    ph.prevX = c.x; ph.prevY = c.y;
    if (g.mode === 'done') return;

    // ── Dragging (1-finger click-and-drag or 3-finger drag)
    if (g.mode === 'drag' || g.mode === 'drag3') {
      if (n === 1 || g.mode === 'drag3') {
        moveCursorRelative(dx, dy);
        dispatchDragMove();
      }
      return;
    }

    // ── 1 finger: move the cursor (or start a drag after a long press)
    if (n === 1 && g.pendingDrag && !g.mode) {
      if (!touch.moved) return; // undecided yet: keep the cursor still
      g.pendingDrag = false;
      state.lastTap = null;
      state.tapHistory = [];
      // (Without Pro the cursor just moves on: a tap then a quick slide is often not meant as a drag.)
      if (isPro() && beginDragAtCursor(t('drag'))) {
        g.mode = 'drag';
        moveCursorRelative(totX, totY);
        dispatchDragMove();
        return;
      }
    }
    if (n === 1) {
      if (g.longPressTimer && touch.moved) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
      if (g.longPress && touch.moved && !g.mode) {
        if (!isPro()) proHint(g, t('drag'));
        else if (beginDragAtCursor(t('drag'))) { g.mode = 'drag'; }
      }
      moveCursorRelative(dx, dy);
      if (g.mode === 'drag') dispatchDragMove(); else queueHover();
      return;
    }

    // ── 2 fingers: scroll / pinch / rotate / edge swipe
    if (n === 2) {
      const m = pairMetrics(list);
      const ratioTotal = ph.startDist > 0 ? m.dist / ph.startDist - 1 : 0;
      const rotation = normAngle(m.angle - ph.startAngle);
      const travelled = Math.hypot(totX, totY);

      if (!g.mode) {
        const rect = trackpadRect();
        const zone = GESTURES.edgeSwipe.startZonePx;
        const fromLeft = rect && ph.minStartX - rect.left < zone;
        const fromRight = rect && rect.right - ph.maxStartX < zone;
        // What each finger did since the phase began. Both going the same way is a scroll, however the gap
        // between them wobbles: a pinch or a rotation always has the fingers going apart, or one of them still.
        const [a, b] = list;
        const ax = a.lastX - a.phaseX, ay = a.lastY - a.phaseY, bx = b.lastX - b.phaseX, by = b.lastY - b.phaseY;
        const la = Math.hypot(ax, ay), lb = Math.hypot(bx, by);
        if (Math.max(la, lb) < 6) return;
        const cos = la > 3 && lb > 3 ? (ax * bx + ay * by) / (la * lb) : 0;
        const together = cos > 0.35, opposite = cos < -0.3;
        const spread = Math.abs(m.dist - ph.startDist);
        const arc = Math.abs(rotation) * Math.PI / 180 * ph.startDist / 2;
        const scrollReady = travelled > GESTURES.scroll.lockThresholdPx && (together || (spread < travelled * 0.6 && arc < travelled));
        const pinchAt = opposite ? GESTURES.pinch.minSpreadPx : GESTURES.pinch.oneFingerSpreadPx;
        if (!together && prefs.pinchZoom && spread >= pinchAt && spread > travelled * 1.2 && spread >= arc) {
          g.mode = 'pinch';
        } else if (!together && arc >= GESTURES.rotate.minArcPx && Math.abs(rotation) > GESTURES.rotate.thresholdDeg && arc > travelled * 1.5 && arc > spread * 1.5) {
          g.mode = 'rotate';
        } else if (scrollReady) {
          if ((fromLeft && totX > 0 || fromRight && totX < 0) && Math.abs(totX) > Math.abs(totY)) {
            g.mode = 'edge';
            g.edgeSide = fromLeft ? 'left' : 'right';
          } else {
            g.mode = 'scroll';
            const target = hitTest(state.cursorX, state.cursorY).target;
            g.scrollEl = findScrollableAncestor(target);
            if (Math.abs(totX) > Math.abs(totY) * GESTURES.scroll.lockRatio) g.axis = 'x';
            else if (Math.abs(totY) > Math.abs(totX) * GESTURES.scroll.lockRatio) g.axis = 'y';
            // The way the fingers went before the scroll was recognised counts too: the page follows them exactly.
            g.catchUp = true;
            showGestureHint(t('scroll'));
          }
        }
        if (g.mode) { ph.prevDist = m.dist; closeMenu(); }
        if (!g.mode) return;
      }

      if (g.mode === 'scroll') {
        let mx = dx, my = dy;
        if (g.catchUp) { g.catchUp = false; mx = totX; my = totY; }
        const fdx = g.axis === 'y' ? 0 : mx, fdy = g.axis === 'x' ? 0 : my;
        // Natural scrolling (the default): the content follows the fingers. The person sets the speed and the way.
        const way = prefs.scrollRate * (prefs.naturalScroll ? -1 : 1);
        // Whole pixels, the rest kept for the next step: no drift between the fingers and the page.
        g.restX = (g.restX || 0) + fdx * way; g.restY = (g.restY || 0) + fdy * way;
        const sx = Math.trunc(g.restX), sy = Math.trunc(g.restY);
        if (!sx && !sy) return;
        g.restX -= sx; g.restY -= sy;
        const hit = hitTest(state.cursorX, state.cursorY);
        g.wheelTarget = hit.target;
        scrollPage(g.scrollEl, hit.target, sx, sy, hit.x ?? state.cursorX, hit.y ?? state.cursorY);
        fx.slide(fdx, fdy);
        noteScroll(g, sx, sy, now);
        updateHover();
      } else if (g.mode === 'pinch') {
        const frame = ph.prevDist > 0 ? m.dist / ph.prevDist : 1;
        ph.prevDist = m.dist;
        fx.grab(1 + ratioTotal, 0, c.x, c.y);
        if (frame === 1) return;
        const hit = hitTest(state.cursorX, state.cursorY);
        const prevented = dispatchWheelEvent(hit.target, 0, -(frame - 1) * 300, hit.x ?? state.cursorX, hit.y ?? state.cursorY, true);
        if (!prevented) applyZoom(state.zoom * frame, state.cursorX, state.cursorY);
      } else if (g.mode === 'rotate') {
        g.rotation = rotation;
        fx.grab(1, rotation * Math.PI / 180, c.x, c.y);
        const target = hitTest(state.cursorX, state.cursorY).target;
        if (target) target.dispatchEvent(new CustomEvent('foldpad:rotate', {
          detail: { rotation }, bubbles: true, composed: true,
        }));
      } else if (g.mode === 'edge') {
        g.edgeDist = g.edgeSide === 'left' ? totX : -totX;
        showEdgeSwipeIndicator(g.edgeSide, Math.max(0, g.edgeDist) / GESTURES.edgeSwipe.triggerDistancePx);
      }
      return;
    }

    // ── 3 fingers: swipes or three-finger drag
    if (n === 3) {
      if (g.mode) return;
      // One finger stays put while the two others slide together (three fingers landed at once, one of them a thumb
      // holding the phone): that one rests, and the two others go on as a two-finger gesture.
      const moves = list.map(t => Math.hypot(t.lastX - t.phaseX, t.lastY - t.phaseY));
      const still = moves.filter(d => d < 8).length, going = moves.filter(d => d >= 30).length;
      if (still === 1 && going === 2) {
        const t = list[moves.findIndex(d => d < 8)];
        t.resting = true;
        for (const [id, x] of state.touches) if (x === t) fx.up(id);
        resetPhase(g, now);
        g.maxTouches = 2;
        return;
      }
      if (state.menuOpen && Math.hypot(totX, totY) > GESTURES.tap.maxDistance) closeMenu();
      if (g.threeHoldReady && Math.hypot(totX, totY) > GESTURES.tap.maxDistance) {
        if (!isPro()) { proHint(g, t('drag3')); g.mode = 'done'; }
        else if (beginDragAtCursor(t('drag3'))) { g.mode = 'drag3'; moveCursorRelative(dx, dy); dispatchDragMove(); }
        return;
      }
      const th = GESTURES.threeFingerSwipe.thresholdPx;
      // A swipe is the three fingers going the same way, each of them: a finger lying still never makes one.
      const allGo = (axis, sign) => list.every(t => (axis === 'x' ? t.lastX - t.phaseX : t.lastY - t.phaseY) * sign > th / 2);
      if (Math.abs(totX) > th && Math.abs(totX) > Math.abs(totY) && allGo('x', Math.sign(totX))) {
        g.mode = 'swipe3';
        // As on a Mac, and like the swipe from the edge on iPhone: the fingers pull the previous page in from the left.
        if (totX > 0) { showGestureHint(t('back')); history.back(); }
        else { showGestureHint(t('forward')); history.forward(); }
      } else if (Math.abs(totY) > th && Math.abs(totY) > Math.abs(totX) && allGo('y', Math.sign(totY))) {
        g.mode = 'swipe3';
        const el = findScrollableAncestor(hitTest(state.cursorX, state.cursorY).target);
        if (totY < 0) { scrollContainerTo(el, 0); showGestureHint(t('top')); }
        else {
          const h = el && el !== document.scrollingElement ? el.scrollHeight : document.scrollingElement.scrollHeight;
          scrollContainerTo(el, h); showGestureHint(t('bottom'));
        }
      }
      return;
    }

    // ── 4 fingers: swipe down hides the panel (applied on lift)
    if (n >= 4 && !g.mode && totY > GESTURES.fourFingerSwipeDown.thresholdPx) {
      g.mode = 'swipe4';
      showGestureHint(t('hide'));
    }
  }

  function onPointerUp(e) {
    const id = e.pointerId;
    const lifted = state.touches.get(id);
    if (!lifted) return;
    state.touches.delete(id);
    if (lifted.resting) { // a resting finger leaves: nothing else changes
      if (!state.touches.size) { clearTimeout(haptics.timer); haptics.unpark(); }
      return;
    }
    fx.up(id);
    flushHover(); // the page must have seen the cursor arrive before it sees the click
    // The switch comes back once the touch is over for the browser too (its own click follows the lift).
    if (activeCount() === 0) { clearTimeout(haptics.timer); if (haptics.parked) setTimeout(() => { if (activeCount() === 0) haptics.unpark(); }, 80); }
    const now = performance.now();
    const g = state.gesture;

    if (activeCount() > 0) {
      if (!g) return;
      if (g.mode === 'drag3') { endDrag(); g.finalMode = 'done'; g.mode = 'done'; }
      else if (g.mode && g.mode !== 'drag' && g.mode !== 'done') {
        // Gesture already decided: the remaining fingers must not move the
        // cursor; the decided action (momentum, swipe, …) runs on final lift.
        // A scroll keeps the speed it had as this first finger left: that is the flick.
        if (g.mode === 'scroll') { g.release = releaseVelocity(g, now); g.releaseAt = now; }
        g.finalMode = g.mode; g.mode = 'done';
      }
      g.liftAt = now;
      if (g.longPressTimer) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
      resetPhase(g, now);
      return;
    }

    if (g && g.mode === 'done' && g.finalMode) g.mode = g.finalMode;
    endGesture(now);
    setTimeout(() => { if (activeCount() === 0 && !state.dragMode) updateHover(); }, 0);
  }

  /** A touch the browser gave up on: it leaves without clicking. */
  function onPointerCancel(e) { dropTouches([e.pointerId]); }

  /** `live`: where the fingers on the glass were at time `at`. A touch of ours that has not moved since, with no
   *  finger near its last place, is gone. */
  function sweepTouches(live, at) {
    // Each finger on the glass accounts for one touch of ours at most, the nearest first: a lost touch next to a
    // real finger is not kept alive by it. (\`at\` counts pointer events, not time: several fingers can land within
    // the same instant, and a touch heard of after the touch event is alive.)
    const pairs = [];
    for (const [id, t] of state.touches) {
      if (t.seq > at) continue; // heard of since: alive
      live.forEach(([x, y], i) => { const d = Math.hypot(x - t.lastX, y - t.lastY); if (d < 64) pairs.push({ id, i, d }); });
    }
    pairs.sort((a, b) => a.d - b.d);
    const kept = new Set(), used = new Set();
    for (const p of pairs) if (!kept.has(p.id) && !used.has(p.i)) { kept.add(p.id); used.add(p.i); }
    const lost = [];
    for (const [id, t] of state.touches) if (t.seq <= at && !kept.has(id)) lost.push(id);
    if (lost.length) dropTouches(lost);
  }

  function dropTouches(ids) {
    let dropped = false;
    for (const id of ids) if (state.touches.delete(id)) { fx.up(id); dropped = true; }
    if (!dropped) return;
    const g = state.gesture;
    if (activeCount() === 0) {
      clearTimeout(haptics.timer); haptics.unpark();
      if (!g) return;
      clearGestureTimers(g);
      state.gesture = null;
      hideEdgeSwipeIndicators();
      if (state.dragMode) endDrag();
      return;
    }
    // Some fingers are still down: the gesture starts again with them alone, as if the lost ones had never been there.
    if (g) { clearGestureTimers(g); if (state.dragMode) endDrag(); }
    const list = touchList();
    startGesture(Math.min(...list.map(t => t.downAt)));
    state.gesture.maxTouches = list.length;
    state.gesture.moved = list.some(t => t.moved);
  }

  // ── Cursor Movement with Acceleration ─────────────────────────────────────
  function moveCursorRelative(dx, dy) {
    const vx = dx / 16;
    const vy = dy / 16;
    const speed = Math.hypot(vx, vy);
    const accel = 1 + Math.min(speed, CONFIG.accelCap) * CONFIG.accelFactor;
    const mul = state.speed * accel;

    const maxY = state.panelRect ? state.panelRect.top - CONFIG.cursorSize / 2 : window.innerHeight - CONFIG.cursorSize / 2;
    const top = CONFIG.cursorSize / 2, wantY = state.cursorY + dy * mul;
    state.cursorX = clamp(state.cursorX + dx * mul, CONFIG.cursorSize / 2, pageWidth() - CONFIG.cursorSize / 2);
    state.cursorY = clamp(wantY, top, maxY);
    // Against the top of the page and still pushing up: the person reaches for Safari's bar, which no page can
    // touch. The address on the pad lights up instead.
    if (wantY < top) { state.pushUp = (state.pushUp || 0) + (top - wantY); if (state.pushUp > 160) beckonAddress(); }
    else if (dy > 0) state.pushUp = 0;
    updateCursorPosition();
    if (state.menuOpen) hoverMenu();
  }

  function updateHover() {
    if (state.hoverRaf) { cancelAnimationFrame(state.hoverRaf); state.hoverRaf = 0; }
    const { target, chain, view } = hitTest(state.cursorX, state.cursorY);
    dispatchHoverEvents(chain);
    if (target !== state.hoverStyled) { state.hoverStyled = target; updateCursorStyle(target); }
    dispatchSynthetic(target, 'pointermove', { buttons: 0, button: 0 }, view);
    dispatchSynthetic(target, 'mousemove', { buttons: 0, button: 0 }, view);
  }
  // The cursor itself moves with every touch event; what the page is told (hover, mousemove) goes out once per
  // frame, so that a heavy page cannot hold the cursor back.
  function queueHover() {
    if (!state.hoverRaf) state.hoverRaf = requestAnimationFrame(() => { state.hoverRaf = 0; updateHover(); });
  }
  function flushHover() { if (state.hoverRaf) updateHover(); }

  // ── Drag Mode ─────────────────────────────────────────────────────────────
  function startDrag(target, chain, view) {
    const btn = 0;
    const buttons = 1;
    dispatchSynthetic(target, 'pointerdown', { buttons, button: btn }, view);
    dispatchSynthetic(target, 'mousedown', { buttons, button: btn }, view);

    // Check for text selection drag
    if (GESTURES.drag.textSelection && !isEditableElement(target)) {
      const caretRange = getCaretRangeFromPoint(state.cursorX, state.cursorY);
      if (caretRange && isTextNode(caretRange.startContainer) && !findDraggableAncestor(target)) {
        state.dragIsTextSelection = true;
        state.dragStartRange = caretRange; // anchor survives scrolling
      }
    }

    // Check for HTML5 drag and drop
    if (GESTURES.drag.html5DragAndDrop) {
      const draggable = findDraggableAncestor(target);
      if (draggable) {
        state.dragIsHtml5Drag = dispatchDragStart(draggable, state.cursorX, state.cursorY);
        if (state.dragIsHtml5Drag) {
          state.dragLastDropTarget = null;
        }
      }
    }
  }

  function edgeScrollSpeed() {
    const zone = GESTURES.drag.edgeScrollZonePx;
    const top = 0;
    const bottom = state.panelRect ? state.panelRect.top : window.innerHeight;
    const max = GESTURES.drag.edgeScrollMaxPxPerFrame;
    if (state.cursorY - top < zone) return -Math.max(1, (zone - (state.cursorY - top)) / zone * max);
    if (bottom - state.cursorY < zone) return Math.max(1, (zone - (bottom - state.cursorY)) / zone * max);
    return 0;
  }

  function ensureEdgeScroll() {
    if (state.edgeScrollRaf || !edgeScrollSpeed()) return;
    const el = findScrollableAncestor(state.dragStartTarget);
    const step = () => {
      const v = state.dragMode ? edgeScrollSpeed() : 0;
      if (!v) { state.edgeScrollRaf = null; return; }
      scrollContainerBy(el, 0, v);
      const view = state.dragElement.ownerDocument.defaultView || window;
      dispatchSynthetic(state.dragElement, 'mousemove', { buttons: 1, button: 0 }, view);
      if (state.dragIsTextSelection) updateTextSelection(state.dragStartX, state.dragStartY, state.cursorX, state.cursorY);
      state.edgeScrollRaf = requestAnimationFrame(step);
    };
    state.edgeScrollRaf = requestAnimationFrame(step);
  }

  function dispatchDragMove() {
    if (!state.dragElement) return;
    const view = state.dragElement.ownerDocument.defaultView || window;
    dispatchSynthetic(state.dragElement, 'pointermove', { buttons: 1, button: 0 }, view);
    dispatchSynthetic(state.dragElement, 'mousemove', { buttons: 1, button: 0 }, view);

    // Handle range input
    const target = state.dragElement;
    if (target && target.tagName === 'INPUT' && target.type === 'range') {
      const rect = target.getBoundingClientRect();
      const relX = clamp(state.cursorX - rect.left, 0, rect.width);
      const min = parseFloat(target.min) || 0;
      const max = parseFloat(target.max) || 100;
      const step = parseFloat(target.step) || 1;
      const value = min + (max - min) * (relX / rect.width);
      const steppedValue = Math.round((value - min) / step) * step + min;
      const clampedValue = clamp(steppedValue, min, max);
      target.value = String(clampedValue);
      target.dispatchEvent(new Event('input', { bubbles: true }));
      target.dispatchEvent(new Event('change', { bubbles: true }));
    }

    // Edge auto-scroll (text selection / HTML5 drag only): when the cursor
    // nears the top of the page area or the panel, keep scrolling each frame.
    if (state.dragIsTextSelection || state.dragIsHtml5Drag) ensureEdgeScroll();

    // Text selection drag
    if (state.dragIsTextSelection) {
      updateTextSelection(state.dragStartX, state.dragStartY, state.cursorX, state.cursorY);
    }

    // HTML5 drag and drop
    if (state.dragIsHtml5Drag) {
      const { target: dropTarget } = hitTest(state.cursorX, state.cursorY);
      if (dropTarget !== state.dragLastDropTarget) {
        if (state.dragLastDropTarget) {
          // Could dispatch dragleave but not strictly needed
        }
        if (dropTarget) {
          const prevented = dispatchDragEnter(dropTarget, state.cursorX, state.cursorY);
          if (!prevented) {
            dispatchDragOver(dropTarget, state.cursorX, state.cursorY);
          }
        }
        state.dragLastDropTarget = dropTarget;
      } else if (dropTarget) {
        dispatchDragOver(dropTarget, state.cursorX, state.cursorY);
      }
    }
  }

  function endDrag() {
    fx.tint(false);
    if (!state.dragElement) return;
    const view = state.dragElement.ownerDocument.defaultView || window;
    const btn = 0;
    dispatchSynthetic(state.dragElement, 'pointerup', { buttons: 0, button: btn }, view);
    dispatchSynthetic(state.dragElement, 'mouseup', { buttons: 0, button: btn }, view);

    // HTML5 drop
    if (state.dragIsHtml5Drag && state.dragLastDropTarget) {
      const lastOverPrevented = dispatchDragOver(state.dragLastDropTarget, state.cursorX, state.cursorY);
      if (lastOverPrevented) {
        dispatchDrop(state.dragLastDropTarget, state.cursorX, state.cursorY);
      }
      dispatchDragEnd(state.dragStartTarget, state.cursorX, state.cursorY);
    }

    const { target } = hitTest(state.cursorX, state.cursorY);
    if (target === state.dragElement) {
      const clickEvt = createMouseEvent('click', state.cursorX, state.cursorY, {
        buttons: 0, button: 0, detail: 1, bubbles: true, cancelable: true, composed: true
      }, view);
      target.dispatchEvent(clickEvt);
    }
    state.dragMode = false;
    state.dragElement = null;
    state.dragStartTarget = null;
    state.dragIsTextSelection = false;
    state.dragStartRange = null;
    state.dragIsHtml5Drag = false;
    state.dragLastDropTarget = null;
    if (state.edgeScrollRaf) { cancelAnimationFrame(state.edgeScrollRaf); state.edgeScrollRaf = null; }
    triggerCursorClick();
  }

  // ── Speed Button UI ───────────────────────────────────────────────────────
  function updateSpeedButton() {
    if (!state.speedBtn) return;
    const idx = CONFIG.speedSteps.indexOf(state.speed);
    const labels = ['1×', '1.5×', '2×', '3×'];
    state.speedBtn.textContent = labels[idx] || `${state.speed}×`;
  }

  // ── Fold Detection ────────────────────────────────────────────────────────
  function setupFoldDetection() {
    if (navigator.devicePosture) {
      state.postureHandler = () => checkFoldState();
      navigator.devicePosture.addEventListener('change', state.postureHandler);
    }

    const mq1 = matchMedia('(device-posture: folded)');
    const mq2 = matchMedia('(vertical-viewport-segments: 2)');
    const mqHandler = () => checkFoldState();
    mq1.addEventListener?.('change', mqHandler);
    mq2.addEventListener?.('change', mqHandler);
    state.mediaQueryListeners.push({ mq: mq1, handler: mqHandler }, { mq: mq2, handler: mqHandler });

    state.visualViewportHandler = () => {
      if (state.enabled) updatePanelGeometry(false);
      checkFoldState();
    };
    window.visualViewport?.addEventListener('resize', state.visualViewportHandler);
    window.visualViewport?.addEventListener('scroll', state.visualViewportHandler);

    state.orientationHandler = () => {
      if (state.enabled) updatePanelGeometry(false);
    };
    window.addEventListener('orientationchange', state.orientationHandler);

    state.resizeHandler = () => {
      if (state.enabled) updatePanelGeometry(false);
    };
    window.addEventListener('resize', state.resizeHandler);
  }

  function teardownFoldDetection() {
    if (state.postureHandler && navigator.devicePosture) {
      navigator.devicePosture.removeEventListener('change', state.postureHandler);
    }
    for (const { mq, handler } of state.mediaQueryListeners) {
      mq.removeEventListener?.('change', handler);
    }
    if (state.visualViewportHandler) {
      window.visualViewport?.removeEventListener('resize', state.visualViewportHandler);
      window.visualViewport?.removeEventListener('scroll', state.visualViewportHandler);
    }
    if (state.orientationHandler) {
      window.removeEventListener('orientationchange', state.orientationHandler);
    }
    if (state.resizeHandler) {
      window.removeEventListener('resize', state.resizeHandler);
    }
  }

  // Only a change of posture opens or closes the pad: a pad closed by hand stays closed while the phone stays folded.
  function checkFoldState() {
    const folded = isFolded();
    if (folded === state.wasFolded) return;
    state.wasFolded = folded;
    if (folded && !state.enabled) {
      enable(true);
    } else if (!folded && state.enabled && state.autoEnabled) {
      disable(false);
    }
  }

  function isFolded() {
    if (navigator.devicePosture?.type === 'folded') return true;
    if (matchMedia('(device-posture: folded)').matches) return true;
    if (window.viewport?.segments?.length === 2) return true;
    if (matchMedia('(vertical-viewport-segments: 2)').matches) return true;
    return false;
  }

  // ── Enable / Disable / Toggle ─────────────────────────────────────────────
  // ── Staying open from page to page ──────────────────────────────────────────
  // The pad is a way of using the browser, not a thing of one page: opened by hand, it stays open on the next page
  // (and in the other tabs) until it is closed by hand. The extension's storage carries it across sites; without
  // the extension, sessionStorage carries it within the site.
  let openKnown = null;
  function rememberOpen(on) {
    if (openKnown === on) return;
    openKnown = on;
    try { sessionStorage.setItem('foldpad:open', on ? '1' : '0'); } catch {}
    try { extStore?.set({ open: on }); } catch {}
  }

  function restoreOpen(v) {
    if (!prefs.stayOpen || state.enabled) return;
    let on = v && typeof v.open === 'boolean' ? v.open : null;
    if (on === null) { try { on = sessionStorage.getItem('foldpad:open') === '1'; } catch { on = false; } }
    openKnown = on;
    if (on) enable(false, true);
  }

  /** `auto`: opened because the phone folded. `restore`: the pad was already open on the previous page. */
  function enable(auto = false, restore = false) {
    if (state.aside) return; // Foldboard: the Foldpad app's own pad is on this page
    if (state.enabled) return;
    if (!auto && !restore) rememberOpen(true);
    state.enabled = true;
    state.autoEnabled = auto;
    state.speed = getSpeed();
    state.zoom = 1;
    state.savedBodyZoom = document.body.style.zoom;

    if (!state.host) buildShadow();

    state.savedPaddingBottom = document.documentElement.style.paddingBottom;

    state.toggleBtn.classList.add('hidden');
    // Coming back on a new page, the pad is simply there: no slide, no wave.
    if (restore) { state.panel.classList.add('instant'); requestAnimationFrame(() => requestAnimationFrame(() => state.panel.classList.remove('instant'))); }
    state.panel.classList.add('visible');
    updatePanelGeometry(true);
    showCursor();
    state.hostnamePill.textContent = location.hostname || 'about:blank';

    // Update lock icon visibility
    const lockIcon = state.shadow.querySelector('.url-lock');
    if (lockIcon) lockIcon.style.display = location.protocol === 'https:' ? 'flex' : 'none';

    // The dots come up in a wave from the fold
    if (restore) fx.effects(prefs.effects); else fx.appear();
  }

  /** `byHand` (the default): closed by the person, so it stays closed on the next pages. */
  function disable(byHand = true) {
    if (!state.enabled) return;
    if (byHand !== false) rememberOpen(false);
    closeMenu();
    tabsClose();
    kbdHide(); KB.ios = null; restoreInputModes(null);
    state.enabled = false;
    state.autoEnabled = false;
    resetZoom();

    // Animate close
    state.panel.classList.remove('visible');
    // Wait for transition then hide
    setTimeout(() => {
      if (!state.enabled) {
        hideCursor();
        clearHoverChain();
        cancelMomentum();
        state.touches.clear();
        fx.reset();
        state.gesture = null;
        hideGestureHint();
        hideEdgeSwipeIndicators();
      }
    }, 250);

    document.documentElement.style.paddingBottom = state.savedPaddingBottom || '';

    state.toggleBtn.classList.remove('hidden');
  }

  function toggle() {
    if (state.enabled) disable();
    else enable(false);
  }

  function isEnabled() {
    return state.enabled;
  }

  // ── Hit Testing ───────────────────────────────────────────────────────────
  function hitTest(x, y) {
    const origPointerEvents = state.host.style.pointerEvents;
    state.host.style.pointerEvents = 'none';

    let doc = document;
    let el = doc.elementFromPoint(x, y);
    let clientX = x;
    let clientY = y;

    while (true) {
      let changed = false;
      if (el && el.shadowRoot) {
        const shadowEl = el.shadowRoot.elementFromPoint(clientX, clientY);
        if (shadowEl && shadowEl !== el) {
          el = shadowEl;
          changed = true;
        }
      }
      if (!changed && el && el.tagName === 'IFRAME') {
        try {
          const iframeDoc = el.contentDocument;
          if (iframeDoc) {
            const rect = el.getBoundingClientRect();
            const iframeX = clientX - rect.left;
            const iframeY = clientY - rect.top;
            const iframeEl = iframeDoc.elementFromPoint(iframeX, iframeY);
            if (iframeEl) {
              doc = iframeDoc;
              el = iframeEl;
              clientX = iframeX;
              clientY = iframeY;
              changed = true;
            }
          }
        } catch { /* cross-origin */ }
      }
      if (!changed) break;
    }

    const target = el;
    const chain = [];
    let current = target;
    let currentDoc = doc;
    while (current) {
      chain.push(current);
      if (current.parentElement) {
        current = current.parentElement;
      } else {
        const root = current.getRootNode();
        if (root.host) {
          current = root.host;
        } else if (currentDoc !== document && currentDoc.defaultView?.frameElement) {
          current = currentDoc.defaultView.frameElement;
          currentDoc = current.ownerDocument;
        } else {
          current = null;
        }
      }
    }

    state.host.style.pointerEvents = origPointerEvents;
    return { target, chain, x: clientX, y: clientY, view: doc.defaultView || window };
  }

  // ── Extension Message Handling ────────────────────────────────────────────
  function handleMessage(msg, sender, sendResponse) {
    if (!msg || !msg.type) return;
    if (msg.type === 'toggle') toggle();
    else if (msg.type === 'speed') setSpeed(msg.value);
    else if (msg.type === 'haptics') haptics.set(msg.value);
    else if (msg.type === 'prefs') savePrefs(msg.value);
    else if (msg.type !== 'status') return;
    const reply = { enabled: state.enabled, speed: state.speed, haptics: haptics.on, hapticsAvailable: haptics.available, prefs: { ...chosen }, pro: isPro(),
      foldApi: !!(navigator.devicePosture || window.viewport || matchMedia('(device-posture: continuous), (device-posture: folded)').matches) };
    if (sendResponse) sendResponse(reply);
    return Promise.resolve(reply); // Safari/Firefox promise-style replies
  }


  const api = globalThis.browser ?? globalThis.chrome;
  if (api?.runtime?.onMessage) {
    api.runtime.onMessage.addListener(handleMessage);
  }
  // The settings belong to the extension, not to each site: they are read from the extension's own storage, and
  // every open page follows when the popup (or another page) changes them.
  function readStore(then) {
    if (!extStore) { then(null); return; }
    let done = false;
    const got = (v) => { if (done) return; done = true; then(v || {}); };
    try { const p = extStore.get(['prefs', 'haptics', 'open', 'pro'], got); if (p && p.then) p.then(got, () => got(null)); }
    catch { got(null); }
  }
  function takeStore(v) {
    if (!v) return;
    if ('pro' in v) takePro(v.pro);
    if (v.prefs) {
      takePrefs(v.prefs);
      try { localStorage.setItem('foldpad:prefs', JSON.stringify(chosen)); } catch {}
    }
    if (typeof v.haptics === 'boolean') haptics.set(v.haptics, false);
  }
  try {
    api?.storage?.onChanged?.addListener((changes, area) => {
      if (area !== 'local') return;
      if (changes.haptics) haptics.set(!!changes.haptics.newValue, false);
      if (changes.prefs) takeStore({ prefs: changes.prefs.newValue });
      if (changes.pro) takePro(changes.pro.newValue);
      if (changes.open && prefs.stayOpen) {
        const on = !!changes.open.newValue;
        openKnown = on;
        if (on && !state.enabled) enable(false, true);
        else if (!on && state.enabled) disable(false);
      }
    });
  } catch {}

  // ── Initialization ────────────────────────────────────────────────────────
  try {
    buildShadow();
    state.panel.classList.remove('visible');
    hideCursor();
    state.toggleBtn.classList.remove('hidden');
    applyPrefs();

    setupFoldDetection();
    checkFoldState();
    readStore(v => { takeStore(v); restoreOpen(v); });
    // Pro may have been bought in the app since: the background script asks it again (the answer lands in storage).
    try { const p = api?.runtime?.sendMessage?.({ type: 'pro?' }); if (p && p.catch) p.catch(() => {}); } catch {}
    // Back from the Foldpad app, where the settings may have changed: the background script fetches them (they
    // land in storage, and every page follows).
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState !== 'visible') return;
      try { const p = api?.runtime?.sendMessage?.({ type: 'sync?' }); if (p && p.catch) p.catch(() => {}); } catch {}
    });
    // Back to a page kept in memory (back / forward): it shows the pad as it is now, not as it was then.
    window.addEventListener('pageshow', (e) => {
      if (!e.persisted) return;
      dropTouches([...state.touches.keys()]);
      readStore(v => {
        takeStore(v);
        const on = v && typeof v.open === 'boolean' ? v.open : null;
        if (on === null || !prefs.stayOpen) return;
        openKnown = on;
        if (on && !state.enabled) enable(false, true);
        else if (!on && state.enabled) disable(false);
      });
    });

    window.__foldpad = {
      enable: () => enable(false),
      disable,
      toggle,
      isEnabled,
      get gestures() { return GESTURES; },
      haptics: { get on() { return haptics.on; }, get available() { return haptics.available; }, set: v => haptics.set(v) },
      // The touch settings, for the userscript and the bookmarklet (the extension has its popup).
      prefs: { get: () => ({ ...prefs }), set: p => savePrefs(p) },
      // Tests: after window.__foldpadForcePro changes.
      refreshPro: () => applyPrefs(),
      addressFor: (text) => addressFor(text),
    };

    // Foldboard: the Foldpad app has its own extension, with the same pad. When both are on for a page, this one
    // steps aside: one pad, one cursor. The other pad's element has no data-app="foldboard".
    const otherPad = () => [...document.documentElement.children].some(el =>
      el !== state.host && el.localName === 'foldpad-host' && el.getAttribute('data-app') !== 'foldboard');
    const stepAside = () => {
      if (state.aside || !otherPad()) return;
      try { if (state.enabled) disable(false); } catch {}
      state.aside = true;
      state.host.style.display = 'none';
    };
    stepAside();
    try { new MutationObserver(stepAside).observe(document.documentElement, { childList: true }); } catch {}
  } catch (e) {
    console.error('[Foldpad] Initialization failed:', e);
    window.__foldpad = { enable: () => enable(false), disable, toggle, isEnabled, get gestures() { return GESTURES; } };
  }
})();