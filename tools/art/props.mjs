// Turns Poly Haven models (CC0) into light props for a phone: joined, simplified, textures at 512.
//   node tools/art/props.mjs <folder with <name>/<name>.gltf> [prop ...]
// Needs: npm i @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions meshoptimizer sharp
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { clearNodeTransform, flatten, join, prune, simplify, weld, transformMesh, getBounds } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import fs from 'node:fs';
import path from 'node:path';

const OUT = path.resolve(import.meta.dirname, '../../assets/props');
// name: [source, triangles, texture size, options]
const PROPS = {
  pistol: ['service_pistol', 3400, 512, { keep: true, nodes: /(pistol|slide|hammer|trigger)_a$/, turn: [0.02, 0.005] }],
  rifle: ['bolt_action_rifle_7_62', 4200, 1024, { keep: true, nodes: /62(_bolt_a|_trigger)?$/, turn: [0.33, 0] }],
  bat: ['baseball_bat', 700, 256, { keep: true }],
  crowbar: ['crowbar_01', 700, 256, { keep: true }],
  machete: ['machete', 900, 512, { keep: true }],
  grenade: ['stick_grenade', 900, 256, { keep: true }],
  ammo: ['ammo_box', 900, 256], crate_army: ['old_military_crate', 2200, 512, { nodes: /(lid|loop|latch|crate)_b$/ }],
  sofa: ['sofa_02', 1800, 512], sofa_long: ['sofa_03', 2600, 512], armchair: ['ArmChair_01', 2000, 512],
  coffee_table: ['modern_coffee_table_01', 700, 512], tv: ['Television_01', 1000, 512], daybed: ['vintage_day_bed', 1600, 512],
  bed: ['GothicBed_01', 3200, 512], nightstand: ['painted_wooden_nightstand', 470, 256], bookshelf: ['wooden_bookshelf_worn', 2600, 512],
  dining_table: ['dining_table', 900, 512], dining_chair: ['dining_chair_02', 1300, 256], stove: ['electric_stove', 1800, 512],
  picture: ['hanging_picture_frame_01', 300, 512], drawers: ['drawer_cabinet', 2200, 512], desk: ['metal_office_desk', 1500, 512],
  shelves: ['steel_frame_shelves_01', 1200, 256, { scale: 0.1 }], wheelchair: ['wheelchair_01', 4200, 512], stool: ['bar_chair_round_01', 1200, 256],
  till: ['CashRegister_01', 1800, 512], cabinet: ['GothicCabinet_01', 2600, 512],
  trashbag: ['trashbag', 900, 512], bin: ['metal_trash_can', 2200, 512, { first: true }], hydrant: ['fire_hydrant', 2200, 512, { drop: /aged/ }],
  barrier: ['concrete_road_barrier', 900, 512], cardboard: ['cardboard_box_01', 700, 512], crate: ['wooden_crate_01', 1300, 512],
  tyre: ['old_tyre', 900, 256], barrel: ['barrel_03', 900, 512], payphone: ['korean_public_payphone_01', 3200, 512],
  aircon: ['exterior_aircon_unit', 1600, 512, { drop: /rusted/ }], utility: ['utility_box_01', 1200, 512], bench: ['painted_wooden_bench', 630, 512],
  recorder: ['cassette_player', 1500, 512], notebook: ['binder_notebook', 1200, 512],
  photo: ['standing_picture_frame_01', 500, 512], radio: ['vintage_radio_transceiver', 3200, 512, { drop: /accessories/ }], watch: ['vintage_pocket_watch', 1800, 512],
  clock: ['vintage_grandfather_clock_01', 3600, 512], medical: ['medical_box', 1200, 256],
};

const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const root = path.resolve(process.argv[2]);
const only = process.argv.slice(3);
fs.mkdirSync(OUT, { recursive: true });
await MeshoptSimplifier.ready;

/// Smooth normals, but hard edges stay hard.
function crease(doc, part, limit = 0.62) {
  const at = part.getAttribute('POSITION'), uv = part.getAttribute('TEXCOORD_0'), index = part.getIndices().getArray();
  const corners = [], faces = [], near = new Map();
  for (let i = 0; i < index.length; i += 3) {
    const [a, b, c] = [0, 1, 2].map((k) => at.getElement(index[i + k], []));
    const u = b.map((v, k) => v - a[k]), w = c.map((v, k) => v - a[k]);
    const n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
    const long = Math.hypot(...n);
    if (long < 1e-12) continue;
    const face = faces.push({ n, unit: n.map((v) => v / long) }) - 1;
    for (const [k, p] of [a, b, c].entries()) {
      const key = p.map((v) => Math.round(v * 20000)).join();
      if (!near.has(key)) near.set(key, []);
      near.get(key).push(face);
      corners.push({ p, uv: uv ? uv.getElement(index[i + k], []) : [0, 0], face, key });
    }
  }
  const normals = corners.flatMap(({ face, key }) => {
    const sum = [0, 0, 0], mine = faces[face].unit;
    for (const other of near.get(key)) if (faces[other].unit.reduce((t, v, k) => t + v * mine[k], 0) > limit) faces[other].n.forEach((v, k) => { sum[k] += v; });
    const long = Math.hypot(...sum) || 1;
    return sum.map((v) => v / long);
  });
  const make = (type, data) => doc.createAccessor().setType(type).setArray(new Float32Array(data)).setBuffer(doc.getRoot().listBuffers()[0]);
  part.setAttribute('POSITION', make('VEC3', corners.flatMap((c) => c.p))).setAttribute('TEXCOORD_0', make('VEC2', corners.flatMap((c) => c.uv))).setAttribute('NORMAL', make('VEC3', normals));
  part.setIndices(doc.createAccessor().setType('SCALAR').setArray(new Uint32Array(corners.keys())).setBuffer(doc.getRoot().listBuffers()[0]));
}

