/* A plain jointed figure made in code, for trying the character systems without a model: arms, a loose braid, a strap on the hip
   and a hood with two blend shapes. It has the same structure as an imported glTF. */
import {AnimationClip, Bone, CapsuleGeometry, Float32BufferAttribute, Group, MeshStandardMaterial, Quaternion, QuaternionKeyframeTrack, Skeleton, SkinnedMesh, SphereGeometry, Uint16BufferAttribute, Vector3} from 'three';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';

const BONES = {   // name: [parent, place in the parent, thickness, end of the part drawn, if not the next joint]
  Hips: [null, [0, .95, 0], .12, [0, .1, 0]], Spine: ['Hips', [0, .12, 0], .12], Chest: ['Spine', [0, .2, 0], .13, [0, .14, 0]], Neck: ['Chest', [0, .24, 0], .05], Head: ['Neck', [0, .1, 0], .1, [0, .1, 0]],
};
for (const [s, x] of [['L', 1], ['R', -1]]) Object.assign(BONES, {
  ['UpperArm.' + s]: ['Chest', [.19 * x, .17, 0], .045], ['LowerArm.' + s]: ['UpperArm.' + s, [.03 * x, -.28, 0], .038], ['Hand.' + s]: ['LowerArm.' + s, [0, -.25, .02], .035, [0, -.09, .01]],
  ['UpperLeg.' + s]: ['Hips', [.1 * x, -.04, 0], .07], ['LowerLeg.' + s]: ['UpperLeg.' + s, [0, -.44, .01], .055], ['Foot.' + s]: ['LowerLeg.' + s, [0, -.42, -.01], .045, [0, -.02, .12]],
});
for (let i = 0; i < 5; i++) BONES['Braid.00' + (i + 1)] = [i ? 'Braid.00' + i : 'Head', i ? [0, -.09, -.004] : [0, .06, -.14], .028 - i * .003, [0, -.09, -.004]];
for (let i = 0; i < 3; i++) BONES['Strap.00' + (i + 1)] = [i ? 'Strap.00' + i : 'Hips', i ? [0, -.14, 0] : [.17, .02, 0], .02, [0, -.14, 0]];

const held = (g, i) => { const n = g.attributes.position.count; g.setAttribute('skinIndex', new Uint16BufferAttribute(Array.from({length: n * 4}, (_, k) => k % 4 ? 0 : i), 4)); g.setAttribute('skinWeight', new Float32BufferAttribute(Array.from({length: n * 4}, (_, k) => k % 4 ? 0 : 1), 4)); return g; };

export function placeholder({colour = 0x8899aa, hood = 0x6b4a3a} = {}) {
  const root = new Group(), bones = {}, list = [], up = new Vector3(0, 1, 0);
  for (const [name, [parent, at]] of Object.entries(BONES)) {
    const b = new Bone();
    b.name = name.replace('.', ''); b.userData.name = name;   // as GLTFLoader does it
    b.position.set(...at); (parent ? bones[parent] : root).add(b); bones[name] = b; list.push(b);
  }
  root.updateMatrixWorld(true);
  const parts = Object.entries(BONES).map(([name, [, , r, end]], i) => {
    const from = bones[name].getWorldPosition(new Vector3()), next = bones[name].children[0], to = end ? new Vector3(...end).add(from) : next.getWorldPosition(new Vector3()), line = to.sub(from), l = line.length();
    const g = new CapsuleGeometry(r, Math.max(.01, l - (r > .06 ? r : 0)), 4, 12);
    g.applyQuaternion(new Quaternion().setFromUnitVectors(up, line.clone().normalize())).translate(...from.addScaledVector(line, .5).toArray());
    return held(g, i);
  });
  const skeleton = new Skeleton(list), body = new SkinnedMesh(mergeGeometries(parts), new MeshStandardMaterial({color: colour, roughness: .7}));
  body.name = 'Body'; root.add(body); body.bind(skeleton);

  // the hood: open at the front, resting on the head; one shape lays it back on the shoulders, the other lifts its rim
  const head = bones.Head.getWorldPosition(new Vector3()), g = new SphereGeometry(.17, 28, 18, Math.PI * .72, Math.PI * 1.56, 0, Math.PI * .72).translate(head.x, head.y + .07, head.z - .01), P = g.attributes.position;
  const down = [], wave = [], v = new Vector3(), pivot = new Vector3(0, head.y - .08, head.z - .1);
  for (let i = 0; i < P.count; i++) {
    v.fromBufferAttribute(P, i);
    const p = v.clone().sub(pivot).applyAxisAngle(new Vector3(1, 0, 0), -1.75).multiply(new Vector3(1.05, .75, .55)).add(pivot), rim = Math.max(0, (v.z - head.z + .04) / .15);
    down.push(p.x - v.x, p.y - v.y, p.z - v.z);
    wave.push(v.x * .25 * rim, .03 * rim * Math.sin(v.x * 30 + 1), -.03 * rim);
  }
  held(g, list.indexOf(bones.Head));
  g.morphTargetsRelative = true;
  g.morphAttributes.position = [new Float32BufferAttribute(down, 3), new Float32BufferAttribute(wave, 3)];
  const cloth = new SkinnedMesh(g, new MeshStandardMaterial({color: hood, roughness: .95, side: 2}));
  cloth.name = 'Hood'; cloth.morphTargetDictionary = {Hood_Down: 0, Hood_Flutter: 1}; cloth.morphTargetInfluences = [0, 0];
  root.add(cloth); cloth.bind(skeleton);
  root.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; } });

  const turn = (name, times, angles, axis = [1, 0, 0]) => new QuaternionKeyframeTrack(bones[name].name + '.quaternion', times, angles.flatMap(a => new Quaternion().setFromAxisAngle(new Vector3(...axis), a).toArray()));
  const clips = [
    new AnimationClip('Idle', 4, [turn('Chest', [0, 2, 4], [0, .02, 0]), turn('UpperArm.L', [0, 4], [.06, .06]), turn('UpperArm.R', [0, 4], [.06, .06]), turn('LowerArm.L', [0, 4], [-.25, -.25]), turn('LowerArm.R', [0, 4], [-.25, -.25])]),
    new AnimationClip('Walk', 1, [...[['L', 1], ['R', -1]].flatMap(([s, k]) => [turn('UpperLeg.' + s, [0, .5, 1], [-.45 * k, .45 * k, -.45 * k]), turn('LowerLeg.' + s, [0, .25, .5, .75, 1], [.1, k > 0 ? .15 : .7, .1, k > 0 ? .7 : .15, .1]), turn('UpperArm.' + s, [0, .5, 1], [.35 * k, -.35 * k, .35 * k]), turn('LowerArm.' + s, [0, 1], [-.35, -.35])])]),
    new AnimationClip('Wave', 1.2, [turn('UpperArm.L', [0, 1.2], [2.6, 2.6], [0, 0, 1]), turn('LowerArm.L', [0, .6, 1.2], [.1, .8, .1], [0, 0, 1])]),
  ];
  return {scene: root, animations: clips, bones};
}
