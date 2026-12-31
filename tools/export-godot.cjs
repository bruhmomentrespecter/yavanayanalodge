/* Exports the estate from index.html for the Godot project.
     node tools/export-godot.cjs pc; node tools/export-godot.cjs       (in this order; needs playwright, sharp and three@0.170.0 in NODE_PATH, or THREE_DIR for the last)
   Without pc it takes the page's phone version and writes godot/estate/world/; with pc the full one, to godot/estate/world_pc/: estate.json (materials, light, rooms, and where each shape lies in world.bin),
   world.bin (gzip: shapes, light map, walking layers) and tex/.
   Where the things stand is written to the system's temporary folder; tools/godot-scene.cjs makes godot/main.tscn of it, only when asked to. */
const fs = require('fs'), path = require('path'), http = require('http'), zlib = require('zlib'), crypto = require('crypto'), {chromium} = require('playwright'), sharp = require('sharp'), {mark} = require('./godot-objects.cjs'), os = require('os');
const ROOT = path.join(__dirname, '..'), PC = process.argv[2] === 'pc', OUT = path.join(ROOT, PC ? 'godot/estate/world_pc' : 'godot/estate/world'), THREE_DIR = process.env.THREE_DIR || path.dirname(require.resolve('three/package.json')), PORT = PC ? 9556 : 9555;

