/* Small helpers shared by the character systems. */
import {Quaternion, Vector3} from 'three';

export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const smooth = t => { t = clamp(t); return t * t * (3 - 2 * t); };
/** Carries v from the range a..b to c..d and stops at the ends. a may be the larger, for "nearer is more". */
export const remap = (v, [a, b], [c, d] = [0, 1]) => c + (a === b ? +(v >= a) : clamp((v - a) / (b - a))) * (d - c);
/** The share of the way to go this frame so that the pace does not depend on the frame rate. */
export const ease = (rate, dt) => 1 - Math.exp(-rate * dt);

/** Importers respell names ('Hair.001' is 'Hair001' in three.js, 'a:b' is 'a_b' in Godot): compare without the punctuation. */
export const tidy = name => String(name).toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
export const nameOf = o => o.userData?.name || o.name || '';

/** The place of a node, a point or a function that gives either, in the world. */
export function placeOf(what, out = new Vector3()) {
  if (typeof what === 'function') what = what();
  return what.isVector3 ? out.copy(what) : what.getWorldPosition(out);
}

const above = new Quaternion();
/** Turns a node to q in the world by changing its own turn only. */
export function turnTo(node, q) {
  if (node.parent) node.quaternion.copy(node.parent.getWorldQuaternion(above).invert()).multiply(q).normalize(); else node.quaternion.copy(q);
  node.updateMatrix();
  node.updateMatrixWorld(true);
}

/** Irregular but smooth, about -1..1; the same t always gives the same value. */
export const wander = (t, seed = 0) => .55 * Math.sin(t + seed) + .3 * Math.sin(t * 2.31 + seed * 1.7) + .15 * Math.sin(t * 5.13 + seed * 2.9);
