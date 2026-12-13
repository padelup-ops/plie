// Foldpad: the first listener of the window, for the pad's touches (see "Shield" in foldpad.js).
(() => {
  if (globalThis.__foldpadShield) return;
  const hook = globalThis.__foldpadShield = { handle: null };
  const types = ['pointerdown', 'pointermove', 'pointerup', 'pointercancel', 'pointerover', 'pointerout', 'pointerenter', 'pointerleave', 'gotpointercapture', 'lostpointercapture', 'touchstart', 'touchmove', 'touchend', 'touchcancel', 'mousedown', 'mouseup', 'mousemove', 'mouseover', 'mouseout', 'mouseenter', 'mouseleave', 'click', 'dblclick', 'contextmenu', 'gesturestart', 'gesturechange', 'gestureend', 'keydown', 'keyup', 'keypress', 'input', 'beforeinput'];
  // touchmove stays passive: it never needs to be cancelled (the pad has touch-action: none), and the page scrolls
  // without waiting for it.
  for (const type of types) window.addEventListener(type, (e) => { if (hook.handle) hook.handle(e); }, { capture: true, passive: type === 'touchmove' });
})();
