import React,{createContext,useContext} from 'react';
type Control={trace:string[];pendingConnect:(()=>void)|null;holdConnect:boolean;failDisconnects:number;room:ControlledRoom|null};
const control=()=>((window as any).__sessionFixture as Control);
export class ControlledRoom {
 state='disconnected';name='cleanup-room';remoteParticipants=new Map();handlers=new Map();
 localParticipant={identity:'cleanup-self',name:'Fixture participant',isMicrophoneEnabled:false,isCameraEnabled:false,
  setMicrophoneEnabled:async()=>{control().trace.push('microphone-request');},
  setCameraEnabled:async()=>{control().trace.push('camera-request');},publishData:async()=>{},performRpc:async()=>''};
 constructor(){control().room=this;}
 async connect(){const c=control();c.trace.push('connect-start');if(c.holdConnect)await new Promise<void>(resolve=>{c.pendingConnect=resolve;});this.state='connected';c.trace.push('connect-finished');}
 async disconnect(){const c=control();c.trace.push('disconnect-start');if(c.failDisconnects>0){c.failDisconnects--;c.trace.push('disconnect-rejected');throw new Error('fixture-disconnect-failed');}this.state='disconnected';c.trace.push('disconnect-finished');}
 on(name:string,fn:unknown){this.handlers.set(name,fn);return this;}
 off(name:string,fn:unknown){if(this.handlers.get(name)===fn)this.handlers.delete(name);return this;}
 registerRpcMethod(name:string,fn:unknown){this.handlers.set(name,fn);}
 unregisterRpcMethod(name:string){this.handlers.delete(name);}
}
export const Room=ControlledRoom;
export class RemoteParticipant {}
export const RoomEvent={DataReceived:'data',Reconnected:'reconnected'};
export const ConnectionState={Connected:'connected',Disconnected:'disconnected',Reconnecting:'reconnecting'};
export const Track={Source:{Camera:'camera',Microphone:'microphone',ScreenShare:'screen'}};
export const RoomContext=createContext<any>(null);
export const useConnectionState=()=>useContext(RoomContext)?.state??'disconnected';
export const useParticipants=()=>[];
export const useTracks=()=>[];
export const useLocalParticipant=()=>({localParticipant:useContext(RoomContext)?.localParticipant,isMicrophoneEnabled:false,isCameraEnabled:false});
export const Empty=()=>null;
export const RoomAudioRenderer=Empty,StartAudio=Empty,KeyboardShortcuts=Empty;
export const useLowCPUOptimizer=()=>{};
export function TrackToggle({children}:{children:React.ReactNode}){return <button>{children}</button>;}
export const MediaDeviceMenu=TrackToggle;
export function ModalOverlay({children,isOpen}:{children:React.ReactNode;isOpen:boolean}){return isOpen?<div>{children}</div>:null;}
export function Modal({children}:{children:React.ReactNode}){return <div>{children}</div>;}
export const Dialog=Modal,Heading=Modal;
export function PreJoin({onSubmit,defaults}:{onSubmit:(value:unknown)=>void;defaults:{username:string}}){
 return <button onClick={()=>onSubmit({username:defaults.username,videoEnabled:false,audioEnabled:false,videoDeviceId:'',audioDeviceId:''})}>Join fixture</button>;
}
