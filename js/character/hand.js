/* Hands that go to a target, hold it and let go.

     const right = rig.add(new HandIK(rig, {side: 'right', upper: 'UpperArm.R', lower: 'LowerArm.R', hand: 'Hand.R', palm: [0, .08, 0]}));
     right.reach(node);                   // false if it is too far
     right.reach(cup, {carry: true});     // on arrival the cup goes with the hand
     right.release();
     right.onLock = target => {};

   States: free -> reaching -> held -> free. Letting go, or a target that gets too far away, eases back to the pose.
   HandIK moves the arm of a skeleton; FloatingHand moves a lone hand model. Both take the same calls.
   In Godot: hand_ik.gd over TwoBoneIK3D. */
import {Object3D, Quaternion, Vector3} from 'three';
import {clamp, placeOf, smooth, turnTo} from './util.js';

class HandReach {
  setUp({side = '', time = .45, lockDistance = .03, range = null, slack = 1.25, matchTurn = true} = {}) {
    // range: how far away a target may be to start reaching. slack: how much further it may get before the hand lets go
    Object.assign(this, {side, time, lockDistance, range, slack, matchTurn, state: 'free', target: null, weight: 0, onLock: null, onRelease: null});
    this.goal = new Vector3(); this.goalTurn = new Quaternion();
    this.from = null;        // where the goal was when the hand changed its mind on the way
    this.change = 1;
    this.keep = new Object3D();   // holds the last goal in the body's own space while the hand goes back
    this.carried = null;
  }

  reach(target, {carry = false, range = this.range ?? this.length, matchTurn = this.matchTurn, onLock = null, onRelease = null} = {}) {
    if (placeOf(target).distanceTo(this.origin()) > range) return false;
    if (this.state !== 'free') this.release();
    this.from = this.weight > 0 ? {at: this.goal.clone(), turn: this.goalTurn.clone()} : null;
    this.change = this.from ? 0 : 1;
    Object.assign(this, {target, far: range * this.slack, turning: matchTurn && !!target.isObject3D, state: 'reaching', call: {carry, onLock, onRelease}});
    return true;
  }

  release() {
    if (this.state === 'free') return;
    const {target, call} = this;
    if (this.carried) (this.carried.home || this.scene()).attach(this.carried.object);
    if (!this.carried) this.stow();
    this.carried = null;
    this.state = 'free'; this.target = null;
    call.onRelease?.(target); this.onRelease?.(target);
  }

  stow() {
    this.body.worldToLocal(this.keep.position.copy(this.goal));
    this.keep.quaternion.copy(this.body.getWorldQuaternion(new Quaternion()).invert().multiply(this.goalTurn));
  }
  scene() { let o = this.body; while (o.parent) o = o.parent; return o; }

  /** Before the arm is solved: how strongly to go, and where to. */
  advance(dt) {
    const step = dt / Math.max(this.time, 1e-3);
    if (this.target && !this.carried && placeOf(this.target).distanceTo(this.origin()) > this.far) this.release();
    const going = this.target && !this.carried;
    this.weight = clamp(this.weight + (going ? step : -step));
    if (going) {
      this.change = clamp(this.change + step);
      placeOf(this.target, this.goal);
      if (this.turning) this.target.getWorldQuaternion(this.goalTurn); else this.palm.getWorldQuaternion(this.goalTurn);
      if (this.from) { const k = smooth(this.change); this.goal.lerpVectors(this.from.at, this.goal, k); this.goalTurn.copy(this.from.turn.clone().slerp(this.goalTurn, k)); if (k >= 1) this.from = null; }
    } else if (this.weight > 0) {
      this.body.localToWorld(this.goal.copy(this.keep.position));
      this.body.getWorldQuaternion(this.goalTurn).multiply(this.keep.quaternion);
    }
    this.influence = smooth(this.weight);
  }

