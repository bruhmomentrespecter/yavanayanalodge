/* Marks, in the page's own code as it is served to tools/export-godot.cjs, where one thing ends and the next begins: a chair, a lantern, a tree.
   begin(name) … end() encloses what belongs together. Whatever is drawn meanwhile carries the thing's number; the rest is the building itself.
   Inside another thing begin() is ignored, unless its second argument says that this one stands for itself. Nothing here uses the page's random numbers, so the picture stays the same. */
const swap = [], put = (a, b) => swap.push([a, b]), before = (a, s) => put(a, s + a), after = (a, s) => put(a, a + s);

after("let zone='',tag='';const REAL={};", `
const OBS=[],ST=[];let OB=null;
const make=(name,den,at)=>{const o={id:OBS.length,name,den,at};OBS.push(o);return o};
const begin=(name,own,at)=>{ST.push(!OB||own?(name?make(name,!!zone,at):null):OB);OB=ST[ST.length-1]},end=()=>{ST.pop();OB=ST.length?ST[ST.length-1]:null};
const obj=(name,f,own,at)=>{begin(name,own,at);try{return f()}finally{end()}},named=(name,den=false)=>(OBS.find(o=>o.name===name)||make(name,den)).id,oid=()=>OB?OB.id:-1;
const THINGS={commode:'Chest of drawers',teatable:'Tea table',armchair:'Armchair',bench:'Bench',bottles:'Bottle',teaset:'Tea set',vase:'Vase',brasspot:'Brass pot',bucket:'Bucket',hermaphroditus:'Sleeping figure',aphrodite:'Aphrodite',greek:'Greek statue',buddha:'Buddha',ottoman:'Pouf',rugrust:'Rug',rugteal:'Rug',daybed:'Daybed',roundtable:'Round table',sidetable:'Side table',velvetchair:'Velvet chair',barcabinet:'Cabinet',bed:'Bed',tablelamp:'Table lamp',chesterfield:'Chesterfield sofa',traytable:'Tray table',barstool:'Bar stool',oak1:'Oak',oak2:'Oak',plantA:'Potted plant',plantB:'Potted plant'};
const OWN=/^(vase|teaset|buddha|aphrodite|greek|hermaphroditus|roundtable)$/,SINGLE={rock:'Rock',rockS:'Stone',fern:'Fern',culm:'Bamboo',coupe:'Glass',tumbler:'Tumbler',icebucket:'Ice bucket'};
{const a=scene.add.bind(scene);scene.add=(...l)=>{for(const o of l)if(OB&&o.isMesh&&o.userData.oid===undefined)o.userData.oid=OB.id;return a(...l)}}`);

/* where things are drawn, their number is kept */
before("  const g=geo.index?geo.toNonIndexed():geo, b=buckets[zone+tag+key]??=", "  if(!OB&&geo.thing)return obj(geo.thing,()=>add(key,geo,m,col,uv));\n");
after("b.p.push(V.x,V.y,V.z);", "(b.o??=[]).push(oid());");
put("function inst(name,geo,mat,m,col){", "function inst(name,geo,mat,m,col){if(!OB&&SINGLE[name])return obj(SINGLE[name],()=>inst(name,geo,mat,m,col),false,[m.elements[12],m.elements[14]]);m.oid=oid();");
put("function prop(n,at,draw){const was=tag;", "function prop(n,at,draw){begin(THINGS[n]||n,OWN.test(n),[at[0][0],at[0][2]]);const was=tag;");
put("(REAL[n]??=[]).push({m:mat4(x,y,wz(x,z),0,ry,0,w,h,d),col,den:!!zone})}", "(REAL[n]??=[]).push({m:Object.assign(mat4(x,y,wz(x,z),0,ry,0,w,h,d),{oid:oid()}),col,den:!!zone});end()}");
put("(REAL.pillow??=[]).push(", "m.oid=oid();(REAL.pillow??=[]).push(");
put("solids.push({x0:Math.min", "solids.push({oid:oid(),x0:Math.min");
put(".push({x,y,z:wz(x,z),i,...o})", ".push({oid:oid(),x,y,z:wz(x,z),i,...o})");
put("denLamps.push({x,y,z,i,cell})", "denLamps.push({oid:oid(),x,y,z,i,cell})");
put("wax.m.push(m.clone().multiply(mat4(0,0,0,0,i*2.4,0)))", "wax.m.push(Object.assign(m.clone().multiply(mat4(0,0,0,0,i*2.4,0)),{oid:m.oid}))");
put("fl.m.push(mat4(e[12],e[13]+h*.42+.004,e[14],0,i,0,q))", "fl.m.push(Object.assign(mat4(e[12],e[13]+h*.42+.004,e[14],0,i,0,q),{oid:m.oid}))");
before("const dn=k.startsWith('den:'),m=new THREE.Mesh(g,M[", "g.setAttribute('oid',new THREE.Float32BufferAttribute(b.o,1));");
before("s.m.forEach((q,i)=>{m.setMatrixAt(i,q);", "m.userData.oids=s.m.map(q=>q.oid??-1);");
before("list.forEach((q,i)=>{m.setMatrixAt(i,q.m);", "m.userData.oids=list.map(q=>q.m.oid??-1);");
put("o.getMatrixAt(i,m);o.getColorAt(i,c);l.push(", "o.getMatrixAt(i,m);m.oid=o.userData.oids[i];o.getColorAt(i,c);l.push(");
after("const geos=main.map(shape);", "geos.forEach((g,i)=>{g.userData.shape=geos.length>1?a.n+'_'+i:a.n});");
put("const light=pickOf('s').length&&pickOf('s').map(shape);", "const light=pickOf('s').length&&pickOf('s').map(shape);if(light)light.forEach((g,i)=>{g.userData.shape=a.n+'_small_'+i});");
before("for(const g of [T.geometry,L.geometry])g.translate(", "T.geometry.userData.shape=L.geometry.userData.shape=n;");
put("const vase=(p)=>lathe(", "const vase=(p)=>Object.assign(lathe(");
put(".getPoints(26).map(v=>[Math.max(0,v.x),v.y]),26);", ".getPoints(26).map(v=>[Math.max(0,v.x),v.y]),26),{thing:'Vase'});");
put("g.visible=!wasHid;scene.add(g);done.push('nighthawks')", "g.visible=!wasHid;const pic=named('Nighthawks');g.traverse(o=>{o.userData.oid=pic});scene.add(g);done.push('nighthawks')");
put("f.rotation.y=-PI/2+a;f.renderOrder=2;scene.add(f)", "f.rotation.y=-PI/2+a;f.renderOrder=2;f.userData.oid=named('Fireplace');scene.add(f)");
put("m.position.set(STAGE[0],.3+h/2,STAGE[1]);m.renderOrder=2;scene.add(m)", "m.position.set(STAGE[0],.3+h/2,STAGE[1]);m.renderOrder=2;m.userData.oid=named('Stage');scene.add(m)");

