/* Drives blend shapes by name, on every mesh of a character that has them.

     morphs.set('Smile', .4);                                        // a slider, a clip or any other call
     morphs.drive('Press', distance(hand, spot), {from: [.15, .02]});   // 0 at 15 cm, 1 at 2 cm
     morphs.drive('Open', progress(handle, shut, open));                // how far along the line between two nodes
     morphs.drive('Flush', effort(rig.root, {gain: .2, decay: .1}));    // builds up with speed, fades at rest
     morphs.drive('Hood_Flutter', flutter({strength: .3}));             // wind; nothing to do with a hand

   Several sources may drive one shape. Each has its own name and they add up, held within min..max, so a hand and the wind
   can share a shape without fighting. A shape nobody drives is left alone, so clips can still animate it. */
import {Vector3} from 'three';
import {clamp, ease, placeOf, remap, tidy, wander} from './util.js';

export class MorphDriver {
  constructor(root) {
    this.shapes = new Map();   // tidy name -> {name, at: [[mesh, index]], values: Map, min, max, last}
    this.drivers = new Map();
    this.missing = new Set();
    root.traverse(o => { for (const [name, i] of Object.entries(o.morphTargetDictionary || {})) {
      const k = tidy(name);
      if (!this.shapes.has(k)) this.shapes.set(k, {name, at: [], values: new Map(), min: 0, max: 1, last: null});
      this.shapes.get(k).at.push([o, i]);
    } });
  }

  get names() { return [...this.shapes.values()].map(s => s.name); }
  find(name) { const s = this.shapes.get(tidy(name)); if (!s && !this.missing.has(name)) { this.missing.add(name); console.info('no blend shape called', name); } return s; }
  has(name) { return this.shapes.has(tidy(name)); }

  /** False if there is no such shape. */
  set(name, value, source = 'main') { const s = this.find(name); if (!s) return false; s.values.set(source, Number.isFinite(value) ? value : 0); return true; }
  get(name) { const s = this.shapes.get(tidy(name)); return s ? s.last ?? s.at[0][0].morphTargetInfluences[s.at[0][1]] : 0; }
  limits(name, min, max) { const s = this.find(name); if (s) Object.assign(s, {min, max}); }
  /** Takes a source away. With none left the shape goes to 0 and is free again. */
  clear(name, source = 'main') { this.shapes.get(tidy(name))?.values.delete(source); this.drivers.delete(tidy(name) + '|' + source); }

  /** input(dt) gives a number each frame; from..to carries it to a weight; rate (1/s) makes it follow softly. */
  drive(name, input, {from = [0, 1], to = [0, 1], rate = 0, source = 'main', curve = null} = {}) {
    if (!this.find(name)) return false;
    this.drivers.set(tidy(name) + '|' + source, {name, input, from, to, rate, source, curve, value: null});
    return true;
  }

  update(dt) {
    for (const d of this.drivers.values()) {
      let v = remap(d.input(dt), d.from, [0, 1]);
      if (d.curve) v = d.curve(v);
      v = d.to[0] + v * (d.to[1] - d.to[0]);
      d.value = d.value === null || !d.rate ? v : d.value + (v - d.value) * ease(d.rate, dt);
      this.set(d.name, d.value, d.source);
    }
    for (const s of this.shapes.values()) {
      if (!s.values.size && s.last === null) continue;
      let sum = 0;
      for (const v of s.values.values()) sum += v;
      const w = clamp(sum, s.min, s.max);
      for (const [mesh, i] of s.at) mesh.morphTargetInfluences[i] = w;
      s.last = s.values.size ? w : null;
    }
  }
}

/* Inputs: each returns a function (dt) => number for drive(). Nodes may also be points, or functions that give one. */

const a = new Vector3(), b = new Vector3(), c = new Vector3();
/** Metres between two nodes. */
export const distance = (one, other) => () => placeOf(one, a).distanceTo(placeOf(other, b));
/** How far a node is along the line from start to end, 0..1. Hang start and end on a bone and it works in any pose. */
export const progress = (node, start, end) => () => { placeOf(start, a); placeOf(end, b).sub(a); return b.lengthSq() ? clamp(placeOf(node, c).sub(a).dot(b) / b.lengthSq()) : 0; };
/** Builds up while a node moves faster than still (m/s) and drains otherwise; gain and decay are per second. A jump is not counted. */
export function effort(node, {gain = .25, decay = .1, still = .1, full = 2, jump = 20} = {}) {
  let was = null, v = 0;
  return dt => {
    placeOf(node, a);
    const speed = was && dt > 0 ? a.distanceTo(was) / dt : 0;
    (was ||= new Vector3()).copy(a);
    if (speed < jump) v = clamp(v + (speed > still ? gain * clamp(speed / full) : -decay) * dt);
    return v;
  };
}
/** Uneven movement from wind, 0..strength. strength may be a function, so that weather or a pull can turn it up and down. */
export function flutter({strength = .3, speed = 3, seed = 0} = {}) {
  let t = seed * 7;
  return dt => { t += dt * speed; const k = typeof strength === 'function' ? strength() : strength; return k * (.5 + .5 * wander(t, seed)); };
}

/** A part that a hand pulls between two places and that stays where it is left: a hood, a curtain, a lid.

      const hood = new MorphPull({start: hoodUp, end: hoodDown});
      morphs.drive('Hood_Down', hood.input);
      hood.grab(hand.palm); ... hood.release();

    start and end are nodes on the bone that carries the part. Taking hold never makes it jump: the pull counts from where the
    hand took it. On release it goes on to the nearer end (settle: false leaves it part way). */
export class MorphPull {
  constructor({start, end, value = 0, settle = true, rate = 8}) {
    Object.assign(this, {value, settle, rate, hand: null, offset: 0, goal: value});
    this.free = node => { placeOf(start, a); placeOf(end, b).sub(a); return b.lengthSq() ? placeOf(node, c).sub(a).dot(b) / b.lengthSq() : 0; };
    this.input = dt => {
      if (this.hand) this.goal = clamp(this.free(this.hand) + this.offset);
      this.value += (this.goal - this.value) * ease(this.rate * (this.hand ? 3 : 1), dt);
      return this.value;
    };
  }
  grab(hand) { this.hand = hand; this.offset = this.value - this.free(hand); }
  release() { this.hand = null; if (this.settle) this.goal = this.value >= .5 ? 1 : 0; }
}
