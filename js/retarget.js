/* Puts a captured pose on any rigged figure, whatever its bones are called and however they are turned.

     import {poseFigure} from './js/retarget.js';
     const {ok, applied, missing} = poseFigure(gltf.scene);              // the default pose, BOW
     poseFigure(gltf.scene, {map: {leftHand: 'Paw_07'}});                // name a bone the matcher cannot guess
     const pose = capturePose(otherMesh); poseFigure(gltf.scene, {pose}); // any other pose
     poseFigure(gltf.scene, {pose: tunePose(BOW, {knee: -20})});         // the same with straighter knees
     poseFigure(gltf.scene, {debug: true}).debug                         // the rig as it was understood, as plain data

   Everything is worked out from the bind pose (the skeleton's inverse bind matrices), so it does not matter whether the file
   was exported standing, in a T pose or part way through a clip. A bone the figure lacks is skipped and its neighbours still
   land where they should, because each bone is given its direction in the room, not relative to its parent. Only rotations are
   written, and the weights of corrective shapes the file itself ties to its bones (jcmDrivers, see driveMorphs): proportions stay the figure's own, and the caller sets it down on the floor.

   It works on objects already in memory. It loads nothing, sends nothing and keeps nothing. */
import {Euler, Matrix4, PropertyBinding, Quaternion, Vector3} from 'three';

const BEND_SHARE = .25;   // of a limb's roll, how much its Bend joint takes; the Twist joint below it takes the rest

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

/** On some rigs a spine bone is a leaf that only holds skin, and the column runs through its parent: 'chestUpper' hangs from
    'chestUpper.Aux', which also carries the neck and arms. Such a bone is swapped for the parent, so skin and all above it turn together. */
function carriers(spine, found) {
  const legs = [found.hips, found.leftUpperLeg, found.rightUpperLeg], above = [found.neck, found.head, found.leftUpperArm, found.rightUpperArm];
  const taken = new Set([...spine, ...Object.values(found)]), out = [...spine];
  spine.forEach((b, i) => {
    const p = b.parent;
    if (!p || p.isScene || taken.has(p) || legs.some(o => o && (o === p || within(o, p)))) return;
    const isAux = readName(nameOf(p)).key === readName(nameOf(b)).key + 'aux', holds = o => o && o !== b && within(o, p);
    const leaf = ![...above, ...spine].some(o => within(o, b));
    if (isAux || (leaf && [...above, ...spine].some(holds))) { taken.add(p); out[i] = p; }
  });
  return out;
}

/** Finds the bones of a skeleton by name: {hips: Bone, leftUpperArm: Bone, ...}. Bones it does not have are simply absent. */
export function mapBones(skeleton, map = {}) {
  const found = {}, shoulders = {left: [], right: []}, all = skeleton.bones.filter(Boolean).map(b => ({b, d: depth(b)})).sort((p, q) => p.d - q.d).map(o => o.b);
  let spine = [];
  for (const b of all) {
    const {side, key} = readName(nameOf(b));
    if (side) { const k = SIDED.get(key); if (k) found[side + k] ??= b; if (k === 'Shoulder') shoulders[side].push(b); }
    else if (HIPS.test(key)) found.hips ??= b;
    else if (NECK.test(key)) found.neck ??= b;
    else if (HEAD.test(key)) found.head ??= b;
    else if (SPINE.test(key)) spine.push(b);
  }
  // a rig can have several collar bones; the one the arm hangs from is the shoulder
  for (const side in shoulders) { const b = shoulders[side].find(b => within(found[side + 'UpperArm'], b)); if (b) found[side + 'Shoulder'] = b; }
  spine = carriers(spine, found);
  // Rigify calls the whole column spine, spine.001 ... : the hips are what the legs hang from, the neck is what rises past the arms
  if (!found.hips && spine.length && within(found.leftUpperLeg, spine[0]) && within(found.rightUpperLeg, spine[0])) found.hips = spine.shift();
  const arm = s => found[s + 'UpperArm'] || found[s + 'Shoulder'], chest = spine.findLast(b => within(arm('left'), b) && within(arm('right'), b));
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
  spine.forEach((b, i) => { if (i && i < n - 1 && i !== n >> 1) found['spineExtra' + i] = b; });   // four or more: see spineCurve
  for (const [k, name] of Object.entries(map)) {
    if (!BONES.includes(k)) continue;
    const b = name && all.find(b => b.name === name || nameOf(b) === name);
    if (b) { for (const o in found) if (found[o] === b) delete found[o]; found[k] = b; } else delete found[k];   // null leaves a bone out
  }
  return found;
}

