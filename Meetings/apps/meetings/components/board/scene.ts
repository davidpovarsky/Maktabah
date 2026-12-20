import { restoreElements } from '@excalidraw/excalidraw';
import type { ExcalidrawElement } from '@excalidraw/excalidraw/element/types';
import type { BinaryFileData } from '@excalidraw/excalidraw/types';
import type { BoardDocument, BoardElement, BoardOperation, BoardValue, BoardAsset } from './board';

const W = 1600, H = 1000;
const kinds = new Set(['rectangle','ellipse','diamond','line','arrow','stroke','text','image']);
const supported = (kind:string) => kinds.has(kind);
const same = (a:unknown,b:unknown) => JSON.stringify(a) === JSON.stringify(b);
const safeLink = (link:unknown) => typeof link === 'string' && /^https:\/\//i.test(link) ? link : null;

export async function hashFile(bytes:ArrayBuffer) {
  return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),
    n=>n.toString(16).padStart(2,'0')).join('');
}

export async function verifiedFile(asset:BoardAsset):Promise<BinaryFileData> {
  if (!['image/png','image/jpeg'].includes(asset.mimeType) || asset.data.length > 349528 ||
      await hashFile(Uint8Array.from(atob(asset.data),c=>c.charCodeAt(0)).buffer) !== asset.hash)
    throw Error('Invalid board asset');
  return {id:asset.hash,mimeType:asset.mimeType,created:Date.now(),
    dataURL:'data:'+asset.mimeType+';base64,'+asset.data} as BinaryFileData;
}

function toEditor(item:BoardElement, available:Set<string>) {
  const p=item.properties, kind=item.kind;
  const opaque=item.extensions.excalidraw;
  const extra=opaque && typeof opaque==='object' && !Array.isArray(opaque) ? opaque : {};
  const base={id:item.id,x:item.x*W,y:item.y*H,width:item.width*W,height:item.height*H,angle:item.rotation};
  if (!supported(kind) || (kind==='image' && !available.has(String(p.assetHash)))) {
    return {...base,type:'text',locked:true,text:'🔒 '+kind,strokeColor:'#868e96',fontFamily:2};
  }
  const points = Array.isArray(p.points) ? p.points as number[][] : [];
  const binding=(id:BoardValue,old:BoardValue)=>typeof id==='string' ?
    {...(old && typeof old==='object' ? old : {focus:0,gap:1}),elementId:id} : null;
  // Restore engine details first. Canonical geometry, text and references always win.
  return {...extra,...base,type:kind==='stroke'?'freedraw':kind,isDeleted:false,
    groupIds:typeof p.groupID==='string' ? [p.groupID,...(Array.isArray(extra.groupIds)?extra.groupIds.slice(1):[])] : [],
    link:safeLink(p.link),strokeColor:p.strokeColor??'#1e1e1e',backgroundColor:p.backgroundColor??'transparent',
    strokeWidth:p.strokeWidth??2,roughness:extra.roughness??0,
    ...(kind==='text' && {text:p.text,originalText:p.text,fontSize:p.fontSize??20,fontFamily:extra.fontFamily??2,
      textAlign:extra.textAlign??(p.direction==='rtl'?'right':'left')}),
    ...(kind==='image' && {fileId:p.assetHash,status:'saved'}),
    ...(points.length && {points:points.map(([x,y])=>[x*W,y*H])}),
    ...(kind==='stroke' && {pressures:points.map(point=>point[2]),simulatePressure:extra.simulatePressure??false}),
    ...(kind==='arrow' && {startBinding:binding(p.startID,extra.startBinding),endBinding:binding(p.endID,extra.endBinding)})};
}

export function scene(board:BoardDocument, files:BinaryFileData[]) {
  const available=new Set<string>(files.map(f=>f.id));
  const raw=board.elements.map(item=>toEditor(item,available));
  return restoreElements(raw as unknown as ExcalidrawElement[],null,{repairBindings:true});
}

function canonical(e:ExcalidrawElement, old?:BoardElement):BoardElement {
  const kind=e.type==='freedraw'?'stroke':e.type;
  if(!supported(kind)) throw Error('Unsupported element');
  const properties:Record<string,BoardValue>={...old?.properties,strokeColor:e.strokeColor,
    backgroundColor:e.backgroundColor,strokeWidth:e.strokeWidth};
  if(e.link) {
    if(!safeLink(e.link)) throw Error('Unsupported link');
    properties.link=e.link;
  } else if(safeLink(properties.link)) delete properties.link;
  if(e.groupIds.length) properties.groupID=e.groupIds[0];
  else delete properties.groupID;
  if(e.type==='text') {properties.text=e.originalText;properties.fontSize=e.fontSize;}
  if(e.type==='image') {
    if(!e.fileId || !/^[a-f0-9]{64}$/.test(e.fileId)) throw Error('Missing asset');
    properties.assetHash=e.fileId;
  }
  if(e.type==='line'||e.type==='arrow'||e.type==='freedraw')
    properties.points=e.points.map(([x,y],i)=>[x/W,y/H,e.type==='freedraw'?e.pressures[i]??0.5:1]);
  if(e.type==='arrow') {
    if(e.startBinding) properties.startID=e.startBinding.elementId;
    else delete properties.startID;
    if(e.endBinding) properties.endID=e.endBinding.elementId;
    else delete properties.endID;
  }
  const {id,x,y,width,height,angle,type,isDeleted,index,...engine}=e;
  return {...old,id,kind,x:x/W,y:y/H,width:width/W,height:height/H,rotation:angle,properties,
    extensions:{...old?.extensions,excalidraw:JSON.parse(JSON.stringify(engine))}};
}

export function changes(board:BoardDocument, initial:readonly ExcalidrawElement[],
                        current:readonly ExcalidrawElement[]):BoardOperation|null {
  const before=new Map(initial.map(e=>[e.id,e]));
  const after=new Map(current.filter(e=>!e.isDeleted).map(e=>[e.id,e]));
  const original=new Map(board.elements.map(item=>[item.id,item]));
  const upsert:BoardElement[]=[],remove:string[]=[];
  for(const item of board.elements) {
    const prev=before.get(item.id);
    if(!prev||prev.locked||!supported(item.kind)) continue;
    if(!after.has(item.id)) remove.push(item.id);
  }
  for(const e of after.values()) {
    const prev=before.get(e.id);
    if(prev?.locked || same(prev,e)) continue;
    if(!prev && original.has(e.id)) throw Error('Duplicate ID');
    upsert.push(canonical(e,original.get(e.id)));
  }
  return upsert.length||remove.length ? {operationID:crypto.randomUUID(),boardID:board.id,
    expectedRevision:board.revision,upsert,remove} : null;
}
