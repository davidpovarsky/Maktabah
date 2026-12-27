'use client';
import React,{useEffect,useRef,useState} from 'react';
import {LoaderCircle,X} from 'lucide-react';
import {Modal,ModalOverlay,Dialog,Heading} from 'react-aria-components';
import {type Locale,type Session,type Share,digest,libraryRequest,request,roomPath,safeMessage} from '@itorah/web/api';
import {type LibraryHit,type LibraryText,hebrewPlace} from '@itorah/web/library';
import type {StudyAnchorV2} from '@itorah/core';
import {tr} from '../../../packages/design-system/i18n';

const TYPING_MS=350;
const DAY=86400;
const encoder=new TextEncoder();

/** Choose a book, look at it privately, and only then open it for the room. */
export default function LibraryPicker({session,locale,shares,onClose,onChosen}:{session:Session;locale:Locale;shares:Share[];onClose:()=>void;onChosen:(share:Share)=>void}){
  const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
  const {roomID,sessionToken}=session;
  const [query,setQuery]=useState('');
  const [hits,setHits]=useState<LibraryHit[]>();
  const [text,setText]=useState<LibraryText>();
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState('');
  const reading=useRef<AbortController>(undefined);
  const body=useRef<HTMLDivElement>(null);
  useEffect(()=>()=>reading.current?.abort(),[]);
  useEffect(()=>{
    setHits(undefined);setError('');
    const q=query.trim();
    if(q.length<2)return;
    const controller=new AbortController();
    const timer=setTimeout(async()=>{
      try{
        const result=await libraryRequest<{hits:LibraryHit[]}>({q},sessionToken,controller.signal);
        if(!controller.signal.aborted)setHits(result.hits);
      }catch(e){if(!controller.signal.aborted)setError(safeMessage(e,locale));}
    },TYPING_MS);
    return ()=>{controller.abort();clearTimeout(timer);};
  },[query,sessionToken,locale]);
  useEffect(()=>{body.current?.querySelector('[aria-current]')?.scrollIntoView({block:'nearest'});},[text]);
  async function read(ref:string){
    reading.current?.abort();
    const controller=reading.current=new AbortController();
    setBusy(true);setError('');
    try{
      const result=await libraryRequest<LibraryText>({ref},sessionToken,controller.signal);
      if(!controller.signal.aborted)setText(result);
    }catch(e){if(!controller.signal.aborted)setError(safeMessage(e,locale));}
    finally{if(!controller.signal.aborted)setBusy(false);}
  }
  async function choose(){
    if(!text || busy)return;
    setBusy(true);setError('');
    try{
      const contentHash=await digest(encoder.encode(JSON.stringify(text.segments)));
      const known=shares.find(s=>!s.recipientIdentity && s.anchor.contentEngineID==='sefaria' && s.anchor.bookID===text.bookID && s.anchor.contentHash===contentHash);
      let share=known;
      if(!share){
        // Edition IDs are limited to 128 bytes.
        const editionID=encoder.encode(text.edition).length<=128?text.edition:'sha256:'+await digest(encoder.encode(text.edition));
        const anchor:StudyAnchorV2={contentEngineID:'sefaria',bookID:text.bookID,editionID,sourceVersion:'1',contentHash,locationID:text.focus,contentType:'text'};
        const license=[...text.license+' · '+text.edition+' · Sefaria'];
        while(encoder.encode(license.join('')).length>256)license.pop();
        share=await request<Share>(roomPath(roomID,'shares'),sessionToken,{clientID:crypto.randomUUID(),title:text.title,anchor,segments:text.segments,
          rights:{canShare:true,canCopy:true,license:license.join(''),sourceURL:text.sourceURL},expiresIn:DAY});
      }
      onChosen(share);onClose();
    }catch(e){setError(safeMessage(e,locale));setBusy(false);}
  }
  const place=(value:string)=>locale==='he'?hebrewPlace(value):value;
  return <ModalOverlay isOpen isDismissable onOpenChange={open=>{if(!open)onClose();}} className="modal-overlay"><Modal className="modal share-modal library-modal"><Dialog>
    <div className="modal-heading"><Heading slot="title">{t('library')}</Heading><button type="button" className="icon-button" aria-label={t('close')} onClick={onClose}><X size={20}/></button></div>
    {!text && <>
      <div className="library-search"><input autoFocus type="search" dir="auto" maxLength={200} aria-label={t('findBook')} placeholder={t('findBookExample')} value={query} onChange={e=>setQuery(e.target.value)}
        onKeyDown={e=>{if(e.key==='Enter' && !e.nativeEvent.isComposing && hits?.length)void read(hits[0].ref);}}/></div>
      <p className="muted">{t('findBook')}</p>
      {hits && !hits.length && <p role="status">{t('noBooks')}</p>}
      <ul className="library-hits">{hits?.map(hit=><li key={hit.ref}><button type="button" disabled={busy} onClick={()=>void read(hit.ref)}><span dir="auto">{hit.title}</span></button></li>)}</ul>
    </>}
    {text && <>
      <div className="library-head"><h3 dir="auto">{text.title}</h3>
        <button type="button" className="button small secondary" disabled={busy || !text.prev} onClick={()=>void read(text.prev!)}>{t('previousSection')}</button>
        <button type="button" className="button small secondary" disabled={busy || !text.next} onClick={()=>void read(text.next!)}>{t('nextSection')}</button></div>
      <div className="library-text" dir="rtl" ref={body} tabIndex={0} role="region" aria-label={text.title} aria-busy={busy}>{text.segments.map(s=>
        <p key={s.locationID} aria-current={s.locationID===text.focus && text.focus!==text.segments[0].locationID?'location':undefined}><small>{place(s.locationID)}</small>{s.text}</p>)}</div>
      <p className="library-edition">{t('edition')}: <bdi>{text.edition}</bdi> · <bdi>{text.license}</bdi> · Sefaria</p>
    </>}
    {busy && <p role="status"><LoaderCircle className="spin" size={16}/> {t('libraryLoading')}</p>}
    {error && <p className="inline-error" role="alert">{error}</p>}
    {text && <div className="modal-actions"><button type="button" className="button secondary" onClick={()=>{setText(undefined);setError('');}}>{t('backToBooks')}</button>
      <button type="button" className="button primary" data-testid="library-open" disabled={busy} onClick={()=>void choose()}>{t('openForRoom')}</button></div>}
  </Dialog></Modal></ModalOverlay>;
}
