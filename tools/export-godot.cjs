/* Exports a part of the estate from index.html for the Godot project: geometry, textures, light map and walking grid.
     node tools/export-godot.cjs            (needs playwright, sharp, @gltf-transform/core and three@0.170.0 in NODE_PATH or beside it)
   Writes godot/estate/: bathhouse.glb (geometry only, one node per material and 16 m block, named m<material>_<block>),
   estate.json (materials, light, walking grid) and tex/. */
const fs = require('fs'), path = require('path'), http = require('http'), {chromium} = require('playwright'), sharp = require('sharp');
const ROOT = path.join(__dirname, '..'), OUT = path.join(ROOT, 'godot/estate'), THREE_DIR = process.env.THREE_DIR || path.dirname(require.resolve('three/package.json')), PORT = 9555;
const PART = {box: [-31, 24, -50, .7], also: [[-5.7, .3, .6, 13.2]], shell: [[-18.2, 7.5, .6, 13.2]], low: -3, top: 40, trees: [-24, 16, -44, .7], walk: [-10, 9.6, -40, -.2], start: 'bathhouse',
  // shell: walls and floors only, seen through the arches
  // leave: furniture of the rooms next door, which cannot be seen from there
  leave: [[-18, -10, -12.7, .7], [9.8, 18, -10.2, .7]]};

