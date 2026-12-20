export type View={position:number[];target:number[]};
export type Packet=View & {sceneID:string;time:number;selection?:string;variant?:string};
export const topic='itorah.scene.camera.v1';

const vector=(a:number[])=>Array.isArray(a)&&a.length===3&&a.every(n=>Number.isFinite(n)&&Math.abs(n)<100000);

export function camera(data:Uint8Array,id:string,duration:number,sender:string,presenter:string){
  if(!presenter||sender!==presenter||data.length>3000)return;
  try{
    const p:Packet=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data));
    if(p.sceneID===id&&vector(p.position)&&vector(p.target)&&p.position.some((n,i)=>n!==p.target[i])&&
      Number.isFinite(p.time)&&p.time>=0&&p.time<=duration&&
      (p.variant==null||typeof p.variant==='string')&&(p.selection==null||typeof p.selection==='string'))return p;
  }catch{}
}
