import {useEffect,useRef} from 'react';
import {RoomEvent,type Room,type RemoteParticipant} from 'livekit-client';
import type {ExcalidrawImperativeAPI,Collaborator,SocketId,ExcalidrawProps} from '@excalidraw/excalidraw/types';

const topic='itorah.board.pointer.v1';
const encoder=new TextEncoder(),decoder=new TextDecoder();

// Lossy room data carries no elements, files, authorization claims or durable state.
export function useBoardPointer(room:Room|undefined,api:ExcalidrawImperativeAPI|undefined,boardID:string) {
  const last=useRef(0);
  useEffect(()=>{
    if(!api||!room)return;
    const collaborators=new Map<SocketId,Collaborator>();
    const seen=new Map<SocketId,number>();
    const receive=(payload:Uint8Array,participant?:RemoteParticipant,_kind?:unknown,name?:string)=>{
      if(name!==topic||!participant||payload.length>320||!room.remoteParticipants.has(participant.identity))return;
      const key=participant.sid as SocketId,now=performance.now();
      if(now-(seen.get(key)??-Infinity)<32)return;
      try {
        const {id,x,y,tool,button}=JSON.parse(decoder.decode(payload));
        if(id!==boardID||!Number.isFinite(x)||!Number.isFinite(y)||Math.abs(x)>1000||Math.abs(y)>1000||
           !['up','down'].includes(button)||!['laser','pointer'].includes(tool))return;
        seen.set(key,now);
        collaborators.set(key,{username:participant.name||participant.identity,button,pointer:{x:x*1600,y:y*1000,tool}});
        api.updateScene({collaborators:new Map(collaborators)});
      }catch{/* Ignore malformed room packets. */}
    };
    room.on(RoomEvent.DataReceived,receive);
    const timer=setInterval(()=>{
      let expired=false;
      for(const [key,time] of seen)if(performance.now()-time>2500){
        seen.delete(key);collaborators.delete(key);expired=true;
      }
      if(expired)api.updateScene({collaborators:new Map(collaborators)});
    },500);
    return ()=>{room.off(RoomEvent.DataReceived,receive);clearInterval(timer);};
  },[api,room,boardID]);

  const send:NonNullable<ExcalidrawProps['onPointerUpdate']>=({pointer,button})=>{
    const now=performance.now();
    if(!room||now-last.current<60)return;
    last.current=now;
    const packet={id:boardID,x:pointer.x/1600,y:pointer.y/1000,tool:pointer.tool,button};
    void room.localParticipant.publishData(encoder.encode(JSON.stringify(packet)),{topic,reliable:false}).catch(()=>{});
  };
  return send;
}
