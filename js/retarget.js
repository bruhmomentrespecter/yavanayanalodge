/* Puts a captured pose on any rigged figure, whatever its bones are called and however they are turned.

     import {poseFigure} from './js/retarget.js';
     const {ok, applied, missing} = poseFigure(gltf.scene);              // the mannequin's bow
     poseFigure(gltf.scene, {map: {leftHand: 'Paw_07'}});                // name a bone the matcher cannot guess
     const pose = capturePose(otherMesh); poseFigure(gltf.scene, {pose}); // any other pose

   Everything is worked out from the bind pose (the skeleton's inverse bind matrices), so it does not matter whether the file
   was exported standing, in a T pose or part way through a clip. A bone the figure lacks is skipped and its neighbours still
   land where they should, because each bone is given its direction in the room, not relative to its parent. Only rotations are
   written: proportions stay the figure's own, and the caller sets it down on the floor.

   It works on objects already in memory. It loads nothing, sends nothing and keeps nothing. */
import {Matrix4, Quaternion, Vector3} from 'three';

const LIMB = {
  Shoulder: 'shoulder clavicle collar',
  UpperArm: 'arm upperarm uparm shldr shldrbend upperarmbend',
  LowerArm: 'forearm lowerarm lowarm forearmbend lowerarmbend elbow',
  Hand: 'hand wrist',
  UpperLeg: 'upleg upperleg thigh thighbend',
  LowerLeg: 'leg lowerleg lowleg shin calf knee',
  Foot: 'foot ankle',
  Toe: 'toebase toe toe0 toes ball',
};
const SIDED = new Map(Object.entries(LIMB).flatMap(([k, s]) => s.split(' ').map(n => [n, k])));
const HIPS = /^(hips?|pelvis)$/, NECK = /^neck(0*1|lower|twist0*1)?$/, HEAD = /^head$/;
const SPINE = /^(spine(lower|upper|\d+)?|(upper|lower)?chest|chest(lower|upper)|abdomen(lower|upper)?|waist|torso)$/;
const PREFIX = /^(mixamorig\d*|def|j|bip\d*|valvebiped|cc|base|c|armature|rig)$/;
export const BONES = ['hips', 'spine', 'spine1', 'spine2', 'neck', 'head',
  ...['left', 'right'].flatMap(s => Object.keys(LIMB).map(k => s + k))];
// limbs are straightened onto the pose's own rest directions first, so T, A and hanging arms all end up alike
const ALONG = {UpperArm: 'LowerArm', LowerArm: 'Hand', UpperLeg: 'LowerLeg', LowerLeg: 'Foot'};
const ABOVE = {LowerArm: 'UpperArm', Hand: 'LowerArm', LowerLeg: 'UpperLeg'};   // feet start afresh: soles are flat at rest

const nameOf = b => b.userData?.name || b.name || '';   // GLTFLoader tidies names and keeps the original here

/** 'mixamorig:LeftForeArm', 'lowerarm_l', 'DEF-forearm.L', 'J_Bip_L_LowerArm' -> {side: 'left', key: 'forearm' or 'lowerarm'} */
function readName(name) {
  let side = '', key = '';
  const words = name.replace(/^.*[:|]/, '').replace(/([a-z\d])([A-Z])/g, '$1 $2').replace(/([A-Z])([A-Z][a-z])/g, '$1 $2').toLowerCase().split(/[^a-z\d]+/).filter(Boolean);
  while (words.length > 1 && PREFIX.test(words[0])) words.shift();
  for (let w of words) {
    if (!side) {
      const m = w.match(/^(left|right)(.*)$/) || w.match(/^()(.+?)(left|right)$/);
      if (m) { side = m[1] || m[3]; w = m[2]; } else if (w === 'l' || w === 'r') { side = w === 'l' ? 'left' : 'right'; w = ''; }
    }
    key += w;
  }
  return {side, key};
}

