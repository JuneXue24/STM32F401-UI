// Optional regression for Docs/FlashPlanner.html. Run with node Scripts/check-flash-planner.mjs.
import { readFileSync } from "node:fs";
import { strict as assert } from "node:assert";

const read = path => readFileSync(new URL("../"+path,import.meta.url));
const html = read("Docs/FlashPlanner.html").toString("utf8");
const source = html.split("<script>")[1].split("// Browser interface")[0];
const {analyze,area,conflicts,firstFit,address} = new Function(
  source+"\nreturn {analyze,area,conflicts,firstFit,address}"
)();

const planned=[];
for (const [name,expected] of [["RuntimeKit",0x200000],["WideKit",0x20d000],["XYD",0x219000]]) {
  const base="Examples/"+name+"/ui_assets.";
  const manifest=JSON.parse(read(base+"json").toString("utf8"));
  const bin=read(base+"bin");
  const result=analyze(manifest,bin);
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
console.log("Flash planner: 3 fixture pairs, CRC, layout, shared data and sector boundaries passed");
