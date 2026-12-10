import { LAND } from './land';

/**
 * The opening animation: the Earth as a field of dots, turning slowly, with messages
 * flying from one city to another and a greeting popping up where each one lands.
 *
 * This file is plain arithmetic with no dependency on React or React Native: it turns a
 * time into the shapes to draw, so the same code drives the app and anything else that
 * can draw SVG paths.
 */

export type City = { lon: number; lat: number; hello: string };

/** One greeting per place, in a language spoken there. */
export const CITIES: readonly City[] = [
  { lon: 2.35, lat: 48.86, hello: 'Bonjour' },
  { lon: -0.13, lat: 51.51, hello: 'Hello' },
  { lon: -3.7, lat: 40.42, hello: 'Hola' },
  { lon: 13.4, lat: 52.52, hello: 'Hallo' },
  { lon: 12.5, lat: 41.9, hello: 'Ciao' },
  { lon: 37.62, lat: 55.75, hello: 'Привет' },
  { lon: 28.98, lat: 41.01, hello: 'Merhaba' },
  { lon: 31.24, lat: 30.04, hello: 'مرحبا' },
  { lon: 3.38, lat: 6.52, hello: 'Bawo' },
  { lon: 36.82, lat: -1.29, hello: 'Jambo' },
  { lon: 28.05, lat: -26.2, hello: 'Sawubona' },
  { lon: 72.88, lat: 19.08, hello: 'नमस्ते' },
  { lon: 100.5, lat: 13.76, hello: 'สวัสดี' },
  { lon: 116.4, lat: 39.9, hello: '你好' },
  { lon: 126.98, lat: 37.57, hello: '안녕' },
  { lon: 139.69, lat: 35.69, hello: 'こんにちは' },
  { lon: 106.85, lat: -6.21, hello: 'Halo' },
  { lon: 151.21, lat: -33.87, hello: 'G’day' },
  { lon: -73.57, lat: 45.5, hello: 'Salut' },
  { lon: -74.0, lat: 40.71, hello: 'Hey' },
  { lon: -118.24, lat: 34.05, hello: 'Hi' },
  { lon: -99.13, lat: 19.43, hello: '¿Qué tal?' },
  { lon: -46.63, lat: -23.55, hello: 'Olá' },
  { lon: -58.38, lat: -34.6, hello: 'Che, hola' },
  { lon: -77.04, lat: -12.05, hello: 'Hola' },
  { lon: -123.12, lat: 49.28, hello: 'Hey there' },
  // The Pacific is half of what we see at times: it has its voices too.
  { lon: -157.86, lat: 21.31, hello: 'Aloha' },
  { lon: -149.57, lat: -17.54, hello: 'Ia ora na' },
  { lon: 178.44, lat: -18.14, hello: 'Bula' },
  { lon: 174.76, lat: -36.85, hello: 'Kia ora' },
  { lon: 120.98, lat: 14.6, hello: 'Kumusta' },
];

export type Bubble = {
  key: number;
  text: string;
  /** Where the bubble is anchored, in pixels from the centre of the globe (y down). */
  x: number;
  y: number;
  scale: number;
  opacity: number;
  /** Which way the bubble opens, so it leans away from the centre. */
  side: 'left' | 'right';
};

export type GlobeFrame = {
  /** Size of the whole globe, 0 to 1 (it pops in at the start). */
  scale: number;
  /** Land dots as SVG path data, nearest to the viewer first: three sizes give the depth. */
  dots: [string, string, string];
  /** The trails of the messages in flight. */
  arcs: string;
  /** The messages themselves. */
  heads: { x: number; y: number }[];
  /** City markers. */
  markers: string;
  /** Rings spreading where a message has just landed. */
  pulses: { x: number; y: number; r: number; opacity: number }[];
  bubbles: Bubble[];
  /** The little moon on its orbit; `front` says whether it passes before or behind the globe. */
  moon: { x: number; y: number; front: boolean };
};

/** The orbit drawn around the globe: an ellipse, as a tilted circle seen from the side. */
export const ORBIT = { rx: 1.34, ry: 0.4, lean: -20 * (Math.PI / 180) };

