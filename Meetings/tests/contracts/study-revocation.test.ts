import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  applyStudyEvent, clearSharedAnchor, createStudySyncState, setPrivateAnchor,
  type StudyEventV2, type StudySyncState,
} from '../../packages/communication-core/index';
const fixture=JSON.parse(readFileSync(new URL('./fixtures/vectors.json',import.meta.url),'utf8'));
const base=JSON.parse(fixture.vectors[0].json) as StudyEventV2;
const event:StudyEventV2={...base,eventID:'revocable-event',sequence:'100'};
function received(following=true):StudySyncState{
 const state=createStudySyncState({roomID:event.roomID,localIdentity:'viewer',
   presenterID:event.presenterID,presenterEpoch:event.presenterEpoch,following});
 const result=applyStudyEvent(state,event,event.presenterID);
 assert.equal(result.accepted,true);return result.state;
}
test('canonical null clears a followed source without changing current presenter or follow choice',()=>{
 const before=received(),cleared=clearSharedAnchor(before);
 assert.equal(cleared.sharedAnchor,undefined);assert.equal(cleared.visibleAnchor,undefined);
 assert.equal(cleared.following,true);assert.equal(cleared.presenterID,before.presenterID);
 assert.equal(cleared.presenterEpoch,before.presenterEpoch);assert.equal(cleared.roomID,before.roomID);
 assert.equal(cleared.localIdentity,before.localIdentity);
 assert.deepEqual(clearSharedAnchor(cleared),cleared);
 assert.equal(before.sharedAnchor?.contentHash,event.anchor.contentHash); // Pure reducer.
});
test('canonical null preserves independent private location and opt-out',()=>{
 const local={...event.anchor,locationID:'line:2'};
 const before=setPrivateAnchor(received(),local),cleared=clearSharedAnchor(before);
 assert.equal(cleared.sharedAnchor,undefined);assert.deepEqual(cleared.visibleAnchor,local);
 assert.equal(cleared.following,false);assert.equal(cleared.lastSequence,'100');
});
test('revocation retains duplicate/stale barriers and permits the next authorized source',()=>{
 const before=received(),cleared=clearSharedAnchor(before);
 assert.equal(cleared.lastSequence,'100');assert.deepEqual(cleared.seenEventIDs,before.seenEventIDs);
 assert.equal(applyStudyEvent(cleared,event,event.presenterID).reason,'duplicate-event');
 assert.equal(applyStudyEvent(cleared,{...event,eventID:'old-replay'},event.presenterID).reason,'stale-sequence');
 assert.equal(applyStudyEvent(cleared,{...event,eventID:'wrong-epoch',sequence:'101',presenterEpoch:'2'},
   event.presenterID).reason,'wrong-epoch');
 const resumed=applyStudyEvent(cleared,{...event,eventID:'next-authorized',sequence:'101'},event.presenterID);
 assert.equal(resumed.accepted,true);assert.equal(resumed.applied,true);
 assert.deepEqual(resumed.state.visibleAnchor,event.anchor);
});
