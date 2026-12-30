/* One imported character: finds its parts and runs everything that moves it, in a fixed order, once a frame.

     const rig = new CharacterRig(gltf.scene, gltf.animations);
     rig.poses.go('idle');
     rig.add(new HandIK(rig, {...}));          // modifiers run in the order they are added
     rig.add(new SecondarySpring(rig, [...]));
     rig.add(new CorrectiveMorphs(rig));       // last, so that it sees the finished pose
     rig.update(dt);                           // every frame

   A frame: undo last frame's modifiers -> animation -> modifiers -> blend shapes. That is what Godot does with
   AnimationTree -> SkeletonModifier3D children -> blend shapes, so the port keeps the same order.

   A modifier is any object with
     bones      the bones it may turn
     process(dt)
     influence  0..1 (optional), active (optional)
   It always writes its full result. The rig blends by influence. */
import {Matrix4, Quaternion, Vector3} from 'three';
import {nameOf, tidy} from './util.js';
import {PoseMachine} from './pose.js';
import {MorphDriver} from './morph.js';

export class CharacterRig {
  constructor(root, clips = []) {
    this.root = root;
    this.meshes = [];
    this.skeletons = new Set();
    this.modifiers = [];
    this.bones = new Map();   // name -> bone; the first of a name counts
    root.traverse(o => {
      if (o.isBone && !this.bones.has(nameOf(o))) this.bones.set(nameOf(o), o);
      if (o.isMesh) { this.meshes.push(o); if (o.skeleton) this.skeletons.add(o.skeleton); }
    });
    for (const s of this.skeletons) for (const b of s.bones) if (b && !this.bones.has(nameOf(b))) this.bones.set(nameOf(b), b);
    this.byTidy = new Map([...this.bones].reverse().map(([n, b]) => [tidy(n), b]));
    this.rests = new Map();
    this.animated = new Map();   // bone -> its turn as the animation left it, before any modifier
    for (const b of this.bones.values()) this.rest(b);
    this.morphs = new MorphDriver(root);
    this.poses = new PoseMachine(this, clips);
  }

  /** A bone by name, or null. Never throws, so a character without that bone still loads. */
  bone(name) { return name?.isBone ? name : this.bones.get(name) || this.byTidy.get(tidy(name)) || null; }

  /** The bones from one name down to another, both included; [] if they are not in one line. Without an end: down to the first fork. */
  chain(from, to) {
    const a = this.bone(from), b = to && this.bone(to), out = [];
    if (!a || (to && !b)) return [];
    if (b) { for (let o = b; o; o = o.parent) { out.unshift(o); if (o === a) return out; } return []; }
    for (let o = a; o; ) { out.push(o); const next = o.children.filter(c => c.isBone); o = next.length === 1 ? next[0] : null; }
    return out;
  }

  /** How a bone is turned on its parent in the bind pose. A file may be saved part way through a pose, so the skin's own data goes first. */
  rest(bone) {
    if (!this.rests.has(bone)) {
      const q = bone.quaternion.clone();
      for (const {bones, boneInverses} of this.skeletons) {
        const i = bones.indexOf(bone), p = bones.indexOf(bone.parent);
        if (i < 0 || p < 0) continue;
        new Matrix4().copy(boneInverses[i]).invert().premultiply(boneInverses[p]).decompose(new Vector3(), q, new Vector3());
        break;
      }
      this.rests.set(bone, q);
    }
    return this.rests.get(bone);
  }

  add(modifier) { this.modifiers.push(modifier); return modifier; }
  remove(modifier) { this.modifiers = this.modifiers.filter(m => m !== modifier); }

  /** Hangs an object on a bone (Godot: BoneAttachment3D). */
  attach(object, boneName) { const b = this.bone(boneName); if (b) b.add(object); return !!b; }

  update(dt) {
    // the mixer writes a bone only when the clip's own value changes, so what modifiers did has to be undone first
    for (const [bone, q] of this.animated) bone.quaternion.copy(q);
    this.poses.update(dt);
    this.animated.clear();
    this.root.updateWorldMatrix(true, true);
    for (const m of this.modifiers) {
      if (m.active === false || !((m.influence ?? 1) > 0)) { m.skipped?.(); continue; }
      const before = m.bones.map(b => b.quaternion.clone());
      m.bones.forEach((b, i) => { if (!this.animated.has(b)) this.animated.set(b, before[i]); });
      m.process(dt);
      const share = m.influence ?? 1;
      m.bones.forEach((b, i) => {
        if (b.quaternion.toArray().every(Number.isFinite)) { if (share < 1) b.quaternion.copy(before[i].clone().slerp(b.quaternion, share)); }
        else b.quaternion.copy(before[i]);   // a bad number would spread to every bone below
      });
      this.root.updateMatrixWorld(true);
    }
    this.morphs.update(dt);
  }
}
