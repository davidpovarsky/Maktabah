import assert from 'node:assert/strict';
import test from 'node:test';
import type {BoardOperation,BoardElement} from '../../apps/meetings/components/board/board';
import {EditConflict,rebase} from '../../apps/meetings/components/board/rebase';
import fixture from '../../apps/meetings/components/board/board.json';

const original=fixture.elements as BoardElement[];
const operation=(n:number,index:number):BoardOperation=>({
  operationID:'op-'+n,boardID:fixture.id,expectedRevision:n,
  upsert:[{...original[index],x:.25}],remove:[]
});
const draft={...operation(0,0),operationID:'local'};
const delta=(op:BoardOperation)=>({canEdit:true,revision:1,changes:[{revision:1,operation:op}]});

test('disjoint changes across pages keep local identity and payload',async()=>{
  const result=await rebase(draft,original,async after=>({
    canEdit:true,revision:2,changes:[{revision:after+1,operation:operation(after,after+2)}]
  }));
  assert.deepEqual(result,{...draft,expectedRevision:2});
  assert.equal(draft.expectedRevision,0);
});
test('shared ID, group, arrow binding and delete/recreate preserve the local draft',async()=>{
  const copy=structuredClone(draft);
  for(const index of [0,1,6])await assert.rejects(rebase(draft,original,async()=>delta(operation(0,index))),EditConflict);
  await assert.rejects(rebase(draft,original,async()=>({canEdit:true,revision:2,changes:[
    {revision:1,operation:{...operation(0,0),remove:['item-0'],upsert:[]}},
    {revision:2,operation:operation(1,0)}
  ]})),EditConflict);
  assert.deepEqual(draft,copy);
});
test('wrong board, revision gap, missing journal or revoked permission fail closed',async()=>{
  const valid=delta(operation(0,2));
  for(const invalid of [delta({...operation(0,2),boardID:'another'}),delta(operation(1,2)),
    {...valid,changes:[]},{...valid,canEdit:false}]){
    await assert.rejects(rebase(draft,original,async()=>invalid),EditConflict);
  }
});
