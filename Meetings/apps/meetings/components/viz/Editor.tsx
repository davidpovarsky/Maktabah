'use client';
import React,{useEffect,useMemo,useRef,useState} from 'react';
import {RoomEvent,type Room,type RemoteParticipant} from 'livekit-client';
import {fields,project,read,type Scene,type Field} from './scene';
import {stage,kinds,type Preset} from './stage';
import {camera,topic,type View} from './camera';
import styles from './viz.module.css';

type Props={
  scene:Scene; sceneID:string; he:boolean; dark:boolean; canEdit:boolean;
  room?:Room; presenter:string; commit:(id:string,field:Field,value:number)=>void;
};

export default function Editor({scene,sceneID,he,dark,room,presenter,canEdit,commit}:Props){
  const [selection,select]=useState(''),[variant,compare]=useState('');
  const [time,seek]=useState(0),[playing,play]=useState(false);
  const [draft,preview]=useState<{id:string;field:Field;value:number}>();
  const [sharing,share]=useState(false),[following,follow]=useState(false);
  const [failed,fail]=useState(false),[attempt,retry]=useState(0);
  const container=useRef<HTMLDivElement>(null);
  const current=useRef<ReturnType<typeof stage>>();
  const local=useRef<View>();
  const restore=useRef<View>();
  const duration=scene.timeline.at(-1)?.time??0;
  const reduced=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const mine=!!room&&room.localParticipant.identity===presenter;
  const l=(h:string,en:string)=>he?h:en;
  const nodes=useMemo(()=>{
    const edited=draft?{...scene,parameters:scene.parameters.map(p=>
      p.nodeID===draft.id&&p.field===draft.field?{...p,value:draft.value}:p)}:scene;
    return project(edited,variant,time);
  },[scene,variant,time,draft]);
  const topology=useMemo(()=>JSON.stringify(scene.nodes.map(n=>
    [n.id,n.kind,n.parentID,n.label,n.points,n.indices])),[scene]);
  const selected=scene.nodes.find(n=>n.id===selection);
  const steps=[...new Set([0,...scene.timeline.map(f=>f.time)])];
  const unsupported=scene.nodes.filter(n=>!kinds.includes(n.kind));
  const state=useRef({selection,variant,time});
  state.current={selection,variant,time};

  useEffect(()=>{
    if(failed)return;
    try{
      const s=stage(container.current!,scene.nodes,dark,select,()=>{},()=>fail(true));
      current.current=s;
      if(restore.current)s.set(restore.current);
      return ()=>{restore.current=s.view();s.dispose();current.current=undefined};
    }catch{fail(true)}
  },[topology,dark,attempt,failed]);
  useEffect(()=>preview(undefined),[scene,selection,canEdit]);
  useEffect(()=>{
    const s=current.current;
    if(!s)return;
    s.controls.enabled=!following;
    s.update(nodes,selection);
  },[nodes,selection,following,attempt,dark]);
  useEffect(()=>{
    if(!playing)return;
    let frame=0;
    const start=performance.now()-state.current.time*1000;
    function tick(now:number){
      const t=Math.min(duration,(now-start)/1000);
      seek(Math.max(t,0));
      if(t>=duration)play(false);
      else frame=requestAnimationFrame(tick);
    }
    frame=requestAnimationFrame(tick);
    return ()=>cancelAnimationFrame(frame);
  },[playing,duration]);

  useEffect(()=>{share(false);follow(false)},[presenter,room]);
  useEffect(()=>{
    if(!room||!mine||!sharing)return;
    const timer=setInterval(()=>{
      if(!current.current)return;
      const data=new TextEncoder().encode(JSON.stringify({sceneID,...current.current.view(),...state.current}));
      void room.localParticipant.publishData(data,{topic,reliable:false}).catch(()=>share(false));
    },120);
    return ()=>clearInterval(timer);
  },[sharing,room,mine,sceneID]);
  useEffect(()=>{
    if(!room||mine||!following)return;
    function receive(data:Uint8Array,peer?:RemoteParticipant,_kind?:unknown,channel?:string){
      if(channel!==topic||!peer||peer.identity!==presenter||!room?.remoteParticipants.has(presenter))return;
      const p=camera(data,sceneID,duration,peer.identity,presenter);
      if(!p)return;
      current.current?.set(p);
      seek(p.time);compare(p.variant??'');select(p.selection??'');
    }
    room.on(RoomEvent.DataReceived,receive);
    return ()=>{room.off(RoomEvent.DataReceived,receive)};
  },[room,mine,following,presenter,sceneID,duration]);

  function move(t:number){play(false);seek(t)}
  function change(field:Field,v:number){
    if(selected&&Number.isFinite(v)&&canEdit)commit(selection,field,v);
  }
  return <div className={styles.editor} dir={he?'rtl':'ltr'} data-dark={dark}>
    <div className={styles.bar}>
      {(['iso','front','top','side'] as Preset[]).map((p,i)=><button key={p} disabled={following}
        onClick={()=>current.current?.preset(p)}>{he?['איפוס','חזית','מבט על','צד'][i]:p}</button>)}
      <select aria-label={l('גרסה','Variant')} value={variant} disabled={following} onChange={e=>compare(e.target.value)}>
        <option value="">{l('מקור','Original')}</option>
        {scene.variants.map(v=><option key={v.id} value={v.id}>{v.title}</option>)}
      </select>
      {room&&(mine?<button aria-pressed={sharing} onClick={()=>share(!sharing)}>{l('שיתוף מצלמה','Share camera')}</button>:
        <button aria-pressed={following} onClick={()=>{
          if(following&&local.current)current.current?.set(local.current);
          else local.current=current.current?.view();
          play(false);follow(!following);
        }}>{following?l('חזרה למבט שלי','My view'):l('מעקב','Follow')}</button>)}
    </div>
    {unsupported.length>0&&<span role="status">{l('לא נתמך','Unsupported')} {unsupported.map(n=>n.id).join(', ')}</span>}
    {failed?<button onClick={()=>{fail(false);retry(attempt+1)}}>{l('טעינה חוזרת של המודל','Retry rendering')}</button>:
      <div ref={container} className={styles.viewport} data-testid="viewport" aria-label={l('מודל תלת ממדי','3D model')}/>}
    {duration>0&&<fieldset disabled={following} className={styles.bar}>
      <button onClick={()=>move(0)}>{l('התחלה','Reset')}</button>
      <button onClick={()=>move(steps.filter(t=>t<time).at(-1)??0)}>{l('הקודם','Previous')}</button>
      {!reduced&&<button onClick={()=>{if(time===duration){seek(0);state.current.time=0}play(!playing)}}>
        {playing?l('השהיה','Pause'):l('ניגון','Play')}</button>}
      <button onClick={()=>move(steps.find(t=>t>time)??duration)}>{l('הבא','Next')}</button>
      <input type="range" aria-label={l('זמן','Time')} min={0} max={duration} step=".01" value={time}
        dir="ltr" onChange={e=>move(e.target.valueAsNumber)}/>
      <output>{time.toFixed(2)}</output>
    </fieldset>}
    <div className={styles.bar}>
      <select aria-label={l('רכיב','Object')} value={selection} disabled={following} onChange={e=>select(e.target.value)}>
        <option value="">{l('בחירה','Select')}</option>
        {nodes.map(n=><option key={n.id} value={n.id}>{n.label||n.id}</option>)}
      </select>
      {!canEdit&&<span>{l('צפייה','View')}</span>}
    </div>
    {selected&&kinds.includes(selected.kind)&&<fieldset className={styles.bar} disabled={!canEdit||following||playing||!!variant}
      key={selection}>
      {fields.map((field,i)=>{
        const p=scene.parameters.find(p=>p.field===field&&p.nodeID===selection);
        const value=p?.value??read(selected,field);
        const title=he?['X','Y','Z','רוחב','גובה','עומק','אטימות','גלוי'][i]:field;
        return <label key={field+value}>{title} {field==='visible'?
          <input type="checkbox" checked={!!value} onChange={e=>change(field,Number(e.target.checked))}/>:
          p?<><input aria-label={title} type="range" min={p.min} max={p.max} step="any" dir="ltr"
            value={draft?.field===field?draft.value:value}
            onChange={e=>preview({id:selection,field,value:e.target.valueAsNumber})}
            onPointerCancel={()=>preview(undefined)}
            onPointerUp={e=>{preview(undefined);if(e.currentTarget.valueAsNumber!==value)change(field,e.currentTarget.valueAsNumber)}}
            onKeyUp={e=>{preview(undefined);if(e.currentTarget.valueAsNumber!==value)change(field,e.currentTarget.valueAsNumber)}}/>
            {Number((draft?.field===field?draft.value:value).toFixed(3))} {p.unit}</>:
          <input type="number" step="any" min={i<3?-1000:i<6?.00001:0} max={i===6?1:1000}
            defaultValue={value} dir="ltr" onKeyDown={e=>{if(e.key==='Enter')e.currentTarget.blur()}}
            onBlur={e=>{if(e.target.checkValidity()&&e.target.value&&e.target.valueAsNumber!==value)change(field,e.target.valueAsNumber);
              e.target.value=String(value)}}/>}</label>
      })}
    </fieldset>}
  </div>;
}
