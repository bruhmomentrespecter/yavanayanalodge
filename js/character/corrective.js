/* Corrective shapes (JCMs): reads how far bones are turned from rest and sets the shapes that repair the skin there.

     rig.add(new CorrectiveMorphs(rig));                    // rules from the file's own extras.jcmDrivers
     rig.add(new CorrectiveMorphs(rig, {rules: [{morph: 'Elbow_90_L', bone: 'LowerArm.L', axis: 'x', in0: 0, in1: 1.57}]}));

   A rule: angle on axis (x, y or z; radians, XYZ order, times scale) from in0..in1 becomes out0..out1 (0..1), held in min..max.
   Of several rules for one shape the strongest counts. Rules given here replace the file's for the same shape.
   Add it last: it has to see the pose after hands and springs. */
import {Euler, Quaternion} from 'three';
import {clamp, tidy} from './util.js';

/** extras.jcmDrivers may be a list, an object of rules, or either as JSON text. */
export function readRules(extras) {
  let v = extras?.jcmDrivers;
  try { for (let i = 0; i < 2 && typeof v === 'string'; i++) v = JSON.parse(v); } catch { return []; }
  const list = Array.isArray(v) ? v : v && typeof v === 'object' ? (v.morph !== undefined ? [v] : Object.values(v).flat()) : [];
  return list.filter(r => r && typeof r === 'object' && r.morph !== undefined && r.bone !== undefined);
}

export function ruleWeight(rule, delta) {
  const angle = new Euler().setFromQuaternion(delta, 'XYZ')[String(rule.axis ?? 'x').toLowerCase()] * (rule.scale ?? 1), {in0 = 0, in1 = 1, out0 = 0, out1 = 1} = rule;
  const t = in1 === in0 ? +(angle >= in0) : clamp((angle - in0) / (in1 - in0));
  return clamp(out0 + t * (out1 - out0), rule.min ?? 0, rule.max ?? 1);
}

export class CorrectiveMorphs {
  constructor(rig, {rules = [], fromFile = true} = {}) {
    this.rig = rig; this.bones = []; this.active = true; this.byShape = new Map(); this.unused = [];
    const own = new Set(rules.map(r => tidy(r.morph))), seen = new Set(), found = [];
    if (fromFile) rig.root.traverse(o => { for (const d of [o.geometry?.userData, o.userData]) if (d && !seen.has(d)) { seen.add(d); for (const r of readRules(d)) if (!own.has(tidy(r.morph))) found.push(r); } });
    const same = new Set();
    for (const rule of [...rules, ...found]) {
      const text = JSON.stringify(rule), bone = rig.bone(rule.bone);   // the loader repeats extras on every part of a mesh
      if (same.has(text)) continue;
      same.add(text);
      if (!bone || !rig.morphs.has(rule.morph)) { this.unused.push({...rule, why: bone ? 'no such shape' : 'no such bone'}); continue; }
      if (!this.byShape.has(rule.morph)) this.byShape.set(rule.morph, []);
      this.byShape.get(rule.morph).push({rule, bone, back: rig.rest(bone).clone().invert()});
    }
  }
  process() {
    const delta = new Quaternion();
    for (const [morph, list] of this.byShape) {
      let best = null;
      for (const {rule, bone, back} of list) {
        delta.copy(back).multiply(bone.quaternion);
        if (delta.w < 0) delta.set(-delta.x, -delta.y, -delta.z, -delta.w);
        const w = ruleWeight(rule, delta);
        if (Number.isFinite(w) && (best === null || Math.abs(w) > Math.abs(best))) best = w;
      }
      this.rig.morphs.set(morph, best ?? 0, 'corrective');
    }
  }
}
