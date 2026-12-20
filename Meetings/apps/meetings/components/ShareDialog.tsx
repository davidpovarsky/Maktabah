'use client';
import React,{useEffect,useRef,useState} from 'react';
import {FileUp,FileText,LoaderCircle,X,RotateCcw,ShieldCheck} from 'lucide-react';
import {Modal,ModalOverlay,Dialog,Heading} from 'react-aria-components';
import {type Locale,type Session,type Share,type Upload,type Rights,request,roomPath,safeMessage,uploadFile,digest} from '@itorah/web/api';
import type {StudyAnchorV2} from '@itorah/core';
import {SharedContentMemoryCache} from '@itorah/content';
import {tr} from '../../../packages/design-system/i18n';
export default function ShareDialog({session,locale,cache,onClose,onShared,recipientIdentity,initialFile,audience,onRestoreFocus}:{session:Session;locale:Locale;cache:SharedContentMemoryCache;onClose:()=>void;onShared:(share:Share)=>void;recipientIdentity?:string;initialFile?:File;audience?:string;onRestoreFocus:(successful:boolean,defaultTarget:Element|null)=>HTMLElement|null}){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const [kind,setKind]=useState<'text'|'file'>(initialFile?'file':'text'),[title,setTitle]=useState(initialFile?.name.slice(0,200)??''),[body,setBody]=useState(''),[license,setLicense]=useState(''),[consent,setConsent]=useState(false),[canCopy,setCanCopy]=useState(true),[file,setFile]=useState<File|null>(initialFile??null),[busy,setBusy]=useState(false),[progress,setProgress]=useState(0),[error,setError]=useState(''),[notice,setNotice]=useState('');
 const controller=useRef<AbortController|null>(null),upload=useRef<Upload|undefined>(undefined),clientID=useRef<string|undefined>(undefined);
 const mounted=useRef(true),generation=useRef(0),inFlight=useRef(false),cancelling=useRef(false),successful=useRef(false),phase=useRef<'idle'|'preparing'|'uploading'|'publishing'|'cancelling'>('idle');
 const current=(ticket:number)=>mounted.current&&generation.current===ticket;
 async function discardUploading(value:Upload|undefined){
  if(!value||value.state!=='uploading')return false;
  const cleanup=new AbortController(),timeout=setTimeout(()=>cleanup.abort(),5000);
  try{await request(roomPath(session.roomID,'uploads/'+value.id),session.sessionToken,undefined,'DELETE',cleanup.signal);return true;}
  catch{return false;}finally{clearTimeout(timeout);}
 }
 useEffect(()=>{
  mounted.current=true;
  return()=>{mounted.current=false;generation.current++;inFlight.current=false;controller.current?.abort();controller.current=null;void discardUploading(upload.current);};
 },[session.roomID,session.sessionToken]);
 function invalidateUpload(){
  const previous=upload.current;upload.current=undefined;setProgress(0);
  // Upload rights are immutable in the original API; a revised choice needs a new upload.
  void discardUploading(previous);
 }
 function requestClose(){if(!inFlight.current)onClose();}
 async function cancel(){
  if(cancelling.current)return;cancelling.current=true;
  const ticket=++generation.current,wasPublishing=phase.current==='publishing',previousUpload=upload.current;
  phase.current='cancelling';controller.current?.abort();controller.current=null;
  try{
   const discarded=await discardUploading(previousUpload);
   if(current(ticket)){
    if(discarded&&upload.current?.id===previousUpload?.id)upload.current={...previousUpload!,state:'cancelled'};
    setNotice(wasPublishing?(locale==='he'?'השליחה נעצרה. אם המקור כבר שותף, אפשר להסיר אותו מרשימת המקורות.':'Sending stopped. If the source was already shared, you can remove it from Sources.'):'');
   }
  }finally{
   cancelling.current=false;
   if(current(ticket)){phase.current='idle';inFlight.current=false;setBusy(false);}
  }
 }
 async function share(event:React.FormEvent){
  event.preventDefault();if(!consent||!title.trim()||!license.trim()||inFlight.current)return;
  const ticket=++generation.current,activeController=new AbortController();
  const active=()=>current(ticket)&&!activeController.signal.aborted;
  inFlight.current=true;successful.current=false;controller.current=activeController;phase.current='preparing';
  setBusy(true);setError('');setNotice('');
  const rights:Rights={canShare:true,canCopy,license:license.trim()};clientID.current??=crypto.randomUUID();
  try{
   let anchor:StudyAnchorV2;let text:string|undefined;let fileID:string|undefined;let bytes:Uint8Array|undefined;
   if(kind==='file'){
    if(!file)throw new Error('file');phase.current='uploading';
    const result=await uploadFile(file,session,rights,
     (done,total)=>{if(active())setProgress(Math.round(done/total*100));},
     activeController.signal,upload.current,value=>{if(active())upload.current=value;});
    if(!active())return;
    upload.current=result.upload;bytes=result.bytes;fileID=result.upload.id;
    const type=file.type==='application/pdf'?'pdf':file.type.startsWith('image/')?'image':file.type.startsWith('text/')?'text':'document';
    anchor={contentEngineID:'itorah.shared-file',bookID:'sha256:'+result.upload.sha256,editionID:result.upload.sha256,sourceVersion:'1',contentHash:result.upload.sha256,locationID:type==='pdf'?'page:1':'document',contentType:type,fileID:'sha256:'+result.upload.sha256,...(type==='pdf'?{page:1}:{})};
   }else{
    if(!body.trim())throw new Error('text');text=body;const hash=await digest(new TextEncoder().encode(text));
    if(!active())return;
    anchor={contentEngineID:'itorah.shared-text',bookID:'sha256:'+hash,editionID:hash,sourceVersion:'1',contentHash:hash,locationID:'text',contentType:'text'};
   }
   if(!active())return;phase.current='publishing';
   const shared=await request<Share>(roomPath(session.roomID,'shares'),session.sessionToken,{clientID:clientID.current,title:title.trim(),anchor,rights,...(recipientIdentity?{recipientIdentity}:{}),...(fileID?{fileID}:{}),...(text!==undefined?{text}:{})},undefined,activeController.signal);
   if(!active())return;
   if(bytes)await cache.put(anchor.contentHash,bytes,shared.expiresAt);
   if(!active())return;
   successful.current=true;onShared(shared);onClose();
  }catch(err){if(active()&&!(err instanceof DOMException&&err.name==='AbortError'))setError(safeMessage(err,locale));}
  finally{if(current(ticket)){controller.current=null;phase.current='idle';inFlight.current=false;setBusy(false);}}
 }
 return <ModalOverlay isOpen isDismissable={!busy} isKeyboardDismissDisabled={busy} onOpenChange={open=>{if(!open)requestClose();}} restoreFocus={({defaultTarget})=>onRestoreFocus(successful.current,defaultTarget)} className="modal-overlay"><Modal className="modal share-modal"><Dialog><div className="modal-heading"><div><p className="eyebrow">{t('study')}</p><Heading slot="title">{t('share')}</Heading></div><button className="icon-button" disabled={busy} aria-label={t('close')} onClick={requestClose}><X size={20}/></button></div><p className="muted">{recipientIdentity?(locale==='he'?'המקור הזה יישלח רק למשתתף בשיחה הפרטית.':'This source will only be shared with your private conversation partner.'):t('shareHint')}</p><form onSubmit={share} onKeyDown={event=>{
   if(event.key==='Enter'&&!event.nativeEvent.isComposing&&event.target instanceof HTMLInputElement&&event.target.type==='text'){
    event.preventDefault();
    const action=event.currentTarget.querySelector<HTMLButtonElement>('[data-share-action]');
    action?.click();
   }
  }}>
  {audience&&<strong dir="auto">{audience}</strong>}<div className="segmented"><button type="button" aria-pressed={kind==='text'} className={kind==='text'?'selected':''} disabled={busy} onClick={()=>{setKind('text');clientID.current=undefined;}}><FileText size={16}/>{t('text')}</button><button type="button" aria-pressed={kind==='file'} className={kind==='file'?'selected':''} disabled={busy} onClick={()=>{setKind('file');clientID.current=undefined;}}><FileUp size={16}/>{t('file')}</button></div>
  <label>{t('sourceTitle')}<input autoFocus value={title} onChange={e=>{setTitle(e.target.value);clientID.current=undefined;}} maxLength={200} required disabled={busy}/></label>
  {kind==='text'?<label>{t('sourceText')}<textarea value={body} onChange={e=>{setBody(e.target.value);clientID.current=undefined;}} rows={6} maxLength={200000} dir="auto" required disabled={busy}/></label>:<label className="file-drop"><FileUp size={30}/><span>{file?.name??t('selectFile')}</span><small>PDF · PNG · JPEG · WebP · TXT · 20 MB</small><input type="file" accept="application/pdf,image/png,image/jpeg,image/webp,text/plain" disabled={busy} onChange={e=>{const chosen=e.target.files?.[0]??null;setFile(chosen);setConsent(false);if(chosen&&!title)setTitle(chosen.name);upload.current=undefined;clientID.current=undefined;setProgress(0);}} required={!file}/></label>}
  <label>{t('license')}<input value={license} onChange={e=>{const value=e.target.value;setLicense(value);clientID.current=undefined;if(value.trim()!==license.trim())invalidateUpload();}} required maxLength={256} disabled={busy}/></label>
  <label className="check-row"><input type="checkbox" checked={consent} onChange={e=>setConsent(e.target.checked)} disabled={busy}/><span>{t('rights')}</span></label><label className="check-row"><input type="checkbox" checked={canCopy} onChange={e=>{setCanCopy(e.target.checked);clientID.current=undefined;invalidateUpload();}} disabled={busy}/><span>{t('allowCopy')}</span></label>
  {busy&&<div className="upload-progress" aria-live="polite"><progress value={progress} max={100}/><span>{t('uploading')} {progress}%</span></div>}{error&&<p className="inline-error" role="alert">{error}</p>}{notice&&<p className="muted share-notice" role="status">{notice}</p>}
  <div className="modal-actions"><button type="button" className="button secondary" onClick={()=>{if(inFlight.current)void cancel();else requestClose();}}>{t('cancel')}</button><button type="button" data-share-action onClick={event=>{if(event.currentTarget.form?.reportValidity())void share(event);}} className="button primary" disabled={busy||!consent||!title.trim()||!license.trim()||(kind==='text'?!body.trim():!file)}>{busy?<LoaderCircle className="spin" size={17}/>:error?<RotateCcw size={17}/>:<ShieldCheck size={17}/>} {error?t('retry'):t('share')}</button></div>
 </form></Dialog></Modal></ModalOverlay>;
}
