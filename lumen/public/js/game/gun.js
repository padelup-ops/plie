// Blaster côté joueur : munitions, cadence, rafales, rechargement.
import { WEAPONS } from '/shared/config.js';
import { settings } from '../settings.js';

export class Gun {
  constructor(id, { onFire, onReload, onEmpty } = {}) {
    this.w = WEAPONS[id] ?? WEAPONS.pulse;
    this.ammo = this.w.mag;
    this.onFire = onFire; this.onReload = onReload; this.onEmpty = onEmpty;
    this.held = false; this.pressed = false;
    this.nextAt = 0; this.reloadEnd = 0; this.reloadStart = 0;
    this.burstLeft = 0; this.enabled = true;
  }

  trigger(down) {
    if (down && !this.held) this.pressed = true;
    this.held = down;
  }

  get reloading() { return this.reloadEnd > 0; }
  reloadProgress(now) { return this.reloading ? Math.min(1, (now - this.reloadStart) / this.w.reload) : -1; }

  reload(now = performance.now()) {
    if (this.reloading || this.ammo >= this.w.mag) return false;
    this.reloadStart = now; this.reloadEnd = now + this.w.reload; this.burstLeft = 0;
    this.onReload?.('start');
    return true;
  }

  update(now) {
    const w = this.w;
    if (this.reloading) {
      if (now >= this.reloadEnd) { this.ammo = w.mag; this.reloadEnd = 0; this.onReload?.('done'); }
      else { this.pressed = false; return; }
    }
    if (!this.enabled) { this.pressed = false; this.burstLeft = 0; return; }
    const wants = this.burstLeft > 0 || this.pressed || (w.auto && this.held);
    if (!wants || now < this.nextAt) { if (now >= this.nextAt) this.pressed = false; return; }
    if (this.ammo <= 0) {
      if (this.pressed) { this.onEmpty?.(); if (settings.autoReload) this.reload(now); }
      this.pressed = false; this.burstLeft = 0;
      return;
    }
    if (w.burst && this.burstLeft === 0 && this.pressed) this.burstLeft = w.burst;
    this.pressed = false;
    this.ammo--;
    if (w.burst) {
      this.burstLeft--;
      this.nextAt = now + (this.burstLeft > 0 && this.ammo > 0 ? w.rate : w.burstGap);
      if (this.ammo <= 0) this.burstLeft = 0;
    } else this.nextAt = now + w.rate;
    this.onFire?.(w);
    if (this.ammo <= 0 && settings.autoReload) this.reload(now);
  }
}