(async () => {
  const types = {'.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json'};
  const server = http.createServer((q, s) => { const u = q.url.split('?')[0]; fs.readFile(path.join(ROOT, u === '/' ? 'index.html' : u), (e, b) => { s.writeHead(e ? 404 : 200, {'content-type': types[path.extname(u) || '.html'] || 'application/octet-stream'}); s.end(b); }); }).listen(PORT);
  const browser = await chromium.launch({args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader']});
  const page = await (await browser.newContext({viewport: {width: 640, height: 400}, isMobile: true, hasTouch: true, userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1'})).newPage();
  page.on('pageerror', e => { console.error(e.message); process.exit(1); });
  await page.addInitScript(() => { window.requestAnimationFrame = () => 0; });
  await page.route(/^https:/, r => { const m = r.request().url().match(/three@0.170.0\/(.*)/); return m ? r.fulfill({path: path.join(THREE_DIR, m[1]), contentType: 'text/javascript'}) : r.abort(); });
  // the light map is not reachable from outside, so hand it out as the page is served
  await page.route('http://localhost:' + PORT + '/', async r => { const b = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8'), mark = 'window.estate={'; if (b.split(mark).length !== 2) throw Error('no estate object'); r.fulfill({contentType: 'text/html', body: b.replace(mark, 'window.estateBake={GX,GZ,CS,BX,BZ,bakeData,U,sky,WL,SHR,pond,pool,steam};' + mark)}); });
  await page.goto('http://localhost:' + PORT + '/');
  await page.waitForFunction(() => window.modelsReady, null, {timeout: 90000}); await page.evaluate(() => window.modelsReady.then(() => 0));

  const data = await page.evaluate(PART => {
    const {scene, ROOMS} = estate, E = estateBake, inBox = (b, x, z) => x >= b[0] && x <= b[1] && z >= b[2] && z <= b[3];
    const V = scene.position.constructor, v = new V(), a = new V(), n = new V(), M4 = scene.matrixWorld.constructor, N3 = scene.normalMatrix.constructor, mats = [], byMat = new Map(), images = [], byImage = new Map(), groups = new Map(), skipped = {};
    estate.place(ROOMS.find(r => r.id === PART.start)); const start = {x: estate.me.x, y: estate.me.y, z: estate.me.z, yaw: estate.me.yaw, pitch: estate.me.pitch};
    scene.updateMatrixWorld(true);
    const image = (t, kind) => {
      if (!t?.image) return -1;
      const key = t.source.uuid + kind + t.flipY;
      if (!byImage.has(key)) {
        const i = t.image, c = document.createElement('canvas'), w = c.width = i.width, h = c.height = i.height, x = c.getContext('2d');
        if (i.data) { const d = x.createImageData(w, h); d.data.set(i.data); if (t.flipY) { const u = document.createElement('canvas'); u.width = w; u.height = h; u.getContext('2d').putImageData(d, 0, 0); x.translate(0, h); x.scale(1, -1); x.drawImage(u, 0, 0); } else x.putImageData(d, 0, 0); }
        else { if (t.flipY) { x.translate(0, h); x.scale(1, -1); } x.drawImage(i, 0, 0, w, h); }
        byImage.set(key, images.length); images.push({kind, url: c.toDataURL('image/png')});
      }
      return byImage.get(key);
    };
    const material = m => {
      if (!byMat.has(m)) {
        const lo = m.userData.lo || {}, u = m.uniforms;
        const kind = m.isMeshStandardMaterial ? 'lit' : m.isMeshBasicMaterial ? 'glow' : u?.o && u?.dayK && u?.lampK ? 'falls' : null;
        if (!kind) { byMat.set(m, -1); skipped[m.type + ' ' + (m.name || Object.keys(u || {}))] = 1; }
        else { byMat.set(m, mats.length); mats.push({kind, color: m.color?.toArray() || [1, 1, 1], map: image(m.map, 'c'), normal: kind === 'lit' ? image(m.normalMap, 'n') : -1, normalScale: m.normalScale?.x ?? 1, metal: m.metalness ?? 0, rough: m.roughness ?? 1, emissive: m.emissive ? m.emissive.clone().multiplyScalar(m.emissiveIntensity).toArray() : [0, 0, 0], emissiveMap: image(m.emissiveMap, 'c'), alpha: m.alphaTest || 0, blend: m.transparent ? (m.blending === 2 ? 'add' : 'mix') : '', opacity: m.opacity, double: m.side === 2, leaf: !!lo.leaf, sway: !!lo.sway, wet: !!lo.wet, moss: !!lo.moss, offset: u?.o?.value ?? 0, peak: 1}); }
      }
      return byMat.get(m);
    };
    scene.traverse(o => {
      if (!o.isMesh || o.isSkinnedMesh || o === E.pool || o === E.pond) return;
      for (let p = o; p; p = p.parent) if (!p.visible && !p.isMesh) return;
      const g = o.geometry, P = g.attributes.position, G = g.attributes.normal, T = g.attributes.uv, C = g.attributes.color, ix = g.index, m = [].concat(o.material)[0], count = ix ? ix.count : P.count;
      if (!P || !G) return;
      const id = material(m); if (id < 0) return;
      const mm = mats[id], mx = m.map && m.map.matrixAutoUpdate !== false ? (m.map.updateMatrix(), m.map.matrix) : m.map?.matrix, inst = o.isInstancedMesh, W = new M4(), N = new N3();
      if (!g.boundingSphere) g.computeBoundingSphere();
      for (let k = 0; k < (inst ? o.count : 1); k++) {
        W.identity(); if (inst) o.getMatrixAt(k, W); W.premultiply(o.matrixWorld); N.getNormalMatrix(W);
        const flip = W.determinant() < 0;
        let box = PART.box;
        if (inst) { v.copy(g.boundingSphere.center).applyMatrix4(W); const wood = g.boundingSphere.radius * W.getMaxScaleOnAxis() > 1; if (!(inBox(wood ? PART.trees : box, v.x, v.z) || PART.also.some(b => inBox(b, v.x, v.z))) || v.y < PART.low || (v.y < 3.2 && PART.leave.some(b => inBox(b, v.x, v.z)))) continue; }
        const col = inst && o.instanceColor ? [o.instanceColor.getX(k), o.instanceColor.getY(k), o.instanceColor.getZ(k)] : [1, 1, 1], seen = new Map();
        for (let i = 0; i < count; i += 3) {
          const t = [0, 1, 2].map(j => ix ? ix.getX(i + j) : i + j), ps = t.map(q => a.clone().fromBufferAttribute(P, q).applyMatrix4(W));
          const cx = (ps[0].x + ps[1].x + ps[2].x) / 3, cy = (ps[0].y + ps[1].y + ps[2].y) / 3, cz = (ps[0].z + ps[1].z + ps[2].z) / 3;
          if (!inst && !((inBox(box, cx, cz) || PART.shell.some(b => inBox(b, cx, cz))) && Math.max(ps[0].y, ps[1].y, ps[2].y) > PART.low && cy < PART.top)) continue;
          // what reaches below the pool is kept apart: the mirror picture has to leave it out
          const low = Math.min(ps[0].y, ps[1].y, ps[2].y) < E.WL - .001 && inBox([-12, 7, -17, 1], cx, cz), sx = inst ? v.x : cx, sz = inst ? v.z : cz, cell = Math.floor((sx + 48) / 16) * 100 + Math.floor((sz + 60) / 16), key = `m${id}_${cell}${low ? '_low' : ''}`;
          let q = groups.get(key); if (!q) groups.set(key, q = {p: [], n: [], t: [], c: [], i: []});
          let own = seen.get(q); if (!own) seen.set(q, own = new Map());
          const at = t.map((s, j) => {
            if (!own.has(s)) {
              own.set(s, q.p.length / 3); q.p.push(ps[j].x, ps[j].y, ps[j].z);
              n.fromBufferAttribute(G, s).applyMatrix3(N).normalize(); q.n.push(n.x, n.y, n.z);
              let x = T ? T.getX(s) : 0, y = T ? T.getY(s) : 0; if (mx) { const e = mx.elements; [x, y] = [e[0] * x + e[3] * y + e[6], e[1] * x + e[4] * y + e[7]]; } q.t.push(x, y);
              const rgb = [0, 1, 2].map(c => (C && m.vertexColors ? C.getComponent(s, c) : 1) * col[c]); q.c.push(...rgb); mm.peak = Math.max(mm.peak, ...rgb);
            }
            return own.get(s);
          });
          q.i.push(at[0], ...(flip ? [at[2], at[1]] : [at[1], at[2]]));
        }
      }
    });
    // where one can walk from the start, by the page's own rules
    const [x0, x1, z0, z1] = PART.walk, S = .1, nx = Math.round((x1 - x0) / S) + 1, nz = Math.round((z1 - z0) / S) + 1, H = new Int16Array(nx * nz).fill(-32768), cell = (x, z) => [Math.round((x - x0) / S), Math.round((z - z0) / S)], q = [[...cell(start.x, start.z), start.y]];
    H[q[0][1] * nx + q[0][0]] = Math.round(start.y * 1000);
    while (q.length) { const [i, j, y] = q.pop(); for (const [d, e] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const I = i + d, J = j + e; if (I < 0 || J < 0 || I >= nx || J >= nz || H[J * nx + I] !== -32768) continue; const x = x0 + I * S, z = z0 + J * S; estate.setY(y); if (!estate.free(x, z)) continue; const Y = estate.floorY(x, z); if (Math.abs(Y - y) > .5) continue; H[J * nx + I] = Math.round(Y * 1000); q.push([I, J, Y]); } }
    const b64 = u8 => { let s = ''; for (let i = 0; i < u8.length; i += 8192) s += String.fromCharCode(...u8.subarray(i, i + 8192)); return btoa(s); };
    const times = {}, lights = {}; scene.traverse(o => { if (o.isHemisphereLight) lights.hemi = o; if (o.isDirectionalLight) lights.sun = o; });
    for (const t of ['day', 'dusk', 'night']) { estate.setTime(t); const U = E.U, k = (c, s = 1) => c.toArray().map(x => x * s);
      times[t] = {sky: k(lights.hemi.color, lights.hemi.intensity), ground: k(lights.hemi.groundColor, lights.hemi.intensity), sun: k(lights.sun.color, lights.sun.intensity), lamp: k(U.lamp.value), day_in: U.dayIn.value, top: k(E.sky.top.value), hor: k(E.sky.hor.value), fog: [scene.fog.near, scene.fog.far], exposure: estate.renderer.toneMappingExposure, lamp_k: E.pool.material.uniforms.uLamp.value, day_k: {day: 1, dusk: 1.05 / 2.05, night: .42 / 2.05}[t]};
      for (const [m, id] of byMat) if (id >= 0) { const w = mats[id]; if (w.kind === 'glow') (w.at ||= {})[t] = m.color.toArray(); else if (w.kind === 'lit') (w.shine ||= {})[t] = m.emissive.clone().multiplyScalar(m.emissiveIntensity).toArray(); } }
    return {mats, images, start, times, skipped: Object.keys(skipped), sun_dir: E.sky.dir.value.toArray(), water: E.WL, shrine: E.SHR,
      pool: {at: E.pool.position.toArray(), size: [8.42, 8.6]}, pond: {at: E.pond.position.toArray(), size: E.pond.scale.toArray()},
      bake: {w: E.GX, h: E.GZ, cell: E.CS, x: E.BX, z: E.BZ, rgba: b64(new Uint8Array(E.bakeData.buffer))}, walk: {w: nx, h: nz, cell: S, x: x0, z: z0, mm: b64(new Uint8Array(H.buffer)), open: H.reduce((s, h) => s + (h !== -32768), 0)},
      groups: [...groups].map(([name, g]) => ({name, ...g}))};
  }, PART);
  await browser.close(); server.close();

  fs.rmSync(path.join(OUT, 'tex'), {recursive: true, force: true}); fs.mkdirSync(path.join(OUT, 'tex'), {recursive: true});
  const files = await Promise.all(data.images.map(async ({url}, i) => {
    const s = sharp(Buffer.from(url.split(',')[1], 'base64')), {isOpaque} = await s.stats(), name = `${String(i).padStart(2, '0')}.${isOpaque ? 'jpg' : 'png'}`;
    await (isOpaque ? s.removeAlpha().jpeg({quality: 88}) : s.png({compressionLevel: 9})).toFile(path.join(OUT, 'tex', name)); return name;
  }));
  for (const m of data.mats) for (const k of ['map', 'normal', 'emissiveMap']) m[k] = m[k] < 0 ? '' : files[m[k]];

  const {Document, NodeIO} = require('@gltf-transform/core'), doc = new Document(), buffer = doc.createBuffer(), scene = doc.createScene('bathhouse');
  let tris = 0;
  for (const g of data.groups) {
    const peak = data.mats[+g.name.match(/^m(\d+)/)[1]].peak, acc = (type, array) => doc.createAccessor().setType(type).setArray(array).setBuffer(buffer), n = g.p.length / 3, rgba = new Uint8Array(n * 4);
    // vertex colours are kept in 8 bits, as square roots so that the dark ones stay smooth; what goes beyond 1 is in the material's peak
    for (let i = 0; i < n; i++) { for (let c = 0; c < 3; c++) rgba[i * 4 + c] = Math.round(255 * Math.sqrt(Math.max(0, g.c[i * 3 + c]) / peak)); rgba[i * 4 + 3] = 255; }
    tris += g.i.length / 3;
    const prim = doc.createPrimitive().setAttribute('POSITION', acc('VEC3', new Float32Array(g.p))).setAttribute('NORMAL', acc('VEC3', new Float32Array(g.n))).setAttribute('TEXCOORD_0', acc('VEC2', new Float32Array(g.t))).setAttribute('COLOR_0', acc('VEC4', rgba).setNormalized(true)).setIndices(acc('SCALAR', n < 65535 ? new Uint16Array(g.i) : new Uint32Array(g.i)));
    scene.addChild(doc.createNode(g.name).setMesh(doc.createMesh(g.name).addPrimitive(prim)));
  }
  await new NodeIO().write(path.join(OUT, 'bathhouse.glb'), doc);
  const meshes = data.groups.length; delete data.groups; delete data.images;
  fs.writeFileSync(path.join(OUT, 'estate.json'), JSON.stringify(data));
  console.log({meshes, tris, materials: data.mats.length, textures: files.length, walkable: data.walk.open, skipped: data.skipped, glbMB: +(fs.statSync(path.join(OUT, 'bathhouse.glb')).size / 1e6).toFixed(1)});
})().catch(e => { console.error(e); process.exit(1); });
