import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, lstatSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root=fileURLToPath(new URL("../",import.meta.url));
function read(pack,file,cap) {
  const target=join(pack,file);
  const stat=lstatSync(target);
  assert.ok(stat.isFile() && stat.size<=cap, target+" must be a regular file within size limits");
  return readFileSync(target);
}
function region(value) {
  if(value===undefined) return;
  assert.ok(Array.isArray(value) && value.length===4 &&
    value.every(n=>typeof n==="number" && n>=0 && n<=1));
  const [x,y,w,h]=value;
  assert.ok(w>0 && h>0 && x+w<=1.00001 && y+h<=1.00001,"Region must fit within the image");
}
test("All bundled and example packs are named, bounded, static, and self-contained",()=>{
  const ids=new Set(["none"]);
  let pixels=0;
  for (const folder of ["Packs","Examples"]) {
    const base=join(root,folder);
    for(const sub of readdirSync(base).filter(name=>!name.startsWith("."))) {
      const pack=join(base,sub);
      assert.ok(lstatSync(pack).isDirectory());
      assert.match(sub,/^[a-z0-9][a-z0-9_-]{0,63}$/);
      const {author,items}=JSON.parse(read(pack,"pack.json",65536));
      assert.ok(typeof author==="string" && author.trim() && [...author].length<=60,pack);
      assert.ok(Array.isArray(items) && items.length>=1 && items.length<=32,pack);
      const files=new Set(["pack.json"]);
      for(const item of items) {
        const {id,kind,name,image,angle=0,faceMask=false}=item;
        assert.match(id,/^[a-z0-9][a-z0-9_-]{0,47}$/);
        assert.ok(!ids.has(id),"Duplicate ID "+id);
        ids.add(id);
        assert.ok(typeof name==="string" && name.trim() && [...name].length<=16, id);
        assert.ok(["pin","expression","outfit"].includes(kind),id);
        assert.ok(typeof (item.mouthMask ?? false)==="boolean",id);
        assert.ok(typeof (item.eyeMask ?? false)==="boolean",id);
        if (item.eyeMask) assert.ok(kind==="expression" && !faceMask && !item.mouthMask,id);
        if (id==="direct") assert.equal(item.eyeMask,true);
        if (item.mouthMask) assert.ok(kind==="expression" && !faceMask,id);
        assert.ok(typeof (item.overlay ?? false)==="boolean",id);
        assert.ok(Number.isFinite(angle) && Math.abs(angle)<=180 && typeof faceMask==="boolean",id);
        region(item.box);
        region(item.crop);
        assert.match(image,/^[a-zA-Z0-9_-]+[.]png$/);
        if(files.has(image)) continue;
        files.add(image);
        const data=read(pack,image,8388608);
        assert.equal(data.subarray(0,8).toString("hex"),"89504e470d0a1a0a");
        const w=data.readUInt32BE(16), h=data.readUInt32BE(20);
        assert.ok(w>=1 && h>=1 && w<=3072 && h<=3072,image);
        pixels+=w*h;
        let pos=8;
        while (pos+12<=data.length) {
          const type=data.toString("ascii",pos+4,pos+8);
          assert.ok(!["acTL","fcTL","eXIf"].includes(type),image+" should be static without EXIF");
          pos+=data.readUInt32BE(pos)+12;
          if (type==="IEND") break;
        }
        assert.equal(pos,data.length,image);
      }
      assert.deepEqual(new Set(readdirSync(pack).filter(name=>name!==".DS_Store")),files);
    }
  }
  for (const id of ["direct","original","smile","blank","race","hoodie","puffer"]) assert.ok(ids.has(id));
  assert.ok(ids.size<=256 && pixels<=80000000);
});