put("try{partOut()}", "try{}");   // the page parts its plants into bunches, which this export does by thing instead

/* functions that make one thing each time; the place is where it stands, when the first two arguments say so */
const maker = (f, name, own = false, at = true) => put(`function ${f}(`, `function ${f}(...a){return obj(${name},()=>${f}_(...a),${own}${at ? ',[a[0],a[1]]' : ''})}function ${f}_(`);
const maker2 = (f, name, own = false, at = 'undefined', lead = 'const ') => put(`${lead}${f}=(`, `${lead}${f}=(...a)=>obj(${name},()=>${f}_(...a),${own},${at}),${f}_=(`);
maker('shoji', "a[5]<1.2?'Paper window':'Paper screen'"); maker('andon', "'Stone lamp'"); maker('ball', "'Hanging lantern'", true, false); maker('sconce', "'Wall candle'", true, false);
maker('planter', "'Potted plant'"); maker('cairn', "'Cairn'"); maker('mapleTree', "'Oak'"); maker('cloudPine', "'Yew'"); maker('toro', "'Stone lantern'");
maker('picture', "'Hanging scroll'", true, false); maker('framed', "'Framed picture'", true, false); maker('tokonoma', "'Alcove'"); maker('byobu', "'Folding screen'"); maker('shelves', "'Bookcase'", false, false);
maker('tableLamp', "'Table lamp'"); maker('mattress', "'Seat cushion'", false, false);
maker('soft', "Math.max(a[3],a[5])>.9&&a[4]<.1?'Rug':'Cushion'", false, false);
maker2('cup', "'Cup'"); maker2('drape', "'Curtain'"); maker2('swag', "'Velvet curtain'");   // lamps marked late in the page come last, so that the numbers of the others stay
 maker2('candle', "'Wall candle'"); maker2('pineAt', "a[3]?null:'Pine'", false, '[a[0],a[1]]', '  const '); maker2('highAt', "a[3]?null:'Tall oak'", false, '[a[0],a[1]]', '  const ');

