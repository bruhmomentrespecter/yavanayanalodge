/* Gives the loose bone chains under a figure's pelvis (a tail, a sash, a tassel, soft parts) some weight, and finds the point it stands on.

     import {looseBones, boneName} from './js/retarget.js';
     import {springsFor, groundOf} from './js/springs.js';
     const springs = springsFor(root, looseBones(root), boneName);   // handed in, so that this file never meets another version of that one
     groundOf(root, springs.loose).y;                   // the lowest point that carries weight: skin held by a loose chain is passed over
     springs.settle(floorY);                            // straight to rest, for a new figure
     springs.step(dt, floorY);                          // every frame; true while anything moves enough to see

   Not a ragdoll: every segment has one resting direction, worked out from its parent, gravity and the floor, and moves towards it as a
   critically damped spring. That is solved exactly rather than in steps, so it cannot overshoot or blow up at a low frame rate.
   The first bone of a chain stays as it was made: its skin is shared with the still pelvis, and would be pulled out at the seam. A short
   branch beside the second bone shares skin with that one, so it takes a part of its bend, and sags a little by itself.
   Only the turns of the chain's own bones are written, and nothing here pushes back on the figure. */
import {Quaternion, Vector3} from 'three';

const DROOP = .35;               // how far gravity turns each segment from its rest direction towards straight down
const LIMIT = 40 * Math.PI / 180;   // the most a joint bends from rest; only the floor may ask for more
const SPEED = 7;                 // of the spring, 1/s: about four fifths of a second to settle
const SHORT = .005;              // metres: a shorter segment has no direction to speak of, and stays stiff
const MARGIN = .02, THICKEST = .1;  // metres kept between a segment's middle and the floor: its own thickness, within these
const SHARE = .35;              // of the second bone's bend, taken over at once by a short branch beside it
const SAG = .1, SAG_SPEED = 2.5;    // such a branch's own droop, and how slowly it gives way, 1/s: it creeps there without any swing
const BRANCH_LIMIT = 18 * Math.PI / 180;   // the most it turns from rest, all told; the floor may not ask for more
const DOWN = new Vector3(0, -1, 0), clamp = (v, a, b) => Math.min(b, Math.max(a, v));

/** For each point of a skinned mesh, the bone that holds it most. */
const holders = new WeakMap();
function holderOf(mesh) {
  const {skinIndex: at, skinWeight: w} = mesh.geometry.attributes;
  if (!at || !w) return null;
  if (!holders.has(mesh.geometry)) {
    const l = new Uint16Array(at.count);
    for (let i = 0; i < l.length; i++) { let most = -1; for (let c = 0; c < 4; c++) { const x = w.getComponent(i, c); if (x > most) { most = x; l[i] = at.getComponent(i, c); } } }
    holders.set(mesh.geometry, l);
  }
  return holders.get(mesh.geometry);
}

/** The lowest point of everything drawn under root, passing over skin held by loose bones: {y, bone, mesh, skipped}.
    With most, only about that many points are looked at. */
export function groundOf(root, loose = new Set(), most = Infinity) {
  const meshes = [], v = new Vector3(), out = {y: Infinity, bone: null, mesh: null, skipped: 0};
  let n = 0;
  root.traverse(o => { if (o.isMesh && o.visible) { meshes.push(o); n += o.geometry.attributes.position.count; } });
  const step = Math.max(1, Math.ceil(n / most));
  for (const o of meshes) {
    const held = o.isSkinnedMesh ? holderOf(o) : null, bones = o.skeleton?.bones, pass = held && loose.size && bones.some(b => loose.has(b)) ? bones.map(b => loose.has(b)) : null;
    for (let i = 0, c = o.geometry.attributes.position.count; i < c; i += step) {
      if (pass?.[held[i]]) { out.skipped++; continue; }
      o.getVertexPosition(i, v).applyMatrix4(o.matrixWorld);
      if (v.y < out.y) { out.y = v.y; out.mesh = o; out.bone = held ? bones[held[i]] : null; }
    }
  }
  return out;
}

