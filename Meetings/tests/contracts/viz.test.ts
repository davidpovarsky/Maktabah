import assert from 'node:assert/strict';
import test from 'node:test';
import {camera} from '../../apps/meetings/components/viz/camera';
import {previewFile,roomCopy} from '../../apps/meetings/components/viz/import';
import {decode,edit,project,type SceneNode} from '../../apps/meetings/components/viz/scene';
import fixture from '../../apps/meetings/components/viz/mavoy.json';
import type {BoardDocument} from '../../apps/meetings/components/board/board';

const input=()=>structuredClone(fixture) as unknown as BoardDocument;
test('host preview bounds input, rejects credential fields and re-scopes the copy',async()=>{
  const doc=input();
  const preview=await previewFile(new Blob([JSON.stringify(doc)]));
  const copy=roomCopy(preview.elements,'other','class');
  assert.notEqual(copy.id,doc.id);
  assert.equal(copy.ownerID,'other');
  assert.equal(copy.workspaceID,'class');
  assert.deepEqual(copy.elements,doc.elements);
  doc.elements[0].extensions.sessionToken='forbidden';
  await assert.rejects(previewFile(new Blob([JSON.stringify(doc)])));
  await assert.rejects(previewFile(new Blob([new Uint8Array(8388609)])));
  await assert.rejects(previewFile(new Blob(['{}'])));
});
test('follow accepts only the selected scene and presenter with bounded camera state',()=>{
  const base={position:[1,2,3],target:[0,0,0],time:2,sceneID:fixture.id};
  const parse=(overrides:object,sender='teacher')=>camera(
    new TextEncoder().encode(JSON.stringify({...base,...overrides})),fixture.id,4,sender,'teacher');
  assert.deepEqual(parse({}),base);
  assert.equal(parse({},'stranger'),undefined);
  for(const patch of [{time:5},{sceneID:'elsewhere'},{position:[0,0,0]},{target:[0,null,1]},
    {target:[1e20,0,0]},{variant:'v'.repeat(3000)},{selection:42}])assert.equal(parse(patch),undefined);
});
test('project before, between, after, with variant',()=>{
  const doc=input();
  const scene=decode(doc);
  for(const [time,z] of [[0,-2],[1,-1],[2,0],[4,2],[5,2]]){
    const nodes=project(scene,'open',time);
    assert.equal(nodes.find(n=>n.id==='marker')!.position[2],z);
    assert.equal(nodes.find(n=>n.id==='beam')!.visible,false);
  }
  assert.equal(project(scene,'',0).find(n=>n.id==='beam')!.visible,true);
  assert.deepEqual(doc,input());
});
test('bound edit is atomic and opaque properties survive',()=>{
  const doc=input();
  doc.elements[0].properties.future={x:'opaque'};
  const op=edit(doc,'beam','height',.5);
  assert.deepEqual(op.upsert.map(e=>e.id),['beam','scene']);
  assert.deepEqual(op.upsert[1].properties.future,{x:'opaque'});
  const scene=decode({...doc,elements:doc.elements.map(e=>op.upsert.find(u=>u.id===e.id)??e)});
  assert.equal(scene.parameters[0].value,.5);
  assert.equal(scene.nodes.find(n=>n.id==='beam')!.size[1],.5);
  assert.equal(edit(doc,'marker','z',1).upsert.length,1);
  assert.equal(decode(doc).parameters[0].value,.25);
  for(const v of [NaN,Infinity,.01,1.01])assert.throws(()=>edit(doc,'beam','height',v));
});
test('reject cycles, invalid meshes, nonfinite transforms and duplicate keys',()=>{
  for(const props of [{parentID:'floor'},{kind:'mesh',indices:[1,2,3]},{position:[NaN,0,0]},
    {kind:'extrusion',points:[[0,1,0],[1,0,0],[1,0,1]]},{size:[0,0,1]},{scale:[11,1,1]},
    {assetHash:'A'.repeat(64)},{assetHash:3},{label:'א'.repeat(1025)},{kind:'א'.repeat(65)}]){
    const doc=input();
    Object.assign(doc.elements[1].properties.node as SceneNode,props);
    assert.throws(()=>decode(doc));
  }
  const doc=input();
  const track=doc.elements[0].properties.timeline as unknown[];
  track.push(track[0]);
  assert.throws(()=>decode(doc));
});