const RAD = Math.PI / 180;
const TILT = 20 * RAD; // we look at the Earth from a little above the equator
const ROLL = -14 * RAD; // and its axis leans, as on a desk globe
const IDLE_SPEED = 9; // degrees of rotation per second
const INTRO_SPIN = 170; // extra degrees, spent in the first seconds
const INTRO_SPIN_TIME = 2.6;
const START_LON = -8; // the longitude facing us once the intro has settled

const ARC_SAMPLES = 36;
const TAIL = 0.5; // length of a trail, as a share of its route
const LAUNCH_EVERY = 0.7;
const FIRST_LAUNCH = 1.75; // once the opening spin has calmed down
const MAX_FLIGHTS = 4;
const PULSE_TIME = 0.7;
const BUBBLE_TIME = 2.3;

const clamp = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);
const easeOutCubic = (p: number) => 1 - Math.pow(1 - p, 3);
const easeInOut = (p: number) => (p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2);
const easeOutBack = (p: number) => {
  const c = 1.70158;
  return 1 + (c + 1) * Math.pow(p - 1, 3) + c * Math.pow(p - 1, 2);
};
const f1 = (v: number) => (Math.round(v * 10) / 10).toString();

function vector(lon: number, lat: number): [number, number, number] {
  const l = lon * RAD;
  const p = lat * RAD;
  return [Math.cos(p) * Math.sin(l), Math.sin(p), Math.cos(p) * Math.cos(l)];
}

/** A small deterministic random generator, so two runs with the same seed look the same. */
function mulberry(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let x = Math.imul(a ^ (a >>> 15), 1 | a);
    x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x;
    return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
  };
}

type Flight = {
  key: number;
  to: number;
  start: number;
  duration: number;
  /** The route, already lifted off the surface: ARC_SAMPLES + 1 points in Earth coordinates. */
  route: Float32Array;
};

export class GlobeSim {
  private readonly count = LAND.length / 3;
  private readonly land = new Float32Array(LAND.length);
  /** Dots appear in this order during the intro. */
  private readonly order: Float32Array;
  private readonly cities = CITIES.map((c) => vector(c.lon, c.lat));
  private readonly random: () => number;
  private flights: Flight[] = [];
  private recent: number[] = [];
  private nextLaunch = FIRST_LAUNCH;
  private nextKey = 1;

  // Rotation of the current frame.
  private cosR = 1;
  private sinR = 0;
  private readonly cosT = Math.cos(TILT);
  private readonly sinT = Math.sin(TILT);
  private readonly cosZ = Math.cos(ROLL);
  private readonly sinZ = Math.sin(ROLL);
  private out: [number, number, number] = [0, 0, 0];

  private readonly startLon: number;
  private readonly launchEvery: number;
  private readonly maxFlights: number;

  /**
   * @param radius radius of the globe in pixels
   * @param intro false to skip the opening (the globe is simply there, turning)
   * @param pace how busy the sky is and which longitude faces us first; the defaults suit a screen people look at for a while
   */
  constructor(
    private readonly radius: number,
    private readonly intro = true,
    seed = 7,
    pace: { firstLaunch?: number; launchEvery?: number; maxFlights?: number; startLon?: number } = {},
  ) {
    this.startLon = pace.startLon ?? START_LON;
    this.launchEvery = pace.launchEvery ?? LAUNCH_EVERY;
    this.maxFlights = pace.maxFlights ?? MAX_FLIGHTS;
    this.nextLaunch = pace.firstLaunch ?? FIRST_LAUNCH;
    for (let i = 0; i < LAND.length; i++) this.land[i] = LAND[i] / 1000;
    this.random = mulberry(seed);
    this.order = new Float32Array(this.count);
    for (let i = 0; i < this.count; i++) this.order[i] = this.random();
    if (!intro) this.nextLaunch = 0.2;
  }