/** How thick the skin round a segment is, in the bone's own units: most of it lies nearer to the line than this. */
function thickness(root, bone, line, length) {
  const far = [], v = new Vector3(), foot = new Vector3();
  root.traverse(o => {
    const k = o.isSkinnedMesh ? o.skeleton.bones.indexOf(bone) : -1, held = k < 0 ? null : holderOf(o);
    if (!held) return;
    const toBone = o.skeleton.boneInverses[k].clone().multiply(o.bindMatrix), P = o.geometry.attributes.position;
    for (let i = 0; i < held.length; i++) if (held[i] === k) { v.fromBufferAttribute(P, i).applyMatrix4(toBone); far.push(foot.copy(line).multiplyScalar(clamp(v.dot(line), 0, length)).distanceTo(v)); }
  });
  far.sort((a, b) => a - b);
  return far[Math.floor(far.length * .8)] || 0;
}

/** How far along a bone's segment the skin held by it and by some bones after it goes, in the bone's own units. */
function skinEnd(root, bone, after, line) {
  const v = new Vector3(), ks = [bone, ...after];
  let end = 0;
  root.traverse(o => {
    const k = o.isSkinnedMesh ? o.skeleton.bones.indexOf(bone) : -1, held = k < 0 ? null : holderOf(o);
    if (!held) return;
    const toBone = o.skeleton.boneInverses[k].clone().multiply(o.bindMatrix), P = o.geometry.attributes.position, ours = o.skeleton.bones.map(b => ks.includes(b));
    for (let i = 0; i < held.length; i++) if (ours[held[i]]) end = Math.max(end, v.fromBufferAttribute(P, i).applyMatrix4(toBone).dot(line) || 0);
  });
  return end;
}

/** The middle of the skin a bone holds, in the bone's own units; null if it holds none. */
function middle(root, bone) {
  const v = new Vector3(), sum = new Vector3();
  let n = 0;
  root.traverse(o => {
    const k = o.isSkinnedMesh ? o.skeleton.bones.indexOf(bone) : -1, held = k < 0 ? null : holderOf(o);
    if (!held) return;
    const toBone = o.skeleton.boneInverses[k].clone().multiply(o.bindMatrix), P = o.geometry.attributes.position;
    for (let i = 0; i < held.length; i++) if (held[i] === k) { sum.add(v.fromBufferAttribute(P, i).applyMatrix4(toBone)); n++; }
  });
  return n ? sum.divideScalar(n) : null;
}

