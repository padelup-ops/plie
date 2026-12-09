// Foldpad: the extension's background script. Its one job is Foldpad Pro: the Foldpad app, where Pro is bought, is
// asked whether it was (by the extension's native handler, which reads the App Store purchases on the phone), and the
// answer is kept in the extension's storage under `pro`, where every page and the popup read it.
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
      const r = await api.runtime.sendNativeMessage('com.padelup.foldpad', { type: 'pro' });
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

api.runtime.onMessage.addListener((msg) => {
  if (!msg || msg.type !== 'pro?') return;
  return askApp(msg.force === true).then(v => ({ pro: v.pro === true, test: v.proTest === true, price: v.proPrice || '', off: v.proOff === true }));
});
api.runtime.onStartup?.addListener(() => { askApp(true); });
api.runtime.onInstalled?.addListener(() => { askApp(true); });