  /** Earth coordinates to screen: turn, tilt, lean. Result in `this.out`: x right, y up, z towards us. */
  private project(x: number, y: number, z: number) {
    const x1 = x * this.cosR + z * this.sinR;
    const z1 = -x * this.sinR + z * this.cosR;
    const y2 = y * this.cosT - z1 * this.sinT;
    const z2 = y * this.sinT + z1 * this.cosT;
    this.out[0] = x1 * this.cosZ - y2 * this.sinZ;
    this.out[1] = x1 * this.sinZ + y2 * this.cosZ;
    this.out[2] = z2;
  }

  private launch(t: number) {
    // Only places we can see, and will still see in a few seconds (the surface moves to the right):
    // a message nobody sees leave or land tells no story.
    const visible: number[] = [];
    this.cities.forEach((c, i) => {
      this.project(c[0], c[1], c[2]);
      if (this.out[2] > 0.3 && this.out[0] < 0.5) visible.push(i);
    });
    const between = (a: readonly number[], b: readonly number[]) =>
      Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
    const busy = this.flights.map((f) => f.to);
    for (let attempt = 0; attempt < 16; attempt++) {
      const from = visible[Math.floor(this.random() * visible.length)];
      const to = visible[Math.floor(this.random() * visible.length)];
      if (from === undefined || to === undefined || from === to || this.recent.includes(to)) continue;
      const a = this.cities[from];
      const b = this.cities[to];
      // Not next to a greeting that is on its way or on screen: two bubbles would sit on each other.
      if (busy.some((other) => between(this.cities[other], b) < 0.36)) continue;
      const angle = between(a, b);
      if (angle < 0.3 || angle > 1.9) continue;

      // A great circle from a to b, bowed outwards like a flight path.
      const route = new Float32Array((ARC_SAMPLES + 1) * 3);
      const lift = 0.1 + 0.22 * (angle / Math.PI);
      const sin = Math.sin(angle);
      for (let k = 0; k <= ARC_SAMPLES; k++) {
        const s = k / ARC_SAMPLES;
        const wa = Math.sin((1 - s) * angle) / sin;
        const wb = Math.sin(s * angle) / sin;
        const h = 1 + lift * Math.sin(Math.PI * s);
        route[k * 3] = (a[0] * wa + b[0] * wb) * h;
        route[k * 3 + 1] = (a[1] * wa + b[1] * wb) * h;
        route[k * 3 + 2] = (a[2] * wa + b[2] * wb) * h;
      }
      this.flights.push({ key: this.nextKey++, to, start: t, duration: 0.95 + 0.45 * angle, route });
      this.recent.push(to);
      if (this.recent.length > 5) this.recent.shift();
      return;
    }
  }

