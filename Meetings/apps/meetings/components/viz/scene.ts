import type { BoardDocument, BoardElement, BoardOperation } from '../board/board';

export type SceneNode = {
  id: string; kind: string; parentID?: string; position: number[]; rotation: number[];
  scale: number[]; size: number[]; color: string; opacity: number; visible: boolean;
  points: number[][]; indices: number[]; label?: string; assetHash?:string;
};
export const fields = ['x','y','z','width','height','depth','opacity','visible'] as const;
export type Field = typeof fields[number];
type Binding = { id:string; nodeID:string; field:Field; value:number };
export type Parameter = Binding & {min:number; max:number; unit:string};
export type Frame = Binding & {time:number};
export type Scene = {
  parameters:Parameter[]; variants:{id:string; title:string; changes:Frame[]}[];
  timeline:Frame[]; nodes:SceneNode[];
};

function check(condition:unknown): asserts condition {
  if (!condition) throw Error('Invalid scene');
}
const finite = (value:number) => Number.isFinite(value) && Math.abs(value)<=1000;
const vector = (v:number[],n=3) => Array.isArray(v) && v.length===n && v.every(finite);
const encoder=new TextEncoder();
const bytes=(s:string)=>encoder.encode(s).length;
const name = (s:string) => typeof s==='string' && !!s.trim() && bytes(s)<=128 && !/[\x00-\x1f\x7f]/.test(s);
function valid(field:Field,value:number){
  const i=fields.indexOf(field);
  return i>=0 && finite(value) && (i<3 || (i<6 ? value>0 :
    i===6 ? value>=0 && value<=1 : value===1 || value===0));
}
export function read(n:SceneNode,field:Field){
  const i=fields.indexOf(field);
  return i<3?n.position[i]:i<6?n.size[i-3]:i===6?n.opacity:Number(n.visible);
}
function write(n:SceneNode,field:Field,value:number){
  check(valid(field,value));
  const i=fields.indexOf(field);
  if(i<3)n.position[i]=value;
  else if(i<6)n.size[i-3]=value;
  else if(i===6)n.opacity=value;
  else n.visible=Boolean(value);
}
export function decode(doc:BoardDocument):Scene {
  check(doc.schemaVersion===1 && doc.elements.length>=2 && doc.elements.length<=513);
  const roots=doc.elements.filter(e=>e.kind==='scene3D');
  check(roots.length===1 && roots[0].id==='scene');
  const root=roots[0].properties;
  check(doc.elements[0]===roots[0] && root.version===1 && root.axes==='RH_Y_UP' && root.unit==='conceptual');
  const {parameters,variants,timeline}=root as unknown as Scene;
  check(Array.isArray(parameters)&&parameters.length<=256&&Array.isArray(variants)&&variants.length<=32&&
    Array.isArray(timeline)&&timeline.length<=4096);
  let budget=20000,indexBudget=120000;
  const map=new Map<string,SceneNode>();
  for(const e of doc.elements){
    if(e===roots[0])continue;
    const n=e.properties.node as SceneNode;
    check(e.kind==='node3D'&&name(n.id)&&n.id===e.id&&n.id!=='scene'&&!map.has(n.id)&&name(n.kind));
    check(vector(n.position)&&vector(n.rotation,4)&&Math.abs(Math.hypot(...n.rotation)**2-1)<0.0001&&
      vector(n.size)&&vector(n.scale)&&n.size.every(x=>x>0)&&n.scale.every(x=>x>0&&x<=10)&&
      valid('opacity',n.opacity)&&typeof n.visible==='boolean'&&/^#[a-f\d]{6}$/i.test(n.color));
    check(n.label===undefined || typeof n.label==='string'&&bytes(n.label)<=2048);
    check(n.assetHash===undefined || typeof n.assetHash==='string'&&/^[a-f0-9]{64}$/.test(n.assetHash));
    check(Array.isArray(n.points)&&Array.isArray(n.indices)&&(budget-=n.points.length)>=0&&
      n.indices.length<=60000&&(indexBudget-=n.indices.length)>=0);
    check(n.points.every(p=>vector(p))&&n.indices.length%3===0&&
      n.indices.every(i=>Number.isInteger(i)&&i>=0&&i<n.points.length));
    if(n.kind==='extrusion')check(n.points.length>=3&&n.points.length<=256&&n.points.every(p=>p[1]===0));
    if(n.kind==='mesh')check(n.indices.length>0);
    if(['path','arrow','measurement'].includes(n.kind))check(n.points.length>=2);
    map.set(n.id,n);
  }
  const nodes=[...map.values()];
  for(let node of nodes){
    let depth=0;
    while(node.parentID!=null){
      check(++depth<12 && map.has(node.parentID));
      node=map.get(node.parentID)!;
    }
  }
  const ids=new Set<string>();
  function binding(b:Binding) {
    check(name(b.id)&&!ids.has(b.id)&&map.has(b.nodeID)&&valid(b.field,b.value));
    ids.add(b.id);
  }
  const targets=new Set<string>();
  for(const p of parameters){
    binding(p);
    const target=p.nodeID+'/'+p.field;
    check(!targets.has(target)&&read(map.get(p.nodeID)!,p.field)===p.value);
    targets.add(target);
    check(valid(p.field,p.min)&&valid(p.field,p.max)&&p.min<=p.value&&p.value<=p.max&&name(p.unit));
  }
  let remaining=4096;
  function track(frames:Frame[]){
    check(Array.isArray(frames)&&(remaining-=frames.length)>=0);
    ids.clear();
    targets.clear();
    for(const f of frames){
      binding(f);
      const key=f.nodeID+'/'+f.field+'/'+f.time;
      check(!targets.has(key)&&Number.isFinite(f.time)&&f.time>=0&&f.time<=86400);
      targets.add(key);
    }
  }
  track(timeline);
  const keys=new Set<string>();
  for(const v of variants){
    check(name(v.id)&&!keys.has(v.id)&&typeof v.title==='string'&&!!v.title.trim()&&bytes(v.title)<=2048);
    keys.add(v.id);
    track(v.changes);
  }
  return {nodes,parameters,variants,timeline:[...timeline].sort((a,b)=>a.time-b.time)};
}

// A projection only. Neither the playhead nor the selected variant edits the journal.
export function project(scene:Scene,variant:string,time:number){
  const nodes=structuredClone(scene.nodes);
  const map=new Map(nodes.map(n=>[n.id,n]));
  function apply(b:Binding){write(map.get(b.nodeID)!,b.field,b.value)}
  scene.parameters.forEach(apply);
  const previous=new Map<string,Frame>();
  const done=new Set<string>();
  for(const frame of scene.timeline){
    const key=frame.nodeID+'/'+frame.field;
    if(done.has(key))continue;
    if(frame.time<=time){
      previous.set(key,frame);
      apply(frame);
      continue;
    }
    done.add(key);
    const from=previous.get(key);
    if(from && frame.field!=='visible'){
      apply({...frame,value:from.value+(frame.value-from.value)*(time-from.time)/(frame.time-from.time)});
    }
  }
  scene.variants.find(v=>v.id===variant)?.changes.forEach(apply);
  return nodes;
}
export function edit(doc:BoardDocument,id:string,field:Field,value:number):BoardOperation{
  const scene=decode(doc);
  const node=structuredClone(doc.elements.find(e=>e.id===id)!);
  write(node.properties.node as SceneNode,field,value);
  const upsert:BoardElement[]=[node];
  if(scene.parameters.some(p=>p.nodeID===id&&p.field===field)){
    const root=structuredClone(doc.elements.find(e=>e.id==='scene')!);
    for(const p of root.properties.parameters as Parameter[]){
      if(p.nodeID===id&&p.field===field){
        check(value>=p.min&&value<=p.max);
        p.value=value;
      }
    }
    upsert.push(root);
  }
  return {operationID:crypto.randomUUID(),boardID:doc.id,expectedRevision:doc.revision,upsert,remove:[]};
}
