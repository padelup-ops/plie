// Foldpad: the extension's background script. Its main job is Foldpad Pro: the Foldpad app, where Pro is bought, is
// asked whether it was (by the extension's native handler, which reads the App Store purchases on the phone), and the
// answer is kept in the extension's storage under `pro`, where every page and the popup read it. It also keeps the
// settings in step with the app, lists the tabs for the pad, and opens, shows and closes them.
// Nothing leaves the phone.
const api = globalThis.browser ?? globalThis.chrome;
const store = api.storage.local;
let askedAt = 0;
let asking = null;

/** Asks the app, and keeps what it says. Resolves to { pro, test, price } as stored. */
function askApp(force) {
  if (asking) return asking;
  asking = (async () => {
    const kept = await store.get(['pro', 'proTest', 'proPrice', 'proOff']).catch(() => ({}));
    // Pages ask as they open. Once Pro is there it rarely changes: the app is asked again every 10 minutes at most.
    // Without it, a purchase may just have been made: every 5 seconds at most.
    const wait = kept.pro === true ? 600000 : 5000;
    if (!force && Date.now() - askedAt < wait) return kept;
    askedAt = Date.now();
    try {
      const r = await api.runtime.sendNativeMessage('com.padelup.foldboard', { type: 'pro' });
      if (r && typeof r.pro === 'boolean') {
        const test = r.test === true;
        // Test builds only (TestFlight): the popup can make Foldpad behave as if Pro had not been bought.
        const pro = r.pro && !(test && kept.proOff === true);
        const patch = {};
        if (kept.pro !== pro) patch.pro = pro;
        if (kept.proTest !== test) patch.proTest = test;
        if (typeof r.price === 'string' && r.price && kept.proPrice !== r.price) patch.proPrice = r.price;
        if (Object.keys(patch).length) await store.set(patch);
        return { ...kept, ...patch };
      }
    } catch {}
    return kept;
  })().finally(() => { asking = null; });
  return asking;
}

// ── The settings, shared with the app ────────────────────────────────────
// The person can change the settings here (the popup, the pad) or in the Foldpad app. The app keeps its copy in
// the keychain; each side stamps what it writes, and the latest wins. They meet whenever a page opens or comes
// back to the screen (the person has just been in the app), and whenever the settings change here.
const SYNCED = ['prefs', 'haptics', 'wide'];
let syncing = null;
let syncedAt = 0;

function syncWithApp(force) {
  if (syncing) return syncing;
  if (!force && Date.now() - syncedAt < 1500) return Promise.resolve(false);
  syncing = (async () => {
    syncedAt = Date.now();
    const kept = await store.get([...SYNCED, 'syncStamp']).catch(() => ({}));
    const values = {};
    for (const k of SYNCED) if (k in kept) values[k] = kept[k];
    const stamp = typeof kept.syncStamp === 'number' ? kept.syncStamp : 0;
    try {
      const r = await api.runtime.sendNativeMessage('com.padelup.foldboard', { type: 'sync', values, stamp });
      if (!r || !r.values || typeof r.stamp !== 'number' || r.stamp <= stamp) return false;
      // Newer in the app: taken here, with its stamp (which tells the listener below not to send it back).
      const patch = { syncStamp: r.stamp };
      if (r.values.prefs && typeof r.values.prefs === 'object') patch.prefs = { ...(kept.prefs || {}), ...r.values.prefs };
      if (typeof r.values.haptics === 'boolean') patch.haptics = r.values.haptics;
      if (typeof r.values.wide === 'boolean') patch.wide = r.values.wide;
      await store.set(patch);
      return true;
    } catch { return false; }
  })().finally(() => { syncing = null; });
  return syncing;
}

api.storage.onChanged.addListener((changes, area) => {
  if (area !== 'local' || 'syncStamp' in changes) return;
  if (!SYNCED.some(k => k in changes)) return;
  // A meeting already on its way has read the settings before this change: this one goes after it.
  const go = () => syncWithApp(true);
  store.set({ syncStamp: Date.now() }).then(() => (syncing || Promise.resolve()).then(go, go), () => {});
});

api.runtime.onMessage.addListener((msg, sender) => {
  if (!msg) return;
  if (msg.type === 'pro?') { syncWithApp(); return askApp(msg.force === true).then(v => ({ pro: v.pro === true, test: v.proTest === true, price: v.proPrice || '', off: v.proOff === true })); }
  if (msg.type === 'sync?') return syncWithApp();
  // Tabs and search (Foldpad Pro): Safari's tabs are out of the pages' reach, the pad asks for them here.
  if (msg.type === 'tabs?') return listTabs(sender);
  if (msg.type === 'tab' && typeof msg.id === 'number') return api.tabs.update(msg.id, { active: true }).then(() => true, () => false);
  if (msg.type === 'tab-close' && typeof msg.id === 'number') return api.tabs.remove(msg.id).then(() => true, () => false);
  if (msg.type === 'tab-new' && /^https?:\/\//i.test(String(msg.url))) return api.tabs.create({ url: msg.url, active: true }).then(() => true, () => false);
});

/** The tabs of the window of the page that asks: { id, title, url, active }. */
async function listTabs(sender) {
  try {
    const windowId = sender && sender.tab ? sender.tab.windowId : undefined;
    const tabs = await api.tabs.query(windowId != null ? { windowId } : { currentWindow: true });
    return tabs.filter(t => !t.incognito || (sender && sender.tab && sender.tab.incognito))
      .map(t => ({ id: t.id, title: t.title || '', url: t.url || '', active: sender && sender.tab ? t.id === sender.tab.id : !!t.active }));
  } catch { return null; }
}
api.runtime.onStartup?.addListener(() => { askApp(true); syncWithApp(true); });
api.runtime.onInstalled?.addListener(() => { askApp(true); syncWithApp(true); });
