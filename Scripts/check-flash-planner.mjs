// Optional regression for Docs/FlashPlanner.html. Run with node Scripts/check-flash-planner.mjs.
import { readFileSync } from "node:fs";
import { strict as assert } from "node:assert";

const read = path => readFileSync(new URL("../"+path,import.meta.url));
const html = read("Docs/FlashPlanner.html").toString("utf8");
const source = html.split("<script>")[1].split("// Browser interface")[0];
const {analyze,area,conflicts,firstFit,address,comparePacks,crc32} = new Function(
  source+"\nreturn {analyze,area,conflicts,firstFit,address,comparePacks,crc32}"
)();

const planned=[];
const verified=[];
for (const [name,expected] of [["RuntimeKit",0x200000],["WideKit",0x20d000],["XYD",0x219000]]) {
  const base="Examples/"+name+"/ui_assets.";
  const manifest=JSON.parse(read(base+"json").toString("utf8"));
  const bin=read(base+"bin");
  const result=analyze(manifest,bin);
  verified.push([result,bin]);
  assert.equal(result.verified,true);
  assert.equal(result.totals.reduce((sum,n)=>sum+n,0),bin.length);
  assert.equal(analyze(manifest).verified,false);
  const start=firstFit(planned,bin.length,result.baseAddress);
  assert.equal(start,expected);
  planned.push(area(name,start,start+bin.length,true));
  for (const offset of [0,5,12,24,32,bin.length-1]) {
    bin[offset]^=1;
    assert.throws(()=>analyze(manifest,bin));
    bin[offset]^=1;
  }
  for (const field of ["format","offset","length","crc32","kind","height","stride","id"]) {
    manifest.entries[1][field]++;
    assert.throws(()=>analyze(manifest,bin));
    manifest.entries[1][field]--;
  }
}
assert.equal(conflicts(planned).length,0);
const first=planned[0];
const tail=area("tail",first.end,first.eraseEnd);
assert.equal(conflicts([first,tail])[0].reason,"末扇区擦除冲突");
assert.equal(conflicts([first,area("existing",first.start-1,first.start)]).length,0);
assert.equal(conflicts([first,area("existing",first.start,first.start+1)])[0].reason,"地址重叠");
assert.equal(firstFit([area("data",0,1)],4096,0),4096);
assert.equal(firstFit([],4096,0x7ff000),0x7ff000);
assert.equal(firstFit([],4097,0x7ff000),null);
assert.throws(()=>area("bad",1,2,true));
assert.throws(()=>area("bad",0,0x800001));
assert.throws(()=>address("0x1z"));
assert.equal(address("0x020000"),131072);
const entry={width:1,height:1,format:1,id:1,offset:64,kind:1,length:1,stride:1,crc32:0};
const manifest={version:1,entries:[entry],totalBytes:68,capacity:8388608,baseAddress:0};
assert.equal(analyze(manifest).raw,68);
manifest.version=2;
entry.offset=96;
manifest.totalBytes=100;
manifest.entries.push({...entry,id:2,sharedWith:1});
assert.equal(analyze(manifest).saved,4);
manifest.entries[1].sharedWith=2;
assert.throws(()=>analyze(manifest));
const [oldKit,wideKit]=verified;
const same=comparePacks(...oldKit,...oldKit);
assert.equal(same.unchanged,13);
assert.equal(same.modifiedBytes,0);
const shrink=comparePacks(...oldKit,...wideKit);
const grow=comparePacks(...wideKit,...oldKit);
assert.equal(shrink.retired,1);
assert.equal(shrink.obsoleteBytes,5476);
assert.equal(shrink.sectors.at(-2).obsolete,3124);
assert.equal(grow.added,1);
assert.equal(grow.newBytes,5476);
assert.equal(grow.modifiedBytes,shrink.modifiedBytes);
assert.equal(grow.sectors.at(-1).start,0x20c000);
assert.throws(()=>comparePacks({...oldKit[0],baseAddress:0},oldKit[1],...wideKit));
const sample=n=>[{baseAddress:0,totalBytes:n,verified:true},new Uint8Array(n)];
const shorter=comparePacks(...sample(4097),...sample(4095));
assert.equal(shorter.unchanged,1);
assert.equal(shorter.retired,1);
assert.equal(shorter.obsoleteBytes,2);
const altered=sample(4097);
altered[1][4096]=255;
const one=comparePacks(...sample(4097),...altered);
assert.equal(one.changed,1);
assert.equal(one.unchanged,1);
assert.equal(one.modifiedBytes,1);
// Five codecs, including odd-width rows. Use a 65 × 10 raster.
for (const [codec,length] of [[1,74],[2,362],[3,1162],[4,170],[5,330]]) {
  const format=codec<=3?3:2;
  const item={...entry,offset:64,codec,width:65,height:10,format,stride:format===3?130:65,length};
  const data={...manifest,entries:[item],totalBytes:64+Math.ceil(length/4)*4};
  assert.equal(analyze(data).count,1);
  item.length=codec===1 ? 73 : length-1;
  data.totalBytes=64+Math.ceil(item.length/4)*4;
  assert.throws(()=>analyze(data));
}
const oversized={...entry,offset:64,format:2,width:1025,stride:1025,length:1025};
assert.throws(()=>analyze({...manifest,entries:[oversized],totalBytes:1092}));

// A zero-length RLE run must still fail even when both CRCs are correct.
const [,original]=verified[2];
const copy=Uint8Array.from(original);
const view=new DataView(copy.buffer);
const alteredManifest=JSON.parse(read("Examples/XYD/ui_assets.json").toString("utf8"));
const index=alteredManifest.entries.findIndex(e=>e.codec===1 && e.sharedWith==null);
const frame=alteredManifest.entries[index];
copy[frame.offset+view.getUint32(frame.offset,true)]=0;
frame.crc32=crc32(copy.subarray(frame.offset,frame.offset+frame.length));
view.setUint32(32+index*32+24,frame.crc32,true);
view.setUint32(24,crc32(copy.subarray(32)),true);
assert.throws(()=>analyze(alteredManifest,copy),/RLE/);
console.log("Flash planner: codecs, sector diff, 3 fixture pairs, CRC, layout, shared data and sector boundaries passed");
