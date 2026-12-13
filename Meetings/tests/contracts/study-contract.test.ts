import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {
  decodeStudyEvent,encodeStudyEvent,parseStudyAnchor,isUInt64Decimal,compareUInt64Decimal,
  createStudySyncState,applyStudyEvent,recordLocalStudyEvent,setFollowing,setPrivateAnchor,applyPresenterGrant,
  createSourceCapabilityRequest,answerSourceCapabilityRequest,parseSourceCapabilityRequest,parseSourceCapabilityResponse
} from '../../packages/communication-core/index';
import type {StudyEventV2} from '../../packages/communication-core/index';
const fixtures=JSON.parse(readFileSync(new URL('./fixtures/vectors.json',import.meta.url),'utf8'));
const parsed=decodeStudyEvent(fixtures.vectors[0].json);
assert.ok(parsed.ok);
const base=parsed.value;
for (const vector of fixtures.vectors) test('shared wire fixture: '+vector.name,()=>{
  const result=decodeStudyEvent(vector.json);
  assert.equal(result.ok,vector.valid,vector.name);
  if (result.ok) {
    const roundtrip=decodeStudyEvent(encodeStudyEvent(result.value));
    assert.ok(roundtrip.ok);assert.deepEqual(roundtrip.value,result.value);
  }
});
test('fixture content hash identifies real unchanged source bytes',()=>{
  const bytes=readFileSync(new URL('./fixtures/shared-source.txt',import.meta.url));
  assert.equal(createHash('sha256').update(bytes).digest('hex'),base.anchor.contentHash);
});
test('UInt64 validation and comparison retain precision above JS safe integer',()=>{
  for (const value of ['0','1','9007199254740993','18446744073709551615']) assert.ok(isUInt64Decimal(value));
  for (const value of ['','00','+1','-1','1.0','1e4','18446744073709551616',1]) assert.equal(isUInt64Decimal(value),false);
  assert.equal(compareUInt64Decimal('9007199254740992','9007199254740993'),-1);
  assert.equal(compareUInt64Decimal('18446744073709551615','9007199254740993'),1);
});
test('invalid UTF8 wire is rejected rather than repaired',()=>{
  assert.equal(decodeStudyEvent(new Uint8Array([0xff,0xfe])).ok,false);
});
function event(overrides:Partial<StudyEventV2>={}):StudyEventV2 {
  return {...base,eventID:'event-1',sequence:'1',...overrides};
}
function initial(following=true) {
  return createStudySyncState({roomID:base.roomID,localIdentity:'viewer',
    presenterID:base.presenterID,presenterEpoch:base.presenterEpoch,following});
}
test('late snapshot navigates only after opt-in',()=>{
  let state=initial(false);
  const result=applyStudyEvent(state,event({kind:'snapshot'}),base.presenterID);
  assert.equal(result.accepted,true);assert.equal(result.applied,false);
  assert.equal(result.state.visibleAnchor,undefined);
  state=setFollowing(result.state,true);
  assert.deepEqual(state.visibleAnchor,base.anchor);
});
test('private navigation remains private while shared state advances',()=>{
  const privateAnchor={...base.anchor,locationID:'line:20'};
  let state=setPrivateAnchor(initial(),privateAnchor);
  const result=applyStudyEvent(state,event(),base.presenterID);
  assert.equal(result.applied,false);
  assert.equal(result.state.visibleAnchor?.locationID,'line:20');
  assert.equal(result.state.sharedAnchor?.locationID,base.anchor.locationID);
  state=setFollowing(result.state,true);
  assert.equal(state.visibleAnchor?.locationID,base.anchor.locationID);
});
test('duplicate, old and wrong-room events cannot alter reader',()=>{
  const accepted=applyStudyEvent(initial(),event({sequence:'9007199254740993'}),base.presenterID).state;
  assert.equal(applyStudyEvent(accepted,event({sequence:'9007199254740994'}),base.presenterID).reason,'duplicate-event');
  assert.equal(applyStudyEvent(accepted,event({eventID:'old',sequence:'9007199254740992'}),base.presenterID).reason,'stale-sequence');
  assert.equal(applyStudyEvent(accepted,event({eventID:'other',roomID:'another-room'}),base.presenterID).reason,'wrong-room');
  assert.equal(applyStudyEvent(accepted,event({eventID:'other'}),'another-person').reason,'unauthorized-presenter');
});
test('peer cannot self-promote with a newer epoch',()=>{
  const state=initial();
  assert.equal(applyStudyEvent(state,event({presenterEpoch:'2'}),base.presenterID).reason,'wrong-epoch');
  const rejected=applyStudyEvent(state,event({presenterID:'viewer',presenterEpoch:'2'}),'viewer');
  assert.equal(rejected.accepted,false);assert.equal(rejected.state,state);
});
test('authoritative presenter transfer resets sequence and retains private follow choice',()=>{
  let state=applyStudyEvent(initial(false),event(),base.presenterID).state;
  state=applyPresenterGrant(state,{roomID:base.roomID,presenterID:'new-presenter',presenterEpoch:'2'});
  assert.equal(state.following,false);assert.equal(state.lastSequence,null);assert.equal(state.sharedAnchor,undefined);
  assert.equal(applyStudyEvent(state,event({eventID:'old-presenter',sequence:'2'}),base.presenterID).accepted,false);
  const next=applyStudyEvent(state,event({eventID:'new',presenterID:'new-presenter',presenterEpoch:'2',sequence:'0'}),'new-presenter');
  assert.equal(next.accepted,true);assert.equal(next.applied,false);
  assert.equal(applyPresenterGrant(next.state,{roomID:base.roomID,presenterID:'former',presenterEpoch:'1'}),next.state);
});
test('local publish records once and its RTC echo is ignored',()=>{
  const host=createStudySyncState({roomID:base.roomID,localIdentity:base.presenterID,presenterID:base.presenterID,presenterEpoch:'1'});
  const local=recordLocalStudyEvent(host,event());
  assert.equal(local.accepted,true);assert.equal(local.applied,true);
  assert.equal(applyStudyEvent(local.state,event(),base.presenterID).reason,'local-echo');
});
test('deduplication storage is bounded without accepting stale events after eviction',()=>{
  let state=initial();
  for(let i=1;i<=300;i++) state=applyStudyEvent(state,event({eventID:'event-'+i,sequence:String(i)}),base.presenterID).state;
  assert.equal(state.seenEventIDs.length,256);
  assert.equal(applyStudyEvent(state,event({eventID:'event-1',sequence:'1'}),base.presenterID).reason,'stale-sequence');
});
test('chosen-source capability request contains no inventory or titles',()=>{
  const request=createSourceCapabilityRequest(base.anchor,'request-1');
  assert.deepEqual(Object.keys(request).sort(),['locationID','protocolVersion','requestID','source']);
  assert.equal('documentID' in request.source,false);
  assert.equal(parseSourceCapabilityRequest({...request,library:['private']}).ok,false);
});
test('declined capability lookup never scans local storage',async()=>{
  let called=false;
  const answer=await answerSourceCapabilityRequest(createSourceCapabilityRequest(base.anchor,'request-1'),false,async()=>{
    called=true;return {status:'exact',contentTypes:['document'],maxTransferBytes:1024};
  });
  assert.equal(called,false);
  assert.deepEqual(answer,{protocolVersion:2,requestID:'request-1',status:'declined',contentTypes:[],maxTransferBytes:0});
});
test('capability reply correlates the exact request and rejects additional disclosure',()=>{
  const reply={protocolVersion:2,requestID:'request-1',status:'exact',contentTypes:['document'],maxTransferBytes:1024};
  assert.equal(parseSourceCapabilityResponse(reply,'request-1').ok,true);
  assert.equal(parseSourceCapabilityResponse(reply,'request-2').ok,false);
  assert.equal(parseSourceCapabilityResponse({...reply,filename:'private.pdf'},'request-1').ok,false);
});
test('decoded anchors do not retain mutable caller arrays',()=>{
  const input={...base.anchor,commentaryIDs:['one']};
  const result=parseStudyAnchor(input);assert.ok(result.ok);
  input.commentaryIDs.push('two');
  assert.deepEqual(result.value.commentaryIDs,['one']);
});
