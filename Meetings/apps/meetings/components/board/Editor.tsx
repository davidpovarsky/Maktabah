'use client';
import React,{useEffect,useRef,useState} from 'react';
import {CaptureUpdateAction,Excalidraw} from '@excalidraw/excalidraw';
import type {ExcalidrawImperativeAPI, BinaryFileData} from '@excalidraw/excalidraw/types';
import type {ExcalidrawElement} from '@excalidraw/excalidraw/element/types';
import '@excalidraw/excalidraw/index.css';
import type {BoardDocument,BoardOperation,BoardAsset} from './board';
import {changes,hashFile,scene,verifiedFile} from './scene';
import {useBoardPointer} from './presence';
import {EditConflict} from './rebase';
import type {Room} from 'livekit-client';

type Props={
  room?:Room;
  document:BoardDocument; files:BoardAsset[]; canEdit:boolean; dark:boolean; he:boolean;
  dirty:(state:boolean)=>void;
  commit:(operation:BoardOperation,assets:BoardAsset[])=>Promise<void>;
};

export default function Editor({document:board,files,canEdit,dark,he,dirty,commit,room}:Props) {
  const [api,setAPI]=useState<ExcalidrawImperativeAPI>();
  const pointer=useBoardPointer(room,api,board.id);
  const fitted=useRef(false);
  const [locked,setLocked]=useState<string[]>([]);
  const [ready,setReady]=useState(false),[failed,setFailed]=useState(false);
  const [saving,setSaving]=useState(false);
  const [conflict,setConflict]=useState(false);
  const initial=useRef<readonly ExcalidrawElement[]>([]);
  const retry=useRef<BoardOperation|null>(null);
  const timer=useRef<ReturnType<typeof setTimeout>>();
  useEffect(()=>{
    if(!api)return;
    let active=true;
    setReady(false);
    setFailed(false);
    clearTimeout(timer.current);
    Promise.all(files.map(verifiedFile)).then((binary:BinaryFileData[])=>{
      if(!active)return;
      const elements=scene(board,binary);
      api.addFiles(binary);
      api.updateScene({elements,captureUpdate:CaptureUpdateAction.NEVER});
      initial.current=api.getSceneElements().slice();
      const lockedIDs=new Set<string>(elements.filter(e=>e.locked).map(e=>e.id));
      setLocked(board.elements.filter(item=>lockedIDs.has(item.id)).map(item=>item.kind));
      if(!fitted.current&&elements.length)api.scrollToContent(elements,{fitToContent:true});
      fitted.current=true;
      setReady(true);
    }).catch(()=>{if(active)setFailed(true);});
    return ()=>{active=false;clearTimeout(timer.current);};
  },[board,files,api]);

  async function save() {
    if(!api||!canEdit||!ready||saving)return;
    clearTimeout(timer.current);
    try {
      const op=changes(board,initial.current,api.getSceneElements());
      if(!op){dirty(false);return;}
      const previous=retry.current;
      if(previous && JSON.stringify({...op,operationID:previous.operationID,expectedRevision:previous.expectedRevision})===JSON.stringify(previous)){
        op.operationID=previous.operationID;
        op.expectedRevision=previous.expectedRevision;
      }
      retry.current=op;
      setSaving(true);
      const assets:BoardAsset[]=[];
      for(const item of op.upsert) {
        const hash=item.properties.assetHash;
        if(item.kind!=='image'||typeof hash!=='string'||files.some(file=>file.hash===hash))continue;
        const file=api.getFiles()[hash];
        if(!file || (file.mimeType!=='image/png'&&file.mimeType!=='image/jpeg'))throw Error('Unsupported image');
        const asset={hash,mimeType:file.mimeType,data:file.dataURL.split(',')[1]} as BoardAsset;
        await verifiedFile(asset);
        assets.push(asset);
      }
      await commit(op,assets);
      retry.current=null;
      setFailed(false);
    } catch(error){setConflict(error instanceof EditConflict);setFailed(true);}
    finally {setSaving(false);}
  }

  return <section dir="ltr" aria-label={he?'לוח':'Board'} style={{height:'100%',display:'flex',flexDirection:'column'}}>
    <div role="status" dir={he?'rtl':'ltr'} style={{display:'flex',gap:12}}>
      {locked.length>0&&<span>{he?'נעול':'Locked'} · {locked.join(', ')}</span>}
      {conflict?(he?'התנגשות בעריכה':'Edit conflict'):failed?(he?'שגיאה בלוח':'Board error'):saving?(he?'שומר':'Saving'):!canEdit?(he?'לצפייה':'Read only'):null}
      {failed&&canEdit&&!conflict&&<button onClick={save}>{he?'ניסיון חוזר':'Retry'}</button>}
      {conflict&&canEdit&&<button onClick={()=>{
        const url=URL.createObjectURL(new Blob([JSON.stringify(retry.current)],{type:'application/json'}));
        const anchor=window.document.createElement('a');
        anchor.href=url;anchor.download=board.id+'-draft.json';anchor.click();
        setTimeout(()=>URL.revokeObjectURL(url),1000);
      }}>{he?'ייצוא טיוטה':'Export draft'}</button>}
    </div>
    <div style={{flex:1,minHeight:0}}>
      <Excalidraw excalidrawAPI={setAPI} viewModeEnabled={!ready||!canEdit||saving||conflict}
        onPointerUpdate={canEdit?pointer:undefined}
        langCode={he?'he-IL':'en'} theme={dark?'dark':'light'} aiEnabled={false} validateEmbeddable={false}
        UIOptions={{canvasActions:{loadScene:false,saveToActiveFile:false,clearCanvas:false},tools:{image:true}}}
        generateIdForFile={async file=>hashFile(await file.arrayBuffer())}
        onChange={(elements,state)=>{
          if(!ready||!canEdit||saving||failed)return;
          const live=elements.filter(e=>!e.isDeleted);
          const changed=live.length!==initial.current.length || live.some((e,i)=>
            e.id!==initial.current[i]?.id||e.versionNonce!==initial.current[i]?.versionNonce);
          clearTimeout(timer.current);
          dirty(changed);
          if(changed&&!state.editingTextElement&&!state.newElement&&!state.isResizing&&!state.isRotating)
            timer.current=setTimeout(save,550);
        }}/>
    </div>
  </section>;
}
