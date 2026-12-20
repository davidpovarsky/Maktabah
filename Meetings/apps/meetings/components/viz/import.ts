import type {BoardDocument} from '../board/board';
import {decode} from './scene';

const limit=8*1024*1024;
export async function previewFile(file:Blob){
  if(!file.size||file.size>limit)throw Error('Size');
  const input=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(await file.arrayBuffer()),(key,value)=>{
    if(/^(?:__proto__|constructor|prototype|authorization|secret|password|(?:api|private)[_-]?key|.*token|inviteCode|cookie)$/i.test(key))
      throw Error('Sensitive field');
    return value;
  }) as BoardDocument;
  const scene=decode(input);
  if(!input.elements[0].properties.metadata||typeof input.elements[0].properties.metadata!=='object'||
    Array.isArray(input.elements[0].properties.metadata))throw Error('Missing metadata');
  for(const e of input.elements){
    if(!e.extensions||Array.isArray(e.extensions)||typeof e.extensions!=='object'||
      [e.x,e.y,e.rotation,e.width,e.height].some(v=>v!==0))throw Error('Invalid envelope');
  }
  // Keep scene-local data, never inherit an external document's authority.
  return {scene,elements:input.elements};
}

export function roomCopy(elements:BoardDocument['elements'],identity:string,roomID:string):BoardDocument{
  return {schemaVersion:1,id:crypto.randomUUID(),accountID:identity,ownerID:identity,workspaceID:roomID,
    revision:0,extensions:{},elements};
}
