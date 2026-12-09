// Foldpad popup: talks to the content script of the active tab.
// One API only (Safari exposes both browser and chrome: using both would
// send every message twice).
const api = globalThis.browser ?? globalThis.chrome;
const usesPromises = typeof globalThis.browser !== 'undefined';
const toggleBtn = document.getElementById('toggle');
const speedInput = document.getElementById('speed');
const speedVal = document.getElementById('speedVal');
const note = document.getElementById('note');
const hapticsInput = document.getElementById('haptics');
const hapticsRow = document.getElementById('hapticsRow');

function call(fn, ...args) {
  if (usesPromises) return fn(...args);
  return new Promise((resolve, reject) => fn(...args, r => {
    const err = api.runtime.lastError;
    err ? reject(err) : resolve(r);
  }));
}

async function activeTab() {
  const tabs = await call(api.tabs.query.bind(api.tabs), { active: true, currentWindow: true });
  return tabs && tabs[0];
}

async function send(msg) {
  const tab = await activeTab();
  if (!tab) return null;
  return call(api.tabs.sendMessage.bind(api.tabs), tab.id, msg);
}

function render(state) {
  const on = !!(state && state.enabled);
  toggleBtn.classList.toggle('on', on);
  toggleBtn.textContent = on ? 'Masquer le pavé' : 'Activer le pavé';
  if (state && state.speed) {
    speedInput.value = state.speed;
    speedVal.textContent = state.speed + '×';
  }
  if (state && typeof state.haptics === 'boolean') {
    hapticsInput.checked = state.haptics;
    hapticsRow.style.display = state.hapticsAvailable === false ? 'none' : '';
  }
}

hapticsInput.onchange = async () => {
  try { render(await send({ type: 'haptics', value: hapticsInput.checked })); } catch {}
};

// Full width on the front screen of iPhone Duo. The setting lives in the extension's storage: one switch for every
// site, and an exception per site.
const wideInput = document.getElementById('wide');
const wideSiteInput = document.getElementById('wideSite');
const wideSiteRow = document.getElementById('wideSiteRow');
let wideSite = '';

function renderWide(state) {
  if (!state) return;
  wideSite = state.site || '';
  wideInput.checked = !!state.on;
  wideSiteInput.checked = !state.siteOff;
  wideSiteRow.style.display = state.on && wideSite ? 'flex' : 'none';
}

async function saveWide() {
  const store = api.storage.local, key = 'wide:off:' + wideSite;
  await call(store.set.bind(store), { wide: wideInput.checked });
  if (wideSite) {
    if (wideSiteInput.checked) await call(store.remove.bind(store), key);
    else await call(store.set.bind(store), { [key]: true });
  }
  try { renderWide(await send({ type: 'wide-settings' })); } catch { wideSiteRow.style.display = wideInput.checked && wideSite ? 'flex' : 'none'; }
}
wideInput.onchange = saveWide;
wideSiteInput.onchange = saveWide;
(async () => {
  try { renderWide(await send({ type: 'wide-state' })); }
  catch { try { const v = await call(api.storage.local.get.bind(api.storage.local), 'wide'); wideInput.checked = !!(v && v.wide); } catch {} }
})();

async function refresh() {
  try {
    render(await send({ type: 'status' }));
    note.textContent = '';
  } catch {
    toggleBtn.disabled = true;
    note.textContent = 'Foldpad ne peut pas s’exécuter sur cette page.';
  }
}

toggleBtn.onclick = async () => {
  try { render(await send({ type: 'toggle' })); } catch {}
  window.close();
};

speedInput.oninput = () => {
  const v = parseFloat(speedInput.value);
  speedVal.textContent = v + '×';
  send({ type: 'speed', value: v }).catch(() => {});
};

refresh();