/** Every joint of some meshes that share bones -> its bind-pose matrix, all in the space of the fullest mesh's vertices.
    An inverse bind matrix starts from the space bindMatrix puts the vertices in, so bindMatrix is taken off again. (GLTFLoader always
    binds with the identity.) Body and hair can be bound in different spaces; a joint they share says how one lies in the other. */
function bindOf(meshes, map) {
  const all = new Map(), fullness = m => Object.keys(mapBones(m.skeleton, map)).length;
  const sound = m => { const d = m?.determinant(); return !!d && Number.isFinite(d); };
  const queue = meshes.map(m => ({m, n: fullness(m)})).sort((a, b) => b.n - a.n).map(o => o.m);
  for (let put = 0; queue.length && put < queue.length;) {   // put: how many in a row had nothing in common with those before
    const mesh = queue.shift(), {bones, boneInverses} = mesh.skeleton, own = [];
    if (sound(mesh.bindMatrix)) bones.forEach((b, i) => { if (b && sound(boneInverses[i])) own.push([b, mesh.bindMatrix.clone().invert().multiply(boneInverses[i].clone().invert())]); });
    const same = own.find(([b]) => all.has(b));
    if (all.size && !same) { queue.push(mesh); put++; continue; }
    const over = same && all.get(same[0]).clone().multiply(same[1].clone().invert());
    for (const [b, m] of own) if (!all.has(b)) all.set(b, over ? m.premultiply(over) : m);
    put = 0;
  }
  return all;
}

