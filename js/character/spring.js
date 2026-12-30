/* Loose bone chains that swing: hair, cloth, straps, tails, things hung from a belt.

     const loose = rig.add(new SecondarySpring(rig, [
       {root: 'Hair.001', end: 'Hair.004', stiffness: 1.2, drag: .3, gravity: .6},
       {root: 'Strap.001', anchor: true, stiffness: 3, drag: .5, limit: 25, centre: 'Hips'}],
       {colliders: [{bone: 'Head', radius: .11, offset: [0, .08, 0]}]}));
     loose.wind.set(.5, 0, 0);     // m/s; or loose.wind = gusts({...})
     loose.reset();                // after a teleport

   The numbers mean the same as in Godot's SpringBoneSimulator3D, so tuning carries over: stiffness pulls back to the pose,
   drag (0..1) kills speed, gravity and wind are speeds, not accelerations. It runs in steps of 1/60 s for the same reason.

   Why a chain does not drift: only turns are written. A bone's place comes from its parent, so the root stays on the bone it
   hangs from however hard the chain swings.
     anchor  also keeps the root's turn, as the pose has it: for a root whose skin is shared with the body
     centre  a bone whose own movement the chain does not feel. None: walking makes it trail. 'Hips': it only feels what the
             body does on top of that, which suits stiff things on a belt
     limit   the most any joint bends away from the pose, in degrees */
import {Matrix4, Quaternion, Vector3} from 'three';
import {clamp, turnTo, wander} from './util.js';

const STEP = 1 / 60, JUMP = 1;   // metres in one frame: further than that is a teleport, not a movement

export class SecondarySpring {
  constructor(rig, chains, {colliders = []} = {}) {
    this.rig = rig; this.active = true; this.influence = 1;
    this.wind = new Vector3();       // or a function (dt) => Vector3
    this.time = 0; this.missing = [];
    this.colliders = colliders.map(c => ({radius: .1, offset: [0, 0, 0], to: null, ...c, node: rig.bone(c.bone)})).filter(c => c.node || (this.missing.push(c.bone), false));
    this.chains = [];
    for (const c of chains) {
      const bones = c.bones ? c.bones.map(n => rig.bone(n)).filter(Boolean) : rig.chain(c.root, c.end);
      const joints = bones.slice(c.anchor ? 1 : 0).map((bone, i, l) => {
        // the last bone has no next one to say where it ends: it goes on as the one before did
        const next = l[i + 1] || bone.children.find(o => o.isBone), arm = next ? next.position.clone() : bone.position.clone().applyQuaternion(rig.rest(bone).clone().invert());
        return arm.length() > 1e-6 ? {bone, arm, now: new Vector3(), was: new Vector3()} : null;
      }).filter(Boolean);
      if (!joints.length) { this.missing.push(c.root || c.bones?.[0]); continue; }
      this.chains.push({stiffness: 1, drag: .4, gravity: 0, gravityDirection: [0, -1, 0], radius: .02, limit: 180, ...c, joints, middle: c.centre ? rig.bone(c.centre) : null});
    }
    if (this.missing.length) console.info('no such loose bones:', this.missing.join(', '));
    this.bones = this.chains.flatMap(c => c.joints.map(j => j.bone));
    this.reset();
  }

  chain(root) { return this.chains.find(c => c.joints[0].bone === this.rig.bone(root) || c.root === root); }
  reset() { this.fresh = true; }
  skipped() { this.fresh = true; }

  process(dt) {
    const at = this.rig.root.getWorldPosition(new Vector3());
    if (this.last && at.distanceTo(this.last) > JUMP) this.fresh = true;
    this.last = at;
    const wind = typeof this.wind === 'function' ? this.wind(dt) : this.wind;
    this.time = Math.min(this.time + dt, STEP * 4);   // after a hitch it slows down a moment rather than piling up work
    const steps = this.fresh ? 1 : Math.floor(this.time / STEP + 1e-6);
    this.time = Math.max(0, this.time - (this.fresh ? this.time : steps * STEP));
    const round = this.colliders.map(c => { const s = c.node.getWorldScale(new Vector3()).x, p = v => c.node.localToWorld(new Vector3(...v).divideScalar(s)); return {a: p(c.offset), b: c.to && p(c.to), r: c.radius, inside: !!c.inside}; });
    for (const c of this.chains) this.run(c, steps, wind, round);
    this.fresh = false;
  }

