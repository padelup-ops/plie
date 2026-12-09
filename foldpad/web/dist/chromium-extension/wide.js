// Foldpad — full width on the front screen of iPhone Duo.
//
// Folded, the Duo shows Safari's buttons in an 84-point column along the right of its front screen, and Safari lays
// pages out beside that column (382 of 466 points upright, 594 of 678 on its side). This script lays pages out the
// full width instead: pictures, cards, headers and coloured sections reach the edge of the glass, while everything
// you read or tap stops before Safari's buttons. Nothing is drawn on the page: the switch is in Foldpad's panel.
//
// How: the viewport tag decides the width of the layout, so the full width is appended to it; then one measuring
// pass gives the blocks that hold text, and the bars that hold buttons, enough padding to end before the column.
// The layout technique (viewport suffix, detection by the width of the gap, taking sideways drags away from the
// page, the measuring pass) is the one of Brim, by AVGVSTVS96, and Overhang, by Khuong Hoang, both under the MIT
// licence (see THIRD-PARTY.md). What differs here: bars keep their buttons reachable, small floating buttons are
// moved beside the column, boxed controls are brought in with their row, and there is no button on the page.
//
// It runs at document_start, only reads where things sit on the page, and never makes a network request.
(() => {
  if (globalThis.__foldpadWide) return;
  globalThis.__foldpadWide = true;
  if (window.top !== window) return;

  const api = globalThis.browser ?? globalThis.chrome;
  const COLUMN = 84;  // points Safari keeps for its buttons
  const GAP = 6;      // points between the buttons and what is read or tapped
  // Widths Safari has been seen to show beside its column (they differ a little between phones and display
  // settings). Only used when the screen's size cannot be trusted: fingerprinting protection reports a made-up one.
  const SHOWN = [377, 382, 589, 594];
  const ATTR = 'data-foldpad-wide', ROW = 'data-foldpad-row';
  const CONTROLS = 'a[href],button,input,label,select,textarea,summary,[role="button"],[role="link"],[role="menuitem"],[role="tab"],[onclick]';

  let root = document.documentElement; // not there yet in a browser that runs the script before the first tag
  const site = location.hostname;
  const K_ON = 'wide', K_OFF = `wide:off:${site}`, MIRROR = 'foldpad:wide';
  // A phone with a touch screen that calls itself an iPhone: nothing else has the column.
  const candidate = /iPhone/.test(navigator.userAgent || '') && typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches
    && typeof visualViewport !== 'undefined';

  // Storage answers after the page has started. What was decided for this site last time is kept beside the page,
  // so that a page is laid out wide from its first frame.
  // Full width is part of Foldpad Pro: `pro` in the extension's storage says it was bought (see foldpad.js).
  const settings = { on: false, siteOff: false, pro: false };
  try { settings.on = settings.pro = localStorage.getItem(MIRROR) === '1'; } catch {}
  const active = () => settings.on && !settings.siteOff && settings.pro;

  const style = document.createElement('style');
  // The page is wider than the part Safari counts as shown, so a sideways drag would slide it under the column.
  // Every box takes only drags up and down and pinches (WebKit starts afresh in each box that scrolls, so the root
  // alone is not enough), except rows that scroll sideways and what is in them.
  style.textContent = `:where(html[${ATTR}],html[${ATTR}] *){touch-action:pan-y pinch-zoom}
:where(html[${ATTR}] [${ROW}],html[${ATTR}] [${ROW}] *){touch-action:auto}
html[${ATTR}] [${ROW}]{overscroll-behavior-x:contain}
html[${ATTR}]{overscroll-behavior-x:none!important}
html[${ATTR}]::-webkit-scrollbar:horizontal{display:none}`;

  let tags = [];      // the page's viewport tags
  let phone = false;  // the page is laid out for phones (device-width)
  let full = 0;       // the screen's width while the page is widened, else 0

  const extra = width => `, width=${width}, height=device-height, initial-scale=1, minimum-scale=1`;
  const EXTRA = new RegExp(extra('\\d+'), 'g');
  // What the page itself asked of a tag, and what goes in it. Some pages write back what they read, our settings
  // included: those are taken off again rather than added twice.
  const own = tag => tag.content.replace(EXTRA, '');
  const want = tag => own(tag) + (full ? extra(full) : '');

  /**
   * The screen's width when Safari has its column on the right of the page, else 0. Safari has its column when the
   * screen is the column's width wider than what it shows. The shown width is scaled, so a pinch on another phone
   * never reads as the Duo's. With the camera on the left (landscape-primary) the column is on the left: left alone.
   */
  function measure() {
    if (!candidate) return 0;
    const type = (screen.orientation && screen.orientation.type) || (innerHeight >= innerWidth ? 'portrait-primary' : 'landscape-secondary');
    if (type !== 'portrait-primary' && type !== 'landscape-secondary') return 0;
    const across = type.startsWith('landscape') ? Math.max(screen.width, screen.height) : Math.min(screen.width, screen.height);
    const shown = visualViewport.width * visualViewport.scale;
    if (Math.abs(across - shown - COLUMN) < 2) return across;
    return SHOWN.some(width => Math.abs(shown - width) < 1) ? Math.round(shown) + COLUMN : 0;
  }

  // A page that keeps writing its own tag back wins: after a few rounds in a second, the page is left as it is.
  let fights = [], yielded = false;

  function widen() {
    if (!root) return;
    full = phone && active() && !yielded ? measure() : 0;
    for (const tag of tags) if (tag.content !== want(tag)) tag.content = want(tag);
    root.toggleAttribute(ATTR, Boolean(full));
    if (!style.isConnected) root.append(style);
    later(0);
  }

  // Pages that set their viewport tag again from script get it widened again. Safari goes by the tag it read last,
  // and some pages add a second one after their first: every tag carries the settings, and the newest says whether
  // the page is laid out for phones.
  function adopt() {
    const found = [...document.querySelectorAll('meta[name="viewport"]')];
    if (found.length === tags.length && found.every((tag, i) => tag === tags[i] && tag.content === want(tag))) return;
    if (full && tags.length) {
      const now = performance.now();
      fights = fights.filter(t => now - t < 1000); fights.push(now);
      if (fights.length > 5) yielded = true;
    }
    tags = found;
    phone = tags.length > 0 && /device-width/.test(own(tags[tags.length - 1]));
    widen();
  }

  // Every change to the page is an inline style that can be taken back.
  let changes = [];   // [element, property, the page's own value, its priority]
  let sliding = [];   // rows that scroll sideways

  function set(el, property, value) {
    changes.push([el, property, el.style.getPropertyValue(property), el.style.getPropertyPriority(property)]);
    el.style.setProperty(property, value, 'important');
  }
  function undo() {
    for (const el of sliding) el.removeAttribute(ROW);
    sliding = [];
    for (let i = changes.length - 1; i >= 0; i--) {
      const [el, property, value, priority] = changes[i];
      if (value) el.style.setProperty(property, value, priority); else el.style.removeProperty(property);
      if (el.getAttribute('style') === '') el.removeAttribute('style'); // leave no trace of an attribute the page never had
    }
    changes = [];
  }

  // The page is laid out the full width and shown unzoomed, the part beside the column counted as shown.
  const fits = () => full && root.clientWidth === full && Math.abs(visualViewport.width + COLUMN - full) <= 2;

  // While Safari's sizes are briefly off (mid-scroll, as its bars move), the last pass's changes stay and the pass
  // is tried again shortly: taking them off in between would make the page jump. If the sizes stay off (a pinch, a
  // turn of the phone), the changes are taken off.
  let misses = 0;

  function arrange() {
    if (!full || !document.body) return undo();
    if (!fits()) {
      misses += 1;
      if (misses % 8 === 0) undo();
      return later();
    }
    misses = 0;
    undo();
    const edge = full - COLUMN - GAP;
    // Everything is measured before anything is written: the page is laid out once.
    const found = { blocks: new Map(), bars: [], floats: [], rows: [] };
    walk(document.body, edge, found, { inside: false, block: null });

    for (const [el, padding] of found.blocks) if (!within(el, found.blocks)) set(el, 'padding-right', `${padding}px`);
    for (const [el, padding] of found.bars) { set(el, 'box-sizing', 'border-box'); set(el, 'padding-right', `${padding}px`); }
    for (const [el, by] of found.floats) set(el, 'translate', `${-by}px 0`);
    for (const el of found.rows) el.setAttribute(ROW, '');
    sliding = found.rows;

    observer.takeRecords(); // our own changes are not the page's
    home();
  }

  // Safari counts only the part beside the column as shown, so it lets the page slide that far sideways. A page that
  // ends up there is put back, once no finger is on it (put back under a finger, the page would shake) and nothing
  // is being typed (Safari slides the page to keep the caret in sight).
  let touches = 0;

  function home() {
    let focused = document.activeElement;
    while (focused && focused.shadowRoot && focused.shadowRoot.activeElement) focused = focused.shadowRoot.activeElement;
    const typing = focused && focused.matches && focused.matches('input,textarea,[contenteditable]:not([contenteditable=false])');
    if (!touches && !typing && fits() && Math.abs(scrollX) > 0.5) scrollBy({ left: -scrollX, top: 0, behavior: 'instant' });
  }

  const px = v => parseFloat(v) || 0;

  /**
   * One pass down the page.
   * - A block holding text that reaches past the edge stops its lines there.
   * - A bar (fixed or sticky) that spans the screen keeps its colour under the column, and is padded when a control
   *   of its own would end up under Safari's buttons, where a finger cannot reach it.
   * - A small fixed box (a floating button) that lands under the column is moved beside it.
   * - A boxed control in the flow that lands under the column brings its row in.
   * - A row that scrolls sideways keeps its own drags.
   */
  function walk(el, edge, found, { inside, block }) {
    const css = getComputedStyle(el);
    if (css.display === 'none') return;
    const r = el.getBoundingClientRect();
    const over = r.right - edge;
    const pinned = css.position === 'fixed' || css.position === 'sticky';

    if (el.tagName === 'IFRAME') return;
    if (/auto|scroll/.test(css.overflowX) && el.scrollWidth > el.clientWidth + 1) return void found.rows.push(el);

    if (pinned && !inside) {
      if (over > 0 && r.width > 0) {
        if (r.width >= root.clientWidth * 0.6) {
          // A bar: does one of its controls sit under the column?
          let reach = 0;
          for (const c of el.querySelectorAll(CONTROLS)) {
            const b = c.getBoundingClientRect();
            if (b.width > 0 && b.height > 0 && b.right > edge && b.left < r.right) reach = Math.max(reach, Math.min(b.right, r.right) - edge);
          }
          if (reach > 0) found.bars.push([el, px(css.paddingRight) + reach]);
        } else if (css.position === 'fixed' && r.left < full && (css.translate === 'none' || !css.translate)) {
          found.floats.push([el, Math.min(over, r.left > 0 ? r.left : over)]);
        }
      }
      // What is inside a bar is left as the page lays it out.
      for (const child of el.children) walk(child, edge, found, { inside: true, block: null });
      return;
    }

    const control = over > 0 && r.width > 0 && r.width < root.clientWidth * 0.4 && el.matches(CONTROLS);
    // The block whose lines this element's text runs in: itself, or for inline text the block around it.
    const holder = /^inline|^contents$/.test(css.display) ? block : el;
    const text = [...el.childNodes].some(node => node.nodeType === Node.TEXT_NODE && node.data.trim());
    const boxed = control && css.display !== 'inline';

    if (!inside) {
      if (boxed) {
        // A control that is a box of its own: its row is brought in, the control itself is not narrowed.
        const row = el.parentElement;
        if (row && row !== root) {
          const rc = getComputedStyle(row);
          found.blocks.set(row, Math.max(found.blocks.get(row) || 0, px(rc.paddingRight) + Math.min(over, COLUMN + GAP)));
        }
      } else if (text && holder) {
        const hc = holder === el ? css : getComputedStyle(holder);
        const by = holder.getBoundingClientRect().right - px(hc.borderRightWidth) - px(hc.paddingRight) - edge;
        if (by > 0) found.blocks.set(holder, Math.max(found.blocks.get(holder) || 0, px(hc.paddingRight) + by));
      }
    }

    // Web components lay out their own open shadow trees, with the page's elements placed in them.
    const next = { inside: inside || boxed || (text && Boolean(holder)), block: holder };
    if (el.shadowRoot) for (const child of el.shadowRoot.children) walk(child, edge, found, next);
    for (const child of el.children) walk(child, edge, found, next);
  }

  // The box around an element, across the edge of a shadow tree.
  const up = el => el.parentElement || (el.parentNode && el.parentNode.host) || null;
  function within(el, boxes) {
    for (let e = up(el); e; e = up(e)) if (boxes.has(e)) return true;
    return false;
  }

  // A pass runs shortly after the page changes, and at most that often while it keeps changing.
  let timer = 0, due = Infinity;
  function later(delay = 120) {
    const at = performance.now() + delay;
    if (timer && at >= due) return;
    clearTimeout(timer);
    due = at;
    timer = setTimeout(() => { timer = 0; due = Infinity; requestAnimationFrame(arrange); }, delay);
  }

  const observer = new MutationObserver(() => { adopt(); if (full) later(); });

  function apply() {
    try { localStorage.setItem(MIRROR, active() ? '1' : '0'); } catch {}
    yielded = false; fights = [];
    widen();
  }

  function read() {
    const store = api && api.storage && api.storage.local;
    if (!store) return Promise.resolve();
    const got = values => {
      // On with Foldpad Pro unless the person turned it off (in Foldpad's panel or the app).
      settings.on = !(values && values[K_ON] === false); settings.siteOff = Boolean(values && values[K_OFF]);
      settings.pro = Boolean(values && values.pro === true);
      apply();
    };
    try {
      const p = store.get([K_ON, K_OFF, 'pro'], v => { if (!(p && p.then)) got(v); });
      return p && p.then ? p.then(got, () => {}) : Promise.resolve();
    } catch { return Promise.resolve(); }
  }

  // The panel asks what is going on in this tab, and says when it has changed a setting.
  if (api && api.runtime && api.runtime.onMessage) {
    api.runtime.onMessage.addListener((message, sender, sendResponse) => {
      if (!message || (message.type !== 'wide-state' && message.type !== 'wide-settings')) return;
      const state = () => ({ available: Boolean(candidate && phone && measure()), duo: Boolean(candidate && measure()), wide: Boolean(full), on: settings.on, siteOff: settings.siteOff, pro: settings.pro, site });
      const answer = (message.type === 'wide-settings' ? read() : Promise.resolve()).then(state);
      if (globalThis.browser) return answer;  // Safari, Firefox: the reply is the promise
      answer.then(sendResponse);              // Chromium: the reply goes through the callback
      return true;
    });
  }
  // For the tests and for other builds of Foldpad (userscript): the same switch without the extension's storage.
  globalThis.__foldpadWideControl = {
    set(on, siteOff = false, pro = true) { settings.on = Boolean(on); settings.siteOff = Boolean(siteOff); settings.pro = Boolean(pro); apply(); },
    get state() { return { duo: Boolean(measure()), wide: Boolean(full), on: settings.on, siteOff: settings.siteOff, pro: settings.pro, yielded }; },
  };

  if (!candidate) return; // not an iPhone: nothing below is ever needed

  function start() {
    root = document.documentElement;
    observer.observe(root, { childList: true, subtree: true, attributes: true, attributeFilter: ['content', 'class'] });
    adopt();
    read();
  }
  if (root) start();
  else new MutationObserver((records, waiting) => { if (document.documentElement) { waiting.disconnect(); start(); } }).observe(document, { childList: true });
  try {
    api.storage.onChanged.addListener((change, area) => { if (area === 'local' && (K_ON in change || K_OFF in change || 'pro' in change)) read(); });
  } catch {}

  addEventListener('resize', widen);
  // Safari can settle the width it shows only after a page has started. Checked once the resize has settled, so a
  // moment mid-scroll cannot narrow the page and widen it again.
  let settling = 0;
  visualViewport.addEventListener('resize', () => {
    clearTimeout(settling);
    settling = setTimeout(() => { if (phone && active() && !yielded && measure() !== full) widen(); }, 300);
  });
  visualViewport.addEventListener('scroll', home);
  for (const type of ['touchstart', 'touchend', 'touchcancel']) {
    addEventListener(type, event => { touches = event.touches.length; home(); }, { capture: true, passive: true });
  }
  if (screen.orientation && screen.orientation.addEventListener) screen.orientation.addEventListener('change', widen);
  addEventListener('load', () => later(0));
})();