const depth = b => { let n = 0; for (let p = b.parent; p; p = p.parent) n++; return n; };
const within = (b, top) => { for (let p = b?.parent; p; p = p.parent) if (p === top) return true; return false; };

/** Finds the bones of a skeleton by name: {hips: Bone, leftUpperArm: Bone, ...}. Bones it does not have are simply absent. */
export function mapBones(skeleton, map = {}) {
  const found = {}, spine = [], all = skeleton.bones.filter(Boolean).map(b => ({b, d: depth(b)})).sort((p, q) => p.d - q.d).map(o => o.b);
  for (const b of all) {
    const {side, key} = readName(nameOf(b));
    if (side) { const k = SIDED.get(key); if (k) found[side + k] ??= b; }
    else if (HIPS.test(key)) found.hips ??= b;
    else if (NECK.test(key)) found.neck ??= b;
    else if (HEAD.test(key)) found.head ??= b;
    else if (SPINE.test(key)) spine.push(b);
  }
  // Rigify calls the whole column spine, spine.001 ... : the hips are what the legs hang from, the neck is what rises past the arms
  if (!found.hips && spine.length && within(found.leftUpperLeg, spine[0]) && within(found.rightUpperLeg, spine[0])) found.hips = spine.shift();
  const arm = s => found[s + 'Shoulder'] || found[s + 'UpperArm'], chest = spine.findLast(b => within(arm('left'), b) && within(arm('right'), b));
  if (chest) {
    const over = spine.filter(b => within(b, chest));
    for (const b of over) spine.splice(spine.indexOf(b), 1);
    if (over.length && !found.head) found.head = over.pop();
    if (over.length) found.neck ??= over[0];
  }
  const n = spine.length;   // one, two, three or more joints share the same curve
  if (n) found.spine2 = spine[n - 1];
  if (n > 1) found.spine = spine[0];
  if (n > 2) found.spine1 = spine[n >> 1];
  for (const [k, name] of Object.entries(map)) {
    if (!BONES.includes(k)) continue;
    const b = name && all.find(b => b.name === name || nameOf(b) === name);
    if (b) { for (const o in found) if (found[o] === b) delete found[o]; found[k] = b; } else delete found[k];   // null leaves a bone out
  }
  return found;
}

/** Bind-pose places and turns of the mapped bones; one with an unusable matrix is dropped. */
function restOf(skeleton, found) {
  const rest = {};
  for (const [k, b] of Object.entries(found)) {
    const inv = skeleton.boneInverses[skeleton.bones.indexOf(b)], det = inv?.determinant();
    if (!det || !Number.isFinite(det)) continue;
    const at = new Vector3(), turn = new Quaternion();
    new Matrix4().copy(inv).invert().decompose(at, turn, new Vector3());
    if (Number.isFinite(at.lengthSq() + turn.lengthSq())) rest[k] = {bone: b, at, turn};
  }
  return rest;
}

/** The turn from bind space to: the figure's left +X, up +Y, front +Z. Null when there are too few bones to tell. */
function uprightOf(rest) {
  const mean = re => { const l = Object.keys(rest).filter(k => re.test(k)); return l.length ? l.reduce((v, k) => v.add(rest[k].at), new Vector3()).divideScalar(l.length) : null; };
  const left = new Vector3();
  for (const k in LIMB) { const l = rest['left' + k], r = rest['right' + k]; if (l && r) left.add(l.at).sub(r.at); }
  const columns = [[/^(neck|head)$/, /^hips$/], [/^(neck|head|spine\d?)$/, /^(hips|.*(Leg|Foot))$/], [/Shoulder|UpperArm/, /^(hips|.*(Leg|Foot))$/], [/^(hips|.*UpperLeg)$/, /LowerLeg|Foot/]];
  let up = null;
  for (const [hi, lo] of columns) { const a = mean(hi), b = mean(lo); if (a && b && a.distanceToSquared(b) > 0) { up = a.sub(b).normalize(); break; } }
  if (!up || !(left.lengthSq() > 0)) return null;
  left.normalize().addScaledVector(up, -left.dot(up));
  if (left.lengthSq() < .05) return null;
  left.normalize();
  const axes = [left, up, new Vector3().crossVectors(left, up)];
  // files are nearly always square to an axis; a head held a little forward must not tilt the whole figure
  const square = axes.map(v => { const a = v.toArray(), i = a.reduce((m, x, i) => Math.abs(x) > Math.abs(a[m]) ? i : m, 0); return new Vector3().setComponent(i, Math.sign(a[i])); });
  const near = axes.every((v, i) => v.dot(square[i]) > .9);
  return new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(...(near ? square : axes))).invert();
}

