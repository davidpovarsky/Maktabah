import React,{useState} from 'react';
import {createRoot} from 'react-dom/client';
import {RoomContext} from '@livekit/components-react';
import {Room,RoomEvent} from 'livekit-client';
import ChatPanel from 'chat-under-test';

const testWindow=window as any;
testWindow.mediaRequests=[];
if(navigator.mediaDevices){
 navigator.mediaDevices.getUserMedia=async constraints=>{testWindow.mediaRequests.push({kind:'user',constraints});throw new Error('Media is outside this component fixture');};
 navigator.mediaDevices.getDisplayMedia=async constraints=>{testWindow.mediaRequests.push({kind:'display',constraints});throw new Error('Display media is outside this component fixture');};
}
const session={roomID:'component-room',sessionToken:'component-only-not-a-live-token',identity:'fixture-self'};
const room=new Room({adaptiveStream:false,dynacast:false});
let root:ReturnType<typeof createRoot>|undefined,changeRole:any;
const peer={identity:'fixture-peer',displayName:'Fixture peer',role:'participant',admission:'admitted',joinedAt:0};
function Harness({initialRole}:{initialRole:string}){
 const [role,setRole]=useState(initialRole);changeRole=setRole;
 const self={identity:session.identity,displayName:'Fixture self',role,admission:'admitted',joinedAt:0};
 return <RoomContext.Provider value={room}><ChatPanel session={session as any} locale="en" members={[self,peer] as any} shares={[]} onOpen={()=>{}} onShare={()=>{}}/></RoomContext.Provider>;
}
testWindow.mountChat=(role='participant')=>{
 root?.unmount();sessionStorage.clear();
 root=createRoot(document.getElementById('root')!);root.render(<Harness initialRole={role}/>);
};
testWindow.setRole=(role:string)=>changeRole(role);
testWindow.refreshChat=()=>room.emit(RoomEvent.Reconnected);
testWindow.unmountChat=()=>{root?.unmount();root=undefined;};
