'use client';
import RoomScene from './viz/RoomScene';
import RoomBoard from './board/RoomBoard';
import React,{useCallback,useEffect,useMemo,useRef,useState} from 'react';
import {BookOpen,ArrowLeft,ArrowRight,ArrowUpRight,AudioLines,Check,ChevronDown,Globe,Hand,Headphones,LayoutGrid,Link,LoaderCircle,MessageCircle,Mic,MicOff,Moon,PanelLeftClose,PanelRight,Phone,Plus,Settings,ShieldCheck,Smile,Sun,Users,Video,VideoOff,Volume2,X,FileText,Maximize2,Minimize2,Copy,Trash2,MonitorUp} from 'lucide-react';
import {Room,RoomEvent,ConnectionState,Track,RemoteParticipant} from 'livekit-client';
import {RoomContext,RoomAudioRenderer,StartAudio,TrackToggle,MediaDeviceMenu,useTracks,useParticipants,useConnectionState,useLocalParticipant} from '@livekit/components-react';
import {Modal,ModalOverlay,Dialog,Heading} from 'react-aria-components';
import {useLowCPUOptimizer} from '../../../upstream/livekit-meet/lib/usePerfomanceOptimiser';
import {KeyboardShortcuts} from '../../../upstream/livekit-meet/lib/KeyboardShortcuts';
import {type StudyAnchorV2,type StudyEventV2,type StudySyncState,createStudySyncState,applyStudyEvent,setFollowing,setPrivateAnchor,applyPresenterGrant,decodeStudyEvent,encodeStudyEvent,STUDY_TOPIC,parseStudyAnchor,sameSource,clearSharedAnchor} from '@itorah/core';
import {SharedContentMemoryCache} from '@itorah/content';
import {type Locale,type Session,type SessionView,type RoomState,type Member,type Share,request,roomPath,safeMessage,invitationURL,isTerminalSessionError} from '@itorah/web/api';
import {tr} from '../../../packages/design-system/i18n';
import ChatPanel from '../../../packages/chat/ChatPanel';
import SourceReader from './SourceReader';
import ShareDialog from './ShareDialog';
import StudyParticipantTile from './StudyParticipantTile';
import AccessiblePreJoin from './AccessiblePreJoin';
import {SourceCapabilityBridge} from '@itorah/web/SourceCapabilityBridge';
import {recordLocalStudyAcknowledgement} from '@itorah/web/studyNavigation';
type Choices={username:string;videoEnabled:boolean;audioEnabled:boolean;videoDeviceId:string;audioDeviceId:string};
type Stage='home'|'prejoin'|'waiting'|'connecting'|'connectError'|'room'|'ended';
export default function MeetingsApp(){
 const [locale,setLocale]=useState<Locale>('he'),[dark,setDark]=useState(false),[stage,setStage]=useState<Stage>('home'),[role,setRole]=useState<'guest'|'host'>('guest'),[code,setCode]=useState(''),[name,setName]=useState(''),[title,setTitle]=useState(''),[admission,setAdmission]=useState<'hostApproval'|'open'>('hostApproval'),[session,setSession]=useState<Session|null>(null),[choices,setChoices]=useState<Choices|null>(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const [room]=useState(()=>new Room({adaptiveStream:true,dynacast:true,videoCaptureDefaults:{resolution:{width:1280,height:720,frameRate:24}},publishDefaults:{simulcast:true}}));
 const chain=useRef<Promise<void>>(Promise.resolve()),generation=useRef(0),activeSession=useRef<Session|null>(null),redeeming=useRef<number|null>(null),mediaConsentApplied=useRef(false);
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const previewLocale=useRef(locale);previewLocale.current=locale;
 const previewError=useCallback(()=>setError(previewLocale.current==='he'?'הגישה להתקן לא אושרה. אפשר להמשיך כשהוא כבוי.':'Device access was not granted. You can continue with it off.'),[]);
 useEffect(()=>{try{const saved=localStorage.getItem('itorah.locale');if(saved==='en'||saved==='he')setLocale(saved);setDark(localStorage.getItem('itorah.theme')==='dark');}catch{}const value=new URLSearchParams(location.hash.slice(1)).get('invite');if(value){setCode(value);history.replaceState(null,'',location.pathname+location.search);}},[]);
 useEffect(()=>{document.documentElement.lang=locale;document.documentElement.dir=locale==='he'?'rtl':'ltr';document.documentElement.dataset.theme=dark?'dark':'light';try{localStorage.setItem('itorah.locale',locale);localStorage.setItem('itorah.theme',dark?'dark':'light');}catch{}},[locale,dark]);
 function invitationCode(raw:string){if(/^https?:\/\//i.test(raw.trim())){try{return new URLSearchParams(new URL(raw.trim()).hash.slice(1)).get('invite')??'';}catch{return '';}}return raw.trim();}
 async function join(value:Choices){
  if(busy||redeeming.current!==null)return;
  const ticket=++generation.current;redeeming.current=ticket;setChoices(value);setBusy(true);setError('');
  try{
   // Drain the redemption response even after UI cancellation. A committed
   // single-use invitation must produce a session that we can explicitly leave.
   const result=await request<Session>('redeem',undefined,{code:invitationCode(code),role,displayName:value.username.trim(),...(role==='host'?{title:title.trim()||t('study'),admission}:{})});
   if(ticket!==generation.current){await request(roomPath(result.roomID,'leave'),result.sessionToken,{}).catch(()=>{});return;}
   activeSession.current=result;mediaConsentApplied.current=false;setSession(result);setCode('');setStage(result.admission==='waiting'?'waiting':'connecting');
  }catch(err){if(ticket===generation.current)setError(safeMessage(err,locale));}
  finally{if(redeeming.current===ticket)redeeming.current=null;if(ticket===generation.current)setBusy(false);}
 }
 useEffect(()=>{
  if(stage!=='waiting'||!session)return;const controller=new AbortController();let running=false;
  const poll=async()=>{if(running)return;running=true;try{
   const current=await request<SessionView>('session',session.sessionToken,undefined,undefined,controller.signal);
   if(current.room.ended||['removed','left'].includes(current.member.admission)){generation.current++;activeSession.current=null;setSession(null);setChoices(null);setBusy(false);setStage('ended');return;}
   if(current.member.admission==='admitted'){
    const token=await request<{token:string;serverURL:string}>('media-token',session.sessionToken,{},undefined,controller.signal);
    if(!controller.signal.aborted){const admitted={...session,...token,admission:'admitted' as const};activeSession.current=admitted;setSession(admitted);setStage('connecting');}
   }
  }catch(err){if(!controller.signal.aborted){setError(safeMessage(err,locale));if(isTerminalSessionError(err)){generation.current++;activeSession.current=null;setSession(null);setChoices(null);setBusy(false);setStage('ended');void room.disconnect();}}}finally{running=false;}};
  void poll();const timer=setInterval(poll,1800);return()=>{controller.abort();clearInterval(timer);};
 },[stage,session,locale]);
 useEffect(()=>{
  if(stage!=='connecting'||!session?.token)return;
  let cancelled=false;const current=++generation.current;
  const next=chain.current.catch(()=>{}).then(async()=>{
   if(cancelled)return;
   try{
    await room.connect(session.serverURL,session.token!);
    if(cancelled||current!==generation.current){await room.disconnect();return;}
    // The original explicit prejoin choices apply once. A reconnect never
    // silently turns a microphone or camera back on after the user muted it.
    if(!mediaConsentApplied.current){
     mediaConsentApplied.current=true;
     if(choices?.audioEnabled)try{await room.localParticipant.setMicrophoneEnabled(true,{deviceId:choices.audioDeviceId||undefined});}catch{setError(locale==='he'?'המיקרופון לא הופעל. אפשר להפעיל אותו מתוך השיחה.':'Microphone was not enabled. You can enable it in the meeting.');}
     if(cancelled||current!==generation.current){await room.disconnect();return;}
     if(choices?.videoEnabled)try{await room.localParticipant.setCameraEnabled(true,{deviceId:choices.videoDeviceId||undefined});}catch{setError(locale==='he'?'המצלמה לא הופעלה. אפשר להפעיל אותה מתוך השיחה.':'Camera was not enabled. You can enable it in the meeting.');}
    }
    if(cancelled||current!==generation.current){await room.disconnect();return;}
    setStage('room');
   }catch(err){if(!cancelled&&current===generation.current){setError(safeMessage(err,locale));setStage('connectError');await room.disconnect();}}
  });
  chain.current=next;return()=>{cancelled=true;};
 },[stage,session?.token,room]);
 const releaseSession=useCallback(async(current:Session|null)=>{
  // Drain the owned RTC lifecycle even if one disconnect fails, then release
  // the same original canonical membership. Unmount must use this path too.
  await room.disconnect().catch(()=>{});
  await chain.current.catch(()=>{});
  await room.disconnect().catch(()=>{});
  if(current)await request(roomPath(current.roomID,'leave'),current.sessionToken,{}).catch(()=>{});
 },[room]);
 const leave=useCallback(async()=>{
  generation.current++;redeeming.current=null;setBusy(true);const old=activeSession.current;activeSession.current=null;
  // Leave is visually immediate; the room lifecycle drains before another join.
  setSession(null);setChoices(null);setStage('ended');
  try{await releaseSession(old);}
  finally{setBusy(false);}
 },[releaseSession]);
 async function reconnect(){
  const current=activeSession.current;if(!current||busy)return;const ticket=++generation.current;setBusy(true);setError('');
  try{
   const canonical=await request<SessionView>('session',current.sessionToken);
   if(ticket!==generation.current)return;
   if(canonical.room.ended||canonical.member.admission!=='admitted'){await leave();return;}
   const token=await request<{token:string;serverURL:string}>('media-token',current.sessionToken,{});
   if(ticket!==generation.current)return;
   const renewed={...current,...token};activeSession.current=renewed;setSession(renewed);setStage('connecting');
  }catch(err){if(ticket===generation.current){setError(safeMessage(err,locale));if(isTerminalSessionError(err))await leave();else setStage('connectError');}}
  finally{if(ticket===generation.current)setBusy(false);}
 }
 useEffect(()=>()=>{generation.current++;const old=activeSession.current;activeSession.current=null;void releaseSession(old);},[releaseSession]);
 if(stage==='room'&&session)return <RoomContext.Provider value={room}><StudyRoom room={room} session={session} locale={locale} setLocale={setLocale} dark={dark} setDark={setDark} onLeave={leave} onReconnect={reconnect} initialError={error}/></RoomContext.Provider>;
 return <div className="app-shell"><SiteHeader locale={locale} setLocale={setLocale} dark={dark} setDark={setDark}/>
  {stage==='home'?<main className="landing"><section className="landing-intro"><div className="eyebrow"><span className="tiny-line"/>{t('tag')}</div><h1>{t('hero')}</h1><p className="hero-description">{t('intro')}</p><div className="intro-note"><span className="intro-note-icon"><BookOpen size={24}/></span><p>{locale==='he'?'פותחים ספר. פוגשים חברותא.':'Open a source. Find your study partner.'}</p></div></section><section className="join-card" aria-labelledby="join-title"><div className="segmented"><button aria-pressed={role==='guest'} className={role==='guest'?'selected':''} onClick={()=>setRole('guest')}>{t('join')}</button><button aria-pressed={role==='host'} className={role==='host'?'selected':''} onClick={()=>setRole('host')}>{t('create')}</button></div><h2 id="join-title">{role==='host'?t('create'):t('join')}</h2><p className="muted">{role==='host'?t('hostHint'):t('guestHint')}</p><form onSubmit={e=>{e.preventDefault();setError('');setStage('prejoin');}}><label>{role==='host'?t('hostCode'):t('invitation')}<input name="invitation" data-testid="invitation-code" type="password" autoComplete="off" value={code} onChange={e=>setCode(e.target.value)} required maxLength={2048} dir="ltr" placeholder={locale==='he'?'הדבקת ההזמנה כאן':'Paste your invitation here'}/></label><label>{t('name')}<input name="displayName" value={name} onChange={e=>setName(e.target.value)} required maxLength={80} autoComplete="nickname"/></label>{role==='host'&&<><label>{t('title')}<input value={title} onChange={e=>setTitle(e.target.value)} maxLength={160}/></label><label className="check-row"><input type="checkbox" checked={admission==='hostApproval'} onChange={e=>setAdmission(e.target.checked?'hostApproval':'open')}/><span>{t('approval')}</span></label></>}<button type="submit" className="button primary wide" disabled={busy||!invitationCode(code)||!name.trim()}>{t('continue')}{locale==='he'?<ArrowLeft size={18}/>:<ArrowRight size={18}/>}</button></form><p className="privacy-note"><ShieldCheck size={16}/>{t('privacy')}</p></section><section className="features">{([[BookOpen,'readerFirst','readerDetail'],[AudioLines,'yourPace','paceDetail'],[Globe,'simpleJoin','joinDetail']] as const).map(([Icon,heading,detail])=><article key={heading}><span className="feature-icon"><Icon size={22}/></span><h3>{t(heading)}</h3><p>{t(detail)}</p></article>)}</section></main>:stage==='prejoin'?<main className="prejoin-page"><button className="text-button" onClick={()=>{generation.current++;redeeming.current=null;setBusy(false);setChoices(null);setStage('home');}}>{locale==='he'?<ArrowRight size={17}/>:<ArrowLeft size={17}/>} {t('back')}</button><div className="prejoin-intro"><p className="eyebrow">{t('tag')}</p><h1>{t('prejoin')}</h1><p>{t('prejoinHint')}</p></div><div className="prejoin-wrap"><AccessiblePreJoin locale={locale} defaults={{username:name,audioEnabled:false,videoEnabled:false}} persistUserChoices={false} onSubmit={value=>void join(value)} onError={previewError} onValidate={value=>!busy&&!!value.username.trim()} joinLabel={busy?t('connecting'):t('enter')} micLabel={t('mic')} camLabel={t('camera')} userLabel={t('name')}/></div>{error&&<p className="inline-error" role="alert">{error}</p>}<p className="privacy-note"><ShieldCheck size={16}/>{t('privacy')}</p></main>:<main className="status-page"><div className="status-icon">{stage==='ended'||stage==='connectError'?<BookOpen size={36}/>:<LoaderCircle size={36} className="spin"/>}</div><p className="eyebrow">{t('tag')}</p><h1>{stage==='waiting'?t('waiting'):stage==='connecting'?t('connecting'):stage==='connectError'?(locale==='he'?'החיבור לא הושלם':'Connection interrupted'):t('ended')}</h1><p>{stage==='waiting'?t('waitingHint'):stage==='ended'?t('endedHint'):t('privacy')}</p>{error&&<p className="inline-error" role="alert">{error}</p>}{stage==='ended'?<button className="button primary" disabled={busy} onClick={()=>{setError('');setStage('home');}}>{t('home')}</button>:<><div className="status-actions">{stage==='connectError'&&<button className="button primary" disabled={busy} onClick={()=>void reconnect()}>{t('retry')}</button>}<button className="button secondary" disabled={busy} onClick={()=>void leave()}>{t('cancel')}</button></div></>}</main>}
  <footer className="site-footer"><span dir="ltr">iTorah Meetings</span><p>{t('privacyFooter')}</p></footer>
 </div>;
}
function SiteHeader({locale,setLocale,dark,setDark}:{locale:Locale;setLocale:(value:Locale)=>void;dark:boolean;setDark:(value:boolean)=>void}){const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);return <header className="site-header"><a className="brand" href="/" aria-label="iTorah Meetings"><span className="brand-mark"><BookOpen size={22}/></span><span dir="ltr"><b>iTorah</b><span>Meetings</span></span></a><nav className="header-actions" aria-label={locale==='he'?'העדפות תצוגה':'Display preferences'}><button className="text-button" onClick={()=>setLocale(locale==='he'?'en':'he')}><Globe size={16}/>{locale==='he'?'English':'עברית'}</button><button className="icon-button" aria-label={dark?t('light'):t('dark')} title={dark?t('light'):t('dark')} onClick={()=>setDark(!dark)}>{dark?<Sun size={19}/>:<Moon size={19}/>}</button></nav></header>;}
function StudyRoom({room,session,locale,setLocale,dark,setDark,onLeave,onReconnect,initialError}:{room:Room;session:Session;locale:Locale;setLocale:(value:Locale)=>void;dark:boolean;setDark:(value:boolean)=>void;onLeave:()=>Promise<void>;onReconnect:()=>Promise<void>;initialError:string}){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 useLowCPUOptimizer(room);
 useEffect(()=>{const protectEditing=(event:KeyboardEvent)=>{const target=event.target;if(target instanceof HTMLElement&&target.closest('input,textarea,[contenteditable=true]')&&(event.ctrlKey||event.metaKey)&&['A','V'].includes(event.key)){event.stopPropagation();}};window.addEventListener('keydown',protectEditing,true);return()=>window.removeEventListener('keydown',protectEditing,true);},[]);
 const connection=useConnectionState(),participants=useParticipants(),tracks=useTracks([{source:Track.Source.Camera,withPlaceholder:true},{source:Track.Source.ScreenShare,withPlaceholder:false}],{onlySubscribed:false}),local=useLocalParticipant();
 const [state,setState]=useState<RoomState|null>(null),[members,setMembers]=useState<Member[]>([]),[shares,setShares]=useState<Share[]>([]),[panel,setPanel]=useState<'chat'|'people'|'sources'|null>('chat'),[layout,setLayout]=useState<'study'|'gallery'|'speaker'>('study'),[dock,setDock]=useState<'side'|'top'|'bottom'|'floating'>('side'),[showVideo,setShowVideo]=useState(true),[panelWidth,setPanelWidth]=useState(330),[expanded,setExpanded]=useState(false),[shareDialog,setShareDialog]=useState(false),[shareRecipient,setShareRecipient]=useState<string|undefined>(),[settings,setSettings]=useState(false),[invite,setInvite]=useState<string|null>(session.inviteCode),[inviteOpen,setInviteOpen]=useState(false),[copied,setCopied]=useState(false),[error,setError]=useState(initialError),[activeID,setActiveID]=useState<string|null>(null),[tabs,setTabs]=useState<string[]>([]),[sync,setSync]=useState<StudySyncState|null>(null),[hand,setHand]=useState(false),[hands,setHands]=useState<Record<string,boolean>>({}),[reactions,setReactions]=useState<{id:string;text:string;name:string}[]>([]);
 const [readerNavigationRevision,setReaderNavigationRevision]=useState(0);
 const cache=useMemo(()=>new SharedContentMemoryCache(24*1024*1024),[]),syncRef=useRef<StudySyncState|null>(null),stateRef=useRef<RoomState|null>(null),sharedID=useRef<string|null>(null),publishQueue=useRef<Promise<void>>(Promise.resolve()),latestGeneration=useRef(0),alive=useRef(true),sourceOpenGeneration=useRef(0),refreshTicket=useRef(0),rtcRefreshAt=useRef(0),sourceIDs=useRef<string[]>([]);


 const roomRoot=useRef<HTMLDivElement>(null),panelButtons=useRef<Partial<Record<'chat'|'people'|'sources',HTMLButtonElement|null>>>({}),shareButton=useRef<HTMLButtonElement>(null),focusSession=useRef({roomID:session.roomID,identity:session.identity});
 focusSession.current={roomID:session.roomID,identity:session.identity};
 const validRoomFocus=(target:Element|null|undefined):target is HTMLElement=>
  alive.current&&focusSession.current.roomID===session.roomID&&focusSession.current.identity===session.identity&&
  target instanceof HTMLElement&&target.isConnected&&!!roomRoot.current?.isConnected&&roomRoot.current.contains(target);
 function closePanel(){
  const target=panel?panelButtons.current[panel]:null;setPanel(null);
  if(validRoomFocus(target))target.focus({preventScroll:true});
 }
 function restoreShareFocus(completed:boolean,defaultTarget:Element|null):HTMLElement|null{
  if(validRoomFocus(defaultTarget))return defaultTarget;
  const target=completed?roomRoot.current?.querySelector<HTMLElement>('.reader-heading h2'):shareButton.current;
  if(validRoomFocus(target))return target;
  return validRoomFocus(shareButton.current)?shareButton.current:null;
 }
 const [capabilityConsent,setCapabilityConsent]=useState(false),[capabilityReady,setCapabilityReady]=useState(false),[availability,setAvailability]=useState<Record<string,'checking'|'exact'|'mapped'|'missing'|'declined'|'error'>>({});
 const capabilityConsentRef=useRef(false),capabilityRef=useRef<SourceCapabilityBridge|null>(null),availabilityGeneration=useRef(0),sharesRef=useRef(shares),pdfCoverage=useRef(new Map<string,number>());
 sharesRef.current=shares;
 const recordPDFCoverage=useCallback((sourceHash:string,payloadHash:string,pages:number)=>{
  if(sourceHash===payloadHash&&Number.isSafeInteger(pages)&&pages>0)pdfCoverage.current.set(sourceHash,pages);
 },[]);
 const availabilityKey=state?.study?JSON.stringify([state.presenterIdentity,state.presenterEpoch,state.study.shareID,state.study.event.anchor]):'';
 useEffect(()=>{availabilityGeneration.current++;setAvailability({});},[availabilityKey]);
 useEffect(()=>{
  setCapabilityReady(false);setAvailability({});
  if(connection!==ConnectionState.Connected)return;
  const bridge=new SourceCapabilityBridge({
   room,roomID:session.roomID,identity:session.identity,
   canonical:async()=>{
    const [current,authorized]=await Promise.all([
     request<RoomState>(roomPath(session.roomID,'state'),session.sessionToken),
     request<{shares:Share[]}>(roomPath(session.roomID,'shares'),session.sessionToken),
    ]);
    if(current.study&&!authorized.shares.some(source=>source.id===current.study!.shareID&&source.expiresAt>Date.now()))return {...current,study:null};
    return current;
   },
   consent:()=>capabilityConsentRef.current,
   lookup:async(requested,value,shareID)=>{
    const supported={contentTypes:['text','pdf','image'] as ('text'|'pdf'|'image')[],maxTransferBytes:20*1024*1024};
    const source=sharesRef.current.find(item=>item.id===shareID&&item.expiresAt>Date.now());
    if(!source||!sameSource(source.anchor,value)||!sameSource(requested.source,value)||requested.locationID!==value.locationID)return {status:'missing',...supported};
    const segment=source.segments?.find(item=>item.locationID===value.locationID);
    const text=segment?.text??(source.anchor.locationID===value.locationID?source.text:undefined);
    if(text!==undefined&&(!value.selection||value.selection.endUTF16<=text.length))return {status:'exact',...supported};
    const payloadHash=source.payloadHash??source.anchor.contentHash;
    const bytes=source.fileID?cache.get(payloadHash):undefined;
    if(!bytes)return {status:'missing',...supported};
    let knownLocation=source.anchor.locationID===value.locationID;
    if(value.contentType==='pdf'){
     const page=value.page??Number(value.locationID.replace(/^page:/,''));
     knownLocation=payloadHash===value.contentHash&&Number.isSafeInteger(page)&&page>0&&value.locationID==='page:'+page&&page<=(pdfCoverage.current.get(value.contentHash)??0);
    }
    if(!knownLocation)return {status:'missing',...supported};
    if(value.contentType==='text'&&value.selection){
     try{if(value.selection.endUTF16>new TextDecoder('utf-8',{fatal:true}).decode(bytes).length)return {status:'missing',...supported};}catch{return {status:'missing',...supported};}
    }
    return {status:'exact',...supported};
   },
  });
  bridge.start();capabilityRef.current=bridge;setCapabilityReady(true);
  return()=>{availabilityGeneration.current++;bridge.stop();if(capabilityRef.current===bridge)capabilityRef.current=null;};
 },[room,connection,session.roomID,session.identity,session.sessionToken,cache]);
 const availabilityLabel=(status:'checking'|'exact'|'mapped'|'missing'|'declined'|'error')=>{
  const labels={
   checking:locale==='he'?'בודקים את המקור…':'Checking shared source…',
   exact:locale==='he'?'המקור המדויק זמין':'Exact source available',
   mapped:locale==='he'?'מהדורה עם מיפוי מאומת זמינה':'Mapped edition available',
   missing:locale==='he'?'המקור אינו זמין מקומית':'Source not available locally',
   declined:locale==='he'?'זמינות המקור לא שותפה':'Availability not shared',
   error:locale==='he'?'בדיקת המקור אינה זמינה':'Check unavailable',
  };return labels[status];
 };
 async function checkAvailability(identity:string){
  const bridge=capabilityRef.current,ticket=availabilityGeneration.current;if(!bridge)return;
  setAvailability(previous=>({...previous,[identity]:'checking'}));
  try{const response=await bridge.requestAvailability(identity);if(alive.current&&ticket===availabilityGeneration.current&&capabilityRef.current===bridge)setAvailability(previous=>({...previous,[identity]:response.status}));}
  catch{if(alive.current&&ticket===availabilityGeneration.current&&capabilityRef.current===bridge)setAvailability(previous=>({...previous,[identity]:'error'}));}
 }
 const active=shares.find(s=>s.id===activeID),anchor=sync?.visibleAnchor&&active&&sync.visibleAnchor.contentHash===active.anchor.contentHash&&sync.visibleAnchor.bookID===active.anchor.bookID?sync.visibleAnchor:active?.anchor;
 const self=members.find(m=>m.identity===session.identity),moderator=self?.role==='host'||self?.role==='cohost',isPresenter=state?.presenterIdentity===session.identity;
 function updateSync(next:StudySyncState,navigate=false){syncRef.current=next;setSync(next);if(navigate)setReaderNavigationRevision(previous=>previous+1);}
 const open=useCallback(async(id:string,value?:StudyAnchorV2,remote=false)=>{
  const ticket=++sourceOpenGeneration.current,current=()=>alive.current&&ticket===sourceOpenGeneration.current;
  let found=shares.find(source=>source.id===id);
  if(!found){try{const result=await request<{shares:Share[]}>(roomPath(session.roomID,'shares'),session.sessionToken);if(!current())return;setShares(result.shares);found=result.shares.find(source=>source.id===id);}catch(err){if(current())setError(safeMessage(err,locale));return;}}
  if(!current())return;
  if(!found){setError(tr(locale,'noSource'));return;}
  if(value&&(value.contentHash!==found.anchor.contentHash||value.bookID!==found.anchor.bookID||value.editionID!==found.anchor.editionID||value.contentEngineID!==found.anchor.contentEngineID)){setError(tr(locale,'noSource'));return;}
  setActiveID(id);setTabs(previous=>previous.includes(id)?previous:[...previous,id]);if(syncRef.current&&!remote)updateSync(setPrivateAnchor(syncRef.current,value??found.anchor),true);
 },[shares,session.roomID,session.sessionToken,locale]);
 useEffect(()=>{alive.current=true;return()=>{alive.current=false;latestGeneration.current++;sourceOpenGeneration.current++;cache.clear();};},[cache]);
 const refresh=useCallback(async(signal?:AbortSignal)=>{
  const ticket=++refreshTicket.current;
  const [newState,people,sources]=await Promise.all([request<RoomState>(roomPath(session.roomID,'state'),session.sessionToken,undefined,undefined,signal),request<{members:Member[]}>(roomPath(session.roomID,'members'),session.sessionToken,undefined,undefined,signal),request<{shares:Share[]}>(roomPath(session.roomID,'shares'),session.sessionToken,undefined,undefined,signal)]);
  if(signal?.aborted||!alive.current||ticket!==refreshTicket.current)return;
  if(syncRef.current&&BigInt(newState.presenterEpoch)<BigInt(syncRef.current.presenterEpoch))return;
  if(sourceIDs.current.some(id=>!sources.shares.some(source=>source.id===id)))cache.clear();
  sourceIDs.current=sources.shares.map(source=>source.id);
  if(newState.ended||['removed','left'].includes(newState.self?.admission??'')){cache.clear();void onLeave();return;}
  stateRef.current=newState;setState(newState);setMembers(people.members);setShares(sources.shares);
  setTabs(previous=>previous.filter(id=>sources.shares.some(s=>s.id===id)));
  setActiveID(previous=>previous&&sources.shares.some(s=>s.id===previous)?previous:null);
  let current=syncRef.current,navigate=false;
  if(!current)current=createStudySyncState({roomID:session.roomID,localIdentity:session.identity,presenterID:newState.presenterIdentity,presenterEpoch:newState.presenterEpoch,following:false});
  else current=applyPresenterGrant(current,{roomID:session.roomID,presenterID:newState.presenterIdentity,presenterEpoch:newState.presenterEpoch});
  if(newState.study){
   sharedID.current=newState.study.shareID;
   const result=newState.study.event.presenterID===session.identity?recordLocalStudyAcknowledgement(current,newState.study.event):applyStudyEvent(current,newState.study.event,newState.study.event.presenterID);
   current=result.state;navigate=result.applied;if(result.applied){setActiveID(newState.study.shareID);setTabs(previous=>previous.includes(newState.study!.shareID)?previous:[...previous,newState.study!.shareID]);}
  }else{
   const previousSharedID=sharedID.current;sharedID.current=null;
   if(current.following&&previousSharedID)setActiveID(previous=>previous===previousSharedID?null:previous);
   current=clearSharedAnchor(current);
  }
  updateSync(current,navigate);
 },[session.roomID,session.sessionToken,session.identity,cache,onLeave]);
 useEffect(()=>{const controller=new AbortController();let running=false;const poll=async()=>{if(running)return;running=true;try{await refresh(controller.signal);}catch(err){if(!controller.signal.aborted){setError(safeMessage(err,locale));if(isTerminalSessionError(err)){cache.clear();void onLeave();}}}finally{running=false;}};void poll();const timer=setInterval(poll,2500);return()=>{controller.abort();clearInterval(timer);};},[refresh,locale]);
 useEffect(()=>{
  const receive=(payload:Uint8Array,participant?:RemoteParticipant,_kind?:unknown,topic?:string)=>{
   if(topic===STUDY_TOPIC&&participant){
    const event=decodeStudyEvent(payload);
    if(!event.ok||event.value.roomID!==session.roomID||event.value.presenterID!==participant.identity)return;
    // RTC is an invalidation hint only. Presenter epochs and snapshots are
    // accepted exclusively from the authenticated canonical server response.
    if(Date.now()-rtcRefreshAt.current>=200){rtcRefreshAt.current=Date.now();void refresh().catch(err=>{if(alive.current)setError(safeMessage(err,locale));});}
   }
   if(topic==='itorah.meetings.presence.v1'&&participant&&payload.byteLength<1024){try{const data=JSON.parse(new TextDecoder().decode(payload));if(data.kind==='hand'&&typeof data.active==='boolean')setHands(previous=>({...previous,[participant.identity]:data.active}));if(data.kind==='reaction'&&['👍','❤️','💡','👏','🙏'].includes(data.emoji)){const id=crypto.randomUUID();setReactions(previous=>[...previous.slice(-4),{id,text:data.emoji,name:participant.name||t('participant')}]);setTimeout(()=>setReactions(previous=>previous.filter(r=>r.id!==id)),4500);}}catch{}}
  };
  room.on(RoomEvent.DataReceived,receive);const reconnected=()=>{void request<SessionView>('session',session.sessionToken).then(current=>{if(current.room.ended||current.member.admission!=='admitted'){cache.clear();void onLeave();return;}return refresh();}).catch(err=>{if(alive.current){setError(safeMessage(err,locale));if(isTerminalSessionError(err)){cache.clear();void onLeave();}}});};room.on(RoomEvent.Reconnected,reconnected);
  return()=>{room.off(RoomEvent.DataReceived,receive);room.off(RoomEvent.Reconnected,reconnected);};
 },[room,session.roomID,session.sessionToken,locale,refresh,cache,onLeave]);
 function follow(value:boolean){if(!syncRef.current)return;const next=setFollowing(syncRef.current,value);updateSync(next,value);if(value&&sharedID.current){setActiveID(sharedID.current);setTabs(previous=>previous.includes(sharedID.current!)?previous:[...previous,sharedID.current!]);}}
 function changeAnchor(value:StudyAnchorV2){if(!syncRef.current)return;updateSync(setPrivateAnchor(syncRef.current,value));if(isPresenter&&active&&sharedID.current===active.id&&!active.recipientIdentity)publish(active,value);}
 function publish(source:Share,value:StudyAnchorV2){
  const parsed=parseStudyAnchor(value);if(!parsed.ok||source.recipientIdentity)return;const generation=latestGeneration.current;
  publishQueue.current=publishQueue.current.catch(()=>{}).then(async()=>{const current=stateRef.current;if(!alive.current||generation!==latestGeneration.current||!current||current.presenterIdentity!==session.identity)return;
   const sequence=(BigInt(syncRef.current?.lastSequence??current.studySequence)+1n).toString();
   const event:StudyEventV2={protocolVersion:2,eventID:crypto.randomUUID(),roomID:session.roomID,presenterID:session.identity,presenterEpoch:current.presenterEpoch,sequence,kind:'anchor',anchor:parsed.value};
   try{await request(roomPath(session.roomID,'study'),session.sessionToken,{event,shareID:source.id});if(!alive.current)return;if(syncRef.current){const result=recordLocalStudyAcknowledgement(syncRef.current,event);updateSync(result.state,result.applied);}sharedID.current=source.id;await room.localParticipant.publishData(new TextEncoder().encode(encodeStudyEvent(event)),{reliable:true,topic:STUDY_TOPIC});}catch(err){if(alive.current)setError(safeMessage(err,locale));}
  });
 }
 async function action(suffix:string,body:unknown={}){try{await request(roomPath(session.roomID,suffix),session.sessionToken,body);setError('');await refresh();}catch(err){setError(safeMessage(err,locale));}}
 async function newInvite(){try{const result=await request<{inviteCode:string}>(roomPath(session.roomID,'invites'),session.sessionToken,{expiresIn:600});setInvite(result.inviteCode);setCopied(false);setInviteOpen(true);}catch(err){setError(safeMessage(err,locale));}}
 async function presence(kind:'hand'|'reaction',value:boolean|string){if(kind==='hand'){setHand(Boolean(value));setHands(previous=>({...previous,[session.identity]:Boolean(value)}));}await room.localParticipant.publishData(new TextEncoder().encode(JSON.stringify(kind==='hand'?{kind,active:value}:{kind,emoji:value})),{reliable:kind==='hand',topic:'itorah.meetings.presence.v1'}).catch(err=>setError(safeMessage(err,locale)));}
 const [sceneOpen,setSceneOpen]=useState(false);
 const [boardOpen,setBoardOpen]=useState(false);
 const visibleTracks=layout==='speaker'?[...tracks].sort((a,b)=>Number(b.participant.isSpeaking)-Number(a.participant.isSpeaking)).slice(0,1):tracks;
 const videoStrip=<section className={'video-strip dock-'+dock} aria-label={t('people')}>{visibleTracks.map(track=><div className="video-card" key={track.participant.identity+track.source}><StudyParticipantTile track={track} displayName={members.find(member=>member.identity===track.participant.identity)?.displayName} locale={locale}/>{hands[track.participant.identity]&&<span className="hand-indicator"><Hand size={15}/></span>}</div>)}</section>;
 return <div ref={roomRoot} className={'room-shell '+(expanded?'reader-expanded':'')} data-lk-theme="default">
  <KeyboardShortcuts/><RoomAudioRenderer/><StartAudio label={locale==='he'?'הפעלת שמע השיחה':'Start meeting audio'}/>
  <header className="room-header"><a className="brand compact" href="#" onClick={e=>e.preventDefault()}><span className="brand-mark"><BookOpen size={21}/></span><span dir="ltr"><b>iTorah</b><span>Meetings</span></span></a><div className="room-title"><h1>{state?.title??t('study')}</h1><span className={'connection '+(connection===ConnectionState.Connected?'online':'')}><span/>{connection===ConnectionState.Connected?t('connected'):t('reconnecting')}</span></div><div className="room-header-actions"><div className="view-tabs"><button aria-pressed={layout==='study'} className={layout==='study'?'selected':''} onClick={()=>setLayout('study')}><BookOpen size={16}/><span>{t('study')}</span></button><button aria-pressed={layout==='gallery'} className={layout==='gallery'?'selected':''} onClick={()=>setLayout('gallery')}><LayoutGrid size={16}/><span>{t('gallery')}</span></button><button aria-pressed={layout==='speaker'} className={layout==='speaker'?'selected':''} onClick={()=>setLayout('speaker')}><Video size={16}/><span>{t('speaker')}</span></button></div>{moderator&&<button className="button secondary small" onClick={()=>void newInvite()}><Plus size={16}/><span>{t('invite')}</span></button>}<button className="icon-button" aria-label={t('settings')} title={t('settings')} onClick={()=>setSettings(true)}><Settings size={19}/></button></div></header>
  {error&&<div className="room-notice" role="alert"><span>{error}</span><button onClick={()=>setError('')} className="icon-button" aria-label={t('close')}><X size={16}/></button></div>}
  {connection!==ConnectionState.Connected&&<div className="connection-notice" role="status">{t('reconnecting')}{connection===ConnectionState.Disconnected&&<button className="text-button" onClick={()=>void onReconnect()}>{t('retry')}</button>}</div>}
  <main className={'room-workspace layout-'+layout+' '+(panel?'has-panel':'')} style={{'--panel-width':panelWidth+'px'} as React.CSSProperties}>
   <nav className="rail" aria-label={t('settings')}>{([[BookOpen,'sources'],[MessageCircle,'chat'],[Users,'people']] as const).map(([Icon,key])=><button key={key} ref={node=>{panelButtons.current[key]=node;}} aria-expanded={panel===key&&!expanded} aria-controls={'room-panel-'+key} className={panel===key?'selected':''} aria-pressed={panel===key} title={t(key)} onClick={()=>setPanel(panel===key?null:key)}><Icon size={21}/><span>{t(key)}</span>{key==='people'&&<small>{members.filter(m=>m.admission==='admitted').length}</small>}</button>)}<button ref={shareButton} title={t('share')} onClick={()=>{setShareRecipient(undefined);setShareDialog(true);}}><Plus size={21}/><span>{t('share')}</span></button></nav>
   <section className={'study-stage videos-'+dock}>
    {layout!=='study'&&<div className="gallery-stage">{videoStrip}</div>}
     {layout==='study'&&showVideo&&!expanded&&videoStrip}
     <div className="reading-workspace" style={layout!=='study'?{display:'none'}:undefined}>
      <div className="study-status"><button className="button small" aria-pressed={boardOpen} onClick={()=>{setSceneOpen(false);setBoardOpen(v=>!v)}}>{locale==='he'?'לוח':'Board'}</button><button className="button small" aria-pressed={sceneOpen} onClick={()=>{setBoardOpen(false);setSceneOpen(v=>!v)}}>3D</button><div className="tabs" role="tablist" aria-label={t('sources')}>{tabs.map(id=>{const source=shares.find(s=>s.id===id);if(!source)return null;return <div className={'source-tab '+(activeID===id?'selected':'')} key={id}><button role="tab" aria-selected={activeID===id} onClick={()=>open(id)}>{source.title}</button><button className="tab-close" aria-label={t('close')+' '+source.title} onClick={()=>{setTabs(tabs.filter(tab=>tab!==id));if(activeID===id){const next=tabs.find(tab=>tab!==id);if(next)open(next);else setActiveID(null);}}}><X size={12}/></button></div>;})}</div><div className="study-actions">{state?.study&&<button className={'follow-button '+(sync?.following?'selected':'')} onClick={()=>follow(!sync?.following)}><Link size={14}/>{sync?.following?t('unfollow'):t('follow')}</button>}{active&&isPresenter&&!active.recipientIdentity&&<button className="text-button" onClick={()=>publish(active,anchor??active.anchor)}>{t('present')}</button>}<button className="icon-button" aria-label={t('fullscreen')} title={t('fullscreen')} onClick={()=>setExpanded(!expanded)}>{expanded?<Minimize2 size={17}/>:<Maximize2 size={17}/>}</button></div></div>
      <RoomBoard visible={boardOpen&&layout==='study'} room={room} key={JSON.stringify([session.roomID,session.identity])} session={session} dark={dark} he={locale==='he'}/>
      <RoomScene visible={sceneOpen&&layout==='study'} session={session} room={room} presenter={state?.presenterIdentity||session.hostIdentity} he={locale==='he'} dark={dark} key={'3d'+JSON.stringify([session.roomID,session.identity])}/>
      {sceneOpen||boardOpen||layout!=='study'?null:active&&anchor?<SourceReader key={active.id} share={active} anchor={anchor} navigationRevision={readerNavigationRevision} session={session} locale={locale} cache={cache} onAnchor={changeAnchor} onPDFPages={recordPDFCoverage}/>:<div className="empty-reader"><div className="empty-book"><BookOpen size={54} strokeWidth={1.15}/></div><p className="eyebrow">{t('readerFirst')}</p><h2>{t('emptySource')}</h2><p>{t('emptySourceHint')}</p><button className="button primary" onClick={()=>{setShareRecipient(undefined);setShareDialog(true);}}><Plus size={18}/>{t('share')}</button>{shares.length>0&&<button className="text-button" onClick={()=>setPanel('sources')}>{t('sharedFiles')} ({shares.length})</button>}</div>}
     </div>
   </section>
   {panel&&!expanded&&<aside className="side-panel" id={'room-panel-'+panel} aria-labelledby={'room-panel-title-'+panel} onKeyDown={event=>{if(event.key==='Escape'&&!event.defaultPrevented&&!event.nativeEvent.isComposing){event.preventDefault();event.stopPropagation();closePanel();}}}><header><h2 id={'room-panel-title-'+panel}>{t(panel)}</h2><button className="icon-button" aria-label={t('close')} onClick={closePanel}><X size={18}/></button></header>
    {panel==='chat'?<ChatPanel session={session} locale={locale} members={members} shares={shares} currentShare={active} currentAnchor={anchor} onOpen={open} onShare={recipient=>{setShareRecipient(recipient);setShareDialog(true);}}/>:panel==='sources'?<div className="sources-list"><button className="button secondary wide" onClick={()=>{setShareRecipient(undefined);setShareDialog(true);}}><Plus size={17}/>{t('share')}</button>{!shares.length&&<div className="panel-empty"><BookOpen size={35}/><p>{t('nothingShared')}</p></div>}{shares.map(share=><article key={share.id}><button className="source-list-item" onClick={()=>{open(share.id);setLayout('study');}}><span className="source-icon">{share.anchor.contentType==='pdf'?<FileText size={20}/>:<BookOpen size={20}/>}</span><span><strong dir="auto">{share.title}</strong><small>{share.anchor.contentType.toUpperCase()} · {share.rights.license}</small></span></button>{(share.ownerIdentity===session.identity||moderator)&&<button className="icon-button" aria-label={t('delete')+' '+share.title} onClick={()=>void request(roomPath(session.roomID,'shares/'+share.id),session.sessionToken,undefined,'DELETE').then(()=>{cache.clear();void refresh();}).catch(err=>setError(safeMessage(err,locale)))}><Trash2 size={15}/></button>}</article>)}</div>:<div className="people-list">{members.filter(m=>m.admission==='waiting'||m.admission==='admitted').map(member=><article key={member.identity}><div className="person-main"><span className="avatar">{member.displayName.slice(0,1)}</span><div><strong dir="auto">{member.displayName}{member.identity===session.identity?' ('+t('you')+')':''}</strong><small>{member.admission==='waiting'?t('waitingPeople'):state?.presenterIdentity===member.identity?t('presenter'):t(member.role)}</small></div>{hands[member.identity]&&<Hand size={16}/>}</div>{moderator&&member.identity!==session.identity&&<div className="person-actions">{member.admission==='waiting'?<button className="button primary small" onClick={()=>void action('members/'+encodeURIComponent(member.identity)+'/admit')}>{t('admit')}</button>:<><button className="text-button" onClick={()=>void action('presenter',{identity:member.identity,expectedEpoch:state?.presenterEpoch})}>{t('makePresenter')}</button>{self?.role==='host'&&member.role!=='host'&&<button className="text-button" onClick={()=>void action('members/'+encodeURIComponent(member.identity)+'/role',{role:member.role==='cohost'?'participant':'cohost'})}>{member.role==='cohost'?t('makeParticipant'):t('makeCohost')}</button>}</>}<button className="text-button danger-text" onClick={()=>void action('members/'+encodeURIComponent(member.identity)+'/remove')}>{t('removePerson')}</button></div>}{isPresenter&&member.identity!==session.identity&&member.admission==='admitted'&&state?.study&&<div className="source-availability-check"><button className="text-button" data-testid="check-source-availability" disabled={!capabilityReady||availability[member.identity]==='checking'||!room.remoteParticipants.has(member.identity)} onClick={()=>void checkAvailability(member.identity)}>{locale==='he'?'בדיקת המקור המשותף':'Check shared source'}</button>{availability[member.identity]&&<span role="status" {...(availability[member.identity]!=='checking'?{'data-testid':'source-availability-result','data-status':availability[member.identity]}:{})}>{availabilityLabel(availability[member.identity])}</span>}</div>}</article>)}</div>}
   </aside>}
  </main>
  <footer className="call-controls"><div className="call-controls-start"><button className={'control '+(hand?'selected':'')} onClick={()=>void presence('hand',!hand)}><Hand size={20}/><span>{hand?t('lowerHand'):t('raiseHand')}</span></button><details className="reaction-menu"><summary className="control"><Smile size={20}/><span>{t('reaction')}</span></summary><div>{['👍','❤️','💡','👏','🙏'].map(emoji=><button key={emoji} onClick={()=>void presence('reaction',emoji)}>{emoji}</button>)}</div></details></div><div className="media-controls"><div className="media-combo"><TrackToggle source={Track.Source.Microphone} showIcon={false} onDeviceError={()=>setError(locale==='he'?'המיקרופון אינו זמין. בדקו הרשאות והתקן.':'Microphone unavailable. Check permissions and device.')}>{local.isMicrophoneEnabled?<Mic size={20}/>:<MicOff size={20}/>}<span>{t('mic')}</span></TrackToggle><MediaDeviceMenu kind="audioinput" requestPermissions={false} aria-label={t('audioDevice')}><ChevronDown size={13}/></MediaDeviceMenu></div><div className="media-combo"><TrackToggle source={Track.Source.Camera} showIcon={false} onDeviceError={()=>setError(locale==='he'?'המצלמה אינה זמינה. בדקו הרשאות והתקן.':'Camera unavailable. Check permissions and device.')}>{local.isCameraEnabled?<Video size={20}/>:<VideoOff size={20}/>}<span>{t('camera')}</span></TrackToggle><MediaDeviceMenu kind="videoinput" requestPermissions={false} aria-label={t('videoDevice')}><ChevronDown size={13}/></MediaDeviceMenu></div><button className="control share-control" onClick={()=>{setShareRecipient(undefined);setShareDialog(true);}}><BookOpen size={21}/><span>{t('share')}</span></button></div><div className="call-controls-end">{self?.role==='host'&&<button className="end-room" onClick={()=>{if(window.confirm(t('endConfirm')))void request(roomPath(session.roomID,'end'),session.sessionToken,{}).then(()=>onLeave()).catch(err=>setError(safeMessage(err,locale)));}}>{t('end')}</button>}<button className="leave-button" onClick={()=>void onLeave()}><Phone size={19}/><span>{t('leave')}</span></button></div></footer>
  <div className="live-reactions" aria-live="polite">{reactions.map(reaction=><span key={reaction.id}>{reaction.text}<small>{reaction.name}</small></span>)}</div>
  {shareDialog&&<ShareDialog session={session} locale={locale} cache={cache} recipientIdentity={shareRecipient} onRestoreFocus={restoreShareFocus} onClose={()=>{setShareDialog(false);setShareRecipient(undefined);}} onShared={share=>{setShares(previous=>[...previous.filter(s=>s.id!==share.id),share]);setTabs(previous=>[...previous.filter(id=>id!==share.id),share.id]);setActiveID(share.id);if(syncRef.current)updateSync(setPrivateAnchor(syncRef.current,share.anchor),true);if(isPresenter&&!share.recipientIdentity&&!shareRecipient)publish(share,share.anchor);void refresh().catch(()=>{});}}/>}
  <ModalOverlay isOpen={settings} onOpenChange={setSettings} isDismissable className="modal-overlay"><Modal className="modal settings-modal"><Dialog><div className="modal-heading"><Heading slot="title">{t('settings')}</Heading><button className="icon-button" aria-label={t('close')} onClick={()=>setSettings(false)}><X size={20}/></button></div><div className="settings-grid"><label>{t('audioDevice')}<MediaDeviceMenu kind="audioinput" requestPermissions={false}>{t('audioDevice')}<ChevronDown size={14}/></MediaDeviceMenu></label><label>{t('videoDevice')}<MediaDeviceMenu kind="videoinput" requestPermissions={false}>{t('videoDevice')}<ChevronDown size={14}/></MediaDeviceMenu></label><label>{t('speakerDevice')}<MediaDeviceMenu kind="audiooutput" requestPermissions={false}>{t('speakerDevice')}<ChevronDown size={14}/></MediaDeviceMenu></label><p className="muted">{t('speakerSupport')}</p><label>{t('dock')}<select value={dock} onChange={e=>setDock(e.target.value as typeof dock)}>{(['side','top','bottom','floating'] as const).map(value=><option key={value} value={value}>{t(value)}</option>)}</select></label><label>{locale==='he'?'רוחב חלונית הצד':'Side panel width'}<input type="range" min={270} max={480} step={10} value={panelWidth} onChange={e=>setPanelWidth(Number(e.target.value))}/><output>{panelWidth} px</output></label><label className="check-row"><input type="checkbox" data-testid="source-availability-consent" checked={capabilityConsent} onChange={e=>{capabilityConsentRef.current=e.target.checked;setCapabilityConsent(e.target.checked);}}/><span>{locale==='he'?'לאפשר למציג לבדוק את זמינות המקור המשותף':'Allow the presenter to check this shared source'}</span></label><p className="muted">{locale==='he'?'הבדיקה מתייחסת רק למקור שנבחר לשיתוף. רשימות ספרים וקבצים פרטיים אינן נשלחות. ההרשאה תקפה לשיחה הנוכחית.':'Only the selected shared source is checked. Private book and file lists are never sent. This choice applies to this session.'}</p><label className="check-row"><input type="checkbox" checked={showVideo} onChange={e=>setShowVideo(e.target.checked)}/>{t('showVideo')}</label><label className="check-row"><input type="checkbox" checked={dark} onChange={e=>setDark(e.target.checked)}/>{t('dark')}</label><label>Language / שפה<select value={locale} onChange={e=>setLocale(e.target.value as Locale)}><option value="he">עברית</option><option value="en">English</option></select></label><button className="button secondary" onClick={()=>cache.clear()}>{t('clearCache')}</button><p className="muted">{t('shortcuts')}</p></div></Dialog></Modal></ModalOverlay>
  <ModalOverlay isOpen={inviteOpen} onOpenChange={setInviteOpen} isDismissable className="modal-overlay"><Modal className="modal invite-modal"><Dialog><div className="modal-heading"><Heading slot="title">{t('invite')}</Heading><button className="icon-button" aria-label={t('close')} onClick={()=>setInviteOpen(false)}><X size={20}/></button></div><div className="invite-art"><Link size={34}/></div><p>{t('inviteHint')}</p><button className="button primary wide" disabled={!invite} onClick={()=>{if(invite)void navigator.clipboard.writeText(invitationURL(invite)).then(()=>setCopied(true)).catch(()=>setError(locale==='he'?'ההעתקה לא הושלמה. בדקו הרשאת לוח.':'Copy failed. Check clipboard permission.'));}}>{copied?<Check size={18}/>:<Copy size={18}/>} {copied?t('copied'):t('copyLink')}</button><button className="text-button" onClick={()=>void newInvite()}>{t('newInvite')}</button></Dialog></Modal></ModalOverlay>
 </div>;
}
