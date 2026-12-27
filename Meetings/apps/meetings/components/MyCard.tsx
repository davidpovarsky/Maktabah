'use client';
import React,{useEffect,useRef,useState} from 'react';
import {IdCard,X} from 'lucide-react';
import type {StudyAnchorV2} from '@itorah/core';
import {type Session,type Share,request,roomPath,safeMessage} from '@itorah/web/api';
import {type CardLink,type OpenedSource,type ParticipantCard,cardItems,cardLink,rememberOpened} from '@itorah/web/participantCard';
import {tr} from '../../../packages/design-system/i18n';

const WRITE_DELAY_MS=700;
const RETRY_MS=3000;

/** What the person lets others see when their card in the room is clicked. Private until ticked. */
export default function MyCard({session,he,shares,active,anchor,onError}:{session:Session;he:boolean;shares:Share[];active?:Share;anchor?:StudyAnchorV2;onError:(message:string)=>void}){
  const locale=he?'he':'en';
  const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
  const {roomID,identity,sessionToken}=session;
  const [open,setOpen]=useState(false);
  const [opened,setOpened]=useState<OpenedSource[]>([]);
  const [shown,setShown]=useState<ReadonlySet<string>>(new Set());
  const [links,setLinks]=useState<CardLink[]>([]);
  const [others,setOthers]=useState<ParticipantCard[]>([]);
  const [address,setAddress]=useState('');
  const [name,setName]=useState('');
  const [invalid,setInvalid]=useState(false);
  const [saved,setSaved]=useState<string>();
  const [attempt,retry]=useState(0);
  const report=useRef(onError);
  report.current=onError;

  // The study frame can be closed and opened again, so start from what is already shown.
  useEffect(()=>{
    const controller=new AbortController();
    let timer:ReturnType<typeof setTimeout>;
    const load=async()=>{
      try{
        const {cards}=await request<{cards:ParticipantCard[]}>(roomPath(roomID,'cards'),sessionToken,undefined,undefined,controller.signal);
        if(controller.signal.aborted)return;
        const mine=cards.find(card=>card.identity===identity)?.items??[];
        const sources=mine.flatMap(item=>item.kind==='source'?[{shareID:item.shareID,anchor:item.anchor}]:[]);
        const kept=mine.flatMap(item=>item.kind==='link'?[item]:[]);
        setOpened(old=>[...old,...sources.filter(item=>!old.some(o=>o.shareID===item.shareID))]);
        setShown(new Set(sources.map(item=>item.shareID)));
        setLinks(kept);
        setSaved(JSON.stringify([...sources.map(item=>({kind:'source',...item})),...kept]));
      }catch{if(!controller.signal.aborted)timer=setTimeout(load,RETRY_MS);}
    };
    void load();
    return ()=>{controller.abort();clearTimeout(timer);};
  },[roomID,identity,sessionToken]);
  useEffect(()=>{
    if(active && anchor)setOpened(old=>rememberOpened(old,active.id,anchor));
  },[active,anchor]);
  useEffect(()=>{
    const show=(event:MessageEvent)=>{
      if(event.source===window.parent && event.origin===location.origin &&
        event.data?.type==='itorah.study.card' && event.data.roomID===roomID)setOpen(true);
    };
    window.addEventListener('message',show);
    return ()=>window.removeEventListener('message',show);
  },[roomID]);
  useEffect(()=>{
    if(!open)return;
    const controller=new AbortController();
    let timer:ReturnType<typeof setTimeout>;
    const load=async()=>{
      try{
        const {cards}=await request<{cards:ParticipantCard[]}>(roomPath(roomID,'cards'),sessionToken,undefined,undefined,controller.signal);
        if(!controller.signal.aborted)setOthers(cards.filter(card=>card.identity!==identity && card.items.length));
      }catch{/* The next round tries again. */}
      if(!controller.signal.aborted)timer=setTimeout(load,RETRY_MS);
    };
    void load();
    return ()=>{controller.abort();clearTimeout(timer);};
  },[open,roomID,identity,sessionToken]);

  const items=cardItems(opened,shown,shares,links);
  const wanted=JSON.stringify(items);
  useEffect(()=>{
    if(saved===undefined || saved===wanted)return;
    const controller=new AbortController();
    let again:ReturnType<typeof setTimeout>;
    const timer=setTimeout(async()=>{
      try{
        await request(roomPath(roomID,'cards'),sessionToken,{items:JSON.parse(wanted)},undefined,controller.signal);
        if(!controller.signal.aborted)setSaved(wanted);
      }catch(e){
        if(controller.signal.aborted)return;
        // Hiding something must reach the server, so keep trying.
        report.current(safeMessage(e,locale));
        again=setTimeout(()=>retry(n=>n+1),RETRY_MS);
      }
    },WRITE_DELAY_MS);
    return ()=>{controller.abort();clearTimeout(timer);clearTimeout(again);};
  },[saved,wanted,attempt,roomID,sessionToken,locale]);

  const rows=opened.flatMap(item=>{const share=shares.find(s=>s.id===item.shareID);return share?[share]:[];});
  const toggle=(id:string)=>setShown(old=>{const next=new Set(old);if(!next.delete(id))next.add(id);return next;});
  // Plug-N-Meet's sandbox around this frame blocks form submission, so there is no <form> here.
  const add=()=>{
    const link=cardLink(address,name);
    setInvalid(!link);
    if(!link)return;
    setLinks(old=>[...old.filter(item=>item.url!==link.url),link].slice(-10));
    setAddress('');setName('');
  };
  return <>
    <button type="button" className="button small" data-testid="my-card" aria-expanded={open} onClick={()=>setOpen(!open)}><IdCard size={15}/>{t('myCard')}{items.length>0 && <span className="my-card-count">{items.length}</span>}</button>
    {open && <section className="my-card" aria-label={t('myCard')}>
      <p className="muted">{t('myCardHint')}</p>
      <h3>{t('openedByMe')}</h3>
      {!rows.length && <p>{t('nothingOpened')}</p>}
      {rows.map(share=><label key={share.id}>
        <input type="checkbox" disabled={!!share.recipientIdentity || saved===undefined} checked={!share.recipientIdentity && shown.has(share.id)} onChange={()=>toggle(share.id)}/>
        <span dir="auto">{share.title}</span>{share.recipientIdentity && <small>{t('privateSource')}</small>}
      </label>)}
      <h3>{t('myLinks')}</h3>
      {links.map(link=><div className="card-row" key={link.url}>
        <span dir="auto">{link.title}</span><small dir="ltr">{new URL(link.url).hostname}</small>
        <button type="button" className="icon-button" aria-label={t('remove')+' '+link.title} onClick={()=>setLinks(old=>old.filter(item=>item!==link))}><X size={15}/></button>
      </div>)}
      <div className="card-row" onKeyDown={e=>{if(e.key==='Enter' && e.target instanceof HTMLInputElement)add();}}>
        <input type="url" dir="ltr" data-testid="card-link" aria-label={t('linkAddress')} placeholder="https://" value={address} onChange={e=>{setAddress(e.target.value);setInvalid(false);}} aria-invalid={invalid}/>
        <input aria-label={t('linkName')} placeholder={t('linkName')} maxLength={100} value={name} onChange={e=>setName(e.target.value)}/>
        <button type="button" className="button small primary" disabled={saved===undefined || !address.trim()} onClick={add}>{t('addLink')}</button>
      </div>
      {invalid && <p role="alert">{t('badLink')}</p>}
      {others.length>0 && <><h3>{t('otherCards')}</h3><div className="card-row">{others.map(card=>
        <button type="button" className="button small secondary" key={card.identity} onClick={()=>window.parent.postMessage({type:'itorah.card.show',roomID,identity:card.identity},location.origin)}><span dir="auto">{card.displayName}</span></button>)}</div></>}
    </section>}
  </>;
}
