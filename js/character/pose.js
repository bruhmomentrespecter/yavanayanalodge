/* Base poses: one state at a time, cross-faded, with layers on top.

     poses.define({idle: {clip: 'Idle'}, walk: {clip: 'Walk'}, sit: {clip: 'SitDown', loop: false, next: 'sitting'}, sitting: {}});
     poses.go('walk', {fade: .3});
     poses.setClip('sitting', clip);                      // the real animation, when it exists
     poses.layer('breath', breathe({bones: ['Spine']}));  // a function, added on top of any state
     rig.add(new ClipLayer(rig, clip, {bones: ['UpperArm.R'], below: true})).influence = .8;   // takes over some bones

   A state without a clip is a placeholder: it can be entered and holds the bind pose. In Godot: AnimationTree. */
import {AnimationMixer, LoopOnce, LoopRepeat, Quaternion} from 'three';
import {tidy} from './util.js';

export class PoseMachine {
  constructor(rig, clips = []) {
    this.rig = rig;
    this.clips = clips;
    this.mixer = new AnimationMixer(rig.root);
    this.states = new Map();
    this.layers = new Map();
    this.current = null;
    this.onEnter = null;     // (name, from) => {}
    this.time = 0;
    this.mixer.addEventListener('finished', e => { const s = this.states.get(this.current); if (s?.action === e.action && s.next) this.go(s.next); });
  }

  define(states) { for (const [name, s] of Object.entries(states)) { this.states.set(name, {loop: true, speed: 1, fade: .25, next: null, ...s, action: null}); if (s.clip) this.setClip(name, s.clip); } return this; }

  /** clip: an AnimationClip or the name of one in the file. True if there is such a clip. */
  setClip(name, clip) {
    const s = this.states.get(name), found = typeof clip === 'string' ? this.clips.find(c => c.name === clip) || this.clips.find(c => tidy(c.name) === tidy(clip)) : clip;
    if (!s || !found) return false;
    const old = s.action, playing = this.current === name;
    s.action = this.mixer.clipAction(found);
    if (old && old !== s.action) old.fadeOut(s.fade);
    if (playing && old !== s.action) this.start(s, s.fade);
    return true;
  }

  start(s, fade) {
    const a = s.action;
    if (!a) return;
    a.reset().setLoop(s.loop ? LoopRepeat : LoopOnce, Infinity).setEffectiveTimeScale(s.speed).setEffectiveWeight(1);
    a.clampWhenFinished = !s.loop;
    if (fade > 0) a.fadeIn(fade);
    a.play();
  }

  go(name, {fade, restart = false} = {}) {
    const to = this.states.get(name), from = this.states.get(this.current);
    if (!to || (to === from && !restart)) return !!to;
    const t = from ? fade ?? to.fade : 0, was = this.current;
    if (from?.action && from.action !== to.action) from.action.fadeOut(t);
    this.start(to, to.action === from?.action ? 0 : t);
    this.current = name;
    this.onEnter?.(name, was);
    return true;
  }

  /** fn(rig, time, dt, weight) turns bones a little further. Pass null to take the layer away. */
  layer(name, fn, weight = 1) { if (fn) this.layers.set(name, {fn, weight, turned: new Map()}); else { this.undo(this.layers.get(name)); this.layers.delete(name); } return this.layers.get(name); }

  undo(l) { if (l) { for (const [b, q] of l.turned) b.quaternion.copy(q); l.turned.clear(); } }

  update(dt) {
    this.time += dt;
    for (const l of [...this.layers.values()].reverse()) this.undo(l);
    this.mixer.update(dt);
    for (const l of this.layers.values()) l.fn({bone: n => { const b = this.rig.bone(n); if (b && !l.turned.has(b)) l.turned.set(b, b.quaternion.clone()); return b; }}, this.time, dt, l.weight);
  }
}

/** A layer for a figure that has no breathing clip: rocks the bones named by a few degrees. axis is the bone's own. */
export function breathe({bones, degrees = 1, perMinute = 14, axis = 'x'}) {
  const v = {x: 0, y: 0, z: 0, [axis]: 1}, q = new Quaternion();
  return (rig, t, dt, weight) => {
    const a = Math.sin(t * perMinute / 60 * 2 * Math.PI) * degrees * weight * Math.PI / 180 / bones.length;
    for (const n of bones) rig.bone(n)?.quaternion.multiply(q.setFromAxisAngle(v, a));
  };
}

/** A modifier that plays a clip on some bones only, over whatever state is active. below: also every bone under those named. */
export class ClipLayer {
  constructor(rig, clip, {bones = null, below = true, loop = true, speed = 1} = {}) {
    Object.assign(this, {clip, loop, speed, time: 0, influence: 1, active: true, tracks: []});
    const chosen = bones?.map(n => rig.bone(n)).filter(Boolean), inside = b => { for (let o = b; o; o = below ? o.parent : null) if (chosen.includes(o)) return true; return false; };
    for (const t of clip.tracks) {
      const [, node, prop] = t.name.match(/^(.*)\.([^.]+)$/) || [], bone = prop === 'quaternion' && (rig.root.getObjectByName(node) || rig.bone(node));
      if (bone && (!chosen || inside(bone))) this.tracks.push({bone, at: t.createInterpolant()});
    }
    this.bones = this.tracks.map(t => t.bone);
  }
  process(dt) {
    const d = this.clip.duration;
    this.time += dt * this.speed;
    if (this.loop && d > 0) this.time = ((this.time % d) + d) % d; else this.time = Math.min(d, Math.max(0, this.time));
    for (const {bone, at} of this.tracks) bone.quaternion.fromArray(at.evaluate(this.time)).normalize();
  }
}