  /** After it is solved: has the hand arrived? */
  arrive() {
    if (this.state !== 'reaching' || this.weight < 1 || this.change < 1) return;
    if (this.palm.getWorldPosition(new Vector3()).distanceTo(placeOf(this.target)) > this.lockDistance) return;
    const {target, call} = this;
    this.state = 'held';
    if (call.carry && target.isObject3D) {
      this.carried = {object: target, home: target.parent};
      this.palm.attach(target);
      this.stow();
    }
    call.onLock?.(target); this.onLock?.(target);
  }
}

/** palm: the point that meets the target, in the hand bone's own units. grip: how a target's turn sits in the hand.
    elbow: which way the elbow goes when the arm is straight, in the figure's own space; or a node to point it at. */
export class HandIK extends HandReach {
  constructor(rig, {upper, lower, hand, palm = [0, 0, 0], grip = null, elbow = [0, -.5, -1], ...rest}) {
    super();
    this.setUp(rest);
    this.rig = rig; this.body = rig.root; this.active = true; this.influence = 0; this.elbow = elbow;
    this.joints = [upper, lower, hand].map(n => rig.bone(n));
    this.ok = this.joints.every(Boolean) && rig.chain(this.joints[0], this.joints[1]).length > 0 && rig.chain(this.joints[1], this.joints[2]).length > 0;
    this.bones = [];
    this.palm = new Object3D();
    this.length = 0;
    if (!this.ok) { console.info('no arm for the hand', upper, lower, hand); return; }
    this.bones = [...this.joints];
    this.palm.position.set(...palm);
    if (grip) this.palm.quaternion.set(...grip);
    this.joints[2].add(this.palm);
    this.measure();
  }

  measure() {
    this.body.updateWorldMatrix(true, true);
    const [a, b, c] = this.joints.map(j => j.getWorldPosition(new Vector3()));
    this.length = a.distanceTo(b) + b.distanceTo(c) + c.distanceTo(this.palm.getWorldPosition(new Vector3()));
  }
  origin(out = new Vector3()) { return this.joints[0]?.getWorldPosition(out) || this.body.getWorldPosition(out); }
  reach(...args) { return this.ok && super.reach(...args); }

  /** The rig calls this in place of process() when the influence is 0: the hand still has to notice a new target. */
  skipped() { if (this.ok && (this.target || this.weight > 0) && this.active) this.influence = 1e-4; }

  process(dt) {
    if (!this.ok) return;
    this.advance(dt);
    if (!(this.influence > 0)) return;
    const [upper, lower, hand] = this.joints, wrist = this.goal.clone(), at = new Vector3(), was = hand.quaternion.clone();
    // the arm places the wrist, but it is the palm that has to arrive: correct by what it misses
    for (let i = 0; i < 4; i++) {
      this.solve(upper, lower, hand, wrist);
      if (this.turning || this.state === 'free') turnTo(hand, this.goalTurn.clone().multiply(this.palm.quaternion.clone().invert())); else hand.quaternion.copy(was);
      hand.updateMatrixWorld(true);
      const miss = this.goal.clone().sub(this.palm.getWorldPosition(at));
      if (miss.lengthSq() < 1e-8) break;
      wrist.add(miss);
      const from = this.origin(), arm = upper.getWorldPosition(new Vector3()).distanceTo(lower.getWorldPosition(new Vector3())) + lower.getWorldPosition(new Vector3()).distanceTo(hand.getWorldPosition(new Vector3()));
      if (wrist.distanceTo(from) > arm * 1.5) wrist.sub(from).setLength(arm * 1.5).add(from);   // out of reach: do not wind up
    }
    this.arrive();
  }