  /** The picture at time `t` (seconds since the start). Call with increasing times. */
  frame(t: number): GlobeFrame {
    const R = this.radius;
    const spin = this.intro ? INTRO_SPIN * (1 - easeOutCubic(clamp(t / INTRO_SPIN_TIME))) : 0;
    const rotation = (-this.startLon - spin + IDLE_SPEED * t) * RAD;
    this.cosR = Math.cos(rotation);
    this.sinR = Math.sin(rotation);

    const scale = this.intro ? Math.max(0, easeOutBack(clamp(t / 0.75))) : 1;
    const shown = this.intro ? easeInOut(clamp((t - 0.15) / 1.25)) : 1;

    // Land.
    const dots: [string, string, string] = ['', '', ''];
    const { land, order, out } = this;
    for (let i = 0; i < this.count; i++) {
      if (order[i] > shown) continue;
      this.project(land[i * 3], land[i * 3 + 1], land[i * 3 + 2]);
      if (out[2] <= 0.02) continue;
      const bucket = out[2] > 0.72 ? 0 : out[2] > 0.38 ? 1 : 2;
      dots[bucket] += `M${f1(out[0] * R)} ${f1(-out[1] * R)}h0`;
    }

    // City markers.
    let markers = '';
    if (shown >= 1) {
      for (const c of this.cities) {
        this.project(c[0], c[1], c[2]);
        if (out[2] <= 0.12) continue;
        const r = 1.6 + 1.4 * out[2];
        const x = out[0] * R;
        const y = -out[1] * R;
        markers += `M${f1(x - r)} ${f1(y)}a${f1(r)} ${f1(r)} 0 1 0 ${f1(2 * r)} 0a${f1(r)} ${f1(r)} 0 1 0 ${f1(-2 * r)} 0`;
      }
    }

    // Messages in flight.
    if (t >= this.nextLaunch) {
      this.nextLaunch = t + this.launchEvery;
      if (this.flights.filter((f) => t < f.start + f.duration).length < this.maxFlights) this.launch(t);
    }
    this.flights = this.flights.filter((f) => t < f.start + f.duration + Math.max(BUBBLE_TIME, TAIL * f.duration) + 0.1);

    let arcs = '';
    const heads: GlobeFrame['heads'] = [];
    const pulses: GlobeFrame['pulses'] = [];
    const bubbles: Bubble[] = [];
    // A trail that goes round to the far side simply ends at the edge.
    const hiddenBehind = (_x: number, _y: number, z: number) => z < 0;

    for (const flight of this.flights) {
      const p = (t - flight.start) / flight.duration;
      const head = easeInOut(clamp(p));
      const tail = easeInOut(clamp(p - TAIL));
      const { route } = flight;

      if (tail < 1) {
        // The stretch of route between tail and head, cut where the globe hides it.
        let drawing = false;
        const first = Math.ceil(tail * ARC_SAMPLES);
        const last = Math.floor(head * ARC_SAMPLES);
        const point = (s: number) => {
          const k = Math.min(ARC_SAMPLES - 1, Math.floor(s * ARC_SAMPLES));
          const mix = s * ARC_SAMPLES - k;
          const a = k * 3;
          this.project(
            route[a] + (route[a + 3] - route[a]) * mix,
            route[a + 1] + (route[a + 4] - route[a + 1]) * mix,
            route[a + 2] + (route[a + 5] - route[a + 2]) * mix,
          );
        };
        const add = () => {
          if (hiddenBehind(out[0], out[1], out[2])) {
            drawing = false;
            return;
          }
          arcs += `${drawing ? 'L' : 'M'}${f1(out[0] * R)} ${f1(-out[1] * R)}`;
          drawing = true;
        };
        point(tail);
        add();
        for (let k = first; k <= last; k++) {
          point(k / ARC_SAMPLES);
          add();
        }
        point(head);
        add();
        if (p < 1 && !hiddenBehind(out[0], out[1], out[2])) heads.push({ x: out[0] * R, y: -out[1] * R });
      }

      if (p >= 1) {
        // Landed: a ring spreads, then the greeting pops up and follows the city as the Earth turns.
        const since = t - (flight.start + flight.duration);
        const city = this.cities[flight.to];
        this.project(city[0], city[1], city[2]);
        if (out[2] > 0.05) {
          const x = out[0] * R;
          const y = -out[1] * R;
          if (since < PULSE_TIME) {
            const q = since / PULSE_TIME;
            pulses.push({ x, y, r: 3 + 15 * easeOutCubic(q), opacity: 1 - q });
          }
          const grow = clamp(since / 0.32);
          const fade = clamp((BUBBLE_TIME - since) / 0.25);
          // Near the edge the city is about to turn out of sight: let the bubble go first.
          const edge = clamp((out[2] - 0.05) / 0.2);
          bubbles.push({
            key: flight.key,
            text: CITIES[flight.to].hello,
            x,
            y,
            scale: Math.max(0, easeOutBack(grow)) * (0.85 + 0.15 * fade),
            opacity: Math.min(clamp(since / 0.12), fade, edge),
            side: x > R * 0.2 ? 'left' : 'right',
          });
        }
      }
    }

    const turn = 0.6 + t * 0.85;
    const ox = Math.cos(turn) * ORBIT.rx * R;
    const oy = Math.sin(turn) * ORBIT.ry * R;
    const moon = {
      x: ox * Math.cos(ORBIT.lean) - oy * Math.sin(ORBIT.lean),
      y: ox * Math.sin(ORBIT.lean) + oy * Math.cos(ORBIT.lean),
      front: Math.sin(turn) > 0,
    };

    return { scale, dots, arcs, heads, markers, pulses, bubbles, moon };
  }
}
