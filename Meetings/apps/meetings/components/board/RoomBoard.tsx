'use client';
import React,{useCallback,useEffect,useRef,useState} from 'react';
import dynamic from 'next/dynamic';
import {ApiError,request,roomPath,type Session} from '@itorah/web/api';
import {rebase} from './rebase';
import type {BoardAsset,BoardDocument,BoardOperation} from './board';
import {RoomEvent,type Room,type RemoteParticipant} from 'livekit-client';

const revisionTopic='itorah.board.refresh.v1';
function announce(room?:Room) {
  // A wake-up only. No document, identity or revision is accepted over RTC.
  void room?.localParticipant.publishData(new Uint8Array([1]),
    {topic:revisionTopic,reliable:false}).catch(()=>{});
}

const Editor=dynamic(async()=>{
  Object.assign(window,{EXCALIDRAW_ASSET_PATH:'/board-assets/'});
  return import('./Editor');
},{ssr:false});
type Snapshot={document:BoardDocument;canEdit:boolean};
type Loaded=Snapshot&{files:BoardAsset[]};

type Props={session:Session;dark:boolean;he:boolean;room?:Room;visible:boolean};
export default function RoomBoard({session,dark,he,room,visible}:Props) {
  const [list,setList]=useState<string[]>([]),[id,select]=useState('');
  const [current,show]=useState<Loaded>();
  const [pending,setPending]=useState(false),[failed,setFailed]=useState(false);
  const [busy,setBusy]=useState(false);
  const dirty=useRef(false),sequence=useRef(0),latest=useRef<Loaded>();
  const api=useCallback(<T,>(suffix:string,body?:unknown)=>
    request<T>(roomPath(session.roomID,'boards'+suffix),session.sessionToken,body),
    [session.roomID,session.sessionToken]);
  const updateDirty=useCallback((value:boolean)=>{dirty.current=value;setPending(value);},[]);
  useEffect(()=>{
    if(!pending&&!busy)return;
    const protect=(event:BeforeUnloadEvent)=>{
      event.preventDefault();
      event.returnValue=true;
    };
    window.addEventListener('beforeunload',protect);
    return ()=>window.removeEventListener('beforeunload',protect);
  },[pending,busy]);
  const refresh=useCallback(async(ack?:number)=>{
    const ticket=++sequence.current;
    try {
      if(!id) {
        const result=await api<{boardIDs:string[]}>('');
        if(ticket===sequence.current)setList(result.boardIDs);
      } else {
        const path='/'+encodeURIComponent(id);
        const value=await api<Snapshot>(path);
        if(ticket!==sequence.current)return;
        const doc=value.document;
        if(doc.id!==id||doc.workspaceID!==session.roomID||doc.schemaVersion!==1||
           (ack!==undefined&&doc.revision<ack)) throw Error('Invalid board');
        const previous=latest.current;
        if(previous && ack===undefined && (dirty.current||doc.revision<=previous.document.revision)) {
          if(previous.canEdit!==value.canEdit)show(latest.current={...previous,canEdit:value.canEdit});
          setFailed(false);
          return;
        }
        const hashes=new Set(doc.elements.filter(e=>e.kind==='image').map(e=>String(e.properties.assetHash)));
        const files:BoardAsset[]=[];
        for(const hash of hashes) {
          if(!/^[a-f0-9]{64}$/.test(hash))continue;
          const asset=previous?.files.find(f=>f.hash===hash)??await api<BoardAsset>(path+'/assets/'+hash);
          if(asset.hash!==hash)throw Error('Invalid image');
          files.push(asset);
        }
        if(ticket!==sequence.current || (ack===undefined&&dirty.current))return;
        show(latest.current={...value,files});
        updateDirty(false);
      }
      if(ticket===sequence.current)setFailed(false);
    }catch{
      if(ticket===sequence.current)setFailed(true);
      if(ack!==undefined)throw Error('Refresh failed');
    }
  },[api,id,session.roomID,updateDirty]);
  useEffect(()=>{
    if(busy||!visible)return;
    let active=true,running=false,again=false,timer:ReturnType<typeof setTimeout>;
    let last=0;
    async function tick() {
      if(!active)return;
      if(running){again=true;return;}
      running=true;
      last=performance.now();
      await refresh();
      running=false;
      if(active)timer=setTimeout(tick,again?Math.max(0,500-(performance.now()-last)):2500);
      again=false;
    }
    function wake(){
      if(!active)return;
      if(running){again=true;return;}
      clearTimeout(timer);
      timer=setTimeout(tick,Math.max(0,500-(performance.now()-last)));
    }
    function receive(data:Uint8Array,peer?:RemoteParticipant,_kind?:unknown,topic?:string) {
      if(topic===revisionTopic&&data.length===1&&data[0]===1&&peer&&room?.remoteParticipants.has(peer.identity))wake();
    }
    room?.on(RoomEvent.DataReceived,receive);
    room?.on(RoomEvent.Reconnected,wake);
    window.addEventListener('online',wake);
    void tick();
    return ()=>{
      active=false;clearTimeout(timer);sequence.current++;
      room?.off(RoomEvent.DataReceived,receive);
      room?.off(RoomEvent.Reconnected,wake);
      window.removeEventListener('online',wake);
    };
  },[refresh,busy,visible,room]);

  async function create(){
    setBusy(true);
    try {
      const document:BoardDocument={schemaVersion:1,id:crypto.randomUUID(),accountID:session.identity,
        ownerID:session.identity,workspaceID:session.roomID,revision:0,elements:[],extensions:{}};
      await api('/'+document.id+'/share',{document});
      announce(room);
      select(document.id);
    }catch{setFailed(true);}
    finally{setBusy(false);}
  }
  async function commit(op:BoardOperation,assets:BoardAsset[]){
    if(!current?.canEdit||op.boardID!==id||busy)throw Error('Unavailable');
    setBusy(true);
    try {
      const path='/'+encodeURIComponent(id);
      for(const asset of assets)await api(path+'/assets/'+asset.hash,asset);
      const send=()=>api<{operationID:string;revision:number}>(path+'/operations',op);
      const ack=await send().catch(async error=>{
        if(!(error instanceof ApiError)||error.status!==409||error.code!=='board_conflict')throw error;
        const next=await rebase(op,current.document.elements,after=>api(path+'/operations?after='+after));
        // Retain the exact payload in Editor if the rebased ACK is lost.
        op.expectedRevision=next.expectedRevision;
        return send();
      });
      if(ack.operationID!==op.operationID||ack.revision<=op.expectedRevision)throw Error('Invalid acknowledgment');
      announce(room);
      await refresh(ack.revision);
    }finally{setBusy(false);}
  }

  return <div hidden={!visible} style={{display:visible?'flex':'none',flexDirection:'column',flex:1,height:'100%',minHeight:0}}>
    <div dir={he?'rtl':'ltr'}>
      {failed&&<span role="alert">{he?'אין חיבור ללוח':'Board unavailable'}</span>}
      {!id && session.role==='host'&&<button className="button primary small" disabled={busy} onClick={create}>
        {he?'יצירה ושיתוף לוח חדש':'Create and share a blank board'}</button>}
      {!id&&list.map((board,index)=><button className="button small" key={board} onClick={()=>select(board)}>
        {he?'לוח ':'Board '}{index+1}</button>)}
      {id&&<button className="button small" disabled={pending||busy} onClick={()=>{
        select('');show(undefined);latest.current=undefined;
      }}>{he?'לוחות':'Boards'}</button>}
      {current&&<span data-testid="board-revision">{current.document.revision}</span>}
    </div>
    {current&&<div style={{flex:1,minHeight:0}}><Editor key={id} {...current} canEdit={!failed&&current.canEdit}
      room={room} commit={commit} he={he} dark={dark} dirty={updateDirty}/></div>}
  </div>;
}

export function BoardProof({session}:{session:Session}){
  const [visible,setVisible]=useState(true);
  return <>
    <button data-testid="board-toggle" aria-pressed={visible} onClick={()=>setVisible(value=>!value)}>לוח</button>
    <RoomBoard visible={visible} session={session} he dark={false}/>
  </>;
}