  /** Two bones, solved exactly: the elbow goes on the side it is on in the pose. */
  solve(upper, lower, hand, goal) {
    const a = upper.getWorldPosition(new Vector3()), b = lower.getWorldPosition(new Vector3()), c = hand.getWorldPosition(new Vector3());
    const ab = b.clone().sub(a), bc = c.clone().sub(b), l1 = ab.length(), l2 = bc.length(), dir = goal.clone().sub(a);
    if (!(l1 > 1e-6 && l2 > 1e-6) || dir.lengthSq() < 1e-10) return;
    const d = clamp(dir.length(), Math.abs(l1 - l2) + 1e-4, (l1 + l2) * .9999);
    dir.normalize();
    const across = v => v.addScaledVector(dir, -v.dot(dir)), hint = this.elbow.isObject3D ? placeOf(this.elbow).sub(a).normalize() : new Vector3(...this.elbow).normalize().applyQuaternion(this.body.getWorldQuaternion(new Quaternion()));
    const side = this.elbow.isObject3D ? across(hint) : across(ab.clone().divideScalar(l1)).add(across(hint).multiplyScalar(.25));
    if (side.lengthSq() < 1e-8) across(side.set(.3, -1, .2));
    side.normalize();
    const cos = clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1), mid = a.clone().addScaledVector(dir, cos * l1).addScaledVector(side, Math.sqrt(1 - cos * cos) * l1);
    this.swing(upper, ab.normalize(), mid.clone().sub(a).normalize());
    this.swing(lower, hand.getWorldPosition(c).sub(lower.getWorldPosition(b)).normalize(), a.addScaledVector(dir, d).sub(b).normalize());
  }
  swing(bone, from, to) { turnTo(bone, new Quaternion().setFromUnitVectors(from, to).multiply(bone.getWorldQuaternion(new Quaternion()))); }
}

/** A hand without an arm, for first person: rests at a place in front of the view and floats to its target. */
export class FloatingHand extends HandReach {
  constructor(view, model, {rest = [.25, -.25, -.45], length = 1.1, ...more} = {}) {
    super();
    this.setUp(more);
    Object.assign(this, {body: view, model, length});
    this.palm = model;
    this.home = new Object3D(); this.home.position.set(...rest); view.add(this.home);
  }
  origin(out = new Vector3()) { return this.body.getWorldPosition(out); }
  update(dt) {
    this.advance(dt);
    const at = this.home.getWorldPosition(new Vector3()), q = this.home.getWorldQuaternion(new Quaternion());
    if (this.weight > 0) { at.lerp(this.goal, this.influence); q.slerp(this.goalTurn, this.influence); }
    if (this.model.parent) { this.model.parent.worldToLocal(at); q.premultiply(this.model.parent.getWorldQuaternion(new Quaternion()).invert()); }
    this.model.position.copy(at); this.model.quaternion.copy(q);
    this.model.updateMatrixWorld(true);
    this.arrive();
  }
}

/** Two hands that meet: a handshake, holding hands, passing something on. Both go to one shared point, so it does not matter
    which figure is updated first and neither lags behind the other. Call update(dt) before the rigs.

      const shake = new Clasp(player.right, npc.right, {shake: .03});  shake.start();  shake.stop(); */
export class Clasp {
  constructor(a, b, {lead = .5, drop = .3, shake = 0, perSecond = 2.2, turnB = [0, 1, 0, 0]} = {}) {
    // lead: 0 meets at a, 1 at b. drop: metres below the shoulders. turnB: how b's palm faces a's (half a turn about y)
    Object.assign(this, {a, b, lead, drop, shake, perSecond, on: false, t: 0, node: new Object3D(), other: new Object3D()});
    this.other.quaternion.set(...turnB); this.node.add(this.other);
  }
  get held() { return this.on && this.a.state === 'held' && this.b.state === 'held'; }
  place(dt = 0) {
    const p = this.a.origin(), q = this.b.origin(), n = this.node;
    this.t = this.held ? this.t + dt : 0;
    n.position.lerpVectors(p, q, this.lead);
    n.position.y -= this.drop - Math.sin(this.t * this.perSecond * 2 * Math.PI) * this.shake * Math.min(1, this.t * 2);
    n.rotation.set(0, Math.atan2(q.x - p.x, q.z - p.z), 0);
    n.updateMatrixWorld(true);
  }
  start() {
    this.place();
    if (!this.a.reach(this.node)) return false;
    if (!this.b.reach(this.other)) { this.a.release(); return false; }
    return this.on = true;
  }
  update(dt) { if (this.on) { if (!this.a.target || !this.b.target) this.stop(); else this.place(dt); } }
  stop() { if (this.on) { this.on = false; if (this.a.target === this.node) this.a.release(); if (this.b.target === this.other) this.b.release(); } }
}