/* things put together in place: from here, to here */
const piece = (from, name, to, own = false) => { before(from, `begin('${name}',${own});`); before(to, ';end();'); };
const whole = (text, name, own = false) => put(text, `{begin('${name}',${own});${text}end();}`);
piece("slab('carve',x-.24,x+.24,z-1,z+1,.46,.1)", 'Stone bench', "}\nfor(let i=0;i<3;i++){prop('bucket'");
put("for(const q of [0,.037])soft(4.25", "begin('Folded towels');for(const q of [0,.037])soft(4.25"); put("{e:.24,ry:(i-1)*.06});}", "{e:.24,ry:(i-1)*.06});end();}");
piece("for(const [y,w,d,h] of [[.06,2,1.04,.12]", 'Statue plinth', "\n  prop('hermaphroditus'");
piece("  {const s0=seed,X0=-15.4,", 'Master bed', "\n  andon(-15.9,-4.7,0,.6,.95)");
piece("prop('vase',[[x+w*.33,y+.18,c,", 'Vase with branches', "\n  lamp(x,y+2,z+dir*.8,.5)", true);
piece("  {const s0=seed,X0=bx-1.6,", 'Canopy bed', "\n  for(const [x,z,w,d] of [[12.9,5.35");
piece("prop('vase',[[11,.8,9.62,", 'Vase with branches', "\nsconce(12.4,1.05,9.62,.7)");
whole("for(const s of [-.07,.07])box('cedar',11.1+i*.5+s,-.11,8.95,.09,.05,.25);", 'Slippers');
piece("  box('block',x-.22,1,z,.62,4.5,2.3);", 'Fireplace', "add('lacquer',vase([[0,0],[.05,0],[.09,.08],[.075,.18]");
piece("for(let i=0;i<4;i++)inst('booksfull'", 'Pile of books', "\n{const g=new THREE.PlaneGeometry(.47,.32,20,1)");
piece("{const g=new THREE.PlaneGeometry(.47,.32,20,1)", 'Open book', "\nsoft(-12.9,LOW,4.05");
piece("for(const s of [-.24,.24])limb('cedar',[-10.6+s", 'Library ladder', "\n\n/* ───────────── 9 · Garden living room");
piece("box('cedar',14.1,.13,-2.05,5.4,.26,1.05);", 'Long sofa', "for(const [x,c] of [[11.75,0x6f5560]");
piece("  for(const [o,ry] of [[-.7,.22],[0,0],[.7,-.22]])", 'Lattice screen', "\n  // stage: turned and fluted base");
piece("  add('walnut',lathe([[sr+.06,0],", 'Stage', "\n  // ceiling: dark coffers");
piece("  for(const [R,n,len] of [[1.12,", 'Crystal chandelier', "\n  // velvet chairs in an arc");
piece("box('lacquer',x-s*.02,1.7,z,.03,.34,.11", 'Brass wall light', "}\n  // herringbone parquet");
piece("  box('walnut',1.0,.54,1.6,.46,1.04,2.1", 'Bar', "\n  for(const y of [1.45,1.85])for(let i=0;i<11;i++)bottle(");
piece("add('lacquer',new THREE.TorusGeometry(R,.035,6,56)", 'Candle wheel', "}limb('lacquer',[cx,y+7.6,cz],[cx,top,cz]");
piece("{const [bx,bz]=at(a,0,9.03);prop('bed'", 'Bed', "\n      skip(1);\n      for(const q of [-1,1]){{const [nx,nz]");
piece("  skip(1);{const B=[cx-.9,", 'Round stage bed', "\n  SEATS.push({x:cx,z:cz+.55");
piece("{ // low clapper bridge", 'Bridge', "\n{ // spring well with its leaning hawthorn");
piece("  const wx=19,wz0=4.6,wy=-.5;", 'Spring well', "\n  const tx=20.9,tz=3.6,P=");
piece("for(let i=0;i<3;i++)limb('bark',P[i],P[i+1],.17-.04*i", 'Hawthorn', "}\n{ // stones in the moss: a niche shrine");
piece("box('lime',nx,y+.45,nz,.8,1.1,.5)", 'Niche shrine', "\n  const ox=-20.6,oz=-26.4");
piece("inst('rock',rockG,rockM(),mat4(ox,oy+.12,oz,.03,.4", 'Standing stone', "FIG[2]=floorY(FIG[0],FIG[1])+.01;");
piece("cyl('lime',x,y-.3,z,.66,.6,.62", 'Mossy pedestal', "\n    prop('aphrodite'");
piece("for(const [b,q,h,c] of [[-.2,1.24,.4,", 'Mossy pedestal', "\n    prop('greek'");
piece("  box('lime',x,y+.1,z,2.3,.36,1.95", 'Moss shrine', "\n  for(let i=0;i<5;i++)inst('rock',rockG,rockM(),mat4(x+Math.sin(i*1.9)*.16");
piece("    add('lime',new THREE.CylinderGeometry(gr+.05,gr+.14,.5,8)", 'Gazebo', "\n    prop('roundtable',[[gx+.1,gy,gz");
piece("inst('rock',rockG,rockM(),mat4(x,-.42+s*.3,z,0,x*2,0,s,s*1.05,s*.8),0x8b8c86);block(x-s*.8", 'Garden rock', "add('ground',new THREE.SphereGeometry(1,16,6,0,6.3,0,PI/2),mat4(x,-.45,z");
piece("add('lacquer',lathe([[0,0],[.08,0],[.14,.05],[.17,.14]", 'Tea things', "block(-12.4,-11.2,11.5,12);");
piece("box('plank',-11.8,LOW+.09,6.45,2.2,.18,.6);", 'Low altar', "\nandon(-13.4,6.6");

exports.mark = html => { for (const [a, b] of swap) { const n = html.split(a).length - 1; if (n !== 1) throw Error(`found ${n} times, not once: ${a}`); html = html.replace(a, () => b); } return html; };
