import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {decodeStudyEvent} from '../../packages/communication-core/index';
const path=process.argv[2];
if(!path)throw new Error('Pass the output JSON from the actual compiled SwiftContractProbe');
const result=JSON.parse(readFileSync(path,'utf8'));
const fixtures=JSON.parse(readFileSync(new URL('./fixtures/vectors.json',import.meta.url),'utf8'));
assert.equal(result.wireVectors,fixtures.vectors.length);
assert.equal(result.verdicts.length,fixtures.vectors.length);
for(const vector of fixtures.vectors){
  const swift=result.verdicts.find((v:{name:string})=>v.name===vector.name);
  assert.ok(swift,vector.name);assert.equal(swift.accepted,vector.valid,vector.name);
  const ts=decodeStudyEvent(vector.json);assert.equal(ts.ok,swift.accepted,vector.name);
  if(ts.ok){
    const output=result.encoded.find((v:{name:string})=>v.name===vector.name);
    assert.ok(output,vector.name);
    const decoded=decodeStudyEvent(output.json);assert.ok(decoded.ok,vector.name);
    assert.deepEqual(decoded.value,ts.value,vector.name);
  }
}
assert.equal(result.v1Roundtrip,true);
assert.equal(result.reducerCases,9);
console.log(JSON.stringify({crossLanguageVectors:fixtures.vectors.length,
  swiftToTypeScriptRoundtrips:result.encoded.length,swiftReducerCases:result.reducerCases,v1Unchanged:true}));
