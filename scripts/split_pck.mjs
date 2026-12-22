import { createHash } from "node:crypto";

// Godot PCK v3/v4, unencrypted standalone export. No resource data is changed.
export function readPack(pack) {
  if (pack.length < 112 || pack.toString("ascii",0,4) !== "GDPC" ||
      ![3,4].includes(pack.readUInt32LE(4)) || (pack.readUInt32LE(20) & ~2) !== 0)
    throw Error("Formato PCK no apto para dividir");
  const base = Number(pack.readBigUInt64LE(24));
  const dir = Number(pack.readBigUInt64LE(32));
  if (base < 40 || dir < base || dir + 4 > pack.length) throw Error("Directorio PCK inválido");
  const count = pack.readUInt32LE(dir), entries = new Map();
  if (count === 0 || count > 4096) throw Error("Cantidad PCK inválida");
  let at = dir+4;
  for (let i=0; i<count; i++) {
    const length = pack.readUInt32LE(at);
    at += 4;
    if (!length || length % 4 || at+length+36 > pack.length) throw Error("Entrada PCK inválida");
    const path = pack.toString("utf8",at,at+length).replace(/\0+$/,"");
    at += length;
    const offset = base+Number(pack.readBigUInt64LE(at)), size = Number(pack.readBigUInt64LE(at+8));
    if (pack.readUInt32LE(at+32) !== 0 || offset < base || size < 0 || offset+size > dir ||
        entries.has(path)) throw Error("Recurso PCK inválido: "+path);
    const data = pack.subarray(offset,offset+size), hash = pack.subarray(at+16,at+32);
    if (!createHash("md5").update(data).digest().equals(hash)) throw Error("Recurso PCK alterado: "+path);
    entries.set(path,{data,hash});
    at += 36;
  }
  return {header:pack.subarray(0,base),entries};
}
const pad = n => (16-n%16)%16;
function writePack(header, entries) {
  const base = header.length;
  let cursor = base;
  const parts = [Buffer.from(header)], listing = [Buffer.alloc(4)];
  listing[0].writeUInt32LE(entries.size);
  for (const [path,{data,hash}] of entries) {
    const encoded = Buffer.from(path,"utf8"), len = (encoded.length+3)&~3;
    const row = Buffer.alloc(4+len+36);
    row.writeUInt32LE(len); encoded.copy(row,4);
    row.writeBigUInt64LE(BigInt(cursor-base),4+len);
    row.writeBigUInt64LE(BigInt(data.length),12+len);
    hash.copy(row,20+len);
    listing.push(row);
    const align = pad(data.length);
    parts.push(data,Buffer.alloc(align)); cursor += data.length+align;
  }
  parts[0].writeBigUInt64LE(BigInt(cursor),32);
  return Buffer.concat([...parts,...listing]);
}
export function splitDistrict(pack) {
  const {header,entries} = readPack(pack), boot = new Map(), district = new Map();
  for (const [path,entry] of entries) {
    const lazy = path.startsWith("assets/peatones/") || path.startsWith(".godot/imported/atlas.webp-");
    (lazy ? district : boot).set(path,entry);
  }
  if (!boot.has("project.binary") || !district.has("assets/peatones/humano_00_cerca.res") ||
      ![...district.keys()].some(name=>name.startsWith(".godot/imported/atlas.webp-")))
    throw Error("No se pudo separar el distrito");
  const first = writePack(header,boot), later = writePack(header,district);
  const recovered = new Map([...readPack(first).entries,...readPack(later).entries]);
  if (recovered.size !== entries.size ||
      ![...entries].every(([name,entry])=>recovered.get(name)?.hash.equals(entry.hash)))
    throw Error("El PCK dividido no conserva todos los recursos");
  return {first,later};
}

