// ==UserScript==
// @name         Foldpad
// @namespace    https://github.com/foldpad
// @version      1.0.0
// @description  Virtual touchpad for foldable iPhone (iPhone Duo)
// @author       Foldpad
// @match        *://*/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==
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
    momentumMinVel: 0.5,
    momentumFriction: 0.95,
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
    pinch: { thresholdRatio: 0.08 },
    rotate: { thresholdDeg: 15 },
    edgeSwipe: { startZonePx: 24, triggerDistancePx: 80 },

    // 3-finger gestures
    threeFingerTap: { maxDuration: 200, maxDistance: 8 },
    threeFingerSwipe: { thresholdPx: 60 },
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

  const getSpeed = () => {
    try { return parseFloat(localStorage.getItem('foldpad:speed')) || CONFIG.speedDefault; }
    catch { return CONFIG.speedDefault; }
  };

  const setSpeed = (v) => {
    try { localStorage.setItem('foldpad:speed', String(v)); } catch {}
    state.speed = v;
    updateSpeedButton();
  };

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

    /* Panel — light frosted glass */
    #panel {
      pointer-events: none;
      position: fixed;
      left: 0; right: 0; bottom: 0;
      height: var(--panel-height, 0px);
      background: linear-gradient(180deg, rgba(160,160,170,.42), rgba(112,112,122,.52));
      backdrop-filter: blur(34px) saturate(170%);
      -webkit-backdrop-filter: blur(34px) saturate(170%);
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
      border-top-left-radius: 26px;
      border-top-right-radius: 26px;
      overflow: hidden;
      display: flex;
      flex-direction: column;
      transform: translate3d(0, var(--panel-height, 0px), 0);
      transition: transform .38s cubic-bezier(.2,.9,.25,1.05), opacity .25s;
      box-shadow:
        inset 0 0 70px rgba(0,0,0,.34),
        inset 0 1px 0 rgba(255,255,255,.55),
        0 -1px 0 rgba(255,255,255,.6);
    }
    #panel::before {
      content: '';
      position: absolute; top: 0; left: 0; right: 0; height: 1px;
      background: rgba(255,255,255,.6);
      pointer-events: none;
    }
    #panel.visible { pointer-events: auto; transform: translate3d(0, 0, 0); opacity: 1; }

    @media (prefers-color-scheme: dark) {
      #panel {
        background: linear-gradient(180deg, rgba(60,60,68,.35), rgba(45,45,52,.30));
        box-shadow:
          inset 0 0 60px rgba(0,0,0,.45),
          inset 0 1px 0 rgba(255,255,255,.12),
          0 -1px 0 rgba(255,255,255,.15);
      }
      #panel::before { background: rgba(255,255,255,.15); }
    }

    @media (prefers-reduced-motion: reduce) {
      #panel { transition: transform .25s ease-in, opacity .2s; }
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
      backdrop-filter: blur(20px) saturate(180%);
      -webkit-backdrop-filter: blur(20px) saturate(180%);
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
    /* The invisible native switch that gives a tap its tick (see Haptics). */
    #tick {
      position: absolute; inset: 0; width: 100%; height: 100%; z-index: 2;
      margin: 0; padding: 0; border: 0; outline: none; opacity: 0;
      -webkit-appearance: auto; appearance: auto;
      touch-action: none; -webkit-tap-highlight-color: transparent;
      -webkit-touch-callout: none; -webkit-user-select: none; user-select: none;
    }
    #trackpad:not(.ticks) #tick { display: none; }
    /* Parked: far to the side its thumb is already on, so that the finger cannot drag it across. */
    #tick.parked { transform: translateX(10000px); }
    #tick.parked:checked { transform: translateX(-10000px); }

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
      cursor: pointer;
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
    #toggle-btn.hidden { opacity: 0; pointer-events: none; transform: scale(0.8); transition: all 0.2s; }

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
      transition: opacity 0.2s ease, transform 0.2s ease;
      box-shadow: 0 4px 16px rgba(0,0,0,.2);
    }
    #gesture-hint.show { opacity: 1; transform: translateX(-50%) translateY(0); }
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
    urlCapsule.append(lockIcon, state.hostnamePill, state.reloadBtn);

    // Capsule 3: Keyboard / Speed
    const toolsCapsule = document.createElement('div');
    toolsCapsule.className = 'glass tools-capsule';
    state.keyboardBtn = $(`<button class="tool-btn" title="${t('keyboard')}" aria-label="${t('showKeyboard')}">` + Icons.keyboard + '</button>');
    state.speedBtn = document.createElement('button');
    state.speedBtn.className = 'tool-btn';
    state.speedBtn.title = t('speed');
    state.speedBtn.setAttribute('aria-label', 'Cursor speed');
    toolsCapsule.append(state.keyboardBtn, state.speedBtn);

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
      const tick = state.tick = document.createElement('input');
      tick.type = 'checkbox'; tick.setAttribute('switch', ''); tick.id = 'tick';
      tick.tabIndex = -1; tick.setAttribute('aria-hidden', 'true');
      trackpad.appendChild(tick);
      // What the switch does stays inside the pad: the page must not see a click or a change it did not ask for.
      for (const type of ['click', 'mousedown', 'mouseup', 'input', 'change']) trackpad.addEventListener(type, e => e.stopPropagation());
    }
    state.trackpad = trackpad;
    haptics.apply();

    state.panel.append(state.topBar, trackpad);
    state.shadow.appendChild(state.panel);

    // Cursor
    state.cursorElement = document.createElement('div');
    state.cursorElement.id = 'cursor';
    state.cursorElement.innerHTML = Icons.cursor;
    state.shadow.appendChild(state.cursorElement);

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

    document.documentElement.appendChild(state.host);

    // Wire events
    state.backBtn.onclick = () => history.back();
    state.forwardBtn.onclick = () => history.forward();
    state.reloadBtn.onclick = () => location.reload();
    state.closeBtn.onclick = () => disable();
    state.keyboardBtn.onclick = showKeyboard;
    state.speedBtn.onclick = cycleSpeed;
    state.toggleBtn.onclick = toggle;

    trackpad.addEventListener('pointerdown', onPointerDown, { passive: false });
    trackpad.addEventListener('pointermove', onPointerMove, { passive: false });
    trackpad.addEventListener('pointerup', onPointerUp, { passive: false });
    trackpad.addEventListener('pointercancel', onPointerUp, { passive: false });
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

  // ── Haptics ──────────────────────────────────────────────────────────────
  // A web page cannot make an iPhone vibrate: Safari has no Vibration API. What it does have is the tick of its
  // native switch control, and (since iOS 26.5) only when a real finger flips it. So the pad lays an invisible
  // switch under the finger: a tap flips it and the phone ticks, exactly like a switch in Settings. A touch that
  // turns into a movement parks the switch aside, so that sliding across the pad stays silent.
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
    if (CONFIG.reducedMotion) return;
    fxs.waves.push({ x, y, t: performance.now(), strength, kind });
    if (fxs.waves.length > 12) fxs.waves.shift();
    ensureRenderLoop();
  };

  // Called from the pointer handlers and the gestures.
  const fx = {
    down(id, clientX, clientY) {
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
    hold(id, ms) { if (!CONFIG.reducedMotion) fxs.hold = { id, t: performance.now(), ms }; ensureRenderLoop(); },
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
    reset() {
      fxs.fingers.clear(); fxs.waves = []; fxs.hold = null; fxs.tint = fxs.tintTo = 0;
      fxs.grab.s = fxs.grab.ts = 1; fxs.grab.a = fxs.grab.ta = 0;
      if (fxs.n) { fxs.e.fill(0); fxs.ox.fill(0); fxs.oy.fill(0); fxs.vx.fill(0); fxs.vy.fill(0); }
    },
  };

  function ensureRenderLoop() {
    if (fxs.raf) return;
    fxs.time = performance.now();
    fxs.raf = requestAnimationFrame(renderFX);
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
  function computePanelHeight() {
    if (window.viewport?.segments?.length === 2) {
      const seg0 = window.viewport.segments[0];
      const seg1 = window.viewport.segments[1];
      if (seg1 && seg1.height > 0 && seg1.top >= seg0.bottom - 1) {
        return seg1.height;
      }
    }
    if (navigator.devicePosture?.type === 'folded') {
      const vv = window.visualViewport;
      return vv ? vv.height * CONFIG.panelHeightRatio : window.innerHeight * CONFIG.panelHeightRatio;
    }
    const vv = window.visualViewport;
    const h = (vv ? vv.height : window.innerHeight) * CONFIG.panelHeightRatio;
    return Math.max(CONFIG.panelMinHeight, Math.min(h, (vv ? vv.height : window.innerHeight) * 0.6));
  }

  function updatePanelGeometry(animate = true) {
    const h = computePanelHeight();
    state.panelHeight = h;
    state.panel.style.setProperty('--panel-height', `${h}px`);
    state.panelRect = state.panel.getBoundingClientRect();

    const maxY = state.panelRect.top - CONFIG.cursorSize / 2;
    state.cursorY = clamp(state.cursorY, CONFIG.cursorSize / 2, maxY);
    state.cursorX = clamp(state.cursorX, CONFIG.cursorSize / 2, window.innerWidth - CONFIG.cursorSize / 2);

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

    if (!isRightClick && !isMiddleClick) {
      const focusable = findFocusableAncestor(target);
      if (focusable) {
        try { focusable.focus({ preventScroll: true }); } catch {}
      }
    }

    dispatchSynthetic(target, 'pointerup', { buttons: 0, button: btn }, view);
    dispatchSynthetic(target, 'mouseup', { buttons: 0, button: btn }, view);

    if (isRightClick) {
      dispatchSynthetic(target, 'contextmenu', { buttons: 0, button: 2, bubbles: true, cancelable: true }, view);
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
    } else if (tag === 'input' || tag === 'textarea' || target.isContentEditable) {
      try { target.focus({ preventScroll: true }); } catch {}
    }

    triggerCursorClick(isRightClick ? 'right' : isMiddleClick ? 'middle' : 'click');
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
    const focusable = findFocusableAncestor(target);
    if (focusable) {
      try { focusable.focus({ preventScroll: true }); } catch {}
    } else {
      const inputs = document.querySelectorAll('input, textarea, select, [contenteditable]');
      for (const input of inputs) {
        const rect = input.getBoundingClientRect();
        if (rect.width > 0 && rect.height > 0 &&
            rect.top >= 0 && rect.left >= 0 &&
            rect.bottom <= window.innerHeight &&
            rect.right <= window.innerWidth) {
          try { input.focus({ preventScroll: true }); } catch {}
          break;
        }
      }
    }
  }

  // ── Momentum Scrolling ────────────────────────────────────────────────────
  function startMomentum(targetEl, vx, vy) {
    cancelMomentum();
    state.momentum.targetEl = targetEl;
    state.momentum.vx = vx;
    state.momentum.vy = vy;
    state.momentum.lastScrollTop = targetEl === document.scrollingElement ? window.scrollY : targetEl.scrollTop;
    state.momentum.lastScrollLeft = targetEl === document.scrollingElement ? window.scrollX : targetEl.scrollLeft;

    function step() {
      if (Math.abs(state.momentum.vx) < CONFIG.momentumMinVel &&
          Math.abs(state.momentum.vy) < CONFIG.momentumMinVel) {
        state.momentum.rafId = null;
        state.momentum.targetEl = null;
        return;
      }
      const el = state.momentum.targetEl;
      let scrollChanged = false;
      fx.slide(-state.momentum.vx, -state.momentum.vy);
      const wt = state.momentum.wheelTarget;
      if (wt && wt.isConnected && dispatchWheelEvent(wt, state.momentum.vx, state.momentum.vy, state.cursorX, state.cursorY)) {
        // A page handler consumed the wheel (map, carousel…): keep decaying without native scroll
        state.momentum.vx *= CONFIG.momentumFriction;
        state.momentum.vy *= CONFIG.momentumFriction;
        state.momentum.rafId = requestAnimationFrame(step);
        return;
      }
      if (el && (el.scrollHeight > el.clientHeight || el.scrollWidth > el.clientWidth)) {
        const oldTop = el.scrollTop;
        const oldLeft = el.scrollLeft;
        el.scrollLeft += state.momentum.vx;
        el.scrollTop += state.momentum.vy;
        scrollChanged = el.scrollTop !== oldTop || el.scrollLeft !== oldLeft;
        state.momentum.lastScrollTop = el.scrollTop;
        state.momentum.lastScrollLeft = el.scrollLeft;
      } else if (el === document.scrollingElement) {
        const oldTop = window.scrollY;
        const oldLeft = window.scrollX;
        window.scrollBy(state.momentum.vx, state.momentum.vy);
        scrollChanged = window.scrollY !== oldTop || window.scrollX !== oldLeft;
        state.momentum.lastScrollTop = window.scrollY;
        state.momentum.lastScrollLeft = window.scrollX;
      }
      if (!scrollChanged) {
        state.momentum.rafId = null;
        state.momentum.targetEl = null;
        return;
      }
      state.momentum.vx *= CONFIG.momentumFriction;
      state.momentum.vy *= CONFIG.momentumFriction;
      state.momentum.rafId = requestAnimationFrame(step);
    }
    state.momentum.rafId = requestAnimationFrame(step);
  }

  function cancelMomentum() {
    if (state.momentum.rafId) {
      cancelAnimationFrame(state.momentum.rafId);
      state.momentum.rafId = null;
      state.momentum.vx = 0;
      state.momentum.vy = 0;
      state.momentum.targetEl = null;
    }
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
  const STRINGS = {"en":{"click":"Click","doubleClick":"Double-click","tripleClick":"Triple-click","rightClick":"Right-click","middleClick":"Middle click","drag":"Drag","drag3":"Three-finger drag","longPress":"Long press","scroll":"Scroll","back":"Back","forward":"Forward","top":"Top of page","bottom":"Bottom of page","keyboard":"Keyboard","hide":"Hide","zoom":"Zoom","rotate":"Rotate","reload":"Reload","speed":"Speed","close":"Close","enable":"Turn on Foldpad","showKeyboard":"Show keyboard","closeApp":"Close Foldpad"},"fr":{"click":"Clic","doubleClick":"Double-clic","tripleClick":"Triple-clic","rightClick":"Clic droit","middleClick":"Clic milieu","drag":"Glisser","drag3":"Glisser à 3 doigts","longPress":"Appui long","scroll":"Défilement","back":"Précédent","forward":"Suivant","top":"Haut de page","bottom":"Bas de page","keyboard":"Clavier","hide":"Masquer","zoom":"Zoom","rotate":"Rotation","reload":"Recharger","speed":"Vitesse","close":"Fermer","enable":"Activer Foldpad","showKeyboard":"Afficher le clavier","closeApp":"Fermer Foldpad"},"de":{"click":"Klick","doubleClick":"Doppelklick","tripleClick":"Dreifachklick","rightClick":"Rechtsklick","middleClick":"Mittelklick","drag":"Ziehen","drag3":"Mit drei Fingern ziehen","longPress":"Langes Drücken","scroll":"Scrollen","back":"Zurück","forward":"Vorwärts","top":"Seitenanfang","bottom":"Seitenende","keyboard":"Tastatur","hide":"Ausblenden","zoom":"Zoom","rotate":"Drehen","reload":"Neu laden","speed":"Tempo","close":"Schließen","enable":"Foldpad aktivieren","showKeyboard":"Tastatur einblenden","closeApp":"Foldpad schließen"},"es":{"click":"Clic","doubleClick":"Doble clic","tripleClick":"Triple clic","rightClick":"Clic derecho","middleClick":"Clic central","drag":"Arrastrar","drag3":"Arrastrar con tres dedos","longPress":"Pulsación larga","scroll":"Desplazar","back":"Atrás","forward":"Adelante","top":"Inicio de la página","bottom":"Final de la página","keyboard":"Teclado","hide":"Ocultar","zoom":"Zoom","rotate":"Girar","reload":"Recargar","speed":"Velocidad","close":"Cerrar","enable":"Activar Foldpad","showKeyboard":"Mostrar teclado","closeApp":"Cerrar Foldpad"},"it":{"click":"Clic","doubleClick":"Doppio clic","tripleClick":"Triplo clic","rightClick":"Clic destro","middleClick":"Clic centrale","drag":"Trascina","drag3":"Trascina con tre dita","longPress":"Pressione prolungata","scroll":"Scorri","back":"Indietro","forward":"Avanti","top":"Inizio pagina","bottom":"Fine pagina","keyboard":"Tastiera","hide":"Nascondi","zoom":"Zoom","rotate":"Ruota","reload":"Ricarica","speed":"Velocità","close":"Chiudi","enable":"Attiva Foldpad","showKeyboard":"Mostra tastiera","closeApp":"Chiudi Foldpad"},"ja":{"click":"クリック","doubleClick":"ダブルクリック","tripleClick":"トリプルクリック","rightClick":"右クリック","middleClick":"中クリック","drag":"ドラッグ","drag3":"3本指ドラッグ","longPress":"長押し","scroll":"スクロール","back":"戻る","forward":"進む","top":"ページの先頭","bottom":"ページの末尾","keyboard":"キーボード","hide":"隠す","zoom":"ズーム","rotate":"回転","reload":"再読み込み","speed":"速度","close":"閉じる","enable":"Foldpadをオン","showKeyboard":"キーボードを表示","closeApp":"Foldpadを閉じる"},"ko":{"click":"클릭","doubleClick":"더블 클릭","tripleClick":"트리플 클릭","rightClick":"오른쪽 클릭","middleClick":"가운데 클릭","drag":"드래그","drag3":"세 손가락 드래그","longPress":"길게 누르기","scroll":"스크롤","back":"뒤로","forward":"앞으로","top":"페이지 맨 위","bottom":"페이지 맨 아래","keyboard":"키보드","hide":"숨기기","zoom":"확대/축소","rotate":"회전","reload":"새로 고침","speed":"속도","close":"닫기","enable":"Foldpad 켜기","showKeyboard":"키보드 보기","closeApp":"Foldpad 닫기"},"zh-Hans":{"click":"单击","doubleClick":"双击","tripleClick":"三击","rightClick":"右键单击","middleClick":"中键单击","drag":"拖移","drag3":"三指拖移","longPress":"长按","scroll":"滚动","back":"后退","forward":"前进","top":"页面顶部","bottom":"页面底部","keyboard":"键盘","hide":"隐藏","zoom":"缩放","rotate":"旋转","reload":"重新载入","speed":"速度","close":"关闭","enable":"开启 Foldpad","showKeyboard":"显示键盘","closeApp":"关闭 Foldpad"},"zh-Hant":{"click":"按一下","doubleClick":"按兩下","tripleClick":"按三下","rightClick":"右鍵按一下","middleClick":"中鍵按一下","drag":"拖移","drag3":"三指拖移","longPress":"長按","scroll":"捲動","back":"上一頁","forward":"下一頁","top":"頁面頂端","bottom":"頁面底部","keyboard":"鍵盤","hide":"隱藏","zoom":"縮放","rotate":"旋轉","reload":"重新載入","speed":"速度","close":"關閉","enable":"開啟 Foldpad","showKeyboard":"顯示鍵盤","closeApp":"關閉 Foldpad"},"pt":{"click":"Clique","doubleClick":"Clique duplo","tripleClick":"Clique triplo","rightClick":"Clique direito","middleClick":"Clique do meio","drag":"Arrastar","drag3":"Arrastar com três dedos","longPress":"Toque longo","scroll":"Rolar","back":"Voltar","forward":"Avançar","top":"Topo da página","bottom":"Fim da página","keyboard":"Teclado","hide":"Ocultar","zoom":"Zoom","rotate":"Girar","reload":"Recarregar","speed":"Velocidade","close":"Fechar","enable":"Ativar Foldpad","showKeyboard":"Mostrar teclado","closeApp":"Fechar Foldpad"},"nl":{"click":"Klik","doubleClick":"Dubbelklik","tripleClick":"Driedubbele klik","rightClick":"Rechtsklik","middleClick":"Middelklik","drag":"Slepen","drag3":"Slepen met drie vingers","longPress":"Lang drukken","scroll":"Scrollen","back":"Terug","forward":"Vooruit","top":"Bovenaan pagina","bottom":"Onderaan pagina","keyboard":"Toetsenbord","hide":"Verberg","zoom":"Zoom","rotate":"Draai","reload":"Herlaad","speed":"Snelheid","close":"Sluit","enable":"Zet Foldpad aan","showKeyboard":"Toon toetsenbord","closeApp":"Sluit Foldpad"}};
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

  function touchList() { return Array.from(state.touches.values()); }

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

  function scrollContainerBy(el, dx, dy) {
    if (!el || el === document.scrollingElement || el === document.documentElement || el === document.body) {
      window.scrollBy(dx, dy);
      if (state.zoom !== 1 && dx) document.body.scrollLeft += dx; // horizontal pan while zoomed
    } else {
      el.scrollLeft += dx;
      el.scrollTop += dy;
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
      const v = state.momentum;
      if (Math.abs(v.vx) > CONFIG.momentumMinVel || Math.abs(v.vy) > CONFIG.momentumMinVel) {
        startMomentum(g.scrollEl, v.vx, v.vy);
      }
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
        if (!target) return;
        const evt = dispatchSynthetic(target, 'auxclick', { buttons: 0, button: 1, detail: 1 }, view);
        triggerCursorClick('middle');
        showGestureHint(t('middleClick'));
        const link = target.closest && target.closest('a[href]');
        if (link && evt && !evt.defaultPrevented) {
          try { window.open(link.href, '_blank', 'noopener'); } catch {}
        }
      } else if (n >= 4) {
        const active = document.activeElement;
        if (active && isEditableElement(active)) active.blur();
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
    e.preventDefault();
    try { e.target.setPointerCapture?.(e.pointerId); } catch {}
    const now = performance.now();
    const id = e.pointerId;
    cancelMomentum();
    state.touches.set(id, {
      startX: e.clientX, startY: e.clientY, lastX: e.clientX, lastY: e.clientY,
      lastTime: now, moved: false,
    });
    fx.down(id, e.clientX, e.clientY);
    if (state.touches.size === 1) haptics.arm();

    if (state.touches.size === 1 || !state.gesture) {
      startGesture(now);
      const g = state.gesture;
      state.momentum.vx = 0; state.momentum.vy = 0;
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
          if (state.gesture === g && !g.moved && !g.mode && state.touches.size === 1) {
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
    g.maxTouches = Math.max(g.maxTouches, state.touches.size);
    if (g.longPressTimer) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
    resetPhase(g, now);
    if (g.mode === 'drag') return; // extra fingers during a 1-finger drag are ignored
    g.mode = g.mode === 'done' ? 'done' : null;
    g.axis = null;
    if (state.touches.size === 3) {
      g.threeHoldReady = false;
      g.holdTimer = setTimeout(() => {
        g.holdTimer = null;
        const ph = g.phase;
        if (state.gesture === g && !g.mode && state.touches.size === 3) {
          const c = centroidOf(touchList());
          if (Math.hypot(c.x - ph.startX, c.y - ph.startY) < GESTURES.tap.maxDistance) g.threeHoldReady = true;
        }
      }, GESTURES.threeFingerDrag.holdMs);
    }
  }

  function onPointerMove(e) {
    const touch = state.touches.get(e.pointerId);
    if (!touch) return;
    e.preventDefault();
    const now = performance.now();
    const dt = Math.max(now - touch.lastTime, 1);
    touch.lastX = e.clientX; touch.lastY = e.clientY; touch.lastTime = now;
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
      if (beginDragAtCursor(t('drag'))) {
        g.mode = 'drag';
        moveCursorRelative(totX, totY);
        dispatchDragMove();
        return;
      }
    }
    if (n === 1) {
      if (g.longPressTimer && touch.moved) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
      if (g.longPress && touch.moved && !g.mode) {
        if (beginDragAtCursor(t('drag'))) { g.mode = 'drag'; }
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
        if (Math.abs(ratioTotal) > GESTURES.pinch.thresholdRatio && Math.abs(ratioTotal) * 120 > travelled) {
          g.mode = 'pinch';
        } else if (Math.abs(rotation) > GESTURES.rotate.thresholdDeg && travelled < 30) {
          g.mode = 'rotate';
        } else if (travelled > GESTURES.scroll.lockThresholdPx) {
          if ((fromLeft && totX > 0 || fromRight && totX < 0) && Math.abs(totX) > Math.abs(totY)) {
            g.mode = 'edge';
            g.edgeSide = fromLeft ? 'left' : 'right';
          } else {
            g.mode = 'scroll';
            const target = hitTest(state.cursorX, state.cursorY).target;
            g.scrollEl = findScrollableAncestor(target);
            if (Math.abs(totX) > Math.abs(totY) * GESTURES.scroll.lockRatio) g.axis = 'x';
            else if (Math.abs(totY) > Math.abs(totX) * GESTURES.scroll.lockRatio) g.axis = 'y';
            showGestureHint(t('scroll'));
          }
        }
        if (g.mode) ph.prevDist = m.dist;
        if (!g.mode) return;
      }

      if (g.mode === 'scroll') {
        const sx = g.axis === 'y' ? 0 : -dx;   // natural scrolling: content follows fingers
        const sy = g.axis === 'x' ? 0 : -dy;
        if (!sx && !sy) return;
        const hit = hitTest(state.cursorX, state.cursorY);
        const prevented = dispatchWheelEvent(hit.target, sx, sy, hit.x ?? state.cursorX, hit.y ?? state.cursorY);
        if (!prevented) scrollContainerBy(g.scrollEl, sx, sy);
        fx.slide(-sx, -sy);
        const k = 16 / dt;
        state.momentum.vx = state.momentum.vx * 0.6 + sx * k * 0.4;
        state.momentum.vy = state.momentum.vy * 0.6 + sy * k * 0.4;
        state.momentum.targetEl = g.scrollEl;
        state.momentum.wheelTarget = hit.target;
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
      if (g.threeHoldReady && Math.hypot(totX, totY) > GESTURES.tap.maxDistance) {
        if (beginDragAtCursor(t('drag3'))) { g.mode = 'drag3'; moveCursorRelative(dx, dy); dispatchDragMove(); }
        return;
      }
      const th = GESTURES.threeFingerSwipe.thresholdPx;
      if (Math.abs(totX) > th && Math.abs(totX) > Math.abs(totY)) {
        g.mode = 'swipe3';
        if (totX < 0) { showGestureHint(t('back')); history.back(); }
        else { showGestureHint(t('forward')); history.forward(); }
      } else if (Math.abs(totY) > th) {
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
    if (!state.touches.has(id)) return;
    state.touches.delete(id);
    fx.up(id);
    flushHover(); // the page must have seen the cursor arrive before it sees the click
    // The switch comes back once the touch is over for the browser too (its own click follows the lift).
    if (state.touches.size === 0) { clearTimeout(haptics.timer); if (haptics.parked) setTimeout(() => { if (state.touches.size === 0) haptics.unpark(); }, 80); }
    const now = performance.now();
    const g = state.gesture;

    if (state.touches.size > 0) {
      if (!g) return;
      if (g.mode === 'drag3') { endDrag(); g.finalMode = 'done'; g.mode = 'done'; }
      else if (g.mode && g.mode !== 'drag' && g.mode !== 'done') {
        // Gesture already decided: the remaining fingers must not move the
        // cursor; the decided action (momentum, swipe, …) runs on final lift.
        g.finalMode = g.mode; g.mode = 'done';
      }
      if (g.longPressTimer) { clearTimeout(g.longPressTimer); g.longPressTimer = null; }
      resetPhase(g, now);
      return;
    }

    if (g && g.mode === 'done' && g.finalMode) g.mode = g.finalMode;
    endGesture(now);
    setTimeout(() => { if (state.touches.size === 0 && !state.dragMode) updateHover(); }, 0);
  }

  // ── Cursor Movement with Acceleration ─────────────────────────────────────
  function moveCursorRelative(dx, dy) {
    const vx = dx / 16;
    const vy = dy / 16;
    const speed = Math.hypot(vx, vy);
    const accel = 1 + Math.min(speed, CONFIG.accelCap) * CONFIG.accelFactor;
    const mul = state.speed * accel;

    const maxY = state.panelRect ? state.panelRect.top - CONFIG.cursorSize / 2 : window.innerHeight - CONFIG.cursorSize / 2;
    state.cursorX = clamp(state.cursorX + dx * mul, CONFIG.cursorSize / 2, window.innerWidth - CONFIG.cursorSize / 2);
    state.cursorY = clamp(state.cursorY + dy * mul, CONFIG.cursorSize / 2, maxY);
    updateCursorPosition();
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

  function checkFoldState() {
    const folded = isFolded();
    if (folded && !state.enabled) {
      enable(true);
    } else if (!folded && state.enabled && state.autoEnabled) {
      disable();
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
  function enable(auto = false) {
    if (state.enabled) return;
    state.enabled = true;
    state.autoEnabled = auto;
    state.speed = getSpeed();
    state.zoom = 1;
    state.savedBodyZoom = document.body.style.zoom;

    if (!state.host) buildShadow();

    state.savedPaddingBottom = document.documentElement.style.paddingBottom;

    state.toggleBtn.classList.add('hidden');
    state.panel.classList.add('visible');
    updatePanelGeometry(true);
    showCursor();
    state.hostnamePill.textContent = location.hostname || 'about:blank';

    // Update lock icon visibility
    const lockIcon = state.shadow.querySelector('.url-lock');
    if (lockIcon) lockIcon.style.display = location.protocol === 'https:' ? 'flex' : 'none';

    // The dots come up in a wave from the fold
    fx.appear();
  }

  function disable() {
    if (!state.enabled) return;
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
    else if (msg.type !== 'status') return;
    const reply = { enabled: state.enabled, speed: state.speed, haptics: haptics.on, hapticsAvailable: haptics.available };
    if (sendResponse) sendResponse(reply);
    return Promise.resolve(reply); // Safari/Firefox promise-style replies
  }


  const api = globalThis.browser ?? globalThis.chrome;
  if (api?.runtime?.onMessage) {
    api.runtime.onMessage.addListener(handleMessage);
  }
  // The haptics setting belongs to the extension, not to each site: it is read from the extension's own storage.
  try {
    const store = api?.storage?.local;
    if (store) {
      const got = (v) => { if (v && typeof v.haptics === 'boolean') haptics.set(v.haptics, false); };
      const p = store.get('haptics', got); if (p && p.then) p.then(got, () => {});
      api.storage.onChanged?.addListener((changes, area) => { if (area === 'local' && changes.haptics) haptics.set(!!changes.haptics.newValue, false); });
    }
  } catch {}

  // ── Initialization ────────────────────────────────────────────────────────
  try {
    setupFoldDetection();
    checkFoldState();

    buildShadow();
    state.panel.classList.remove('visible');
    hideCursor();
    state.toggleBtn.classList.remove('hidden');

    window.__foldpad = {
      enable: () => enable(false),
      disable,
      toggle,
      isEnabled,
      get gestures() { return GESTURES; },
      haptics: { get on() { return haptics.on; }, get available() { return haptics.available; }, set: v => haptics.set(v) },
    };
  } catch (e) {
    console.error('[Foldpad] Initialization failed:', e);
    window.__foldpad = { enable: () => enable(false), disable, toggle, isEnabled, get gestures() { return GESTURES; } };
  }
})();