/** Reads the pose a skinned mesh is in now, as plain data that can be kept as JSON. */
export function capturePose(mesh, {root = null, map} = {}) {
  const rest = restOf(mesh.skeleton, mapBones(mesh.skeleton, map)), upright = uprightOf(rest);
  if (!upright) return null;
  (root || mesh).updateWorldMatrix(true, true);
  const room = root ? root.getWorldQuaternion(new Quaternion()).invert() : new Quaternion(), back = upright.clone().invert(), pose = {}, r = a => a.map(v => +v.toFixed(4));
  for (const [k, {bone, at, turn}] of Object.entries(rest)) {
    bone.updateWorldMatrix(true, false);
    pose[k] = {at: r(at.applyQuaternion(upright).toArray()), turn: r(room.clone().multiply(bone.getWorldQuaternion(new Quaternion())).multiply(turn.invert()).multiply(back).toArray())};
  }
  return pose;
}

/** Puts a pose on one SkinnedMesh. Returns {ok, applied, missing}; when ok is false nothing was touched. */
export function retargetPose(mesh, {pose = BOW, map, root = null} = {}) {
  const none = {ok: false, applied: [], missing: Object.keys(pose)};
  if (!mesh?.isSkinnedMesh || !mesh.skeleton) return none;
  const rest = restOf(mesh.skeleton, mapBones(mesh.skeleton, map)), upright = uprightOf(rest);
  const keys = BONES.filter(k => rest[k] && pose[k]);
  if (!upright || !keys.length) return none;
  const room = root ? root.getWorldQuaternion(new Quaternion()) : new Quaternion(), align = {};
  const alignOf = k => {
    if (align[k]) return align[k];
    const [, side, part] = k.match(/^(left|right)(.+)$/) || [], up = side && ABOVE[part] && side + ABOVE[part], q = up && rest[up] && pose[up] ? alignOf(up).clone() : new Quaternion();
    const next = side && ALONG[part] && side + ALONG[part];
    if (next && rest[next] && pose[next]) {
      const mine = rest[next].at.clone().sub(rest[k].at).applyQuaternion(upright).applyQuaternion(q), want = new Vector3(...pose[next].at).sub(new Vector3(...pose[k].at));
      if (mine.lengthSq() > 0 && want.lengthSq() > 0) q.premultiply(new Quaternion().setFromUnitVectors(mine.normalize(), want.normalize()));
    }
    return align[k] = q;
  };
  for (const k of keys.sort((a, b) => depth(rest[a].bone) - depth(rest[b].bone))) {   // parents first
    const {bone, turn} = rest[k], q = room.clone().multiply(new Quaternion(...pose[k].turn).normalize()).multiply(alignOf(k)).multiply(upright).multiply(turn);
    if (bone.parent) { bone.parent.updateWorldMatrix(true, false); q.premultiply(bone.parent.getWorldQuaternion(new Quaternion()).invert()); }
    bone.quaternion.copy(q.normalize());
    bone.updateMatrix();
  }
  return {ok: true, applied: keys, missing: Object.keys(pose).filter(k => !keys.includes(k))};
}

