'use client';
import React,{useEffect,useRef,useState} from 'react';
import {BookOpen,ChevronLeft,ChevronRight,Copy,FileText,Image as ImageIcon,Minus,Plus,Search,NotebookPen,PanelLeft,Link,LoaderCircle,MousePointer2} from 'lucide-react';
import type {StudyAnchorV2} from '@itorah/core';
import {SharedContentMemoryCache} from '@itorah/content';
import {type Locale,type Session,type Share,type Note,request,roomPath,safeMessage,digest} from '@itorah/web/api';
import {hebrewPlace} from '@itorah/web/library';
import {tr} from '../../../packages/design-system/i18n';
import type {PDFDocumentProxy,RenderTask} from 'pdfjs-dist';
export type ReaderProps={share:Share;anchor:StudyAnchorV2;navigationRevision:number;session:Session;locale:Locale;cache:SharedContentMemoryCache;onAnchor:(anchor:StudyAnchorV2)=>void;onPDFPages?:(sourceHash:string,payloadHash:string,pages:number)=>void};
export default function SourceReader({share,anchor,navigationRevision,session,locale,cache,onAnchor,onPDFPages}:ReaderProps){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const contentKey=JSON.stringify([session.roomID,share.id,share.fileID??null,share.payloadHash??share.anchor.contentHash,share.anchor.contentType]);
 const [payload,setPayload]=useState<{key:string;bytes:Uint8Array}|null>(null),[error,setError]=useState(''),[loading,setLoading]=useState(false),[progress,setProgress]=useState(0),[fontSize,setFontSize]=useState(23),[leading,setLeading]=useState(1.9),[query,setQuery]=useState(''),[showContents,setShowContents]=useState(false),[showNotes,setShowNotes]=useState(false),[imageContent,setImageContent]=useState<{key:string;url:string}|null>(null),[pdfContent,setPDFContent]=useState<{key:string;document:PDFDocumentProxy}|null>(null),[pages,setPages]=useState(0),[zoom,setZoom]=useState(1.2),[searchPages,setSearchPages]=useState<number[]>([]),[searching,setSearching]=useState(false),[searchError,setSearchError]=useState(''),[pointing,setPointing]=useState(false);
 const [readyLayout,setReadyLayout]=useState<string|null>(null);
 const bytes=payload?.key===contentKey?payload.bytes:null,imageURL=imageContent?.key===contentKey?imageContent.url:'',pdf=pdfContent?.key===contentKey?pdfContent.document:null;
 const layoutKey=JSON.stringify([contentKey,share.anchor.contentType==='pdf'?anchor.page??1:null,share.anchor.contentType==='pdf'?zoom:null,share.anchor.contentType==='pdf'?share.rights.canCopy:null]);
 const layoutScope=useRef(layoutKey);layoutScope.current=layoutKey;
 const layoutReady=share.anchor.contentType==='pdf'?!!pdf&&readyLayout===layoutKey:share.anchor.contentType==='image'?!!imageURL&&readyLayout===layoutKey:!share.fileID||!!bytes;
 const canvas=useRef<HTMLCanvasElement>(null),textLayer=useRef<HTMLDivElement>(null),scroller=useRef<HTMLDivElement>(null),article=useRef<HTMLElement>(null),lastScroll=useRef(0),lastPointer=useRef(0),remoteScroll=useRef(false);
 const readerState=useRef({anchor,onAnchor,ready:layoutReady});
 const searchRequest=useRef(0),searchContext=useRef({pdf,query,contentKey,navigationRevision});
 searchContext.current={pdf,query,contentKey,navigationRevision};
 const pendingRestore=useRef<{token:string;scope:string;fraction:number}|null>(null),lastNavigation=useRef<string|null>(null);
 const remoteScrollTimer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const trailingScroll=useRef<ReturnType<typeof setTimeout>|null>(null);
 const lastPublishedScroll=useRef<{scope:string;fraction:number}|null>(null);
 readerState.current={anchor,onAnchor,ready:layoutReady};
 function markLayoutReady(key:string){if(layoutScope.current===key)setReadyLayout(key);}
 function cancelRemoteScroll(){if(remoteScrollTimer.current!==null)clearTimeout(remoteScrollTimer.current);remoteScrollTimer.current=null;remoteScroll.current=false;}
 function scrollScope(value:StudyAnchorV2){
  return JSON.stringify([value.contentHash,value.locationID,value.page??null]);
 }
 function cancelPendingScroll(){
  if(trailingScroll.current!==null)clearTimeout(trailingScroll.current);
  trailingScroll.current=null;
 }
 function publishScroll(scope:string){
  const el=scroller.current,current=readerState.current;
  if(!el||remoteScroll.current||pendingRestore.current||!current.ready||scope!==scrollScope(current.anchor))return;
  const fraction=Math.max(0,Math.min(1,el.scrollTop/Math.max(1,el.scrollHeight-el.clientHeight)));
  if(lastPublishedScroll.current?.scope===scope&&lastPublishedScroll.current.fraction===fraction)return;
  lastScroll.current=Date.now();
  lastPublishedScroll.current={scope,fraction};
  current.onAnchor({...current.anchor,scroll:{elementID:current.anchor.locationID,fraction}});
 }
 function scrolled(){
  if(remoteScroll.current||pendingRestore.current||!readerState.current.ready||!scroller.current)return;
  const scope=scrollScope(readerState.current.anchor);
  const delay=350-(Date.now()-lastScroll.current);
  if(delay<=0){
   cancelPendingScroll();publishScroll(scope);
  }else if(trailingScroll.current===null){
   // Keep one trailing sample so a short animated wheel gesture reaches its final place.
   trailingScroll.current=setTimeout(()=>{trailingScroll.current=null;publishScroll(scope);},delay);
  }
 }
 useEffect(()=>{
  cancelPendingScroll();lastPublishedScroll.current=null;lastScroll.current=0;
  return cancelPendingScroll;
 },[anchor.contentHash,anchor.locationID,anchor.page]);
 useEffect(()=>{
  const controller=new AbortController();setPayload(null);setError('');setProgress(0);
  const load=async()=>{if(!share.fileID)return;setLoading(true);try{
   const payloadHash=share.payloadHash??share.anchor.contentHash;if(share.expiresAt<=Date.now())throw new Error('expired');
   const local=cache.get(payloadHash);if(local){if(!controller.signal.aborted)setPayload({key:contentKey,bytes:local});return;}
   const response=await fetch('/api/meetings/v2/'+roomPath(session.roomID,'files/'+share.fileID),{headers:{Authorization:'Bearer '+session.sessionToken},cache:'no-store',redirect:'error',signal:controller.signal});
   if(!response.ok)throw new Error('content-unavailable');
   const length=Number(response.headers.get('content-length')??0);if(length>20*1024*1024)throw new Error('content-limit');
   const reader=response.body?.getReader();if(!reader)throw new Error('content-unavailable');const chunks:Uint8Array[]=[];let total=0;
   while(true){const chunk=await reader.read();if(chunk.done)break;total+=chunk.value.length;if(total>20*1024*1024){await reader.cancel();throw new Error('content-limit');}chunks.push(chunk.value);setProgress(length?Math.round(total/length*100):0);}
   const joined=new Uint8Array(total);let offset=0;for(const chunk of chunks){joined.set(chunk,offset);offset+=chunk.length;}
   if(await digest(joined)!==payloadHash)throw new Error('integrity');
   if(controller.signal.aborted)return;await cache.put(payloadHash,joined,share.expiresAt);if(!controller.signal.aborted)setPayload({key:contentKey,bytes:joined});
  }catch(err){if(!controller.signal.aborted)setError(safeMessage(err,locale));}finally{if(!controller.signal.aborted)setLoading(false);}};
  void load();return()=>controller.abort();
 },[contentKey,share.id,share.fileID,share.payloadHash,share.anchor.contentHash,share.expiresAt,session.roomID,session.sessionToken,cache,locale]);
 useEffect(()=>{
  setReadyLayout(null);
  if(!bytes||share.anchor.contentType!=='image'){setImageContent(null);return;}
  const blob=new Blob([bytes as BlobPart]);const url=URL.createObjectURL(blob);setImageContent({key:contentKey,url});return()=>URL.revokeObjectURL(url);
 },[bytes,contentKey,share.anchor.contentType]);
 useEffect(()=>{
  let destroyed=false;let task:{destroy:()=>Promise<void>}|undefined;setPDFContent(null);setPages(0);
  if(!bytes||share.anchor.contentType!=='pdf')return;
  void import('pdfjs-dist').then(async lib=>{
   lib.GlobalWorkerOptions.workerSrc='/pdf-worker?v=6.5.438';
   const loadingTask=lib.getDocument({data:bytes.slice(),useSystemFonts:true});task=loadingTask;
   const document=await loadingTask.promise;if(destroyed){await loadingTask.destroy();return;}setPDFContent({key:contentKey,document});setPages(document.numPages);onPDFPages?.(share.anchor.contentHash,share.payloadHash??share.anchor.contentHash,document.numPages);
  }).catch(err=>{if(!destroyed)setError(safeMessage(err,locale));});
  return()=>{destroyed=true;void task?.destroy();};
 },[bytes,contentKey,share.anchor.contentType,share.anchor.contentHash,share.payloadHash,locale,onPDFPages]);
 useEffect(()=>{
  setReadyLayout(null);
  if(!pdf||!canvas.current)return;let cancelled=false;let render:RenderTask|undefined;let layer:{cancel:()=>void}|undefined;
  const paint=async()=>{const page=await pdf.getPage(Math.max(1,Math.min(anchor.page??1,pdf.numPages)));if(cancelled||!canvas.current)return;
   const view=page.getViewport({scale:zoom});const ratio=Math.min(window.devicePixelRatio||1,2);const element=canvas.current;const context=element.getContext('2d');if(!context)return;element.width=view.width*ratio;element.height=view.height*ratio;element.style.width=view.width+'px';element.style.height=view.height+'px';
   render=page.render({canvasContext:context,canvas:element,viewport:view,transform:ratio!==1?[ratio,0,0,ratio,0,0]:undefined});await render.promise;
   if(cancelled||!textLayer.current)return;textLayer.current.replaceChildren();textLayer.current.style.setProperty('--scale-factor',String(view.scale));textLayer.current.style.width=view.width+'px';textLayer.current.style.height=view.height+'px';
   if(share.rights.canCopy){const lib=await import('pdfjs-dist');if(cancelled||!textLayer.current)return;const content=await page.getTextContent();if(cancelled||!textLayer.current)return;layer=new lib.TextLayer({textContentSource:content,container:textLayer.current,viewport:view});await (layer as unknown as {render:()=>Promise<void>}).render();}
   if(!cancelled)markLayoutReady(layoutKey);
  };void paint().catch(err=>{if(!cancelled&&!(err instanceof Error&&err.name==='RenderingCancelledException'))setError(safeMessage(err,locale));});
  return()=>{cancelled=true;render?.cancel();layer?.cancel();};
 },[pdf,anchor.page,zoom,share.rights.canCopy,locale,layoutKey]);
 useEffect(()=>{
  // A new navigation owns one pending restore. Bytes alone do not establish the
  // dimensions of an image or PDF; wait for the current renderer to finish.
  const token=JSON.stringify([contentKey,navigationRevision]),current=readerState.current.anchor;
  if(lastNavigation.current!==token){
   lastNavigation.current=token;cancelPendingScroll();lastPublishedScroll.current=null;cancelRemoteScroll();
   pendingRestore.current=current.scroll?.elementID===current.locationID?{token,scope:scrollScope(current),fraction:current.scroll.fraction}:null;
  }
  const pending=pendingRestore.current;
  if(!pending)return;
  if(pending.scope!==scrollScope(current)){pendingRestore.current=null;return;}
  const el=scroller.current;if(!layoutReady||!el)return;
  // Consume before touching scrollTop so neither its scroll event nor a local
  // zoom/repaint can echo or replay an already applied remote navigation.
  pendingRestore.current=null;remoteScroll.current=true;
  el.scrollTop=pending.fraction*Math.max(0,el.scrollHeight-el.clientHeight);
  remoteScrollTimer.current=setTimeout(()=>{remoteScrollTimer.current=null;remoteScroll.current=false;},200);
 },[navigationRevision,contentKey,layoutReady,layoutKey,anchor.contentHash,anchor.locationID,anchor.page]);
 useEffect(()=>()=>{cancelPendingScroll();cancelRemoteScroll();pendingRestore.current=null;lastNavigation.current=null;},[]);
 useEffect(()=>{
  searchRequest.current++;setSearchPages([]);setSearching(false);setSearchError('');
  return()=>{searchRequest.current++;};
 },[pdf,contentKey,query]);
 const text=share.text??share.segments?.map(s=>s.text).join('\n\n')??(bytes&&share.anchor.contentType==='text'?new TextDecoder().decode(bytes):'');
 function marked(value:string,locationID:string){
  const marks:{start:number;end:number;kind:'search'|'selection'}[]=[];
  if(query.trim()){const lower=value.toLocaleLowerCase(),needle=query.toLocaleLowerCase();let index=lower.indexOf(needle);while(index!==-1&&marks.length<500){marks.push({start:index,end:index+needle.length,kind:'search'});index=lower.indexOf(needle,index+needle.length);}}
  if(anchor.locationID===locationID&&anchor.selection){const start=Math.max(0,Math.min(value.length,anchor.selection.startUTF16)),end=Math.max(0,Math.min(value.length,anchor.selection.endUTF16));if(end>start)marks.push({start,end,kind:'selection'});}
  if(!marks.length)return value;
  const bounds=[...new Set([0,value.length,...marks.flatMap(mark=>[mark.start,mark.end])])].sort((a,b)=>a-b);
  return bounds.slice(0,-1).map((start,index)=>{const end=bounds[index+1],selected=marks.some(mark=>mark.start<=start&&mark.end>=end&&mark.kind==='selection'),searched=marks.some(mark=>mark.start<=start&&mark.end>=end&&mark.kind==='search');const text=value.slice(start,end);return selected||searched?<mark key={start} className={selected?'shared-selection':''}>{text}</mark>:text;});
 }
 async function searchPDF(){
  const requestID=++searchRequest.current,document=pdf,term=query;
  setSearchPages([]);setSearchError('');
  if(!document||!term.trim()){setSearching(false);return;}
  const origin=readerState.current.anchor,revision=navigationRevision,scrollTop=scroller.current?.scrollTop;
  const active=()=>searchRequest.current===requestID&&searchContext.current.pdf===document&&searchContext.current.query===term&&searchContext.current.contentKey===contentKey;
  setSearching(true);const hits:number[]=[];
  try{
   for(let page=1;page<=document.numPages;page++){
    const value=await document.getPage(page);if(!active())return;
    const content=await value.getTextContent();if(!active())return;
    if(content.items.map(item=>'str'in item?item.str:'').join(' ').toLocaleLowerCase().includes(term.toLocaleLowerCase()))hits.push(page);
   }
   setSearchPages(hits);
   // Results remain available, but a late scan must not undo reading or a
   // navigation that happened after this explicit search was started.
   if(hits[0]&&readerState.current.anchor===origin&&searchContext.current.navigationRevision===revision&&scroller.current?.scrollTop===scrollTop){
    readerState.current.onAnchor({...origin,page:hits[0],locationID:'page:'+hits[0]});
   }
  }catch(err){if(active())setSearchError(safeMessage(err,locale));}
  finally{if(active())setSearching(false);}
 }
 function selection(){
  if(!share.rights.canCopy||!article.current)return;
  const picked=window.getSelection();if(!picked||picked.isCollapsed||!picked.rangeCount)return;
  const range=picked.getRangeAt(0),node=range.startContainer.nodeType===Node.ELEMENT_NODE?range.startContainer as Element:range.startContainer.parentElement;
  const paragraph=node?.closest<HTMLElement>('[data-source-location]');
  if(!paragraph||!article.current.contains(paragraph)||!paragraph.contains(range.endContainer))return;
  const before=range.cloneRange();before.selectNodeContents(paragraph);before.setEnd(range.startContainer,range.startOffset);
  const startUTF16=before.toString().length;
  onAnchor({...anchor,locationID:paragraph.dataset.sourceLocation??anchor.locationID,selection:{startUTF16,endUTF16:startUTF16+range.toString().length}});
 }
 function point(event:React.PointerEvent<HTMLDivElement>){
  if(!pointing||Date.now()-lastPointer.current<120)return;
  const element=(event.target as HTMLElement).closest<HTMLElement>('[data-pointer-surface]');
  if(!element)return;const bounds=element.getBoundingClientRect();if(!bounds.width||!bounds.height)return;
  lastPointer.current=Date.now();
  onAnchor({...anchor,pointer:{elementID:anchor.locationID,x:Math.max(0,Math.min(1,(event.clientX-bounds.left)/bounds.width)),y:Math.max(0,Math.min(1,(event.clientY-bounds.top)/bounds.height))}});
 }
 const pointer=anchor.pointer&&anchor.pointer.elementID===anchor.locationID?<span aria-hidden className="study-pointer" style={{left:(anchor.pointer.x*100)+'%',top:(anchor.pointer.y*100)+'%'}}><MousePointer2 size={18}/></span>:null;
 return <section className="source-reader" aria-label={share.title}>
  <header className="reader-heading"><div className="source-symbol">{share.anchor.contentType==='pdf'?<FileText size={23}/>:share.anchor.contentType==='image'?<ImageIcon size={23}/>:<BookOpen size={23}/>}</div><div><h2 dir="auto" tabIndex={-1}>{share.title}</h2></div><div className="reader-heading-actions"><button className={'icon-button '+(showContents?'selected':'')} aria-label={t('section')} title={t('section')} onClick={()=>setShowContents(!showContents)}><PanelLeft size={18}/></button><button className={'icon-button '+(showNotes?'selected':'')} aria-label={t('notes')} title={t('notes')} onClick={()=>setShowNotes(!showNotes)}><NotebookPen size={18}/></button></div></header>
  <div className="reader-tools"><label className="search-field"><Search size={16}/><input dir="auto" value={query} onChange={e=>setQuery(e.target.value)} placeholder={t('searchSource')} aria-label={t('searchSource')} onKeyDown={e=>{if(e.key==='Enter')void searchPDF();}}/></label>{pdf?<><button className="icon-button" onClick={()=>void searchPDF()} disabled={searching} aria-label={t('search')}>{searching?<LoaderCircle size={16} className="spin"/>:<Search size={16}/>}</button><button className="icon-button" disabled={(anchor.page??1)<=1} aria-label={t('previous')} onClick={()=>onAnchor({...anchor,page:(anchor.page??1)-1,locationID:'page:'+((anchor.page??1)-1)})}><ChevronLeft size={17}/></button><label className="page-control"><span>{t('page')}</span><input type="number" min={1} max={pages} aria-label={t('page')} value={anchor.page??1} onChange={e=>{const page=Math.max(1,Math.min(pages,Number(e.target.value)));onAnchor({...anchor,page,locationID:'page:'+page});}}/><span dir="ltr">/ {pages}</span></label><button className="icon-button" disabled={(anchor.page??1)>=pages} aria-label={t('next')} onClick={()=>onAnchor({...anchor,page:(anchor.page??1)+1,locationID:'page:'+((anchor.page??1)+1)})}><ChevronRight size={17}/></button><button className="icon-button" aria-label={t('zoom')+' −'} onClick={()=>setZoom(Math.max(.5,zoom-.15))}><Minus size={16}/></button><span className="zoom-value">{new Intl.NumberFormat(locale,{style:'percent'}).format(zoom)}</span><button className="icon-button" aria-label={t('zoom')+' +'} onClick={()=>setZoom(Math.min(3,zoom+.15))}><Plus size={16}/></button></>:<><button className="icon-button" aria-label={t('fontSize')+' −'} onClick={()=>setFontSize(Math.max(16,fontSize-1))}><Minus size={16}/></button><span className="font-indicator" aria-hidden="true">{t('fontSample')}</span><button className="icon-button" aria-label={t('fontSize')+' +'} onClick={()=>setFontSize(Math.min(42,fontSize+1))}><Plus size={16}/></button><select aria-label={t('lineHeight')} value={leading} onChange={e=>setLeading(Number(e.target.value))}><option value={1.6}>1.6</option><option value={1.9}>1.9</option><option value={2.2}>2.2</option></select></>}<button className={'icon-button '+(pointing?'selected':'')} aria-pressed={pointing} aria-label={t('studyPointer')} title={t('studyPointer')} onClick={()=>setPointing(!pointing)}><MousePointer2 size={16}/></button><button className="icon-button" disabled={!share.rights.canCopy||!text} title={share.rights.canCopy?t('copy'):t('noCopy')} aria-label={t('copy')} onClick={()=>void navigator.clipboard.writeText(text).catch(()=>{})}><Copy size={16}/></button></div>
  {searchPages.length>0&&<div className="search-results">{searchPages.map(page=><button key={page} onClick={()=>onAnchor({...anchor,page,locationID:'page:'+page})}>{t('page')} {page}</button>)}</div>}
  <div className="reader-body">
   {showContents&&<nav className="contents" aria-label={t('section')}><h3>{t('section')}</h3>{pdf?Array.from({length:Math.min(pages,1000)},(_,i)=><button key={i} className={anchor.page===i+1?'selected':''} onClick={()=>onAnchor({...anchor,page:i+1,locationID:'page:'+(i+1)})}>{t('page')} {i+1}</button>):share.segments?.map(segment=><button key={segment.locationID} onClick={()=>{document.getElementById('segment-'+segment.locationID)?.scrollIntoView({block:'start',behavior:'smooth'});onAnchor({...anchor,locationID:segment.locationID});}}>{segment.locationID}</button>)??<p>{share.title}</p>}</nav>}
   <div className="reader-scroll" ref={scroller} onPointerMove={point} onCopy={e=>{if(!share.rights.canCopy)e.preventDefault();}} onScroll={scrolled}>
    {loading&&<div className="reader-loading"><LoaderCircle className="spin" size={26}/><p>{t('loading')} {progress>0&&progress+'%'}</p></div>}
    {(error||searchError)&&<p className="inline-error" role="alert">{error||searchError}</p>}
    {pdf?<div className="pdf-page" data-pointer-surface style={{direction:'ltr'}}><canvas ref={canvas} aria-label={t('page')+' '+(anchor.page??1)}/><div ref={textLayer} className="textLayer"/>{pointer}</div>:imageURL?<div className="shared-image-wrap" data-pointer-surface><img key={imageURL} className="shared-image" src={imageURL} alt={share.title} onLoad={event=>{if(event.currentTarget.naturalHeight>0)markLayoutReady(layoutKey);}} onError={()=>setError(safeMessage(new Error('content-unavailable'),locale))}/>{pointer}</div>:text?<article ref={article} data-pointer-surface className={'source-text '+(!share.rights.canCopy?'no-copy':'')} dir="auto" style={{fontSize,lineHeight:leading}} onMouseUp={selection} onTouchEnd={selection}>{share.segments?share.segments.map(segment=><section key={segment.locationID} id={'segment-'+segment.locationID}><small className="segment-label">{locale==='he' && share.anchor.contentEngineID==='sefaria'?hebrewPlace(segment.locationID):segment.locationID}</small><p data-source-location={segment.locationID}>{marked(segment.text,segment.locationID)}</p></section>):<p data-source-location={share.anchor.locationID}>{marked(text,share.anchor.locationID)}</p>}{pointer}</article>:!loading&&!error&&<div className="panel-empty"><BookOpen size={40}/><p>{t('noSource')}</p></div>}
   </div>
   {showNotes&&<NotesPanel key={JSON.stringify([session.roomID,session.identity,session.sessionToken,share.id])} session={session} share={share} locale={locale}/>}
  </div>
  <footer className="source-footer"><bdi>{share.rights.license}</bdi><span>{share.rights.canCopy?t('allowCopy'):t('noCopy')}</span>{share.rights.sourceURL&&<a href={share.rights.sourceURL} target="_blank" rel="noopener noreferrer"><Link size={12}/>{t('sourceInfo')}</a>}</footer>
 </section>;
}
function NotesPanel({session,share,locale}:{session:Session;share:Share;locale:Locale}){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const [notes,setNotes]=useState<Note[]>([]),[text,setText]=useState(''),[editing,setEditing]=useState<Note|null>(null),[error,setError]=useState(''),[saving,setSaving]=useState(false);
 const mutation=useRef<{revision:number;id:string}|null>(null);
 const pendingSave=useRef<AbortController|null>(null),draftRevision=useRef(0),currentEditor=useRef(editing),currentLocale=useRef(locale);
 currentEditor.current=editing;currentLocale.current=locale;
 const path=roomPath(session.roomID,'shares/'+share.id+'/notes');
 function change(value:string){draftRevision.current++;setText(value);}
 function mergeNotes(rows:Note[]){
  setNotes(previous=>{
   const merged=new Map(previous.map(note=>[note.id,note]));
   for(const note of rows){const old=merged.get(note.id);if(!old||note.version>=old.version)merged.set(note.id,note);}
   return [...merged.values()].sort((a,b)=>a.created-b.created||a.id.localeCompare(b.id));
  });
 }
 useEffect(()=>{
  const controller=new AbortController();let loading=false;
  const load=async()=>{
   if(loading||controller.signal.aborted)return;loading=true;
   try{const value=await request<{notes:Note[]}>(path,session.sessionToken,undefined,undefined,controller.signal);if(!controller.signal.aborted)mergeNotes(value.notes);}
   catch(err){if(!controller.signal.aborted)setError(safeMessage(err,currentLocale.current));}
   finally{loading=false;}
  };
  void load();const timer=setInterval(load,4000);
  return()=>{controller.abort();clearInterval(timer);pendingSave.current?.abort();};
 },[path,session.sessionToken]);
 async function save(event:React.FormEvent){
  event.preventDefault();if(!text.trim()||pendingSave.current)return;
  const controller=new AbortController(),revision=draftRevision.current,note=editing;
  if(mutation.current?.revision!==revision)mutation.current={revision,id:crypto.randomUUID()};
  const clientMutationID=mutation.current.id;
  pendingSave.current=controller;setSaving(true);
  try{
   const row=await request<Note>(path+(note?'/'+note.id:''),session.sessionToken,note?{text,expectedVersion:note.version,clientMutationID}:{text,clientMutationID},note?'PATCH':'POST',controller.signal);
   if(controller.signal.aborted)return;
   // Apply the original server receipt directly. An older poll may not replace
   // this revision, and the response consumes only the draft that submitted it.
   mergeNotes([row]);setError('');
   if(draftRevision.current===revision){draftRevision.current++;setText('');setEditing(null);}
   else if(note&&currentEditor.current?.id===note.id){
    setEditing(value=>value?.id===note.id&&value.version<row.version?row:value);
   }
  }catch(err){if(!controller.signal.aborted&&draftRevision.current===revision)setError(safeMessage(err,currentLocale.current));}
  finally{if(pendingSave.current===controller){pendingSave.current=null;if(!controller.signal.aborted)setSaving(false);}}
 }
 return <aside className="notes-panel"><h3>{t('notes')}</h3>{error&&<p role="alert">{error}</p>}{!notes.filter(note=>!note.deleted).length&&<p className="muted">{t('noNotes')}</p>}{notes.filter(note=>!note.deleted).map(note=><article className="note" key={note.id}><p dir="auto">{note.body}</p>{note.author===session.identity&&<button className="text-button" onClick={()=>{setEditing(note);change(note.body);}}>{t('edit')}</button>}</article>)}<form onSubmit={save} aria-busy={saving}><textarea value={text} onChange={e=>change(e.target.value)} maxLength={8000} aria-label={t('addNote')} rows={3} dir="auto"/><button type="button" onClick={event=>void save(event)} className="button primary" disabled={saving||!text.trim()}>{editing?t('save'):t('addNote')}</button>{editing&&<button type="button" onClick={()=>{setEditing(null);change('');}}>{t('cancel')}</button>}</form></aside>;
}
