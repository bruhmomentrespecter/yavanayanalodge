/* Exports the estate from index.html for the Godot project.
     node tools/export-godot.cjs [pc]       (needs playwright, sharp and three@0.170.0 in NODE_PATH, or THREE_DIR for the last)
   Without pc it takes the page's phone version and writes godot/estate/world/; with pc the full one, to godot/estate/world_pc/: estate.json (materials, light, rooms, seats and where each piece of geometry lies in world.bin),
   world.bin (gzip: geometry, light map, walking layers) and tex/. */
const fs = require('fs'), path = require('path'), http = require('http'), zlib = require('zlib'), crypto = require('crypto'), {chromium} = require('playwright'), sharp = require('sharp');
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
      const b = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8'), mark = 'window.estate={'; if (b.split(mark).length !== 2) throw Error('no estate object');
      s.writeHead(200, {'content-type': 'text/html'}); s.end(b.replace(mark, 'window.estateBake={THREE,GX,GZ,CS,BX,BZ,bakeData,solidG,U,sky,far,skyT,WL,SHR,DC,SP,STAGE,WELL,DZ,pond,pool,mirrorWall,neonB,neonV,flameM,WX,TIMES,lamps,denLamps,glow,hemi,sun,GAZ};' + mark)); return;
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

  const data = await page.evaluate(async () => {
    const {scene, ROOMS, SEATS, me} = estate, E = estateBake, {THREE} = E, CELL = 16;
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

    /* geometry: [vertices, normals, uvs, colours, indices], and instances where that is the smaller way to say it */
    const groups = new Map(), sets = new Map(), points = {};
    const group = (key, m, den) => { let q = groups.get(key); if (!q) groups.set(key, q = {m, den, p: [], n: [], t: [], c: [], i: []}); return q; };
    const put = (q, o, W, tint, tris) => {   // adds a mesh, or the listed triangles of it, moved to its place
      const g = o.geometry, m = o.material, mm = mats[q.m], P = g.attributes.position, G = g.attributes.normal, S = g.attributes.s, T = g.attributes.uv, C = m.vertexColors && g.attributes.color, ix = g.index, N = new THREE.Matrix3().getNormalMatrix(W), flip = W.determinant() < 0 !== (m.side === 1), own = new Map(), tx = m.map?.matrix;
      if (m.map?.matrixAutoUpdate) m.map.updateMatrix();
      const add = s => {
        if (own.has(s)) return own.get(s);
        const at = q.p.length / 3; own.set(s, at);
        if (o.isSkinnedMesh) { o.getVertexPosition(s, v); n.fromBufferAttribute(G, s); w.fromBufferAttribute(P, s).addScaledVector(n, 1e-3 / W.getMaxScaleOnAxis()); o.applyBoneTransform(s, w); v.applyMatrix4(W); w.applyMatrix4(W); n.copy(w).sub(v).normalize(); }
        else { v.fromBufferAttribute(P, s).applyMatrix4(W); if (G) n.fromBufferAttribute(G, s).applyMatrix3(N).normalize(); else n.set(0, 1, 0); }
        q.p.push(v.x, v.y, v.z); q.n.push(n.x, n.y, n.z);
        let x = T ? T.getX(s) : 0, y = T ? T.getY(s) : 0; if (mm.kind === 'oculus') { x = P.getX(s); y = P.getY(s); } if (S) x = S.getX(s); if (tx) { const e = tx.elements; [x, y] = [e[0] * x + e[3] * y + e[6], e[1] * x + e[4] * y + e[7]]; }
        q.t.push(x, y); for (let c = 0; c < 3; c++) q.c.push((C ? C.getComponent(s, c) : 1) * tint[c]);
        return at;
      };
      const all = (ix || P).count / 3;
      for (let k = 0; k < (tris ? tris.length : all); k++) { const f = (tris ? tris[k] : k) * 3, [a, b, c] = [0, 1, 2].map(j => add(ix ? ix.getX(f + j) : f + j)); q.i.push(a, ...(flip ? [b, c] : [c, b])); }   // Godot's front is clockwise
    };
    const cellOf = (x, z) => Math.floor((x + 64) / CELL) * 100 + Math.floor((z + 96) / CELL);
    scene.traverse(o => {
      if (o.isPoints) { const u = o.material.uniforms, k = u.lampK ? 'steam' : u.dayK ? 'leaves' : u.px ? null : o.material.vertexShader.includes('*1.6;') ? 'mist' : 'fog', P = o.geometry.attributes.position, s = o.geometry.attributes.s; if (k) points[k] = Array.from({length: P.count}, (_, i) => [P.getX(i), P.getY(i), P.getZ(i), s.getX(i)]); return; }
      if (!o.isMesh || o.material === E.pond.material || o === E.pool || o === E.mirrorWall || o.layers.mask === 2) return;
      for (let p = o; p; p = p.parent) if (!p.visible) return;
      const g = o.geometry, m = o.material, id = material(m); if (id < 0) return;
      const den = !!o.userData.den, ix = g.index, P = g.attributes.position, special = !/lit|glow/.test(mats[id].kind);
      if (o.isInstancedMesh) {
        const l = `${g.uuid}|${id}|${den}`; let s = sets.get(l); if (!s) sets.set(l, s = {o, id, den, cells: new Map()});
        for (let k = 0; k < o.count; k++) {
          const W = new THREE.Matrix4(); o.getMatrixAt(k, W); W.premultiply(o.matrixWorld);
          const c = cellOf(W.elements[12], W.elements[14]); if (!s.cells.has(c)) s.cells.set(c, []);
          s.cells.get(c).push([W, o.instanceColor ? [0, 1, 2].map(i => o.instanceColor.array[k * 3 + i]) : [1, 1, 1]]);
        }
        return;
      }
      if (special || o.isSkinnedMesh) { const q = group(`${id}|${o.uuid}`, id, den); q.figure = o.isSkinnedMesh; return put(q, o, o.matrixWorld, [1, 1, 1]); }
      const cells = new Map(), count = (ix || P).count / 3;
      for (let k = 0; k < count; k++) { v.set(0, 0, 0); for (let j = 0; j < 3; j++) v.add(w.fromBufferAttribute(P, ix ? ix.getX(k * 3 + j) : k * 3 + j)); v.divideScalar(3).applyMatrix4(o.matrixWorld); const c = cellOf(v.x, v.z); if (!cells.has(c)) cells.set(c, []); cells.get(c).push(k); }
      for (const [c, l] of cells) put(group(`${id}|${den}|${c}`, id, den), o, o.matrixWorld, [1, 1, 1], l);
    });
    const shapes = new Map(), many = [];
    for (const {o, id, den, cells} of sets.values()) for (const [c, l] of cells) {
      const tris = (o.geometry.index || o.geometry.attributes.position).count / 3;
      if (mats[id].book || mats[id].flame || (l.length > 3 && l.length * tris > 1500 && l.every(q => q[0].determinant() > 0))) {
        const key = o.geometry.uuid + '|' + id; if (!shapes.has(key)) { shapes.set(key, {m: id, den, only: true, p: [], n: [], t: [], c: [], i: []}); put(shapes.get(key), o, new THREE.Matrix4(), [1, 1, 1]); }
        many.push({shape: key, den, l});
      } else for (const [W, tint] of l) put(group(`${id}|${den}|${c}`, id, den), o, W, tint);
    }
    // vertex and instance colours are kept as square roots of a share of the material's brightest, so none is above 1
    const all = [...groups.values(), ...shapes.values()], tintPeak = {};
    for (const q of all) for (const x of q.c) if (x > mats[q.m].peak) mats[q.m].peak = x;
    for (const {shape, l} of many) { const m = shapes.get(shape).m; tintPeak[m] = Math.max(tintPeak[m] || 1, ...l.flatMap(q => q[1])); }
    for (const m in tintPeak) mats[m].tintPeak = tintPeak[m];

    /* world.bin: 4-byte numbers, rounded a little so that they pack well */
    const parts = []; let at = 0; const push = a => { const l = a.length; parts.push(a); at += l; return [(at - l) * 4, l * 4]; }, round = (a, k) => Float32Array.from(a, x => Math.round(x * k) / k);
    const pieces = [], number = new Map(); let tris = 0, drawn = 0;
    const store = q => { const peak = mats[q.m].peak * (q.only ? 1 : mats[q.m].tintPeak || 1), n = q.p.length / 3, c = new Float32Array(n * 4); for (let i = 0; i < n; i++) { for (let k = 0; k < 3; k++) c[i * 4 + k] = Math.round(255 * Math.sqrt(Math.max(0, q.c[i * 3 + k]) / peak)) / 256 * (256 / 255); c[i * 4 + 3] = 1; } tris += q.i.length / 3; return {m: q.m, den: q.den, ...q.figure && {figure: true}, v: push(round(q.p, 2048)), n: push(round(q.n, 128)), t: push(round(q.t, 4096)), c: push(c), i: push(Int32Array.from(q.i))}; };
    for (const [k, q] of shapes) { number.set(k, pieces.length); pieces.push({...store(q), only: true}); }
    for (const q of groups.values()) { pieces.push(store(q)); drawn += q.i.length / 3; }
    const crowds = many.map(({shape, den, l}) => {
      const q = shapes.get(shape), peak = mats[q.m].tintPeak, b = new Float32Array(l.length * 16); drawn += l.length * q.i.length / 3;
      l.forEach(([W, c], i) => { const e = W.elements; b.set([e[0], e[4], e[8], e[12], e[1], e[5], e[9], e[13], e[2], e[6], e[10], e[14], ...c.map(x => Math.sqrt(Math.max(0, x) / peak)), 1], i * 16); });
      return {piece: number.get(shape), m: q.m, den, count: l.length, b: push(b)};
    });

    /* where one can walk from the rooms, by the page's own rules. Floors above one another go to layers */
    const S = .1, x0 = -30, z0 = -43, nx = 712, nz = 590, NONE = -32768, layers = [], todo = [];
    const visit = (i, j, y) => { const h = Math.round(y * 1000), k = j * nx + i; for (const l of layers) { if (l[k] === NONE) { l[k] = h; todo.push([i, j, y]); return; } if (Math.abs(l[k] - h) < 60) return; } if (layers.length > 5) throw Error('too many floors'); layers.push(new Int16Array(nx * nz).fill(NONE)); layers.at(-1)[k] = h; todo.push([i, j, y]); };
    const rooms = ROOMS.map(r => {
      estate.place(r); const at = [me.x, me.y, me.z, me.yaw, me.pitch], i = Math.round((me.x - x0) / S), j = Math.round((me.z - z0) / S);
      let best = null; for (let a = -4; a < 5; a++) for (let b = -4; b < 5; b++) { const x = x0 + (i + a) * S, z = z0 + (j + b) * S; estate.setY(me.y); if (estate.free(x, z) && Math.abs(estate.floorY(x, z) - me.y) < .3 && (!best || Math.hypot(a, b) < best[0])) best = [Math.hypot(a, b), i + a, j + b, estate.floorY(x, z)]; }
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
    return {size: body.length, sky: byImage.get('sky'), sky_flip: E.skyT.value.flipY, mats, pieces, crowds, points, walk, bake, light, rooms, waters, pool: {...put3(E.pool), size: [8.42, 8.6]}, mirror: {...put3(E.mirrorWall), size: [4.1, 2.62]},
      seats: SEATS.map(s => ({at: [s.x, s.y, s.z], to: s.to, den: !!s.den})), lamps: [...E.lamps.map(l => [l, false]), ...E.denLamps.map(l => [l, true])].map(([l, den]) => ({at: [l.x, l.y, l.z], i: l.i, c: k3(new THREE.Color(l.c || 0xffbd84)), fire: !!l.fire, den, cell: l.cell ?? -1})),
      sun_dir: E.sky.dir.value.toArray(), shrine: [E.SHR[0], E.SHR[2], E.SHR[1]], hall: E.DC, water: E.WL, stats: {tris, drawn, pieces: pieces.length, crowds: crowds.length, skipped: Object.keys(skipped)}};
  });
  await browser.close(); server.close();

  const files = []; fs.mkdirSync(path.join(OUT, 'tex'), {recursive: true}); const keep = new Set();
  for (const [id, file, bytes] of await Promise.all(pictures)) { files[id] = file; keep.add(file); const to = path.join(OUT, 'tex', file); if (!fs.existsSync(to)) fs.writeFileSync(to, bytes); }
  for (const f of fs.readdirSync(path.join(OUT, 'tex'))) if (/\.(jpg|png)$/.test(f) && !keep.has(f)) fs.rmSync(path.join(OUT, 'tex', f));
  for (const m of data.mats) for (const k of ['map', 'normal', 'emissiveMap']) if (k in m) m[k] = m[k] < 0 ? '' : files[m[k]];
  data.sky = files[data.sky];
  if (data.mats.some(m => m.bump === null)) throw Error('a bump picture of its own is not exported yet');
  const bin = zlib.gzipSync(saved.get('/save/world'), {level: 9}); if (saved.get('/save/world').length !== data.size) throw Error('world.bin was cut short');
  fs.writeFileSync(path.join(OUT, 'world.bin'), bin);
  const {stats} = data; delete data.stats; fs.writeFileSync(path.join(OUT, 'estate.json'), JSON.stringify(data));
  const kinds = {}; for (const m of data.mats) kinds[m.kind] = (kinds[m.kind] || 0) + 1;
  console.log({...stats, materials: kinds, textures: keep.size, floors: data.walk.open, rawMB: +(data.size / 1e6).toFixed(1), binMB: +(bin.length / 1e6).toFixed(1)});
})().catch(e => { console.error(e); process.exit(1); });
