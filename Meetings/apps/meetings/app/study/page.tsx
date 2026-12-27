'use client';
import React, {useEffect,useRef,useState,useMemo} from 'react';
import {chatSource,matchesChatReceipt} from '@itorah/web/chatSource';
import {type Member,type Message,type Session,type SessionView,type RoomState,type Share,request,roomPath,isTerminalSessionError,safeMessage} from '@itorah/web/api';
import {frameToken,admittedSession} from '@itorah/web/studyFrame';
import {type StudyAnchorV2,type StudyEventV2,type StudySyncState,createStudySyncState,applyPresenterGrant,
  applyStudyEvent,setFollowing,setPrivateAnchor,clearSharedAnchor,sameSource,parseStudyAnchor} from '@itorah/core';
import {recordLocalStudyAcknowledgement} from '@itorah/web/studyNavigation';
import {SharedContentMemoryCache} from '@itorah/content';
import RoomBoard from '../../components/board/RoomBoard';
import RoomScene from '../../components/viz/RoomScene';
import SourceReader from '../../components/SourceReader';
import RoomInvite from '../../components/RoomInvite';
import LibraryPicker from '../../components/LibraryPicker';
import MyCard from '../../components/MyCard';
import ShareDialog from '../../components/ShareDialog';

export default function StudyFrame(){
  const [session,setSession]=useState<Session>();
  const [failed,setFailed]=useState(false);
  const [he,setHe]=useState(true);
  useEffect(()=>{
    const params=new URLSearchParams(location.search);
    const roomID=params.get('room')??'';
    setHe(params.get('lang')!=='en');
    if(window.parent===window || !roomID){setFailed(true);return;}
    const controller=new AbortController();
    const receive=async(event:MessageEvent)=>{
      const token=frameToken(event,window.parent,location.origin,roomID);
      if(!token)return;
      window.removeEventListener('message',receive);
      try{
        const view=await request<SessionView>('session',token,undefined,undefined,controller.signal);
        const current=admittedSession(view,roomID,token);
        if(!controller.signal.aborted){setFailed(!current);setSession(current);}
      }catch{if(!controller.signal.aborted)setFailed(true);}
    };
    window.addEventListener('message',receive);
    window.parent.postMessage({type:'itorah.study.ready',roomID},location.origin);
    const timeout=setTimeout(()=>setFailed(true),15000);
    return ()=>{clearTimeout(timeout);controller.abort();window.removeEventListener('message',receive);};
  },[]);
  return session?<Study session={session} he={he} revoke={()=>{setSession(undefined);setFailed(true);}}/>:
    <div role="status">{failed?(he?'אין גישה לחדר':'Room unavailable'):(he?'מתחבר…':'Connecting…')}</div>;
}

