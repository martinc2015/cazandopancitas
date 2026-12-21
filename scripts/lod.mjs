import fs from "node:fs"
import {createRequire} from "node:module"
const dir=process.argv[2]
const {MeshoptSimplifier:s}=createRequire(dir+"/package.json")("meshoptimizer")
await s.ready
for(let i=0;i<Number(process.argv[3]);i++){
 const doc=JSON.parse(fs.readFileSync(dir+"/"+i+".gltf"))
 const b=fs.readFileSync(dir+"/"+i+".bin")
 function get(n,T){
  let v=doc.bufferViews[n]
  return new T(b.buffer,b.byteOffset+v.byteOffset,v.byteLength/4)
 }
 const p=get(1,Float32Array),uv=get(3,Float32Array),idx=get(7,Uint32Array)
 for(const n of [5200,980]){
  const [out]=s.simplifyWithAttributes(idx,p,3,uv,2,[.08,.08],null,n*3,1,["Permissive","Prune"])
  fs.writeFileSync(dir+"/"+i+"-"+n+".raw",out)
 }
}
