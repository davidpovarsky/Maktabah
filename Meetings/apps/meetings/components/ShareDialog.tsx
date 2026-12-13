'use client';
import React,{useRef,useState} from 'react';
import {FileUp,FileText,LoaderCircle,X,RotateCcw,ShieldCheck} from 'lucide-react';
import {Modal,ModalOverlay,Dialog,Heading} from 'react-aria-components';
import {type Locale,type Session,type Share,type Upload,type Rights,request,roomPath,safeMessage,uploadFile,digest} from '@itorah/web/api';
import type {StudyAnchorV2} from '@itorah/core';
import {SharedContentMemoryCache} from '@itorah/content';
import {tr} from '../../../packages/design-system/i18n';
export default function ShareDialog({session,locale,cache,onClose,onShared,recipientIdentity}:{session:Session;locale:Locale;cache:SharedContentMemoryCache;onClose:()=>void;onShared:(share:Share)=>void;recipientIdentity?:string}){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const [kind,setKind]=useState<'text'|'file'>('text'),[title,setTitle]=useState(''),[body,setBody]=useState(''),[license,setLicense]=useState(''),[consent,setConsent]=useState(false),[canCopy,setCanCopy]=useState(true),[file,setFile]=useState<File|null>(null),[busy,setBusy]=useState(false),[progress,setProgress]=useState(0),[error,setError]=useState('');
 const controller=useRef<AbortController|null>(null),upload=useRef<Upload|undefined>(undefined),clientID=useRef<string|undefined>(undefined);
 async function cancel(){controller.current?.abort();if(upload.current&&upload.current.state==='uploading'){try{await request(roomPath(session.roomID,'uploads/'+upload.current.id),session.sessionToken,undefined,'DELETE');upload.current={...upload.current,state:'cancelled'};}catch{}}setBusy(false);}
 async function share(event:React.FormEvent){event.preventDefault();if(!consent||!title.trim()||!license.trim()||busy)return;setBusy(true);setError('');controller.current=new AbortController();
  const rights:Rights={canShare:true,canCopy,license:license.trim()};clientID.current??=crypto.randomUUID();
  try{
   let anchor:StudyAnchorV2;let text:string|undefined;let fileID:string|undefined;let bytes:Uint8Array|undefined;
   if(kind==='file'){
    if(!file)throw new Error('file');const result=await uploadFile(file,session,rights,(done,total)=>setProgress(Math.round(done/total*100)),controller.current.signal,upload.current,value=>{upload.current=value;});
    upload.current=result.upload;bytes=result.bytes;fileID=result.upload.id;
    const type=file.type==='application/pdf'?'pdf':file.type.startsWith('image/')?'image':file.type.startsWith('text/')?'text':'document';
    anchor={contentEngineID:'itorah.shared-file',bookID:'sha256:'+result.upload.sha256,editionID:result.upload.sha256,sourceVersion:'1',contentHash:result.upload.sha256,locationID:type==='pdf'?'page:1':'document',contentType:type,fileID:'sha256:'+result.upload.sha256,...(type==='pdf'?{page:1}:{})};
   }else{
    if(!body.trim())throw new Error('text');text=body;const hash=await digest(new TextEncoder().encode(text));anchor={contentEngineID:'itorah.shared-text',bookID:'sha256:'+hash,editionID:hash,sourceVersion:'1',contentHash:hash,locationID:'text',contentType:'text'};
   }
   const shared=await request<Share>(roomPath(session.roomID,'shares'),session.sessionToken,{clientID:clientID.current,title:title.trim(),anchor,rights,...(recipientIdentity?{recipientIdentity}:{}),...(fileID?{fileID}:{}),...(text!==undefined?{text}:{})},undefined,controller.current.signal);
   if(bytes)await cache.put(anchor.contentHash,bytes,shared.expiresAt);
   onShared(shared);onClose();
  }catch(err){if(!(err instanceof DOMException&&err.name==='AbortError'))setError(safeMessage(err,locale));}finally{setBusy(false);}
 }
 return <ModalOverlay isOpen isDismissable={!busy} onOpenChange={open=>{if(!open)onClose();}} className="modal-overlay"><Modal className="modal share-modal"><Dialog><div className="modal-heading"><div><p className="eyebrow">{t('study')}</p><Heading slot="title">{t('share')}</Heading></div><button className="icon-button" disabled={busy} aria-label={t('close')} onClick={onClose}><X size={20}/></button></div><p className="muted">{recipientIdentity?(locale==='he'?'המקור הזה יישלח רק למשתתף בשיחה הפרטית.':'This source will only be shared with your private conversation partner.'):t('shareHint')}</p><form onSubmit={share}>
  <div className="segmented"><button type="button" aria-pressed={kind==='text'} className={kind==='text'?'selected':''} disabled={busy} onClick={()=>{setKind('text');clientID.current=undefined;}}><FileText size={16}/>{t('text')}</button><button type="button" aria-pressed={kind==='file'} className={kind==='file'?'selected':''} disabled={busy} onClick={()=>{setKind('file');clientID.current=undefined;}}><FileUp size={16}/>{t('file')}</button></div>
  <label>{t('sourceTitle')}<input autoFocus value={title} onChange={e=>{setTitle(e.target.value);clientID.current=undefined;}} maxLength={200} required disabled={busy}/></label>
  {kind==='text'?<label>{t('sourceText')}<textarea value={body} onChange={e=>{setBody(e.target.value);clientID.current=undefined;}} rows={6} maxLength={200000} dir="auto" required disabled={busy}/></label>:<label className="file-drop"><FileUp size={30}/><span>{file?.name??t('selectFile')}</span><small>PDF · PNG · JPEG · WebP · TXT · 20 MB</small><input type="file" accept="application/pdf,image/png,image/jpeg,image/webp,text/plain" disabled={busy} onChange={e=>{const chosen=e.target.files?.[0]??null;setFile(chosen);if(chosen&&!title)setTitle(chosen.name);upload.current=undefined;clientID.current=undefined;setProgress(0);}} required/></label>}
  <label>{t('license')}<input value={license} onChange={e=>{setLicense(e.target.value);clientID.current=undefined;}} required maxLength={256} disabled={busy}/></label>
  <label className="check-row"><input type="checkbox" checked={consent} onChange={e=>setConsent(e.target.checked)} disabled={busy}/><span>{t('rights')}</span></label><label className="check-row"><input type="checkbox" checked={canCopy} onChange={e=>{setCanCopy(e.target.checked);clientID.current=undefined;}} disabled={busy}/><span>{t('allowCopy')}</span></label>
  {busy&&<div className="upload-progress" aria-live="polite"><progress value={progress} max={100}/><span>{t('uploading')} {progress}%</span></div>}{error&&<p className="inline-error" role="alert">{error}</p>}
  <div className="modal-actions"><button type="button" className="button secondary" onClick={()=>{if(busy)void cancel();else onClose();}}>{t('cancel')}</button><button className="button primary" disabled={busy||!consent||!title.trim()||!license.trim()||(kind==='text'?!body.trim():!file)}>{busy?<LoaderCircle className="spin" size={17}/>:error?<RotateCcw size={17}/>:<ShieldCheck size={17}/>} {error?t('retry'):t('share')}</button></div>
 </form></Dialog></Modal></ModalOverlay>;
}