function Study({session,he,revoke}:{session:Session;he:boolean;revoke:()=>void}){
  const {roomID,identity,sessionToken}=session;
  const locale=he?'he':'en';
  const [mode,setMode]=useState<'reader'|'board'|'scene'>('reader');
  const [shares,setShares]=useState<Share[]>([]);
  const [activeID,setActiveID]=useState('');
  const [sharing,setSharing]=useState(false);
  const [library,setLibrary]=useState(false);
  const [attachment,setAttachment]=useState<{file:File;recipientIdentity?:string;audience:string}>();
  useEffect(()=>{
    if(sharing)return;
    const controller=new AbortController();
    let preparing=false;
    const prepare=async(event:MessageEvent)=>{
      if(event.source!==window.parent || event.origin!==location.origin ||
          event.data?.type!=='itorah.study.attachment' || event.data.roomID!==roomID || preparing)return;
      const {file,recipientIdentity}=event.data;
      const direct=Object.hasOwn(event.data,'recipientIdentity');
      if(!(file instanceof File) || !file.name || !file.size || file.size>20*1024*1024 ||
        !['application/pdf','image/png','image/jpeg','image/webp','text/plain'].includes(file.type) ||
        (direct && (typeof recipientIdentity!=='string'||!recipientIdentity.trim()||recipientIdentity===identity))){
        setError(he?'קובץ או נמען לא תקינים':'Invalid file or recipient');return;
      }
      preparing=true;
      try{
        const view=await request<SessionView>('session',sessionToken,undefined,undefined,controller.signal);
        if(!admittedSession(view,roomID,sessionToken) || view.member.identity!==identity)throw new Error('session');
        let audience=he?'כל החדר':'Everyone';
        if(direct){
          const {members}=await request<{members:Member[]}>(roomPath(roomID,'members'),sessionToken,undefined,undefined,controller.signal);
          const peer=members.find(m=>m.identity===recipientIdentity&&m.admission==='admitted');
          if(!peer)throw new Error('recipient');
          audience=(he?'פרטי · ':'Private · ')+peer.displayName+' · '+peer.identity;
        }
        if(!controller.signal.aborted){setAttachment({file,recipientIdentity,audience});setSharing(true);}
      }catch(e){if(!controller.signal.aborted)setError(safeMessage(e,locale));}
      finally{preparing=false;}
    };
    window.addEventListener('message',prepare);
    return ()=>{controller.abort();window.removeEventListener('message',prepare);};
  },[sessionToken,roomID,identity,locale,sharing,he]);
  const [error,setError]=useState('');
  const [revision,navigate]=useState(0);
  const [sync,setSync]=useState<StudySyncState>();
  const cache=useMemo(()=>new SharedContentMemoryCache(24*1024*1024),[]);
  const state=useRef<RoomState>();
  const current=useRef<StudySyncState>();
  const queue=useRef(Promise.resolve());
  const alive=useRef(false);
  function update(next:StudySyncState,jump=false){
    current.current=next;setSync(next);if(jump)navigate(v=>v+1);
  }
  useEffect(()=>{
    alive.current=true;
    const controller=new AbortController();
    let timer:ReturnType<typeof setTimeout>;
    let ids:string[]=[];
    let running=false, pending=false;
    let requested:{id:string;anchor?:StudyAnchorV2}|undefined;
    const unavailable=()=>setError(he?'המקור אינו זמין':'Source unavailable');
    const invalidate=(event:MessageEvent)=>{
      if(event.origin!==location.origin || event.source!==window.parent ||
          event.data?.roomID!==roomID)return;
      if(event.data.type==='itorah.study.open'){
        const id=event.data.shareID;
        if(typeof id!=='string' || !id || id.length>256)return;
        const parsed=event.data.anchor===undefined?undefined:parseStudyAnchor(event.data.anchor);
        if(parsed && !parsed.ok)return unavailable();
        requested={id,anchor:parsed?.value};
      }else if(event.data.type!=='itorah.study.refresh')return;
      if(running){pending=true;return;}
      clearTimeout(timer);timer=setTimeout(poll,100);
    };
    const poll=async()=>{
      running=true;
      try{
        const read=<T,>(path:string)=>request<T>(roomPath(roomID,path),sessionToken,undefined,undefined,controller.signal);
        const [room,result]=await Promise.all([read<RoomState>('state'),read<{shares:Share[]}>('shares')]);
        if(controller.signal.aborted)return;
        if(room.ended || room.roomID!==roomID || (room.self && room.self.admission!=='admitted'))return revoke();
        const available=result.shares.filter(s=>s.expiresAt>Date.now());
        if(ids.some(id=>!available.some(s=>s.id===id)))cache.clear();
        ids=available.map(s=>s.id);
        setShares(available);
        const grant={roomID,presenterID:room.presenterIdentity,presenterEpoch:room.presenterEpoch};
        let next=current.current?applyPresenterGrant(current.current,grant):createStudySyncState({...grant,localIdentity:identity,following:false});
        state.current=room;
        const study=room.study;
        if(study && available.some(s=>s.id===study.shareID && sameSource(s.anchor,study.event.anchor))){
          const result=study.event.presenterID===identity?recordLocalStudyAcknowledgement(next,study.event):
            applyStudyEvent(next,study.event,study.event.presenterID);
          update(result.state,result.applied);
          if(result.applied)setActiveID(study.shareID);
        }else update(clearSharedAnchor(next));
        // Resolve only through the authenticated per-member collection, never a URL from chat.
        if(requested && !pending){
          const target=requested;
          requested=undefined;
          const source=available.find(s=>s.id===target.id);
          const value=target.anchor??source?.anchor;
          if(!source || !value || !sameSource(source.anchor,value) ||
              value.contentType!==source.anchor.contentType || value.fileID!==source.anchor.fileID ||
              (value.contentType==='text' && value.locationID!==source.anchor.locationID &&
                !source.segments?.some(segment=>segment.locationID===value.locationID)))unavailable();
          else if(current.current){
            setError('');setMode('reader');setActiveID(source.id);
            update(setPrivateAnchor(current.current,value),true);
          }
        }
      }catch(e){
        if(controller.signal.aborted)return;
        if(isTerminalSessionError(e))return revoke();
        setError(safeMessage(e,locale));
      }
      running=false;
      if(!controller.signal.aborted)timer=setTimeout(poll,pending?100:1000);
      pending=false;
    };
    window.addEventListener('message',invalidate);
    void poll();
    const expiry=setTimeout(revoke,Math.max(0,session.sessionExpiresAt-Date.now()));
    return ()=>{alive.current=false;window.removeEventListener('message',invalidate);controller.abort();clearTimeout(timer);clearTimeout(expiry);cache.clear();};
  },[session,cache,he]);
  const active=shares.find(s=>s.id===activeID);
  const presenter=state.current?.presenterIdentity===identity;
  function open(source:Share){
    if(!current.current)return;
    setMode('reader');setActiveID(source.id);
    update(setPrivateAnchor(current.current,source.anchor),true);
  }
  function publish(source:Share,anchor:StudyAnchorV2){
    if(source.recipientIdentity || !presenter)return;
    const epoch=state.current?.presenterEpoch;
    queue.current=queue.current.then(async()=>{
      const room=state.current;
      if(!alive.current || !current.current || !room || room.presenterIdentity!==identity || room.presenterEpoch!==epoch)return;
      const sequence=(BigInt(current.current.lastSequence??room.studySequence)+1n).toString();
      const event:StudyEventV2={protocolVersion:2,eventID:crypto.randomUUID(),roomID,presenterID:identity,presenterEpoch:epoch,sequence,kind:'anchor',anchor};
      await request(roomPath(roomID,'study'),sessionToken,{event,shareID:source.id});
      if(alive.current && current.current.presenterEpoch===epoch){
        update(recordLocalStudyAcknowledgement(current.current,event).state);
        window.parent.postMessage({type:'itorah.study.publish',roomID,event},location.origin);
      }
    }).catch(e=>{if(alive.current)setError(safeMessage(e,locale));});
  }
  const anchor=active && sync?.visibleAnchor && sameSource(active.anchor,sync.visibleAnchor)?sync.visibleAnchor:active?.anchor;
  const pendingCards=useRef(new Map<string,NonNullable<ReturnType<typeof chatSource>>>());
  const sending=useRef(false);
  const [cardStatus,setCardStatus]=useState<{id:string;status:'sending'|'sent'|'retry'}>();
  async function sendCard(){
    if(!active || !anchor || sending.current)return;
    const {id}=active;
    const body=pendingCards.current.get(id)??chatSource(active,anchor,identity,crypto.randomUUID());
    if(!body || !chatSource(active,body.source.anchor,identity,body.clientID) ||
        body.recipientIdentity!==(active.recipientIdentity??undefined))return;
    pendingCards.current.set(id,body);
    sending.current=true;setCardStatus({id,status:'sending'});
    try{
      const row=await request<Message>(roomPath(roomID,'chat'),sessionToken,body);
      if(!matchesChatReceipt(row,body,roomID,identity))throw new Error('chat-receipt');
      pendingCards.current.delete(id);
      if(alive.current){setError('');setCardStatus({id,status:'sent'});}
    }catch(e){
      if(alive.current){setError(safeMessage(e,locale));setCardStatus({id,status:'retry'});}
    }finally{sending.current=false;}
  }
  const status=cardStatus?.id===active?.id?cardStatus?.status:undefined;
  const dark=typeof window!=='undefined' && window.matchMedia('(prefers-color-scheme: dark)').matches;
  return <main dir={he?'rtl':'ltr'} lang={locale} className="reading-workspace" style={{height:'100dvh'}}>
    <div className="study-status" style={{flexWrap:'wrap',height:'auto'}}>
      <select aria-label={he?'מקורות':'Sources'} value={active?.id??''} onChange={e=>{const s=shares.find(item=>item.id===e.target.value);if(s)open(s);}}>
        <option value="" disabled>{he?'מקורות':'Sources'}</option>
        {shares.map(s=><option key={s.id} value={s.id}>{s.title}</option>)}
      </select>
      <button className="button small primary" data-testid="library" disabled={!sync} onClick={()=>setLibrary(true)}>{he?'ספרייה':'Library'}</button>
      <button className="button small" disabled={!sync} onClick={()=>setSharing(true)}>{he?'שיתוף מקור':'Share source'}</button>
      {active && anchor && active.rights.canShare && (!active.recipientIdentity || active.ownerIdentity===identity) &&
        <button type="button" className="button small" data-share-chat disabled={cardStatus?.status==='sending'} onClick={()=>void sendCard()}>
          {status==='sending'?'…':status==='retry'?(he?'ניסיון חוזר':'Retry'):
           active.recipientIdentity?(he?'שליחה פרטית':'Send privately'):(he?'שליחה לצ׳אט':'Send to chat')}
        </button>}
      {status==='sent' && <span role="status">{he?'נשלח':'Sent'}</span>}
      {presenter && active && anchor && !active.recipientIdentity && <button className="button small" onClick={()=>publish(active,anchor)}>{he?'הצגה':'Present'}</button>}
      {!presenter && <button className="button small" disabled={!sync?.sharedAnchor} aria-pressed={!!sync?.following} onClick={()=>{
        if(!current.current || !state.current?.study)return;
        const follow=!current.current.following;
        update(setFollowing(current.current,follow),follow);
        if(follow){setMode('reader');setActiveID(state.current.study.shareID);}
      }}>{sync?.following?(he?'קריאה עצמאית':'Independent'):(he?'חזרה למציג':'Return to presenter')}</button>}
      <button className="button small" aria-pressed={mode==='board'} onClick={()=>setMode(mode==='board'?'reader':'board')}>{he?'לוח':'Board'}</button>
      <button className="button small" aria-pressed={mode==='scene'} onClick={()=>setMode(mode==='scene'?'reader':'scene')}>3D</button>
      <RoomInvite session={session} he={he} onError={setError}/>
      <MyCard session={session} he={he} shares={shares} active={active} anchor={anchor} onError={setError}/>
    </div>
    {error && <button role="alert" onClick={()=>setError('')}>{error}</button>}
    <RoomBoard session={session} he={he} dark={dark} visible={mode==='board'}/>
    <RoomScene session={session} he={he} dark={dark} visible={mode==='scene'} presenter={state.current?.presenterIdentity??session.hostIdentity}/>
    {mode==='reader' && active && anchor && <SourceReader key={active.id} share={active} anchor={anchor} navigationRevision={revision}
      session={session} locale={locale} cache={cache} onAnchor={value=>{
        if(current.current)update(setPrivateAnchor(current.current,value));
        if(presenter && state.current?.study?.shareID===active.id)publish(active,value);
      }}/>}
    {library && <LibraryPicker session={session} locale={locale} shares={shares} onClose={()=>setLibrary(false)}
      onChosen={source=>{setShares(old=>[...old.filter(s=>s.id!==source.id),source]);open(source);if(presenter)publish(source,source.anchor);}}/>}
    {sharing && <ShareDialog session={session} locale={locale} cache={cache} initialFile={attachment?.file} audience={attachment?.audience} recipientIdentity={attachment?.recipientIdentity} onClose={()=>{setSharing(false);setAttachment(undefined);}}
      onRestoreFocus={(_,target)=>target instanceof HTMLElement?target:null} onShared={source=>{setShares(old=>[...old.filter(s=>s.id!==source.id),source]);open(source);if(presenter&&!attachment)publish(source,source.anchor);}}/>}
  </main>;
}
