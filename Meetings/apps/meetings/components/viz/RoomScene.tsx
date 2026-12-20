'use client';
import React,{useCallback,useEffect,useRef,useState} from 'react';
import dynamic from 'next/dynamic';
import {ApiError,request,roomPath,type Session} from '@itorah/web/api';
import type {Room} from 'livekit-client';
import type {BoardDocument,BoardOperation} from '../board/board';
import {decode,edit,read,type Scene,type Field} from './scene';
import sample from './mavoy.json';
import {previewFile,roomCopy} from './import';
import styles from './viz.module.css';

const Editor=dynamic(()=>import('./Editor'),{ssr:false});
type Snapshot={document:BoardDocument;canEdit:boolean};
type History={revision:number;target:string;field:Field;before:number;after:number;undone:boolean};
type Props={room?:Room;session:Session;presenter:string;he:boolean;dark:boolean;visible?:boolean};
export default function RoomScene({session,presenter,room,he,dark,visible=true}:Props){
  const [ids,list]=useState<string[]>([]),[id,open]=useState('');
  const [current,show]=useState<(Snapshot&{scene:Scene})>();
  const [failed,fail]=useState(false),[busy,wait]=useState(false);
  const [pending,retain]=useState<BoardOperation>();
  const [history,remember]=useState<History>();
  const [preview,inspect]=useState<Awaited<ReturnType<typeof previewFile>>>();
  const [invalid,reject]=useState(false);
  const proposed=useRef<History>();
  const [conflict,warn]=useState(false);
  const sequence=useRef(0);
  const api=useCallback(<T,>(suffix:string,body?:unknown)=>
    request<T>(roomPath(session.roomID,'boards'+suffix),session.sessionToken,body),
    [session.sessionToken,session.roomID]);
  const refresh=useCallback(async()=>{
    const ticket=++sequence.current;
    try{
      if(!id){
        const result=await api<{sceneIDs?:string[]}>('');
        if(ticket!==sequence.current)return;
        list(result.sceneIDs??[]);
      }else{
        const result=await api<Snapshot>('/'+encodeURIComponent(id));
        if(ticket!==sequence.current)return;
        const doc=result.document;
        if(doc.id!==id||doc.workspaceID!==session.roomID)throw Error();
        const scene=decode(doc);
        show(prev=>prev&&prev.document.revision>=doc.revision?
          {...prev,canEdit:result.canEdit}:{...result,scene});
      }
      fail(false);
    }catch(error){
      if(ticket!==sequence.current)return;
      if(error instanceof ApiError&&[401,403,404,410].includes(error.status)){
        show(undefined);list([]);retain(undefined);remember(undefined);warn(false);
      }
      fail(true);
    }
  },[api,id]);
  useEffect(()=>{
    if(busy||!visible)return;
    let timer:ReturnType<typeof setTimeout>,active=true;
    async function tick(){await refresh();if(active)timer=setTimeout(tick,1500)}
    void tick();
    window.addEventListener('online',refresh);
    return ()=>{active=false;sequence.current++;clearTimeout(timer);window.removeEventListener('online',refresh)};
  },[refresh,busy,visible]);
  useEffect(()=>{
    if(!visible){show(undefined);list([])}
  },[visible]);
  useEffect(()=>{
    if(!pending)return;
    const protect=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue=true};
    window.addEventListener('beforeunload',protect);
    return ()=>window.removeEventListener('beforeunload',protect);
  },[pending]);
  async function load(file:File){
    reject(false);wait(true);
    try{inspect(await previewFile(file))}catch{reject(true)}finally{wait(false)}
  }
  async function create(){
    if(session.role!=='host'||busy)return;
    wait(true);
    try{
      const document=roomCopy(preview?.elements??(sample as unknown as BoardDocument).elements,session.identity,session.roomID);
      await api('/'+document.id+'/share',{document});
      inspect(undefined);reject(false);
      open(document.id);
    }catch{fail(true)}finally{wait(false)}
  }
  async function send(op:BoardOperation){
    wait(true);retain(op);
    try{
      const ack=await api<{operationID:string;revision:number}>('/'+encodeURIComponent(id)+'/operations',op);
      if(ack.operationID!==op.operationID||ack.revision<=op.expectedRevision)throw Error();
      if(proposed.current)remember({...proposed.current,revision:ack.revision});
      retain(undefined);
      if(visible)await refresh();
    }catch(e){
      if(e instanceof ApiError&&e.status===409)warn(true);
      else fail(true);
    }finally{wait(false)}
  }
  function commit(target:string,field:Field,value:number,reversal?:History){
    if(!current?.canEdit||busy||pending||failed)return;
    try{
      const before=read(current.scene.nodes.find(node=>node.id===target)!,field);
      proposed.current=reversal??{target,field,before,after:value,revision:current.document.revision,undone:false};
      void send(edit(current.document,target,field,value));
    }catch{fail(true)}
  }
  const metadata=current?.document.elements[0].properties.metadata as {title?:unknown;assumptions?:unknown}|undefined;
  if(!visible)return null;
  return <section className={styles.editor} data-dark={dark} dir={he?'rtl':'ltr'} style={{overflow:'auto'}}>
    <div className={styles.bar}>
      {!id&&session.role==='host'&&!preview&&<>
        <button disabled={busy} onClick={create}>{he?'יצירה ושיתוף מבוי':'Create and share alley'}</button>
        <label>{he?'ייבוא מודל':'Import scene'} <input type="file" accept=".json,application/json" disabled={busy}
          onChange={e=>{const file=e.target.files?.[0];e.target.value='';if(file)void load(file)}}/></label>
        {invalid&&<span role="alert">{he?'קובץ לא תקין':'Invalid file'}</span>}
      </>}
      {preview&&<>
        <strong>{he?'תצוגה מקדימה':'Preview'}</strong>
        <button disabled={busy} onClick={()=>inspect(undefined)}>{he?'ביטול':'Cancel'}</button>
        <button disabled={busy||session.role!=='host'} onClick={create}>{he?'שיתוף עותק בחדר':'Share a copy in this room'}</button>
      </>}
      {!id&&!preview&&ids.map((key,i)=><button key={key} disabled={busy} onClick={()=>open(key)}>{he?'מודל':'Model'} {i+1}</button>)}
      {id&&<button disabled={busy||!!pending} onClick={()=>{open('');show(undefined);remember(undefined)}}>{he?'מודלים':'Models'}</button>}
      {typeof metadata?.title==='string'&&<strong>{metadata.title}</strong>}
      {current&&<span data-testid="revision">{current.document.revision}</span>}
      {Array.isArray(metadata?.assumptions)&&metadata.assumptions.filter(s=>typeof s==='string').slice(0,4).map((s,i)=>
        <span key={i}>{s}</span>)}
      {current?.canEdit&&history&&current.document.revision===history.revision&&
        <button disabled={busy||!!pending||failed} onClick={()=>commit(history.target,history.field,
          history.undone?history.after:history.before,{...history,undone:!history.undone})}>
          {history.undone?(he?'ביצוע חוזר':'Redo'):(he?'ביטול שינוי':'Undo')}
        </button>}
      {failed&&<span role="alert">{he?'המודל אינו זמין':'Scene unavailable'}</span>}
      {pending&&!busy&&<>
        <span role="alert">{conflict?(he?'התנגשות גרסאות':'Revision conflict'):(he?'לא נשמר':'Unsaved')}</span>
        {!conflict&&current?.canEdit&&<button onClick={()=>send(pending)}>{he?'ניסיון חוזר':'Retry'}</button>}
        <button onClick={()=>{retain(undefined);warn(false)}}>{he?'ויתור על שינוי':'Discard change'}</button>
      </>}
    </div>
    {preview&&<Editor scene={preview.scene} sceneID="" he={he} dark={dark} presenter="" commit={()=>{}} canEdit={false}/>}
    {current&&<Editor key={id} scene={current.scene} sceneID={id} he={he} dark={dark}
      room={room} presenter={presenter} commit={commit} canEdit={current.canEdit&&!busy&&!pending&&!failed}/>}
  </section>;
}

export function SceneProof({session}:{session:Session}){
  const [visible,toggle]=useState(true);
  return <>
    <button data-testid="toggle" onClick={()=>toggle(!visible)}>3D</button>
    <RoomScene session={session} presenter="teacher" he dark={false} visible={visible}/>
  </>;
}