  run(c, steps, wind, round) {
    const middle = c.middle?.matrixWorld || new Matrix4(), back = middle.clone().invert(), down = new Vector3(...c.gravityDirection).normalize().multiplyScalar(c.gravity).add(wind).multiplyScalar(STEP);
    const head = new Vector3(), tail = new Vector3(), pose = new Vector3(), speed = new Vector3(), dir = new Vector3(), q = new Quaternion(), limit = c.limit * Math.PI / 180;
    for (const {bone, arm, now, was} of c.joints) {
      // here the bone has the pose's own turn, on a parent that has already swung
      bone.updateWorldMatrix(false, false);
      bone.getWorldPosition(head);
      bone.localToWorld(pose.copy(arm)).sub(head);
      const length = pose.length();
      if (!(length > 1e-6)) continue;
      pose.divideScalar(length);
      if (this.fresh) { now.copy(head).addScaledVector(pose, length).applyMatrix4(back); was.copy(now); }
      // kept in the centre's space: what the centre does itself is no movement there
      tail.copy(now).applyMatrix4(middle); const old = was.clone().applyMatrix4(middle);
      for (let i = 0; i < steps; i++) {
        speed.copy(tail).sub(old).multiplyScalar(1 - clamp(c.drag));
        old.copy(tail);
        tail.add(speed).addScaledVector(pose, c.stiffness * STEP).add(down);
        this.hold(tail, head, pose, length, limit);
        for (const r of round) if (push(tail, r, c.radius)) this.hold(tail, head, pose, length, limit);
      }
      dir.copy(tail).sub(head).normalize();
      if (!Number.isFinite(dir.x + dir.y + dir.z)) { this.reset(); continue; }
      now.copy(tail).applyMatrix4(back); was.copy(old).applyMatrix4(back);
      // no step this frame (a fast screen): the head may still have moved, so keep to the length and limit for the look alone
      if (!steps) { this.hold(tail, head, pose, length, limit); dir.copy(tail).sub(head).normalize(); }
      turnTo(bone, q.setFromUnitVectors(pose, dir).multiply(bone.getWorldQuaternion(new Quaternion())));
    }
  }

  /** Puts the end of a bone back at its own length, and within the limit. */
  hold(tail, head, pose, length, limit) {
    tail.sub(head);
    if (tail.lengthSq() < 1e-12) tail.copy(pose);
    tail.normalize();
    const angle = pose.angleTo(tail);
    if (angle > limit) tail.copy(pose).applyQuaternion(new Quaternion().slerp(new Quaternion().setFromUnitVectors(pose, tail), limit / angle));
    tail.multiplyScalar(length).add(head);
  }
}

/** Moves a point out of a ball or capsule, or back into one with inside. */
function push(p, {a, b, r, inside}, own) {
  const near = a.clone();
  if (b) { const ab = b.clone().sub(a), l = ab.lengthSq(); if (l) near.addScaledVector(ab, clamp(p.clone().sub(a).dot(ab) / l)); }
  const away = p.clone().sub(near), d = away.length(), want = inside ? r - own : r + own;
  if (d < 1e-9 || (inside ? d <= want : d >= want)) return false;
  p.copy(near).addScaledVector(away, want / d);
  return true;
}

/** Wind that comes and goes. direction need not be of length 1; strength and gust are m/s. */
export function gusts({direction = [1, 0, 0], strength = .4, gust = .4, speed = 1.3, seed = 0} = {}) {
  const d = new Vector3(...direction).normalize(), side = new Vector3(-d.z, 0, d.x), out = new Vector3();
  let t = 0;
  return dt => { t += dt * speed; return out.copy(d).multiplyScalar(Math.max(0, strength + gust * wander(t, seed))).addScaledVector(side, gust * .4 * wander(t * 1.7, seed + 3)); };
}
