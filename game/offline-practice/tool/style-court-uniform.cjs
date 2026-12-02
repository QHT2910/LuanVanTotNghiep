// Material-only variant of Quaternius's CC0 model. Skin, mesh vertices and clips stay pinned.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');

const directory = path.resolve(__dirname, '../assets/human-ual-standard');
const source = fs.readFileSync(path.join(directory, 'HumanBasketballLayered.glb'));
assert.equal(crypto.createHash('sha256').update(source).digest('hex'),
  '87d9b9a6d5a3e2bd89621972c38196aadb52638b91bff21eda685f5e488741ba');
const jsonEnd = 20 + source.readUInt32LE(12);
const doc = JSON.parse(source.subarray(20, jsonEnd));
const bin = source.subarray(jsonEnd + 8);
const sections = [bin];
let offset = bin.length;

const palette = [
  ['Skin', [.69, .39, .24, 1]],
  ['Jersey teal', [.035, .34, .43, 1]],
  ['Jersey trim', [.90, .90, .78, 1]],
  ['Shorts navy', [.025, .055, .14, 1]],
  ['Crew socks', [.81, .87, .96, 1]],
  ['Court shoes', [.09, .13, .24, 1]],
];
doc.materials = palette.map(([name, baseColorFactor]) => ({
  name, pbrMetallicRoughness: {baseColorFactor, metallicFactor: 0, roughnessFactor: .85},
}));

function accessor(index, elementBytes) {
  const a = doc.accessors[index], view = doc.bufferViews[a.bufferView];
  return i => (view.byteOffset ?? 0) + (a.byteOffset ?? 0) +
    i * (view.byteStride ?? elementBytes);
}

function uniformRegion(x, y) {
  if (y < .125) return 5;
  if (y < .25) return 4;
  if (y < 1.04 && y > .68) return 3;
  if (Math.abs(x) > .37 || y >= 1.52 || y < 1.04) return 0;
  if (y < 1.085 || y > 1.47 || Math.abs(x) > .32) return 2;
  return 1;
}

for (const mesh of doc.meshes) {
  mesh.primitives = mesh.primitives.flatMap(primitive => {
    const at = accessor(primitive.attributes.POSITION, 12);
    const index = accessor(primitive.indices, 2);
    const groups = palette.map(() => []);
    const count = doc.accessors[primitive.indices].count;
    for (let i = 0; i < count; i += 3) {
      const triangle = [0, 1, 2].map(k => bin.readUInt16LE(index(i + k)));
      const coordinates = triangle.map(at);
      const x = coordinates.reduce((sum, p) => sum + bin.readFloatLE(p), 0) / 3;
      const y = coordinates.reduce((sum, p) => sum + bin.readFloatLE(p + 4), 0) / 3;
      groups[uniformRegion(x, y)].push(...triangle);
    }
    return groups.flatMap((group, material) => {
      if (!group.length) return [];
      const buffer = Buffer.alloc((group.length * 2 + 3) & ~3);
      group.forEach((value, i) => buffer.writeUInt16LE(value, i * 2));
      const bufferView = doc.bufferViews.push({
        buffer: 0, byteOffset: offset, byteLength: group.length * 2, target: 34963,
      }) - 1;
      const indices = doc.accessors.push({
        bufferView, componentType: 5123, count: group.length, type: 'SCALAR',
      }) - 1;
      sections.push(buffer);
      offset += buffer.length;
      return [{...primitive, material, indices}];
    });
  });
}

doc.buffers[0].byteLength = offset;
const encoded = Buffer.from(JSON.stringify(doc));
const json = Buffer.alloc((encoded.length + 3) & ~3, 0x20);
encoded.copy(json);
const header = Buffer.alloc(20);
header.write('glTF');
header.writeUInt32LE(2, 4);
header.writeUInt32LE(20 + json.length + 8 + offset, 8);
header.writeUInt32LE(json.length, 12);
header.write('JSON', 16);
const binHeader = Buffer.alloc(8);
binHeader.writeUInt32LE(offset);
binHeader.write('BIN\0', 4);
fs.writeFileSync(path.join(directory, 'HumanCourtUniform.glb'),
  Buffer.concat([header, json, binHeader, ...sections]));
