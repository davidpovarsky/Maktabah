import type {BoardElement,BoardOperation} from './board';

interface Delta {
  canEdit:boolean;
  revision:number;
  changes:{revision:number;operation:BoardOperation}[];
}

export class EditConflict extends Error {}

function footprint(op:BoardOperation,prior:Map<string,BoardElement>) {
  const ids=new Set([...op.remove,...op.upsert.map(e=>e.id)]);
  const touched=new Set([...ids].map(id=>'element:'+id));
  function related(e?:BoardElement){
    if(!e)return;
    for(const key of ['startID','endID']){
      const id=e.properties[key];
      if(typeof id==='string')touched.add('element:'+id);
    }
    if(typeof e.properties.groupID==='string')touched.add('group:'+e.properties.groupID);
    const extra=e.extensions.excalidraw;
    if(!extra||typeof extra!=='object'||Array.isArray(extra))return;
    for(const key of ['containerId','frameId']){
      if(typeof extra[key]==='string')touched.add('element:'+extra[key]);
    }
    if(Array.isArray(extra.boundElements))for(const binding of extra.boundElements)
      if(binding&&typeof binding==='object'&&!Array.isArray(binding)&&typeof binding.id==='string')
        touched.add('element:'+binding.id);
    if(Array.isArray(extra.groupIds))for(const group of extra.groupIds)touched.add('group:'+group);
  }
  for(const id of ids)related(prior.get(id));
  op.upsert.forEach(related);
  return touched;
}

// Inspect the journal rather than comparing snapshots: delete/recreate and
// edit/revert on the same object are conflicts, even when the bytes match.
export async function rebase(local:BoardOperation,initial:BoardElement[],read:(after:number)=>Promise<Delta>) {
  const prior=new Map(initial.map(e=>[e.id,e]));
  const mine=footprint(local,prior);
  let revision=local.expectedRevision;
  let goal:number|undefined;
  do {
    const delta=await read(revision);
    goal??=delta.revision;
    if(!delta.canEdit||!Number.isSafeInteger(goal)||goal<=revision||delta.revision<goal||!delta.changes.length)
      throw new EditConflict();
    for(const change of delta.changes){
      const remote=change.operation;
      if(remote.boardID!==local.boardID||remote.expectedRevision!==revision||change.revision!==revision+1)
        throw new EditConflict();
      for(const key of footprint(remote,prior))if(mine.has(key))throw new EditConflict();
      remote.remove.forEach(id=>prior.delete(id));
      remote.upsert.forEach(e=>prior.set(e.id,e));
      revision=change.revision;
      if(revision===goal)break;
    }
  }while(revision<goal);
  return {...local,expectedRevision:revision};
}