/** Bind-pose places, turns and scales of the mapped bones; one with an unusable matrix is dropped. */
function restOf(bind, found) {
  const rest = {};
  for (const [k, bone] of Object.entries(found)) {
    if (!bind.has(bone)) continue;
    const at = new Vector3(), turn = new Quaternion(), scale = new Vector3();
    bind.get(bone).decompose(at, turn, scale);
    if (Number.isFinite(at.lengthSq() + turn.lengthSq())) rest[k] = {bone, at, turn, scale};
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
  const rest = restOf(bindOf([mesh], map), mapBones(mesh.skeleton, map)), upright = uprightOf(rest);
  if (!upright) return null;
  (root || mesh).updateWorldMatrix(true, true);
  const room = root ? root.getWorldQuaternion(new Quaternion()).invert() : new Quaternion(), back = upright.clone().invert(), pose = {}, r = a => a.map(v => +v.toFixed(4));
  for (const [k, {bone, at, turn}] of Object.entries(rest)) {
    if (!BONES.includes(k)) continue;
    bone.updateWorldMatrix(true, false);
    pose[k] = {at: r(at.applyQuaternion(upright).toArray()), turn: r(room.clone().multiply(bone.getWorldQuaternion(new Quaternion())).multiply(turn.invert()).multiply(back).toArray())};
  }
  return pose;
}

/** Splits a turn in two: first a roll about axis, then a swing that carries the axis where it goes. q = swing * roll */
function swingTwist(q, axis) {
  const short = q => q.w < 0 ? q.set(-q.x, -q.y, -q.z, -q.w) : q;   // q and -q are the same turn; this one goes the short way round
  const turn = short(q.clone()), d = turn.x * axis.x + turn.y * axis.y + turn.z * axis.z, roll = new Quaternion(axis.x * d, axis.y * d, axis.z * d, turn.w);
  if (roll.lengthSq() < 1e-8) roll.identity(); else short(roll.normalize());   // swung right over: any roll will do
  return {roll, swing: turn.multiply(roll.clone().invert())};
}

/** lShldrBend -> lShldrTwist, the joint that carries the limb's roll: below it as a rule, but some rigs hang the two side by side. */
function twistFor(bone, pool) {
  const {side, key} = readName(nameOf(bone)), want = key.replace(/bend$/, 'twist');
  const is = b => { const n = readName(nameOf(b)); return n.side === side && n.key === want; };
  return want !== key && (bone.children.find(c => c.isBone && is(c)) || pool.find(is)) || null;
}

/** Where the lower limb hangs beside the upper bone and not from it: the joint that carries it and lies where the upper bone does. */
function pivotFor(bone, loose, bind) {
  const place = b => new Vector3().setFromMatrixPosition(bind.get(b)), from = place(bone);
  for (const {bone: b, reach} of loose) {
    let pivot = null;   // the last one found is the nearest to the body
    for (let p = b; p && p !== bone.parent && !within(bone, p); p = p.parent) if (bind.has(p) && place(p).distanceTo(from) < reach * .15) pivot = p;
    if (pivot) return pivot;
  }
  return null;
}

/** With more than three spine joints, each takes an even step along the pose's curve, so none is left stiff beside a kink. */
function spineCurve(rest, pose) {
  const joints = Object.keys(rest).filter(k => k.startsWith('spine')).sort((a, b) => depth(rest[a].bone) - depth(rest[b].bone)), key = ['spine', 'spine1', 'spine2'].map(k => pose[k]);
  if (joints.length < 4 || key.includes(undefined)) return {};
  return Object.fromEntries(joints.map((k, i) => { const t = 2 * i / (joints.length - 1), a = Math.min(1, Math.floor(t)); return [k, {turn: new Quaternion(...key[a].turn).slerp(new Quaternion(...key[a + 1].turn), t - a).toArray()}]; }));
}

/** How a bone sat on its parent when first seen, so that posing a figure again does not start from the last pose. */
const made = new WeakMap();
function madeOn(bone) {
  if (!made.has(bone)) made.set(bone, new Matrix4().compose(bone.position, bone.quaternion, bone.scale));
  return made.get(bone).clone();
}

/** Finds the bones of meshes that share a skeleton, or part of one, and which way up they were bound. */
function readRig(meshes, map) {
  const bind = bindOf(meshes, map), found = mapBones({bones: [...new Set(meshes.flatMap(m => m.skeleton.bones))]}, map);
  for (const b of Object.values(found)) {   // a carrier that holds no skin has no bind matrix: its leaf says where it lies
    const leaf = !bind.has(b) && b.children.find(c => bind.has(c) && SPINE.test(readName(nameOf(c)).key));
    if (leaf) bind.set(b, bind.get(leaf).clone().multiply(madeOn(leaf).invert()));
  }
  const rest = restOf(bind, found), pool = [...bind.keys()], twists = {}, pivots = {}, mapped = new Set(Object.values(found));
  for (const [k, b] of Object.entries(found)) { const t = twistFor(b, pool); if (t && !mapped.has(t)) twists[k] = t; }
  for (const [part, over] of Object.entries(ABOVE)) for (const side of ['left', 'right']) {
    const up = rest[side + over], low = rest[side + part];
    if (!up || !low) continue;
    const reach = low.at.distanceTo(up.at), loose = [twists[side + over], low.bone].filter(b => b && !within(b, up.bone));
    // joints between the lower bone and the body need not hold skin; those that do not are placed by the bone they carry
    for (const b of loose) for (let c = b, p = b.parent; p && !within(up.bone, p) && p !== up.bone.parent; c = p, p = p.parent)
      if (!bind.has(p) && bind.has(c)) bind.set(p, bind.get(c).clone().multiply(madeOn(c).invert()));
    const pivot = pivotFor(up.bone, loose.map(bone => ({bone, reach})), bind);
    if (pivot && !mapped.has(pivot)) pivots[side + over] = pivot;
  }
  return {meshes, bind, found, rest, twists, pivots, upright: uprightOf(rest)};
}

/** Parents first, and an upper limb before the lower one even where they hang side by side. */
function inOrder(keys, rest) {
  const out = [], seen = new Set(), byDepth = [...keys].sort((a, b) => depth(rest[a].bone) - depth(rest[b].bone));
  const visit = k => {
    if (seen.has(k)) return;
    seen.add(k);
    for (const o of byDepth) if (within(rest[k].bone, rest[o].bone)) visit(o);
    const [, side, part] = k.match(/^(left|right)(.+)$/) || [], up = ABOVE[part] && side + ABOVE[part];
    if (byDepth.includes(up)) visit(up);
    out.push(k);
  };
  byDepth.forEach(visit);
  return out;
}

function poseRig({bind, rest, twists, pivots, upright}, {pose, root}) {
  const target = {...pose, ...spineCurve(rest, pose)}, keys = Object.keys(rest).filter(k => target[k]);
  if (!upright || !keys.length) return [];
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
  const turnOf = b => { const q = new Quaternion(); bind.get(b).decompose(new Vector3(), q, new Vector3()); return q; };
  const now = b => { b.updateWorldMatrix(true, false); return b.getWorldQuaternion(new Quaternion()); };
  const set = (bone, q) => { if (bone.parent) q.premultiply(now(bone.parent).invert()); bone.quaternion.copy(q.normalize()); bone.updateMatrix(); };
  for (const k of inOrder(keys, rest)) {
    const {bone, at, turn} = rest[k], q = room.clone().multiply(new Quaternion(...target[k].turn).normalize()).multiply(alignOf(k)).multiply(upright).multiply(turn);
    const twist = twists[k], pivot = pivots[k], beside = (b, turned) => set(b, turned.clone().multiply(turn.clone().invert()).multiply(turnOf(b)));   // turned as this bone is
    const low = rest[k.replace('Upper', 'Lower')], axis = twist && new Vector3().setFromMatrixPosition(bind.get(twist)).sub(at);
    if (axis && low && low.bone !== bone && axis.length() < low.at.distanceTo(at) * .15) axis.copy(low.at).sub(at);   // both start at the joint: the limb itself is the axis
    if (!axis || !(axis.lengthSq() > 0)) { set(bone, q.clone()); if (pivot) beside(pivot, q); if (twist) beside(twist, q); continue; }
    if (k.endsWith('UpperLeg') && !within(twist, bone)) {
      // side by side they share the same skin, so both are measured from rest in the room, about the line of the limb.
      // Not the upper arms: from rest in the room their roll is large, and the shoulder would be wrung thin
      const start = room.clone().multiply(upright), line = (low && low.bone !== bone ? low.at.clone().sub(at) : axis).applyQuaternion(start).normalize();
      const {swing, roll} = swingTwist(q.clone().multiply(start.multiply(turn).invert()), line), bend = swing.multiply(new Quaternion().slerp(roll, BEND_SHARE)).multiply(room).multiply(upright).multiply(turn);
      set(bone, bend.clone());
      if (pivot && pivot !== twist) beside(pivot, bend);
      beside(twist, q);
      continue;
    }
    axis.applyQuaternion(turn.clone().invert());
    // where the bone would be if it only went along with what it hangs from, and what the pose asks on top of that
    let above = bone.parent; while (above && !bind.has(above)) above = above.parent;
    const along = above ? now(above).multiply(turnOf(above).invert()).multiply(turn) : room.clone().multiply(upright).multiply(turn);
    const {swing, roll} = swingTwist(along.clone().invert().multiply(q), axis.normalize());
    const bend = along.multiply(swing).multiply(new Quaternion().slerp(roll, BEND_SHARE));
    set(bone, bend.clone());
    if (pivot && pivot !== twist) beside(pivot, bend);   // swings the lower limb round as the Bend bone would have
    beside(twist, q);   // the full turn; over its Bend joint that is the rest of the roll
  }
  return keys;
}

/** The rules in an object's extras under jcmDrivers, as an array: they may be stored as a list, an object of rules or JSON text. */
export function jcmRules(extras) {
  let v = extras?.jcmDrivers;
  try { for (let i = 0; i < 2 && typeof v === 'string'; i++) v = JSON.parse(v); } catch { return []; }
  const list = Array.isArray(v) ? v : v && typeof v === 'object' ? (v.morph !== undefined ? [v] : Object.values(v).flat()) : [];
  return list.filter(r => r && typeof r === 'object' && r.morph !== undefined);
}

/** How a bone is turned on its parent at rest: from the bind pose, or as it was made where that does not say. */
function restTurn(bone, rigs) {
  const bind = rigs.find(g => g.bind.has(bone) && g.bind.has(bone.parent))?.bind, rest = new Quaternion();
  (bind ? bind.get(bone.parent).clone().invert().multiply(bind.get(bone)) : madeOn(bone)).decompose(new Vector3(), rest, new Vector3());
  return rest;
}

/** What a rule makes of a bone's turn from rest: the angle on one axis, carried from in0..in1 to out0..out1. NaN if the rule is unusable. */
function ruleWeight(rule, delta) {
  const val = new Euler().setFromQuaternion(delta, 'XYZ')[String(rule.axis).toLowerCase()] * (rule.scale ?? 1), {in0, in1, out0 = 0, out1 = 1} = rule;
  const t = in1 === in0 ? +(val >= in0) : Math.min(1, Math.max(0, (val - in0) / (in1 - in0)));
  return Math.min(rule.max ?? 1, Math.max(rule.min ?? 0, out0 + t * (out1 - out0)));
}

/** Sets the corrective shapes that the figure's own jcmDrivers tie to its bones, from the pose it is in now.
    GLTFLoader makes one mesh per material and puts extras on the mesh, its geometry or the group above, so for each mesh the
    nearest rule for a shape counts: geometry, mesh, what it hangs from, then anywhere else in the figure. If one place has several
    rules for a shape, the strongest is used. Returns {weights: {shape: weight}, driven: mesh -> how many, skipped: [{morph, bone, why}]}. */
function driveMorphs(rigs, root) {
  const weights = {}, driven = new Map(), skipped = new Map(), everywhere = [], cache = new Map(), all = rigs.flatMap(g => g.meshes);
  const rulesOf = data => { if (!cache.has(data)) cache.set(data, jcmRules(data)); return cache.get(data); };
  const skip = (rule, why) => skipped.set(rule.morph + '|' + rule.bone, {morph: rule.morph, bone: rule.bone, why});
  root?.traverse(o => { for (const d of [o.geometry?.userData, o.userData]) if (d && rulesOf(d).length) everywhere.push(rulesOf(d)); });
  const clean = PropertyBinding.sanitizeNodeName, named = (bones, name) => bones.find(b => b && (nameOf(b) === name || b.name === name)) || bones.find(b => b && b.name === clean(name));
  for (const {meshes, bind} of rigs) for (const mesh of meshes) {
    const near = [rulesOf(mesh.geometry.userData)];
    for (let o = mesh; o; o = o.parent) near.push(rulesOf(o.userData));
    const sources = [...near, ...everywhere], names = mesh.morphTargetDictionary || {};
    for (const l of sources) for (const r of l) if (!all.some(m => m.morphTargetDictionary?.[r.morph] !== undefined)) skip(r, 'no such shape');
    for (const [morph, idx] of Object.entries(names)) {
      const rules = sources.map(l => l.filter(r => String(r.morph) === morph)).find(l => l.length);
      if (!rules) continue;
      driven.set(mesh, (driven.get(mesh) || 0) + 1);
      let best = 0;
      for (const rule of rules) {
        const name = String(rule.bone), bone = named(mesh.skeleton.bones, name) || named(meshes.flatMap(m => m.skeleton.bones), name) || named(all.flatMap(m => m.skeleton.bones), name);
        if (!bone) { skip(rule, 'no such bone'); continue; }
        const delta = restTurn(bone, [{bind}, ...rigs]).invert().multiply(bone.quaternion);
        if (delta.w < 0) delta.set(-delta.x, -delta.y, -delta.z, -delta.w);
        const w = ruleWeight(rule, delta);
        if (!Number.isFinite(w)) { skip(rule, 'rule cannot be read'); continue; }
        if (Math.abs(w) > Math.abs(best)) best = w;
      }
      mesh.morphTargetInfluences[idx] = best;
      if (!(Math.abs(weights[morph]) > Math.abs(best))) weights[morph] = best;
    }
  }
  return {weights, driven, skipped: [...skipped.values()]};
}

/** What was made of the rigs, as plain data: names, matrices and turns, nothing of where the file came from. */
function explain(rigs, applied, {pose, root, jcm}) {
  const r = a => a.map(v => +v.toFixed(5)), plain = s => String(s).split(/[\\/|]/).pop().slice(0, 80), tidy = o => o ? plain(nameOf(o)) : null, meshes = rigs.flatMap(g => g.meshes), skeletons = [...new Set(meshes.map(m => m.skeleton))];
  // local is the bone's whole turn on its parent, how it was made included; restLocal is that part, and moved what the pose added, in degrees
  const joint = (bone, scale, bind) => {
    const own = bind.get(bone), over = bind.get(bone.parent), rest = own && over ? new Quaternion() : null;
    if (rest) over.clone().invert().multiply(own).decompose(new Vector3(), rest, new Vector3());
    return {bone: tidy(bone), parent: tidy(bone.parent), restScale: scale ? r(scale.toArray()) : null, local: r(bone.quaternion.toArray()), restLocal: rest && r(rest.toArray()), moved: rest && +(rest.angleTo(bone.quaternion) * 180 / Math.PI).toFixed(1)};
  };
  return {
    ok: applied.size > 0, missing: BONES.filter(k => pose[k] && !applied.has(k)), room: r((root ? root.getWorldQuaternion(new Quaternion()) : new Quaternion()).toArray()),
    meshes: meshes.map(m => {
      const pos = new Vector3(), quat = new Quaternion(), scale = new Vector3(); m.bindMatrix.decompose(pos, quat, scale);
      return {name: tidy(m), rig: rigs.findIndex(g => g.meshes.includes(m)), skeleton: skeletons.indexOf(m.skeleton), sharesSkeleton: meshes.some(o => o !== m && o.skeleton === m.skeleton), joints: m.skeleton.bones.length, activeMorphs: jcm.driven.get(m) || 0, bindMatrix: {pos: r(pos.toArray()), quat: r(quat.toArray()), scale: r(scale.toArray())}};
    }),
    // the corrective shapes tied to bones, with what each stands at now; jcmSkipped: rules that could not be used, and why
    jcmWeights: Object.fromEntries(Object.entries(jcm.weights).sort(([a], [b]) => a.localeCompare(b)).map(([k, w]) => [plain(k), +w.toFixed(3)])),
    jcmSkipped: jcm.skipped.map(s => ({morph: plain(s.morph), bone: plain(s.bone), why: s.why})),
    rigs: rigs.map(({bind, found, rest, twists, pivots, upright}) => ({
      upright: upright && r(upright.toArray()),
      // from each bone up to the hips; a limb's lower bones should pass through its upper ones
      chains: Object.fromEntries(['leftLowerLeg', 'leftUpperLeg', 'leftLowerArm', 'leftUpperArm', 'leftHand', 'head'].filter(k => found[k]).map(k => {
        const names = [], top = within(found[k], found.hips) ? found.hips : null;
        for (let b = found[k]; b && (top || b.isBone); b = b.parent) { names.push(tidy(b)); if (b === top) break; }
        return [names[0], names.slice(1)];
      })),
      bones: Object.fromEntries(Object.entries(found).flatMap(([k, b]) => {
        const size = o => new Vector3().setFromMatrixScale(bind.get(o)), [, side, part] = k.match(/^(left|right)(.+)$/) || [], up = ABOVE[part] && found[side + ABOVE[part]];
        // gap: how far a joint is from where the upper bone would carry it, in the room's units. Turning bones cannot close one
        const gap = (o, up) => { if (!bind.has(o) || !bind.has(up)) return {}; const p = new Vector3().setFromMatrixPosition(bind.get(up).clone().invert().multiply(bind.get(o))); up.updateWorldMatrix(true, false); o.updateWorldMatrix(true, false); return {gap: +p.applyMatrix4(up.matrixWorld).distanceTo(new Vector3().setFromMatrixPosition(o.matrixWorld)).toFixed(4)}; };
        // bendTwistDeg: the angle between what a Bend bone and its Twist bone were turned by; offAxisDeg: how far apart that points the limb
        const pair = t => {
          const low = found[k.replace('Upper', 'Lower')], end = low && low !== b && bind.has(low) ? low : t;
          if (!bind.has(b) || !bind.has(t) || !bind.has(end)) return {};
          const turned = o => { const q = new Quaternion(); bind.get(o).decompose(new Vector3(), q, new Vector3()); o.updateWorldMatrix(true, false); return o.getWorldQuaternion(new Quaternion()).multiply(q.invert()); };
          const at = o => new Vector3().setFromMatrixPosition(bind.get(o)), line = at(end).sub(at(b)), one = turned(b), two = turned(t), deg = a => +(a * 180 / Math.PI).toFixed(1);
          return {bendTwistDeg: deg(one.angleTo(two)), offAxisDeg: line.lengthSq() > 0 ? deg(line.clone().applyQuaternion(one).angleTo(line.applyQuaternion(two))) : 0};
        };
        const extra = (name, o) => o ? [[k + name, {...joint(o, size(o), bind), ...gap(o, b), ...name === 'Twist' ? pair(o) : {}}]] : [];
        return [[k, {...joint(b, rest[k]?.scale, bind), ...up ? gap(b, up) : {}}], ...extra('Twist', twists[k]), ...pivots[k] !== twists[k] ? extra('Pivot', pivots[k]) : []];
      })),
    })),
  };
}

function poseMeshes(groups, {pose = BOW, map, root = null, debug = false}) {
  const rigs = groups.map(g => readRig(g, map)).sort((a, b) => Object.keys(b.rest).length - Object.keys(a.rest).length), applied = new Set(), lead = rigs[0];
  for (const g of rigs) {
    // hair on a copy of the spine has no left or right of its own; it was bound the way the body was
    if (!g.upright && lead.upright && g.rest.hips && lead.rest.hips) g.upright = lead.upright.clone().multiply(lead.rest.hips.turn).multiply(g.rest.hips.turn.clone().invert());
    for (const k of poseRig(g, {pose, root})) applied.add(k);
  }
  const jcm = driveMorphs(rigs, root), out = {ok: applied.size > 0, applied: [...applied], missing: Object.keys(pose).filter(k => !applied.has(k))};
  if (debug) out.debug = explain(rigs, applied, {pose, root, jcm});
  return out;
}

/** Puts a pose on one SkinnedMesh. Returns {ok, applied, missing}, and debug when asked; when ok is false nothing was touched. */
export function retargetPose(mesh, opts = {}) {
  return poseMeshes(mesh?.isSkinnedMesh && mesh.skeleton ? [[mesh]] : [], opts);
}

/** The skinned meshes under root; those that have bones in common are one rig, and each bone is turned once. */
function groupsOf(root) {
  let groups = [];
  root.updateWorldMatrix(true, true);
  root.traverse(o => {
    if (!o.isSkinnedMesh || !o.skeleton) return;
    const bones = new Set(o.skeleton.bones), near = g => g.some(m => m.skeleton === o.skeleton || m.skeleton.bones.some(b => b && bones.has(b)));
    groups = [...groups.filter(g => !near(g)), [...groups.filter(near).flat(), o]];
  });
  return groups;
}

/** Puts a pose on everything skinned under root (body, hair, clothes), facing root's +Z. Same options and result as retargetPose. */
export function poseFigure(root, opts = {}) {
  const out = poseMeshes(groupsOf(root), {...opts, root});
  root.updateMatrixWorld(true);
  return out;
}

/** A bone's name as it may be shown: without anything that looks like a path. */
export const boneName = b => nameOf(b).split(/[\\/|]/).pop().slice(0, 80);

/** The bones that really hold skin: some point of a mesh follows them by more than a trace. */
function holding(root, least = .05) {
  const out = new Set();
  root.traverse(o => {
    const {skinIndex: at, skinWeight: w} = o.isSkinnedMesh ? o.geometry.attributes : {};
    if (!at || !w) return;
    const on = new Uint8Array(o.skeleton.bones.length);
    for (let i = 0; i < at.count; i++) for (let c = 0; c < 4; c++) if (w.getComponent(i, c) > least) on[at.getComponent(i, c)] = 1;
    o.skeleton.bones.forEach((b, i) => { if (b && on[i]) out.add(b); });
  });
  return out;
}

/** What hangs from the pelvis and is no part of the body as posed: neither a bone the pose turns, nor on the way to one, nor a lone helper.
    loose: all such bones with everything below them, to be left out when looking for what the figure stands on.
    chains: those that can swing, [{bones, tip, rest, branches}]: from each topmost bone that holds skin, the longest way down through such bones, if it
    has three joints or more. branches: the short ways down beside it from its first bone, one or two joints that hold skin, as {bones, tip,
    rest}. Any other side branch just goes along. Bones no skin follows, and anything called skirt, never swing.
    tip is a bone after the last one, if there is any, and rest each bone's turn on its parent. */
export function looseBones(root, {map} = {}) {
  const rigs = groupsOf(root).map(g => readRig(g, map)), body = new Set(rigs.flatMap(g => [g.found, g.twists, g.pivots].flatMap(o => Object.values(o))));
  const loose = new Set(), chains = [], seen = new Set(), skin = holding(root), below = b => b.children.filter(c => c.isBone), marker = b => !below(b).length && /(^|[^a-z])(end|nub)$/i.test(nameOf(b));
  const long = b => 1 + Math.max(0, ...below(b).filter(c => !marker(c)).map(long)), leads = b => body.has(b) || below(b).some(leads), skirt = b => /^skirt/.test(readName(nameOf(b)).key);
  const reach = l => l.slice(1).reduce((s, b) => s + b.position.length(), 0);
  // the way down with the most joints, the longer one if two have as many; it ends at the last bone that holds skin
  const path = b => {
    if (skirt(b)) return [];
    const on = below(b).map(path).filter(l => l.length).sort((p, q) => q.length - p.length || reach(q) - reach(p))[0];
    return on ? [b, ...on] : skin.has(b) ? [b] : [];
  };
  const hang = b => {
    if (skirt(b)) return;
    if (!skin.has(b)) { below(b).forEach(hang); return; }   // only a holder: what it carries is looked at one by one
    const bones = path(b), last = bones.at(-1);
    const part = l => ({bones: l, tip: below(l.at(-1))[0] || null, rest: l.map(b => restTurn(b, rigs))});
    if (bones.length > 2) chains.push({...part(bones), branches: below(b).filter(c => c !== bones[1]).map(path).filter(l => l.length && l.length < 3).map(part)});
  };
  const search = b => {
    if (seen.has(b)) return;
    seen.add(b);
    for (const c of below(b)) {
      if (body.has(c)) continue;
      if (leads(c)) search(c);   // a second pelvis bone, or a joint that carries a leg
      else if (long(c) > 1) { c.traverse(o => o.isBone && loose.add(o)); hang(c); }
    }
  };
  for (const g of rigs) if (g.found.hips) search(g.found.hips);
  return {loose, chains};
}

/** A pose with some joints bent more or less, in degrees; 0 leaves it as it was. The pose handed in is not changed.
    hips: pelvis and all above it lean forward, the legs stay. thigh: the whole leg lifts towards the chest. spread: the whole leg goes
    outwards. knee: heel towards the thigh. spine: curls forward, shared evenly by the spine joints. */
export function tunePose(pose, {hips = 0, thigh = 0, spread = 0, knee = 0, spine = 0} = {}) {
  const out = structuredClone(pose), rad = Math.PI / 180, X = new Vector3(1, 0, 0);
  const turn = (keys, axis, deg) => {
    if (!deg) return;
    const by = new Quaternion().setFromAxisAngle(axis, deg * rad);
    for (const k of keys) if (out[k]) out[k].turn = by.clone().multiply(new Quaternion(...out[k].turn).normalize()).toArray().map(v => +v.toFixed(5));
  };
  // which way a bone points in the room, and the hinge that swings one way towards another
  const way = (a, b) => pose[a] && pose[b] ? new Vector3(...pose[b].at).sub(new Vector3(...pose[a].at)).applyQuaternion(new Quaternion(...pose[a].turn)).normalize() : null;
  const hinge = (from, to) => { const v = from && to ? new Vector3().crossVectors(from, to) : new Vector3(); return v.length() > .05 ? v.normalize() : null; };
  for (const side of ['left', 'right']) {
    const leg = ['UpperLeg', 'LowerLeg', 'Foot', 'Toe'].map(k => side + k), upper = way(leg[0], leg[1]), lower = way(leg[1], leg[2]);
    turn(leg.slice(1), hinge(upper, lower) || X, knee);
    const outwards = hinge(upper, new Vector3(side === 'left' ? 1 : -1, 0, 0));
    if (outwards) turn(leg, outwards, spread);
    turn(leg, X, -thigh);
  }
  const over = ['neck', 'head', ...['left', 'right'].flatMap(s => ['Shoulder', 'UpperArm', 'LowerArm', 'Hand'].map(k => s + k))];
  ['spine', 'spine1', 'spine2'].forEach((k, i) => turn([k], X, spine * (i + 1) / 3 + hips));
  turn(over, X, spine + hips);
  turn(['hips'], X, hips);
  return out;
}

/* The bow in assets/models/bow.glb, read with capturePose. It is kept here so that the pose survives when that file is replaced.
   at: joint at rest, in metres. turn: how far the bone is turned from rest, as a quaternion in the room.
   The arms are rolled about their own length from what the file has. There the forearm is wrung 146 degrees at the elbow and 156 back at
   the wrist, which cannot be seen on wooden segments but wrings skin shut. Every joint is still in the same place. */
export const DEEP_BOW = {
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
  leftUpperArm: {at: [0.185, 1.395, -0.005], turn: [-0.0872, -0.3751, 0.2088, 0.8989]},
  rightUpperArm: {at: [-0.185, 1.395, -0.005], turn: [-0.0888, 0.3943, -0.2192, 0.8881]},
  leftLowerArm: {at: [0.235, 1.12, -0.015], turn: [0.7702, 0.5092, -0.1648, -0.3469]},
  rightLowerArm: {at: [-0.235, 1.12, -0.015], turn: [-0.8033, 0.4871, -0.1533, 0.3065]},
  leftHand: {at: [0.262, 0.875, 0.02], turn: [0.6731, 0.7263, -0.0991, -0.098]},
  rightHand: {at: [-0.262, 0.875, 0.02], turn: [-0.6731, 0.7263, -0.0991, 0.098]},
  spine2: {at: [0, 1.28, 0], turn: [0.7716, 0, 0, 0.6361]},
  spine: {at: [0, 1.05, 0], turn: [0.5948, 0, 0, 0.8039]},
  spine1: {at: [0, 1.16, 0], turn: [0.7071, 0, 0, 0.7071]},
};

/** The default pose: the bow raised until hips and thighs bend no more than they comfortably do, which creases skin far less.
    Pelvis 17 degrees forward, spine nearly straight, thighs some 36 and knees 81 degrees bent; arms, head and feet as in the deep bow. */
export const BOW = tunePose(DEEP_BOW, {hips: -45, spine: -40, thigh: -57, knee: -80});