(async () => {
  const types = {'.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json'}, saved = new Map(), pictures = [];
  // a picture is named after what is in it, so that a new export leaves the unchanged ones alone
  const picture = async (id, w, h, raw) => {
    const name = crypto.createHash('md5').update(`${w}x${h}`).update(raw).digest('hex').slice(0, 10);
    let opaque = true; for (let i = 3; i < raw.length && opaque; i += 4) opaque = raw[i] === 255;
    const s = sharp(raw, {raw: {width: w, height: h, channels: 4}}), file = `${name}.${opaque ? 'jpg' : 'png'}`;
    return [id, file, await (opaque ? s.removeAlpha().jpeg({quality: 88}) : s.png({compressionLevel: 9})).toBuffer()];
  };
  const server = http.createServer((q, s) => {
    const u = new URL(q.url, 'http://x');
    if (q.method === 'POST') { const parts = []; q.on('data', b => parts.push(b)).on('end', () => { const b = Buffer.concat(parts), g = k => u.searchParams.get(k); if (g('w')) pictures.push(picture(+g('id'), +g('w'), +g('h'), b)); else saved.set(u.pathname, b); s.end(); }); return; }
    if (u.pathname === '/') {   // what the page keeps to itself is handed out as it is served
      const b = mark(fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8')), here = 'window.estate={'; if (b.split(here).length !== 2) throw Error('no estate object');
      s.writeHead(200, {'content-type': 'text/html'}); s.end(b.replace(here, 'window.estateBake={OBS,solids,near,THINGS,THREE,GX,GZ,CS,BX,BZ,bakeData,solidG,U,sky,far,skyT,WL,SHR,DC,SP,STAGE,WELL,DZ,pond,pool,mirrorWall,neonB,neonV,flameM,WX,TIMES,roofM:M.roof,lamps,denLamps,glow,hemi,sun,GAZ};' + here)); return;
    }
    fs.readFile(path.join(ROOT, u.pathname), (e, b) => { s.writeHead(e ? 404 : 200, {'content-type': types[path.extname(u.pathname) || '.html'] || 'application/octet-stream'}); s.end(b); });
  }).listen(PORT);
  const browser = await chromium.launch({args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader']});
  const page = await (await browser.newContext(PC ? {viewport: {width: 640, height: 400}} : {viewport: {width: 640, height: 400}, isMobile: true, hasTouch: true, userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1'})).newPage();
  page.on('pageerror', e => { console.error(e.message); process.exit(1); });
  await page.addInitScript(() => { window.requestAnimationFrame = () => 0; });
  await page.route(/^https:/, r => { const m = r.request().url().match(/three@0.170.0\/(.*)/); return m ? r.fulfill({path: path.join(THREE_DIR, m[1]), contentType: 'text/javascript'}) : r.abort(); });
  await page.goto('http://localhost:' + PORT + '/');
  await page.waitForFunction(() => window.modelsReady, null, {timeout: 90000}); await page.evaluate(() => window.modelsReady.then(() => 0)); await page.unrouteAll();   // else everything saved below would pass through here

  // both versions share one scene, so the phone's things keep the middle and the names that the full ones have
  const first = PC ? {} : JSON.parse(fs.readFileSync(path.join(ROOT, 'godot/estate/world_pc/estate.json'))).shapes;
  const data = await page.evaluate(async FIRST => {
    const {scene, ROOMS, SEATS, me} = estate, E = estateBake, {THREE} = E, CELL = 32;
    const v = new THREE.Vector3(), w = new THREE.Vector3(), n = new THREE.Vector3(), mats = [], byMat = new Map(), byImage = new Map(), sends = [], skipped = {};
    for (const o of scene.children) if (!o.isLight) o.visible = true;
    scene.updateMatrixWorld(true);

    /* pictures */
    const image = t => {
      if (!t?.image) return -1;
      const key = t.source.uuid + t.flipY;
      if (!byImage.has(key)) {
        const i = t.image, c = document.createElement('canvas'), W = c.width = i.width, H = c.height = i.height, x = c.getContext('2d', {willReadFrequently: true});
        if (t.flipY) { x.translate(0, H); x.scale(1, -1); }
        if (i.data) { const u = document.createElement('canvas'); u.width = W; u.height = H; const g = u.getContext('2d'), d = g.createImageData(W, H); d.data.set(i.data); g.putImageData(d, 0, 0); x.drawImage(u, 0, 0); } else x.drawImage(i, 0, 0, W, H);
        const id = byImage.size; byImage.set(key, id); sends.push(fetch(`/save/pic?id=${id}&w=${W}&h=${H}`, {method: 'POST', body: new Blob([x.getImageData(0, 0, W, H).data])}));
      }
      return byImage.get(key);
    };

    // the mean of a roughness picture; one number is enough for the port
    const dullness = t => {
      if (!t?.image) return 1;
      const c = document.createElement('canvas'), x = c.getContext('2d', {willReadFrequently: true}); c.width = c.height = 32;
      if (t.image.data) { const u = document.createElement('canvas'), g = u.getContext('2d'); u.width = t.image.width; u.height = t.image.height; const d = g.createImageData(u.width, u.height); d.data.set(t.image.data); g.putImageData(d, 0, 0); x.drawImage(u, 0, 0, 32, 32); } else x.drawImage(t.image, 0, 0, 32, 32);
      const d = x.getImageData(0, 0, 32, 32).data; let sum = 0; for (let i = 1; i < d.length; i += 4) sum += d[i]; return Math.round(sum / 1024 / 2.55) / 100;
    };
    /* materials: standard ones by their values, drawn ones by the kind of shader and its numbers */
    const kindOf = u => !u ? null : u.al ? 'curtain' : u.k && u.far ? 'hills' : u.lampK && u.o ? 'falls' : u.c ? 'beam' : u.s && u.o ? 'haze' : u.uT && u.o ? 'fire' : Object.keys(u).join() === 'uT' ? 'oculus' : null;
    const material = m => {
      if (!byMat.has(m)) {
        const lo = m.userData.lo || {}, u = m.uniforms, kind = m.isMeshStandardMaterial ? 'lit' : m.isMeshBasicMaterial ? 'glow' : kindOf(u);
        if (!kind) { byMat.set(m, -1); skipped[m.type + ' ' + Object.keys(u || {})] = 1; }
        else {
          byMat.set(m, mats.length); const p = {}; for (const k in u || {}) if (typeof u[k].value === 'number' && !/uT|lampK|dayK|night|skyOn/.test(k)) p[k === 's' ? 'grain' : k] = u[k].value;
          mats.push(kind === 'lit' ? {kind, map: image(m.map), normal: image(m.normalMap), normalScale: m.normalScale.x, bump: m.bumpMap && !m.normalMap ? (m.bumpMap === m.map ? m.bumpScale : NaN) : 0, metal: m.metalness, rough: m.roughness * dullness(m.roughnessMap), emissiveMap: image(m.emissiveMap), alpha: m.alphaTest || 0, double: m.side === 2, peak: 1, ...Object.fromEntries(['leaf', 'sway', 'wet', 'moss', 'env', 'book'].map(k => [k, !!lo[k]]))}
            : kind === 'glow' ? {kind, map: image(m.map), flame: m === E.flameM, neon: m === E.neonB ? 1 : m === E.neonV ? 2 : 0, double: m.side === 2, peak: 1} : {kind, p, peak: 1});
        }
      }
      return byMat.get(m);
    };

    /* geometry, sorted into things (what tools/godot-objects.cjs marked), crowds (moss, vines, the far woods) and the building */
    const things = new Map(), crowds = new Map(), house = new Map(), points = {}, CROWD = /vine|moss|^forest/, NAMES = {vine: 'Hanging vines', moss: 'Moss'};
    const fresh = m => ({m, p: [], n: [], t: [], c: [], a: [], i: []});
    const put = (q, o, W, tint, tris) => {   // adds a mesh, or the listed triangles of it, moved to its place
      const g = o.geometry, m = o.material, mm = mats[q.m], P = g.attributes.position, G = g.attributes.normal, S = g.attributes.s, T = g.attributes.uv, C = m.vertexColors && g.attributes.color, ix = g.index, N = new THREE.Matrix3().getNormalMatrix(W), flip = W.determinant() < 0 !== (m.side === 1), own = new Map(), tx = m.map?.matrix;
      if (m.map?.matrixAutoUpdate) m.map.updateMatrix();
      const e = W.elements, high = Math.hypot(e[4], e[5], e[6]), beat = e[12] * 13.1 + e[13] * 7.7 + e[14] * 17.3, phase = beat / 2 / Math.PI - Math.floor(beat / 2 / Math.PI);   // a flame sways by its own height and beat
      const add = s => {
        if (own.has(s)) return own.get(s);
        const at = q.p.length / 3; own.set(s, at);
        if (o.isSkinnedMesh) { o.getVertexPosition(s, v); n.fromBufferAttribute(G, s); w.fromBufferAttribute(P, s).addScaledVector(n, 1e-3 / W.getMaxScaleOnAxis()); o.applyBoneTransform(s, w); v.applyMatrix4(W); w.applyMatrix4(W); n.copy(w).sub(v).normalize(); }
        else { v.fromBufferAttribute(P, s).applyMatrix4(W); if (G) n.fromBufferAttribute(G, s).applyMatrix3(N).normalize(); else n.set(0, 1, 0); }
        q.p.push(v.x, v.y, v.z); q.n.push(n.x, n.y, n.z);
        let x = T ? T.getX(s) : 0, y = T ? T.getY(s) : 0; if (mm.kind === 'oculus') { x = P.getX(s); y = P.getY(s); } if (S) x = S.getX(s); if (tx) { const e = tx.elements; [x, y] = [e[0] * x + e[3] * y + e[6], e[1] * x + e[4] * y + e[7]]; }
        if (mm.flame) { x = P.getY(s); y = high; }
        q.t.push(x, y); q.a.push(mm.flame ? phase : 1); for (let c = 0; c < 3; c++) q.c.push((C ? C.getComponent(s, c) : 1) * tint[c]);
        return at;
      };
      const all = (ix || P).count / 3;
      for (let k = 0; k < (tris ? tris.length : all); k++) { const f = (tris ? tris[k] : k) * 3, [a, b, c] = [0, 1, 2].map(j => add(ix ? ix.getX(f + j) : f + j)); q.i.push(a, ...(flip ? [b, c] : [c, b])); }   // Godot's front is clockwise
    };
    const cellOf = (x, z) => [Math.floor((x + 64) / CELL), Math.floor((z + 96) / CELL)];
    // which room a place belongs to; outdoors, which square of the grounds
    const roomAt = (x, y, z, den) => {
      if (den) return 'Lower level';
      if (z >= 8.5 && z < 11.8 && x > .2 && x < 7.3 && y > (Math.abs(x - 3.6) > 1.1 ? -.35 : z < 10.93 ? .57 : 1.425) && y < Math.max(3.2, z < 10.8 ? 4.45 - .417 * Math.abs(x - 3.6) : 0)) return 'Private show room';   // its back room, over the stairs and the hallway
      if (y > -1.6 && y < 3.2) for (const r of ROOMS) if (r.raw && r.r.some(([a, b, c, d]) => x > a && x < b && z > c && z < d)) return r.name;
      let best = null; if (y < 9) for (const r of ROOMS) for (const [a, b, c, d] of r.r) { const e = Math.max(a - x, x - b, c - z, z - d); if (e < (r.off ? .8 : .45) && (!best || e < best[0])) best = [e, r.name]; }
      return best ? best[1] : '';
    };
    const thing = id => { let q = things.get(id); if (!q) things.set(id, q = []); return q; };
    const builds = (id, o, W, tint, tris, x, y, z, den) => {
      const roof = o.material === E.roofM, r = roof ? 'Roof' : roomAt(x, y, z, den), key = r && !roof ? r : (roof ? 'Roof ' : 'Grounds ') + cellOf(x, z).join(' '); let q = house.get(key); if (!q) house.set(key, q = {name: key, den, parts: new Map()});
      if (!q.parts.has(id)) q.parts.set(id, fresh(id)); put(q.parts.get(id), o, W, tint, tris);
    };
    let air = 0;
    scene.traverse(o => {
      if (o.isPoints) { const u = o.material.uniforms, k = u.lampK ? 'steam' : u.dayK ? 'leaves' : u.px ? null : o.material.vertexShader.includes('*1.6;') ? 'mist' : 'fog', P = o.geometry.attributes.position, s = o.geometry.attributes.s; if (k) points[k] = Array.from({length: P.count}, (_, i) => [P.getX(i), P.getY(i), P.getZ(i), s.getX(i)]); return; }
      if (!o.isMesh || o.material === E.pond.material || o === E.pool || o === E.mirrorWall || o.layers.mask === 2) return;
      for (let p = o; p; p = p.parent) if (!p.visible) return;
      const g = o.geometry, m = o.material, id = material(m); if (id < 0) return;
      const den = !!o.userData.den, ix = g.index, P = g.attributes.position, special = !/lit|glow/.test(mats[id].kind);
      if (o.isInstancedMesh) {
        const set = (o.userData.set || '').replace(/^(den|show):/, ''), title = g.userData.shape || set;
        for (let k = 0; k < o.count; k++) {
          const W = new THREE.Matrix4(); o.getMatrixAt(k, W); W.premultiply(o.matrixWorld);
          const tint = o.instanceColor ? [0, 1, 2].map(i => o.instanceColor.array[k * 3 + i]) : [1, 1, 1], oid = o.userData.oids?.[k] ?? -1, x = W.elements[12], y = W.elements[13], z = W.elements[14];
          if (oid >= 0) thing(oid).push({o, m: id, W, tint, title});
          else if (CROWD.test(set) || /sorrel/.test(title)) { const c = cellOf(x, z).join('_'), name = NAMES[set] || (/sorrel/.test(title) ? 'Wood sorrel' : 'Woods beyond the wall'), key = `${name}@${c}`; if (!crowds.has(key)) crowds.set(key, {name, title: key, l: []}); crowds.get(key).l.push({o, m: id, W, tint, title}); }
          else builds(id, o, W, tint, undefined, x, y, z, den);
        }
        return;
      }
      if (o.isSkinnedMesh) { let q = E.OBS.find(q => q.name === 'Bowing figure'); if (!q) E.OBS.push(q = {id: E.OBS.length, name: 'Bowing figure', den: false}); thing(q.id).push({o, m: id, W: o.matrixWorld, tint: [1, 1, 1], mesh: true}); return; }
      if (o.userData.oid !== undefined) return void thing(o.userData.oid).push({o, m: id, W: o.matrixWorld, tint: [1, 1, 1], mesh: true});
      if (special) { const q = {id: E.OBS.length, name: {haze: 'Mist', falls: 'Waterfall', hills: 'Distant hills', curtain: 'Mist in the woods', oculus: 'Oculus'}[mats[id].kind] || mats[id].kind, den, air: true}; E.OBS.push(q); air++; thing(q.id).push({o, m: id, W: o.matrixWorld, tint: [1, 1, 1], mesh: true}); return; }
      const O = g.attributes.oid, count = (ix || P).count / 3, mine = new Map(), rest = new Map();
      for (let k = 0; k < count; k++) {
        const a = ix ? ix.getX(k * 3) : k * 3, own = O ? O.getX(a) : -1;
        if (own >= 0) { if (!mine.has(own)) mine.set(own, []); mine.get(own).push(k); continue; }
        v.set(0, 0, 0); for (let j = 0; j < 3; j++) v.add(w.fromBufferAttribute(P, ix ? ix.getX(k * 3 + j) : k * 3 + j)); v.divideScalar(3).applyMatrix4(o.matrixWorld);
        const c = (m === E.roofM ? 'r' : roomAt(v.x, v.y, v.z, den)) + cellOf(v.x, v.z); if (!rest.has(c)) rest.set(c, [v.x, v.y, v.z, []]); rest.get(c)[3].push(k);
      }
      for (const [own, l] of mine) thing(own).push({o, m: id, W: o.matrixWorld, tint: [1, 1, 1], tris: l, mesh: true});
      for (const [x, y, z, l] of rest.values()) builds(id, o, o.matrixWorld, [1, 1, 1], l, x, y, z, den);
    });

    /* shapes: what a thing looks like, round its own middle; things alike share one. nodes: which shape stands where */
    const shapes = [], nodes = [], alike = new Map(), taken = new Map(), round2 = (x, k = 20) => Math.round(x * k) / k, ident = new THREE.Matrix4();
    const title = s => { const k = s.toLowerCase().replace(/[^a-z0-9@]+/g, '_'), n = (taken.get(k) || 0) + 1; taken.set(k, n); return n > 1 ? `${k}~${n}` : k; };   // the same in both versions, as long as both draw the same things in the same order
    const tintOf = l => [0, 1, 2].map(i => Math.max(...l.map(t => t[i]))), share = (t, top) => { const k = Math.max(...top); return t.map(x => x / k); };
    const pieces = new Map(), swarm = (l, move) => {   // many of the same: each piece is kept once, whoever uses it
      const by = new Map(); for (const q of l) { const key = q.o.geometry.uuid + '|' + q.m; if (!by.has(key)) by.set(key, []); by.get(key).push(q); if (!pieces.has(key)) pieces.set(key, {o: q.o, m: q.m, k: 0, title: title('piece ' + q.title)}); const p = pieces.get(key); p.k = Math.max(p.k, ...q.tint); }
      return [...by].map(([key, l]) => ({of: pieces.get(key), l: l.map(q => ({W: q.W.clone().premultiply(move), t: q.tint}))}));
    };
    const back = (x, y, z) => new THREE.Matrix4().makeTranslation(-x, -y, -z), seen = {};
    for (const [id, parts] of [...things].sort((a, b) => a[0] - b[0])) {
      const ob = E.OBS[id], first = parts[0].W.elements, node = {name: ob.name, den: ob.den, air: ob.air, id};
      const lone = !parts.some(p => p.mesh || mats[p.m].flame || mats[p.m].book) && parts.every(p => p.W.elements.every((x, i) => Math.abs(x - first[i]) < 1e-5));
      if (lone) {
        const key = parts.map(p => p.o.geometry.uuid + '|' + p.m).sort().join(); let a = alike.get(key); if (!a) alike.set(key, a = {title: parts[0].title, parts: parts.map(p => ({o: p.o, m: p.m, t: []})), nodes: []});
        parts.forEach(p => a.parts.find(q => q.m === p.m && q.o.geometry === p.o.geometry).t.push(p.tint)); a.nodes.push(node); node.W = parts[0].W;
      } else {
        const box = new THREE.Box3(), qs = new Map(), books = parts.filter(p => mats[p.m].book);
        for (const p of parts) if (!mats[p.m].book) { if (!qs.has(p.m)) qs.set(p.m, fresh(p.m)); put(qs.get(p.m), p.o, p.W, p.tint, p.tris); }
        for (const q of qs.values()) for (let i = 0; i < q.p.length; i += 3) box.expandByPoint(v.set(q.p[i], q.p[i + 1], q.p[i + 2]));
        for (const p of books) box.expandByPoint(v.setFromMatrixPosition(p.W));
        const name = title(ob.name), first = FIRST[name]?.at, far = box.max.x - box.min.x > 60, x = first ? first[0] : ob.air && far ? 0 : ob.at ? round2(ob.at[0]) : round2((box.min.x + box.max.x) / 2), z = first ? first[2] : ob.air && far ? 0 : ob.at && Math.abs(ob.at[1] - (box.min.z + box.max.z) / 2) < 1.2 ? round2(ob.at[1]) : round2((box.min.z + box.max.z) / 2), y = first ? first[1] : ob.air && far ? 0 : round2(box.min.y, 100);
        for (const q of qs.values()) for (let i = 0; i < q.p.length; i += 3) { q.p[i] -= x; q.p[i + 1] -= y; q.p[i + 2] -= z; }
        const s = {title: name, s: [...qs.values()]}; if (books.length) s.crowds = swarm(books, back(x, y, z)); shapes.push(s);
        s.at = [x, y, z]; Object.assign(node, {shape: s.title, W: new THREE.Matrix4().makeTranslation(x, y, z)});
      }
      nodes.push(node);
    }
    for (const a of alike.values()) {   // where the tints differ, the thing has its own; a second part that differs too gets the mean
      const wide = a.parts.map(p => Math.max(...[0, 1, 2].map(i => Math.max(...p.t.map(t => t[i])) - Math.min(...p.t.map(t => t[i]))))), k = wide.indexOf(Math.max(...wide)), vary = wide[k] > 1e-3 ? k : -1;
      const s = {title: title(a.title), s: [], tint: vary};
      a.parts.forEach((p, i) => { const q = fresh(p.m), top = tintOf(p.t), m = Math.max(...top); put(q, p.o, ident, i === vary ? [m, m, m] : [0, 1, 2].map(c => p.t.reduce((s, t) => s + t[c], 0) / p.t.length)); s.s.push(q); if (i === vary) a.nodes.forEach((n, j) => { n.tint = share(p.t[j], top); }); });
      a.nodes.forEach(n => { n.shape = s.title; }); shapes.push(s);
    }
    for (const c of crowds.values()) {
      const [x, z] = c.title.split('@')[1].split('_').map((k, i) => (+k + .5) * CELL - [64, 96][i]), s = {title: title(c.title), s: [], crowds: swarm(c.l, back(x, 0, z))};
      shapes.push(s); nodes.push({name: c.name, shape: s.title, crowd: true, W: new THREE.Matrix4().makeTranslation(x, 0, z)});
    }
    for (const h of house.values()) { const s = {title: title('building ' + h.name), s: [...h.parts.values()]}; shapes.push(s); nodes.push({name: h.name, shape: s.title, house: true, den: h.den, W: ident.clone()}); }

    for (const p of pieces.values()) { const q = fresh(p.m); put(q, p.o, ident, [p.k, p.k, p.k]); shapes.push({title: p.title, s: [q]}); }

    // colours are kept as square roots of a share of the material's brightest, so none is above 1
    const all = shapes.flatMap(s => s.s);
    for (const q of all) for (const x of q.c) if (x > mats[q.m].peak) mats[q.m].peak = x;

    /* world.bin: 4-byte numbers, rounded a little so that they pack well */
    const parts = []; let at = 0; const push = a => { const l = a.length; parts.push(a); at += l; return [(at - l) * 4, l * 4]; }, round = (a, k) => Float32Array.from(a, x => Math.round(x * k) / k);
    let tris = 0, drawn = 0; const root = x => Math.round(255 * Math.sqrt(Math.max(0, x))) / 255;
    const store = q => { const peak = mats[q.m].peak, n = q.p.length / 3, c = new Float32Array(n * 4); for (let i = 0; i < n; i++) { for (let k = 0; k < 3; k++) c[i * 4 + k] = root(q.c[i * 3 + k] / peak); c[i * 4 + 3] = Math.round(q.a[i] * 255) / 255; } tris += q.i.length / 3; return {m: q.m, v: push(round(q.p, 2048)), n: push(round(q.n, 128)), t: push(round(q.t, 4096)), c: push(c), i: push(Int32Array.from(q.i))}; };
    const out = {}, size = {}, count = new Map(); for (const n of nodes) count.set(n.shape, (count.get(n.shape) || 0) + 1);
    for (const s of shapes) {
      const e = out[s.title] = {s: s.s.map(store)}; size[s.title] = s.s.reduce((k, q) => k + q.i.length / 3, 0); if (s.tint >= 0) e.tint = s.tint; if (s.at) e.at = s.at; if (count.get(s.title) > 11 && s.s.length === 1 && !s.crowds) e.many = true;
      if (s.crowds) e.crowds = s.crowds.map(({of, l}) => { const b = new Float32Array(l.length * 16); l.forEach(({W, t}, i) => { const e = W.elements; b.set([e[0], e[4], e[8], e[12], e[1], e[5], e[9], e[13], e[2], e[6], e[10], e[14], ...t.map(x => root(x / of.k)), 1], i * 16); }); return {of: of.title, count: l.length, b: push(b)}; });
    }
    for (const n of nodes) drawn += size[n.shape] + (out[n.shape].crowds || []).reduce((k, c) => k + c.count * size[c.of], 0);

    const placed = ROOMS.map(r => { estate.place(r); return [me.x, me.y, me.z, me.yaw, me.pitch]; });   // while the furniture still stands in the way

    /* what goes with a thing: the ground it takes up, places to sit, its light */
    { const bounds = new Map(shapes.map(s => { const b = new THREE.Box3(); for (const q of s.s) for (let i = 0; i < q.p.length; i += 3) b.expandByPoint(v.set(q.p[i], q.p[i + 1], q.p[i + 2])); return [s.title, b]; })), byId = new Map(nodes.filter(n => n.id !== undefined && !n.air).map(n => [n.id, n])), light = new Set(shapes.filter(s => s.s.some(q => mats[q.m].kind === 'glow')).map(s => s.title));
      for (const n of byId.values()) { n.box = bounds.get(n.shape).clone().applyMatrix4(n.W); n.back = n.W.clone().invert(); n.blocks = []; n.seats = []; n.lamps = []; n.at = [n.W.elements[12], n.W.elements[14]]; }
      const list = [...byId.values()].filter(n => !n.box.isEmpty()), loc = (n, x, y, z) => v.set(x, y, z).applyMatrix4(n.back).toArray().map(q => +q.toFixed(3));
      const pick = f => { let best = null, k = 1e-6; for (const n of list) { const q = f(n); if (q > k) { k = q; best = n; } } return best; };
      for (const s of E.solids) {
        if (s.wall) continue; let n = byId.get(s.oid);
        if (!n) { const cx = (s.x0 + s.x1) / 2, cz = (s.z0 + s.z1) / 2, a = (s.x1 - s.x0) * (s.z1 - s.z0);
          n = pick(n => { if (n.den || n.box.max.y - n.box.min.y < .2) return 0; if (Math.hypot(n.at[0] - cx, n.at[1] - cz) < .12 && /Oak|Yew|Pine|oak|Hawthorn|Rock/.test(n.name)) return 9; const w = Math.min(n.box.max.x, s.x1) - Math.max(n.box.min.x, s.x0), d = Math.min(n.box.max.z, s.z1) - Math.max(n.box.min.z, s.z0), both = Math.max(0, w) * Math.max(0, d), b = (n.box.max.x - n.box.min.x) * (n.box.max.z - n.box.min.z); const q = both / (a + b - both); return q > .3 ? q : 0; }); }
        if (n) { s.oid = n.id; for (const [x, z] of [[s.x0, s.z0], [s.x1, s.z0], [s.x1, s.z1], [s.x0, s.z1]]) { const q = loc(n, x, n.W.elements[13], z); n.blocks.push([q[0], q[2]]); } } else s.oid = -1;
      }
      const near = (n, x, y, z, m) => x > n.box.min.x - m && x < n.box.max.x + m && z > n.box.min.z - m && z < n.box.max.z + m && y > n.box.min.y - .15 && y < n.box.max.y + .2;
      SEATS.forEach((s, i) => { const n = pick(n => !/Rug|plant|Stage$|lamp|Bookcase|Book|Curtain|lantern|Fern|table/.test(n.name) && near(n, s.x, s.y, s.z, .08) ? 1 + 1 / (1 + (n.box.max.x - n.box.min.x) * (n.box.max.z - n.box.min.z)) + (n.box.max.y - n.box.min.y > .3 ? 1 : 0) : 0); if (n) { n.seats.push(loc(n, s.x, s.y, s.z), loc(n, ...s.to)); s.oid = n.id; } });
      [...E.lamps.filter(l => !l.late), ...E.denLamps, ...E.lamps.filter(l => l.late)].forEach((l, i) => { const n = byId.get(l.oid) || pick(n => { if (!light.has(n.shape)) return 0; const d = n.box.distanceToPoint(v.set(l.x, l.y, l.z)); return d < .75 ? 1 / (1 + d) : 0; }); if (n) { n.lamps.push([i, loc(n, l.x, l.y, l.z)]); l.oid = n.id; } else l.oid = -1; });
      for (const l of [E.solids, ...Object.values(E.near)]) for (let i = l.length; i--;) if (l[i].oid >= 0) l.splice(i, 1);   // from here on one can walk where they stand: the game takes that ground away again
      for (const n of nodes) { const b = n.box; n.room = n.house || n.crowd || n.air ? '' : roomAt((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, (b.min.z + b.max.z) / 2, n.den); n.W = n.W.elements.slice(); n.top = b?.max.y; delete n.box; delete n.back; delete n.at; }
    }

    /* where one can walk from the rooms, by the page's own rules. Floors above one another go to layers */
    const S = .1, x0 = -30, z0 = -43, nx = 712, nz = 590, NONE = -32768, layers = [], todo = [];
    const visit = (i, j, y) => { const h = Math.round(y * 1000), k = j * nx + i; for (const l of layers) { if (l[k] === NONE) { l[k] = h; todo.push([i, j, y]); return; } if (Math.abs(l[k] - h) < 60) return; } if (layers.length > 5) throw Error('too many floors'); layers.push(new Int16Array(nx * nz).fill(NONE)); layers.at(-1)[k] = h; todo.push([i, j, y]); };
    const rooms = ROOMS.map((r, n) => {
      const at = placed[n], [mx, my, mz] = at, i = Math.round((mx - x0) / S), j = Math.round((mz - z0) / S);
      let best = null; for (let a = -4; a < 5; a++) for (let b = -4; b < 5; b++) { const x = x0 + (i + a) * S, z = z0 + (j + b) * S; estate.setY(my); if (estate.free(x, z) && Math.abs(estate.floorY(x, z) - my) < .3 && (!best || Math.hypot(a, b) < best[0])) best = [Math.hypot(a, b), i + a, j + b, estate.floorY(x, z)]; }
      if (!best) throw Error('nowhere to stand in ' + r.id); visit(best[1], best[2], best[3]);
      return {id: r.id, n: r.n, name: r.name, off: !!r.off, raw: !!r.raw, rects: r.r, at};
    });
    while (todo.length) { const [i, j, y] = todo.pop(); for (const [d, e] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const I = i + d, J = j + e; if (I < 0 || J < 0 || I >= nx || J >= nz) continue; const x = x0 + I * S, z = z0 + J * S; estate.setY(y); if (!estate.free(x, z)) continue; const Y = estate.floorY(x, z); if (Math.abs(Y - y) < .9) visit(I, J, Y); } }
    const bytes = u8 => { const a = new Uint8Array(Math.ceil(u8.byteLength / 4) * 4); a.set(new Uint8Array(u8.buffer, u8.byteOffset, u8.byteLength)); return push(new Int32Array(a.buffer)); };
    const walk = {w: nx, h: nz, cell: S, x: x0, z: z0, layers: layers.map(bytes), open: layers.map(l => l.reduce((s, h) => s + (h !== NONE), 0))};
    const bake = {w: E.GX, h: E.GZ, cell: E.CS, x: E.BX, z: E.BZ, rgba: bytes(new Uint8Array(E.bakeData.buffer)), solid: bytes(E.solidG)};

    /* light, by time of day and weather */
    const light = {}, k3 = (c, s = 1) => c.toArray().map(x => +(x * s).toFixed(5)), U = E.U;
    for (const wx in E.WX) for (const t in E.TIMES) {
      estate.setWeather(wx); estate.setTime(t); const W = E.WX[wx];
      light[wx + ' ' + t] = {sky: k3(E.hemi.color, E.hemi.intensity), ground: k3(E.hemi.groundColor, E.hemi.intensity), sun: k3(E.sun.color, E.TIMES[t].sun * W.sun), sun_disc: k3(E.sky.sunC.value), lamp: k3(U.lamp.value), day_in: U.dayIn.value, zenith: k3(E.sky.top.value), horizon: k3(E.sky.hor.value), far: k3(E.far.value), night: E.sky.night.value,
        fog: W.fog, exposure: estate.renderer.toneMappingExposure, lamp_k: E.TIMES[t].lamp, day_k: +(E.TIMES[t].hemi / 2.05).toFixed(4), sky_k: U.skyK.value, wet: U.wet.value, ripples: U.rain.value, rain: W.rain, volume: W.vol, len: W.len || .3, fall: W.fall || 1, alpha: W.a || 0, wind: W.wind || 0};
    }
    estate.setWeather('off'); for (const t in E.TIMES) { estate.setTime(t); for (const [m, id] of byMat) if (id >= 0) { const q = mats[id]; if (q.kind === 'glow') (q.at ||= {})[t] = k3(m.color); if (q.kind === 'lit') { q.color = k3(m.color); (q.shine ||= {})[t] = k3(m.emissive, m.emissiveIntensity); } } }

    /* the photographed overcast sky, as brightness only: the time of day colours it */
    { const i = E.skyT.value.image, W = i.width, H = i.height, d = new Uint8ClampedArray(W * H * 4), half = THREE.DataUtils.fromHalfFloat; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const f = (y * W + x) * 4, a = i.data, g = q => a instanceof Uint16Array ? half(a[q]) : a[q], l = (g(f) * .2126 + g(f + 1) * .7152 + g(f + 2) * .0722) * .83, r = E.skyT.value.flipY ? y : y, o = (r * W + x) * 4; d[o] = d[o + 1] = d[o + 2] = 255 * Math.sqrt(Math.min(1, l / 2)); d[o + 3] = 255; }
      const id = byImage.size; byImage.set('sky', id); sends.push(fetch(`/save/pic?id=${id}&w=${W}&h=${H}`, {method: 'POST', body: new Blob([d])})); }
    const body = new Uint8Array(at * 4); { let o = 0; for (const a of parts) { body.set(new Uint8Array(a.buffer, a.byteOffset, a.byteLength), o); o += a.byteLength; } }
    await Promise.all([...sends, fetch('/save/world', {method: 'POST', body: new Blob([body])})]);
    const put3 = (o, turn) => ({at: o.position.toArray(), turn}), waters = []; scene.traverse(o => { if (o.isMesh && o.material === E.pond.material) waters.push({at: o.position.toArray(), size: o === E.pond ? [8.2, 4.9] : [.84, .84]}); });
    return {size: body.length, sky: byImage.get('sky'), sky_flip: E.skyT.value.flipY, mats, shapes: out, nodes, points, walk, bake, light, rooms, waters, pool: {...put3(E.pool), size: [8.42, 8.6]}, mirror: {...put3(E.mirrorWall), size: [4.1, 2.62]},
      seats: SEATS.filter(s => s.oid === undefined).map(s => ({at: [s.x, s.y, s.z], to: s.to, den: !!s.den})), lamps: [...E.lamps.filter(l => !l.late).map(l => [l, false]), ...E.denLamps.map(l => [l, true]), ...E.lamps.filter(l => l.late).map(l => [l, false])].map(([l, den]) => ({at: [l.x, l.y, l.z], i: l.i, c: k3(new THREE.Color(l.c || 0xffbd84)), fire: !!l.fire, den, cell: l.cell ?? -1, own: l.oid >= 0})),
      sun_dir: E.sky.dir.value.toArray(), shrine: [E.SHR[0], E.SHR[2], E.SHR[1]], hall: E.DC, water: E.WL, stats: {tris, drawn, shapes: shapes.length, nodes: nodes.length, air, skipped: Object.keys(skipped)}};
  }, Object.fromEntries(Object.entries(first).map(([k, q]) => [k, {at: q.at}])));
  await browser.close(); server.close();

  const files = []; fs.mkdirSync(path.join(OUT, 'tex'), {recursive: true}); const keep = new Set();
  for (const [id, file, bytes] of await Promise.all(pictures)) { files[id] = file; keep.add(file); const to = path.join(OUT, 'tex', file); if (!fs.existsSync(to)) fs.writeFileSync(to, bytes); }
  for (const f of fs.readdirSync(path.join(OUT, 'tex'))) if (/\.(jpg|png)$/.test(f) && !keep.has(f)) fs.rmSync(path.join(OUT, 'tex', f));
  for (const m of data.mats) for (const k of ['map', 'normal', 'emissiveMap']) if (k in m) m[k] = m[k] < 0 ? '' : files[m[k]];
  data.sky = files[data.sky];
  for (const k in first) if (!(k in data.shapes)) { const like = k.replace(/\d+$/, n => n % 4); if (!(like in data.shapes)) throw Error('the phone has no ' + k); data.shapes[k] = {like}; }
  if (data.mats.some(m => m.bump === null)) throw Error('a bump picture of its own is not exported yet');
  const bin = zlib.gzipSync(saved.get('/save/world'), {level: 9}); if (saved.get('/save/world').length !== data.size) throw Error('world.bin was cut short');
  fs.writeFileSync(path.join(OUT, 'world.bin'), bin);
  const {stats, nodes} = data; delete data.stats; delete data.nodes; fs.writeFileSync(path.join(os.tmpdir(), `estate_things_${PC ? 'pc' : 'phone'}.json`), JSON.stringify(nodes)); fs.writeFileSync(path.join(OUT, 'estate.json'), JSON.stringify(data));
  const kinds = {}; for (const m of data.mats) kinds[m.kind] = (kinds[m.kind] || 0) + 1;
  console.log({...stats, materials: kinds, textures: keep.size, floors: data.walk.open, rawMB: +(data.size / 1e6).toFixed(1), binMB: +(bin.length / 1e6).toFixed(1)});
})().catch(e => { console.error(e); process.exit(1); });
