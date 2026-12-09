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
