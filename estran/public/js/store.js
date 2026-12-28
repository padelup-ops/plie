// La sauvegarde : dans le navigateur, et dans l'espace privé du joueur quand la page
// est publiée sur claude.ai (elle suit alors d'un appareil à l'autre).

const KEY = 'estran.v1';
const blank = () => ({ done: {}, daily: {}, mine: '', lang: '', sound: true, music: true, seen: 0 });

function merge(a, b) {
  const out = { ...a };
  out.done = { ...a.done };
  for (const [id, r] of Object.entries(b.done || {})) {
    const o = out.done[id];
    out.done[id] = o ? { s: o.s | r.s, t: Math.min(o.t, r.t) } : r;
  }
  out.daily = { ...a.daily };
  for (const [d, r] of Object.entries(b.daily || {})) {
    const o = out.daily[d];
    out.daily[d] = o ? { s: o.s | r.s, t: Math.min(o.t, r.t) } : r;
  }
  out.mine ||= b.mine || '';
  return out;
}

export const store = {
  data: blank(),
  cloud: null,

  load(onSync) {
    try { this.data = { ...blank(), ...JSON.parse(localStorage.getItem(KEY) || '{}') }; } catch { /* stockage refusé : on joue sans */ }
    this.sync(onSync);
  },

  async sync(onSync) {
    try {
      const use = window.claude?.use;
      if (!use) return;
      const [db, user] = await Promise.all([window.claude.use('db'), window.claude.use('user')]);
      if (!db || !user) return;
      const id = await user.id();
      if (!id) return;
      const doc = db.doc(`data/users/${id}/progress`);
      const snap = await doc.get();
      if (snap.exists) this.data = merge(this.data, JSON.parse(snap.data().json || '{}'));
      // Une réponse gardée en mémoire peut dater : on la lit, mais on n'écrit rien par-dessus.
      if (!snap.metadata?.fromCache) { this.cloud = doc; this.sent = snap.exists ? snap.data().json : ''; }
      this.save();
      onSync?.();
    } catch { /* pas de compte ou pas de réseau : la copie locale suffit */ }
  },

  save() {
    try { localStorage.setItem(KEY, JSON.stringify(this.data)); } catch { /* idem */ }
    if (!this.cloud) return;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => { this.busy = (this.busy || Promise.resolve()).then(() => this.push()).catch(() => {}); }, 800);
  },

  /** Envoie la partie, après avoir repris ce qu'un autre appareil aurait gagné entre-temps. */
  async push() {
    const snap = await this.cloud.get();
    if (snap.metadata?.fromCache) return;
    if (snap.exists) { this.sent = snap.data().json; this.data = merge(this.data, JSON.parse(this.sent || '{}')); }
    const { done, daily, mine } = this.data;
    const json = JSON.stringify({ done, daily, mine });
    if (json === this.sent) return;
    await this.cloud.set({ json });
    this.sent = json;
  },

  /** Note une réussite. Les étoiles s'ajoutent d'une partie à l'autre. */
  record(kind, id, stars, t) {
    const box = this.data[kind];
    const old = box[id];
    const time = Math.round(t * 100) / 100;
    const r = { s: (old?.s || 0) | stars, t: old ? Math.min(old.t, time) : time };
    const better = !old || time < old.t;
    box[id] = r;
    this.save();
    return { ...r, better, first: !old };
  },
};

export const countBits = (s) => (s & 1) + ((s >> 1) & 1) + ((s >> 2) & 1);