async function make(name) {
  const [source, budget, size, more = {}] = PROPS[name];
  const doc = await io.read(`${root}/${source}/${source}.gltf`);
  const top = doc.getRoot();
  const seen = new Set();
  // Many files hold several versions, or loose parts laid out side by side.
  if (more.nodes) for (const node of top.listNodes()) if (node.getMesh() && !more.nodes.test(node.getName())) node.setMesh(null);
  await doc.transform(prune({ keepAttributes: true, propertyTypes: ['Mesh', 'Primitive'] }));
  for (const mesh of top.listMeshes()) for (const part of mesh.listPrimitives()) {
    const material = part.getMaterial();
    if (more.drop && more.drop.test(material.getName())) part.dispose();
  }
  if (more.first) {
    // Several versions of one thing side by side: keep the first group.
    const main = top.listMaterials().find((m) => !(more.drop?.test(m.getName())));
    for (const mesh of top.listMeshes()) for (const part of mesh.listPrimitives()) if (part.getMaterial() !== main) part.dispose();
  }
  const files = [];
  let i = 0;
  for (const material of top.listMaterials()) {
    const color = material.getBaseColorTexture(), bump = material.getNormalTexture();
    if (/glass|lens$/.test(material.getName()) && !/body/.test(material.getName())) material.setName('glass');
    else {
      const id = i++ ? `${name}${i}` : name;
      if (material.listParents().filter((p) => p.propertyType === 'Primitive').length === 0) { i--; }
      else {
        files.push([color, `${OUT}/${id}_a.webp`, size, 86], [bump, `${OUT}/${id}_n.webp`, size, 88]);
        const rough = material.getMetallicRoughnessTexture();
        if (more.keep && rough) files.push([rough, `${OUT}/${id}_r.webp`, size / 2, 86]);
        material.setName(`prop_${id}`);
      }
    }
    seen.add(material);
  }
  await Promise.all(files.map(([texture, to, px, quality]) => texture && sharp(Buffer.from(texture.getImage())).resize(px, px).removeAlpha().webp({ quality }).toFile(to)));
  for (const material of seen) material.setBaseColorTexture(null).setNormalTexture(null).setMetallicRoughnessTexture(null).setOcclusionTexture(null).setEmissiveTexture(null);
  await doc.transform(prune({ keepAttributes: true }), flatten());
  for (const node of top.listNodes()) clearNodeTransform(node);
  // Normals are worked out again at the end; without them the seams close and the shape can be simplified.
  for (const mesh of top.listMeshes()) for (const part of mesh.listPrimitives()) for (const name of part.listSemantics()) if (!['POSITION', 'TEXCOORD_0'].includes(name)) part.setAttribute(name, null);
  await doc.transform(join({ keepNamed: false }), weld());
  const count = () => top.listMeshes().flatMap((m) => m.listPrimitives()).reduce((n, p) => n + p.getIndices().getCount() / 3, 0);
  const before = count();
  for (const error of [0.002, 0.006, 0.015, 0.04, 0.1]) {
    if (count() <= budget * 1.1) break;
    await doc.transform(simplify({ simplifier: MeshoptSimplifier, ratio: budget / count(), error, lockBorder: false }));
  }
  for (const mesh of top.listMeshes()) for (const part of mesh.listPrimitives()) crease(doc, part);
  await doc.transform(weld());
  if (more.scale) for (const mesh of top.listMeshes()) transformMesh(mesh, [more.scale, 0, 0, 0, 0, more.scale, 0, 0, 0, 0, more.scale, 0, 0, 0, 0, 1]);
  // Guns point along +Z, with the hand at the origin.
  if (more.turn) for (const mesh of top.listMeshes()) transformMesh(mesh, [0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, more.turn[1], more.turn[0], 1]);
  const { min, max } = getBounds(top.listScenes()[0]);
  const shift = more.keep ? [0, 0, 0] : [-(min[0] + max[0]) / 2, -min[1], -(min[2] + max[2]) / 2];
  for (const mesh of top.listMeshes()) transformMesh(mesh, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, ...shift, 1]);
  await doc.transform(prune({ keepAttributes: true }));
  await io.write(`${OUT}/${name}.glb`, doc);
  return `${name}: ${before} -> ${count()} triangles, ${max.map((v, k) => (v - min[k]).toFixed(2)).join(' x ')} m, ${top.listMaterials().map((m) => m.getName())}` + (more.keep ? ` from ${min.map((v) => v.toFixed(2))}` : '');
}

const names = Object.keys(PROPS).filter((n) => !only.length || only.includes(n));
for (let at = 0; at < names.length; at += 6) for (const line of await Promise.all(names.slice(at, at + 6).map((n) => make(n).catch((e) => `${n} FAILED ${e.stack.slice(0, 300)}`)))) console.log(line);
