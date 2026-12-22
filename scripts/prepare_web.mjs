import { readFileSync, writeFileSync, mkdirSync, cpSync, unlinkSync, readdirSync } from "node:fs";
import { resolve, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createHash } from "node:crypto";
import { splitDistrict } from "./split_pck.mjs";
import { brotliCompressSync, brotliDecompressSync, constants } from "node:zlib";

const root = fileURLToPath(new URL("..", import.meta.url));
const out = resolve(process.argv[2] || join(root, "docs"));
const wasm = readFileSync(join(out, "index.wasm"));
let cached;
for (const file of readdirSync(out).filter(name => /^engine-[a-f0-9]{16}\.bin$/.test(name))) {
  const trial = readFileSync(join(out,file));
  try { if (brotliDecompressSync(trial).equals(wasm)) { cached = trial; break; } } catch {}
}
const compact = cached || brotliCompressSync(wasm, { params: {
  [constants.BROTLI_PARAM_QUALITY]: 11,
  [constants.BROTLI_PARAM_SIZE_HINT]: wasm.length,
} });
if (!brotliDecompressSync(compact).equals(wasm)) throw Error("El motor compacto no coincide con el original");
const hash = createHash("sha256").update(compact).digest("hex").slice(0,16);
const filename = "engine-" + hash + ".bin";
const meta = JSON.parse(readFileSync(join(root,"build_info.json"),"utf8"));
const dest = join(out,"vendor","cazando-brotli-2.3.2");
mkdirSync(dest,{recursive:true});
cpSync(join(root,"web","vendor","cazando-brotli-2.3.2"),dest,{recursive:true});
cpSync(join(root,"web","paseo-mobile-v1.mp3"),join(out,"paseo-mobile-v1.mp3"));
writeFileSync(join(out,filename),compact);
const htmlPath = join(out,"index.html");
let html = readFileSync(htmlPath,"utf8");
const replace = (key, value) => {
  if (html.split(key).length !== 2) throw Error("Marcador de export inválido: " + key);
  html = html.replace(JSON.stringify(key),JSON.stringify(value).replaceAll("<","\\u003c"));
};
replace("__CAZANDO_RELEASE__", "v" + meta.version + " · " + meta.date + " · " + meta.author);
replace("__CAZANDO_COMPACT__",filename);
replace("__CAZANDO_COMPACT_BYTES__",String(compact.length));
const pckPath = join(out,"index.pck");
const {first,later} = splitDistrict(readFileSync(pckPath));
const packName = "index-" + createHash("sha256").update(first).digest("hex").slice(0,16) + ".pck";
const districtName = "district-" + createHash("sha256").update(later).digest("hex").slice(0,16) + ".pck";
writeFileSync(join(out,packName),first);
writeFileSync(join(out,districtName),later);
unlinkSync(pckPath);
replace("__CAZANDO_DISTRICT__",districtName);
replace("__CAZANDO_DISTRICT_BYTES__",String(later.length));
console.log("Pack inicial:",first.length,"B; peatones diferidos:",later.length,"B");
const configMarker = 'const config = {';
if (!html.includes(configMarker) || !html.includes('"index.pck":')) throw Error("No está la configuración Godot");
html = html.replace(configMarker,configMarker + '"mainPack":' + JSON.stringify(packName) + ',')
  .replace(/"index\.pck":\d+/,JSON.stringify(packName) + ":" + first.length)
  .replace('</head>','' +
    '<link rel="preload" as="fetch" href="' + packName + '" crossorigin="anonymous"></head>');
writeFileSync(htmlPath,html);
console.log("Web " + meta.version + ": motor " + compact.length + " B, respaldo " + wasm.length + " B");
