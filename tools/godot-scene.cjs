/* Writes godot/main.tscn: the estate as an ordinary scene, one node for each thing, sorted into rooms, all locked.
     node tools/godot-scene.cjs new       (after both runs of tools/export-godot.cjs)
   EVERY THING GOES BACK TO ITS FIRST PLACE, AND WHATEVER WAS MOVED OR ADDED THERE IN GODOT IS LOST: only do it when asked to. */
const fs = require('fs'), os = require('os'), path = require('path');
if (process.argv[2] !== 'new') { console.error('This replaces godot/main.tscn and all that was moved or added in it. If that is wanted: node tools/godot-scene.cjs new'); process.exit(1); }
const read = v => JSON.parse(fs.readFileSync(path.join(os.tmpdir(), `estate_things_${v}.json`))), nodes = read('pc'), phone = read('phone');
const ROOMS = ['Entrance hall', 'Harem lounge', 'Garden living room', 'Bathhouse', 'Master bedroom', 'Transition steps', 'Library', 'Meditation room', 'Cliffside gallery', 'Private show room', 'East landing', 'Stairs to the lower level', 'Woodland gazebo'];
const PLANTS = {Fern: 'Ferns', Stone: 'Stones', Rock: 'Rocks', 'Garden rock': 'Rocks', Bamboo: 'Bamboo', Oak: 'Trees', Yew: 'Trees', Pine: 'Trees', 'Tall oak': 'Trees', Hawthorn: 'Trees'};
const folder = n => n.house ? 'Manor/' + (n.den ? 'Lower level' : 'House and garden/Walls, floors, roofs, ground') : n.crowd || n.air ? 'Manor/' + (n.den ? 'Lower level' : 'House and garden/Scenery')
  : n.den ? 'Manor/Lower level' + (/lamp|candle|Candle/.test(n.name) ? '/Lamps and candles' : /^Bed|Curtain|Rug|Side table/.test(n.name) ? `/${n.name}s` : '') : 'Manor/House and garden/' + (n.room || (PLANTS[n.name] ? 'Garden/' + PLANTS[n.name] : 'Garden'));

/* a phone shows fewer plants: as many of each kind as the web page gives it, evenly chosen */
const tally = (l, k) => { const m = new Map(); for (const n of l) m.set(k(n), (m.get(k(n)) || 0) + 1); return m; }, many = tally(nodes, n => n.name), few = tally(phone, n => n.name), seen = new Map();
for (const n of nodes) { const i = seen.get(n.name) || 0, share = Math.min(1, (few.get(n.name) || 0) / many.get(n.name)); seen.set(n.name, i + 1); n.full = PLANTS[n.name] && Math.floor((i + 1) * share) === Math.floor(i * share); }

const num = x => String(+x.toFixed(4)).replace(/^-0$/, '0'), vec = l => l.flat().map(num).join(', '), title = s => s.replace(/[.:@/"%]/g, ' ');
const paths = ['Manor', 'Manor/House and garden', ...ROOMS.map(r => 'Manor/House and garden/' + r), 'Manor/House and garden/Garden', 'Manor/House and garden/Garden/Trees', 'Manor/House and garden/Garden/Bamboo', 'Manor/House and garden/Garden/Ferns', 'Manor/House and garden/Garden/Rocks', 'Manor/House and garden/Garden/Stones',
  'Manor/House and garden/Scenery', 'Manor/House and garden/Walls, floors, roofs, ground', 'Manor/Lower level', ...['Beds', 'Curtains', 'Rugs', 'Side tables', 'Lamps and candles'].map(k => 'Manor/Lower level/' + k)];
const inside = new Map(paths.map(p => [p, []])); for (const n of nodes) { const p = folder(n); if (!inside.has(p)) throw Error('no folder ' + p); inside.get(p).push(n); }
let out = '[gd_scene load_steps=4 format=3]\n\n[ext_resource type="Script" path="res://main.gd" id="1"]\n[ext_resource type="Script" path="res://estate/estate_scene.gd" id="2"]\n[ext_resource type="Script" path="res://estate/estate_thing.gd" id="3"]\n\n[node name="Main" type="Node3D"]\nscript = ExtResource("1")\n\n[node name="My models" type="Node3D" parent="."]\n';
for (const p of paths) {
  const at = p.lastIndexOf('/'), parent = at < 0 ? '.' : p.slice(0, at);
  out += `\n[node name="${p.slice(at + 1)}" type="Node3D" parent="${parent}"]\n${p === 'Manor' ? 'script = ExtResource("2")\n' : ''}metadata/_edit_lock_ = true\n`;
}
for (const p of paths) {
  const l = inside.get(p), all = tally(l, n => n.name), used = new Map(), names = new Set(paths.filter(q => q.startsWith(p + '/')).map(q => q.slice(p.length + 1)));
  for (const n of l) {
    const i = (used.get(n.name) || 0) + 1; used.set(n.name, i); const base = n.house && p.endsWith(n.name) ? n.name + ' walls and floors' : n.name, name = title(all.get(n.name) > 1 ? `${base} ${i}` : base); if (names.has(name)) throw Error(`two of ${name} in ${p}`); names.add(name);
    const e = n.W; out += `\n[node name="${name}" type="MeshInstance3D" parent="${p}"]\n`;
    const t = [e[0], e[4], e[8], e[1], e[5], e[9], e[2], e[6], e[10], e[12], e[13], e[14]].map(num); if (t.join() !== '1,0,0,0,1,0,0,0,1,0,0,0') out += `transform = Transform3D(${t.join(', ')})\n`;
    out += `script = ExtResource("3")\nshape = &"${n.shape}"\n`;
    if (n.tint) { const c = n.tint.map(x => Math.round(Math.sqrt(Math.max(0, x)) * 16) / 16); if (c.some(x => x !== 1)) out += `tint = Color(${vec(c)}, 1)\n`; }
    if (n.blocks?.length) out += `blocks = PackedVector2Array(${vec(n.blocks)})\n`;
    if (n.seats?.length) out += `seats = PackedVector3Array(${vec(n.seats)})\n`;
    if (n.lamps?.length) out += `lamps = PackedInt32Array(${n.lamps.map(q => q[0]).join(', ')})\nlamps_at = PackedVector3Array(${vec(n.lamps.map(q => q[1]))})\n`;
    if (n.full) out += 'full_version_only = true\n';
    out += 'metadata/_edit_lock_ = true\n';
  }
}
fs.writeFileSync(path.join(__dirname, '../godot/main.tscn'), out);
console.log(paths.map(p => `${p}: ${inside.get(p).length}`).join('\n') + `\n${nodes.length} things, ${nodes.filter(n => n.full).length} of them not on phones, ${Math.round(out.length / 1024)} KB`);
