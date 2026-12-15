import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {decodeStudyEvent,sourceIdentity} from '../../packages/communication-core/index';
import {resolveSharedContent} from '../../packages/content-sharing/index';
import type {SourceAvailability} from '../../packages/content-sharing/index';
const fixtures=JSON.parse(readFileSync(new URL('./fixtures/vectors.json',import.meta.url),'utf8'));
const decoded=decodeStudyEvent(fixtures.vectors[0].json);assert.ok(decoded.ok);
const anchor=decoded.value.anchor,source=sourceIdentity(anchor);
const policy={now:1000,maxTransferBytes:1024*1024,allowedRemoteOrigins:['https://api.itorah.pp.ua']};
const local={source,locationID:anchor.locationID,readable:true,handle:'local-document-handle'};
const remote={source,locationID:anchor.locationID,url:'https://api.itorah.pp.ua/meetings/test-content',authorized:true,expiresAt:2000};
const transfer={source,locationID:anchor.locationID,transferID:'transfer-1',byteLength:878,expiresAt:2000,
  senderConsented:true,receiverConsented:true,licenseAllowsTransfer:true,scope:'file' as const};
test('exact local content wins with zero transfer even when remote and transfer exist',()=>{
  const result=resolveSharedContent(anchor,{local,remote,transfer},policy);
  assert.equal(result.mode,'local');assert.equal('transferBytes' in result && result.transferBytes,0);
});
test('matching title/book without edition or hash agreement is never local',()=>{
  for(const changed of [{editionID:'another-edition'},{sourceVersion:'new-version'},{contentHash:'a'.repeat(64)}]) {
    assert.equal(resolveSharedContent(anchor,{local:{...local,source:{...source,...changed}}},policy).mode,'unavailable');
  }
});
test('exact content missing the chosen location is not treated as available',()=>{
  assert.equal(resolveSharedContent(anchor,{local:{...local,locationID:'line:999'}},policy).mode,'unavailable');
});
test('verified exact edition map explicitly discloses edition change',()=>{
  const result=resolveSharedContent(anchor,{editionMapping:{from:source,fromLocationID:anchor.locationID,
    to:{...local,source:{...source,editionID:'mapped-edition'},locationID:'mapped-location'},mappingID:'map-1',verifiedExact:true,fromSelection:anchor.selection,mappedSelection:{startUTF16:30,endUTF16:47}}},policy);
  assert.equal(result.mode,'mapped');
  assert.equal('discloseEditionChange' in result && result.discloseEditionChange,true);
  assert.equal('locationID' in result && result.locationID,'mapped-location');
});
test('uncertain edition map falls through to authorized exact remote source',()=>{
  const result=resolveSharedContent(anchor,{remote,editionMapping:{from:source,fromLocationID:anchor.locationID,
    to:{...local,source:{...source,editionID:'other'}},mappingID:'uncertain',verifiedExact:false}},policy);
  assert.equal(result.mode,'remote');
});
test('map for another book is never accepted',()=>{
  const result=resolveSharedContent(anchor,{editionMapping:{from:source,fromLocationID:anchor.locationID,
    to:{...local,source:{...source,bookID:'other-book',editionID:'other'}},mappingID:'wrong',verifiedExact:true,fromSelection:anchor.selection,mappedSelection:anchor.selection}},policy);
  assert.equal(result.mode,'unavailable');
});
test('remote source requires exact identity, explicit authorization, origin and freshness',()=>{
  for(const changed of [{authorized:false},{expiresAt:1000},{url:'https://other.example/content'},
    {url:'http://api.itorah.pp.ua/content'},{source:{...source,contentHash:'b'.repeat(64)}}]) {
    assert.equal(resolveSharedContent(anchor,{remote:{...remote,...changed}},policy).mode,'unavailable');
  }
});
test('missing source can use a scoped, consented, bounded transfer',()=>{
  const result=resolveSharedContent(anchor,{transfer},policy);
  assert.equal(result.mode,'transfer');
  assert.equal('byteLength' in result && result.byteLength,878);
});
test('transfer requires sender consent, receiver consent and licensing independently',()=>{
  for(const field of ['senderConsented','receiverConsented','licenseAllowsTransfer'] as const) {
    assert.equal(resolveSharedContent(anchor,{transfer:{...transfer,[field]:false}},policy).mode,'unavailable');
  }
});
test('expired, oversized, empty and wrong-version transfers remain unavailable',()=>{
  const failures:SourceAvailability[]=[
    {transfer:{...transfer,expiresAt:999}},
    {transfer:{...transfer,byteLength:1024*1024+1}},
    {transfer:{...transfer,byteLength:0}},
    {transfer:{...transfer,source:{...source,sourceVersion:'different'}}}
  ];
  for(const availability of failures) assert.equal(resolveSharedContent(anchor,availability,policy).mode,'unavailable');
});
test('PDF with matching source hash opens local file without a transfer',()=>{
  const result=resolveSharedContent({...anchor,contentType:'pdf',page:72},{local},policy);
  assert.equal(result.mode,'local');
});
test('no known source returns an explicit unavailable result',()=>{
  assert.deepEqual(resolveSharedContent(anchor,{},policy),{mode:'unavailable',reason:'no-authorized-matching-source'});
});

test('selected range never crosses editions without an exact verified range map',()=>{
  const mapping={from:source,fromLocationID:anchor.locationID,
    to:{...local,source:{...source,editionID:'mapped-edition'},locationID:'mapped-location'},
    mappingID:'selected-range-map',verifiedExact:true};
  assert.equal(resolveSharedContent(anchor,{editionMapping:mapping,remote},policy).mode,'remote');
  assert.equal(resolveSharedContent(anchor,{editionMapping:{...mapping,
    fromSelection:{startUTF16:1,endUTF16:17},mappedSelection:{startUTF16:30,endUTF16:47}},remote},policy).mode,'remote');
  const result=resolveSharedContent(anchor,{editionMapping:{...mapping,
    fromSelection:anchor.selection,mappedSelection:{startUTF16:30,endUTF16:47}},remote},policy);
  assert.equal(result.mode,'mapped');
  assert.deepEqual('mappedSelection' in result && result.mappedSelection,{startUTF16:30,endUTF16:47});
});