/** Puts a pose on everything skinned under root (body, hair, clothes), facing root's +Z. Same options and result as retargetPose. */
export function poseFigure(root, opts = {}) {
  const pose = opts.pose || BOW, sets = new Map(), applied = new Set();
  root.updateWorldMatrix(true, true);
  root.traverse(o => { if (o.isSkinnedMesh && o.skeleton && !sets.has(o.skeleton)) sets.set(o.skeleton, {o, n: Object.keys(mapBones(o.skeleton, opts.map)).length}); });
  // the fullest skeleton goes last: where several share bones, it has the last word
  for (const {o} of [...sets.values()].sort((a, b) => a.n - b.n)) for (const k of retargetPose(o, {...opts, pose, root}).applied) applied.add(k);
  root.updateMatrixWorld(true);
  return {ok: applied.size > 0, applied: [...applied], missing: Object.keys(pose).filter(k => !applied.has(k))};
}

/* The bow in assets/models/bow.glb, read with capturePose. It is kept here so that the pose survives when that file is replaced.
   at: joint at rest, in metres. turn: how far the bone is turned from rest, as a quaternion in the room. */
export const BOW = {
  hips: {at: [0, 0.94, 0], turn: [0.515, 0, 0, 0.8572]},
  leftUpperLeg: {at: [0.092, 0.9, 0], turn: [-0.5817, 0.1005, 0.1073, 0.8]},
  rightUpperLeg: {at: [-0.092, 0.9, 0], turn: [-0.5817, -0.1005, -0.1073, 0.8]},
  leftLowerLeg: {at: [0.1, 0.49, 0.008], turn: [0.6593, 0.1426, -0.1304, 0.7266]},
  rightLowerLeg: {at: [-0.1, 0.49, 0.008], turn: [0.6593, -0.1426, 0.1304, 0.7266]},
  leftFoot: {at: [0.106, 0.085, -0.018], turn: [0.9684, 0.002, -0.1073, 0.2251]},
  rightFoot: {at: [-0.106, 0.085, -0.018], turn: [0.9684, -0.002, 0.1073, 0.2251]},
  neck: {at: [0, 1.455, -0.01], turn: [0.6018, 0, 0, 0.7986]},
  leftShoulder: {at: [0.05, 1.41, 0], turn: [0.7716, 0, 0, 0.6361]},
  leftToe: {at: [0.118, 0.03, 0.1], turn: [0.9985, 0.0012, -0.0498, 0.0248]},
  rightShoulder: {at: [-0.05, 1.41, 0], turn: [0.7716, 0, 0, 0.6361]},
  rightToe: {at: [-0.118, 0.03, 0.1], turn: [0.9985, -0.0012, 0.0498, 0.0248]},
  head: {at: [0, 1.53, 0.005], turn: [0.7071, 0, 0, 0.7071]},
  leftUpperArm: {at: [0.185, 1.395, -0.005], turn: [0.1142, -0.7497, 0.2411, 0.6056]},
  rightUpperArm: {at: [-0.185, 1.395, -0.005], turn: [0.1173, 0.76, -0.2528, 0.5871]},
  leftLowerArm: {at: [0.235, 1.12, -0.015], turn: [0.0607, -0.2587, 0.873, -0.4089]},
  rightLowerArm: {at: [-0.235, 1.12, -0.015], turn: [-0.034, -0.2204, 0.8974, 0.3807]},
  leftHand: {at: [0.262, 0.875, 0.02], turn: [0.6731, 0.7263, -0.0991, -0.098]},
  rightHand: {at: [-0.262, 0.875, 0.02], turn: [-0.6731, 0.7263, -0.0991, 0.098]},
  spine2: {at: [0, 1.28, 0], turn: [0.7716, 0, 0, 0.6361]},
  spine: {at: [0, 1.05, 0], turn: [0.5948, 0, 0, 0.8039]},
  spine1: {at: [0, 1.16, 0], turn: [0.7071, 0, 0, 0.7071]},
};