export function springsFor(root, {chains, loose}, boneName = b => b.name) {
  root.updateWorldMatrix(true, true);
  const list = chains.map(({bones, tip, rest, branches = []}) => ({clamped: false, bones, rest, joints: bones.map((bone, i) => {
    if (!i) { bone.quaternion.copy(rest[0]); return null; }   // the anchor
    // the last bone has no joint after it to say where it ends: it goes on as the one before did
    const next = bones[i + 1] || tip, arm = next ? next.position.clone() : bone.position.clone().applyQuaternion(rest[i].clone().invert());
    const length = arm.length();
    if (!(length * new Vector3().setFromMatrixScale(bone.matrixWorld).x >= SHORT)) { bone.quaternion.copy(rest[i]); return null; }   // also when it is not a number
    const line = arm.divideScalar(length);
    return {bone, rest: rest[i], line, length, thick: thickness(root, bone, line, length), dir: null, speed: new Vector3(), clamped: false};
  }).filter(Boolean), branches: branches.map(({bones: [bone, second], tip, rest: [still]}) => {
    // which way it points: to its next joint, or else to the middle of its skin
    const next = second || tip, line = next ? next.position.clone() : middle(root, bone), length = line?.length();
    return {bone, bones: second ? [bone, second] : [bone], rest: still, line: length > 0 && length < Infinity ? line.divideScalar(length) : null, sag: null, turn: 0};
  })})).filter(c => c.joints.length);
  // the last segment that swings reaches as far as the skin does, so that what lies beyond it on stiff bones stays off the floor too
  for (const {bones, joints} of list) { const j = joints.at(-1); j.length = Math.max(j.length, skinEnd(root, j.bone, bones.slice(bones.indexOf(j.bone) + 1), j.line)); }
  const parentTurn = new Quaternion(), turn = new Quaternion(), swing = new Quaternion(), at = new Vector3(), scale = new Vector3(), was = new Vector3(), goal = new Vector3(), straight = new Vector3(), off = new Vector3(), next = new Quaternion(), pull = new Vector3(), flat = new Vector3();

  /** Turns dir so that it is no more than angle away from the direction given. */
  const within = (dir, from, angle) => { const a = from.angleTo(dir); if (a > angle) dir.copy(from).applyQuaternion(swing.setFromUnitVectors(from, dir).slerp(turn.identity(), 1 - angle / a)); return dir; };

  /** How steeply joint i may point down, in radians, so that it and those after it, each levelling out by LIMIT, stay off the floor. */
  const steepest = (joints, i, height) => {
    const fits = a => { let drop = 0; for (let j = i; j < joints.length; j++) { const s = Math.sin(j === i ? a : Math.max(0, a - LIMIT * (j - i))); drop += s * joints[j].reach; if (drop > height - joints[j].margin) return false; if (s <= 0) break; } return true; };
    let lo = -Math.PI / 3, hi = Math.PI / 2;
    if (fits(hi)) return hi;
    for (let k = 0; k < 14; k++) { const m = (lo + hi) / 2; if (fits(m)) lo = m; else hi = m; }
    return lo;
  };
  /** Lifts a direction that would go through the floor just enough, keeping its heading. True if it had to. */
  const lift = (dir, steep) => {
    if (Math.asin(clamp(-dir.y, -1, 1)) <= steep + 1e-6) return false;
    flat.set(dir.x, 0, dir.z);
    if (flat.lengthSq() < .0025) flat.set(straight.x, 0, straight.z);
    if (flat.lengthSq() < .0025) flat.set(0, 0, -1).applyQuaternion(root.getWorldQuaternion(turn)).setY(0);   // hangs straight down: to the back
    if (flat.lengthSq() < .0025) flat.set(0, 0, -1);
    dir.copy(flat.normalize()).multiplyScalar(Math.cos(steep)).setY(-Math.sin(steep));
    return true;
  };

  /** Turns a branch along with the second bone's bend, both told in the frame of the first bone, which carries them. */
  const follow = (chain, b, dt, snap) => {
    const bend = chain.bones[1].quaternion.clone().multiply(turn.copy(chain.rest[1]).invert()), sag = new Quaternion(), before = b.bone.quaternion.clone();
    b.bone.parent.getWorldQuaternion(parentTurn);
    if (b.line) {
      straight.copy(b.line).applyQuaternion(b.rest).applyQuaternion(parentTurn);
      if (straight.lengthSq() > .5) {
        swing.setFromUnitVectors(straight.normalize(), DOWN).slerp(turn.identity(), 1 - SAG);
        sag.copy(parentTurn).invert().multiply(swing).multiply(parentTurn);
      }
    }
    if (snap || !b.sag) b.sag = sag; else b.sag.slerp(sag, 1 - Math.exp(-SAG_SPEED * dt));
    next.identity().slerp(bend, SHARE).premultiply(b.sag).normalize();
    const angle = next.angleTo(turn.identity());
    if (!Number.isFinite(angle)) { next.identity(); b.sag = null; } else if (angle > BRANCH_LIMIT) next.slerp(turn, 1 - BRANCH_LIMIT / angle);
    b.turn = Math.min(angle, BRANCH_LIMIT) || 0;
    b.bone.quaternion.copy(next).multiply(b.rest).normalize();
    return !snap && before.angleTo(b.bone.quaternion) > .01 * dt;
  };

  const run = (dt, floor, snap) => {
    let moving = false;
    for (const chain of list) {
      const {joints} = chain;
      joints[0].bone.parent.updateWorldMatrix(true, false);
      for (const j of joints) { j.bone.updateMatrix(); j.bone.updateWorldMatrix(false, false); const s = scale.setFromMatrixScale(j.bone.matrixWorld).x; j.reach = j.length * s; j.margin = clamp(j.thick * s, MARGIN, THICKEST); }
      joints.forEach((j, i) => {
        const {bone, dir: old, speed} = j;
        bone.parent.getWorldQuaternion(parentTurn);
        bone.updateWorldMatrix(false, false);
        at.setFromMatrixPosition(bone.matrixWorld);
        const held = parentTurn.clone().multiply(j.rest);   // the bone's turn if its joint were stiff
        straight.copy(j.line).applyQuaternion(held);
        if (!(straight.lengthSq() > .5) || !Number.isFinite(at.y)) return;   // the parent has no usable turn: leave this one be
        straight.normalize();
        const steep = steepest(joints, i, at.y - floor);
        goal.copy(straight).applyQuaternion(swing.setFromUnitVectors(straight, DOWN).slerp(turn.identity(), 1 - DROOP));
        within(goal, straight, LIMIT);
        j.clamped = lift(goal, steep);
        if (snap || !old) { j.dir = (old || new Vector3()).copy(goal); speed.set(0, 0, 0); }
        else {
          was.copy(old); off.copy(old).sub(goal); pull.copy(speed).addScaledVector(off, SPEED).multiplyScalar(dt);
          const fade = Math.exp(-SPEED * dt);
          speed.addScaledVector(pull, -SPEED).multiplyScalar(fade);
          old.copy(goal).add(off.add(pull).multiplyScalar(fade));
          if (old.lengthSq() > 1e-6) old.normalize(); else old.copy(goal);
          within(old, straight, Math.max(LIMIT, straight.angleTo(goal)));
          if (lift(old, steep)) { j.clamped = true; if (speed.y < 0) speed.y = 0; }
          speed.addScaledVector(old, -speed.dot(old));   // along the segment there is nowhere to go
          if (was.distanceTo(old) > .01 * dt) moving = true;   // about half a degree a second
        }
        next.copy(parentTurn.invert().multiply(swing.setFromUnitVectors(straight, j.dir)).multiply(held)).normalize();
        if (!(Math.abs(next.length() - 1) < .01)) { next.copy(j.rest); j.dir = null; speed.set(0, 0, 0); }   // never let a bad number into the figure
        bone.quaternion.copy(next);
        bone.updateMatrix(); bone.updateWorldMatrix(false, false);
      });
      for (const b of chain.branches) if (follow(chain, b, dt, snap)) moving = true;
      chain.bones[0].updateMatrixWorld(true);
      chain.clamped = joints.some(j => j.clamped);
    }
    return moving;
  };
  return {
    loose, count: list.length,
    settle: floor => { run(0, floor, true); },
    step: (dt, floor) => list.length > 0 && dt > 0 && run(Math.min(dt, 1 / 30), floor, false),
    /** For the debug copy: the bones by name, the first, which is held still, those too short to swing, which of them the floor
        is holding up now, and the short branches that go along with the second, with how far each is turned. */
    report: () => list.map(c => ({bones: c.bones.map(boneName), anchorBone: boneName(c.bones[0]), stiffBones: c.bones.filter((b, i) => i && !c.joints.some(j => j.bone === b)).map(boneName), floorClamped: c.clamped, clampedBones: c.joints.filter(j => j.clamped).map(j => boneName(j.bone)),
      coupledBranches: c.branches.map(b => ({bones: b.bones.map(boneName), follows: boneName(c.bones[1]), share: SHARE, turnedDeg: +(b.turn * 180 / Math.PI).toFixed(1), limitDeg: Math.round(BRANCH_LIMIT * 180 / Math.PI)}))})),
  };
}
