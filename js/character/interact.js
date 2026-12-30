/* First-person interaction: finds what the player looks at and sends a hand there. What that does is up to the thing itself.

     const touch = new Interactor(camera, {left, right});     // HandIK or FloatingHand, both optional
     touch.add({node: cup, carry: true});
     touch.add({node: hoodHandle, onLock: hand => hood.grab(hand.palm), onRelease: () => hood.release()});
     touch.add({node: npc.right.palm, onUse: hand => new Clasp(hand, npc.right).start()});   // instead of a plain reach
     touch.update(dt);  touch.focus;  touch.use();  touch.release();

   In Godot: interactor.gd, with a RayCast3D and Area3D things. */
import {Raycaster, Vector3} from 'three';

export class Interactor {
  constructor(view, hands = {}, {reach = 1.4, cone = 22, solids = null} = {}) {
    // reach: metres. cone: degrees from the middle of the view. solids: objects that things can be hidden behind
    Object.assign(this, {view, hands, reach, cone, solids, things: new Set(), focus: null, onFocus: null, busy: new Map(), ray: new Raycaster()});
  }
  add(thing) { this.things.add(thing); return thing; }
  remove(thing) { for (const [hand, t] of this.busy) if (t === thing) this.release(hand.side); this.things.delete(thing); if (this.focus === thing) this.setFocus(null); }
  setFocus(t) { if (t !== this.focus) { this.focus = t; this.onFocus?.(t); } }

  update() {
    const from = this.view.getWorldPosition(new Vector3()), ahead = this.view.getWorldDirection(new Vector3()), to = new Vector3(), max = this.cone * Math.PI / 180;
    let best = null, least = Infinity;
    for (const t of this.things) {
      if (t.enabled === false || [...this.busy.values()].includes(t)) continue;
      const d = t.node.getWorldPosition(to).distanceTo(from), size = Math.atan2(t.radius ?? .05, Math.max(d, .01)), angle = ahead.angleTo(to.sub(from));
      if (d > (t.reach ?? this.reach) || angle - size > max) continue;
      const score = Math.max(0, angle - size) + d * .1;
      if (score < least && this.clear(from, to.normalize(), d, t.node)) { least = score; best = t; }
    }
    this.setFocus(best);
    for (const hand of this.busy.keys()) if (hand.state === 'free' && !hand.target) this.busy.delete(hand);
  }
  clear(from, dir, d, node) {
    if (!this.solids) return true;
    this.ray.set(from, dir); this.ray.far = Math.max(0, d - .05);
    return !this.ray.intersectObjects(this.solids, true).some(({object}) => { for (let o = object; o; o = o.parent) if (o === node) return false; return true; });
  }

  /** The free hand nearest to a node; side picks one. */
  handFor(node, side) {
    const at = node.getWorldPosition(new Vector3()), gap = h => h.palm.getWorldPosition(new Vector3()).distanceTo(at);
    return Object.entries(this.hands).filter(([s, h]) => h && h.state === 'free' && (!side || s === side)).map(e => e[1]).sort((a, b) => gap(a) - gap(b))[0] || null;
  }

  /** Reaches for what is in focus. True if a hand is on its way. */
  use(side) {
    const t = this.focus, hand = t && this.handFor(t.node, side ?? t.side);
    if (!t) return false;
    if (t.onUse) { if (t.onUse(hand) === false) return false; if (hand?.target) this.busy.set(hand, t); return true; }
    if (!hand || !hand.reach(t.grip || t.node, {carry: t.carry, onLock: () => t.onLock?.(hand), onRelease: () => t.onRelease?.(hand)})) return false;
    this.busy.set(hand, t);
    return true;
  }
  release(side) { for (const [s, h] of Object.entries(this.hands)) if (h && (!side || s === side || h.side === side)) { h.release(); this.busy.delete(h); } }
}
