'use client';
import React,{useEffect,useRef,useState} from 'react';
import {Check,Copy,UserPlus,X} from 'lucide-react';
import {type Member,type Session,request,roomPath,safeMessage} from '@itorah/web/api';
import {meetingURL,showMeetingCode} from '@itorah/web/meetingCode';
import {tr} from '../../../packages/design-system/i18n';

const POLL_MS=2000;

/** Host and co-host tools that the original Plug-N-Meet room does not have:
 * the meeting's code and link, and letting in guests who wait for approval. */
export default function RoomInvite({session,he,onError}:{session:Session;he:boolean;onError:(message:string)=>void}){
  const locale=he?'he':'en';
  const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
  const [members,setMembers]=useState<Member[]>([]);
  const [open,setOpen]=useState(false);
  const [code,setCode]=useState('');
  const [copied,setCopied]=useState(false);
  const [replacing,setReplacing]=useState(false);
  const [busy,setBusy]=useState(false);
  const greeted=useRef(false);
  const report=useRef(onError);
  report.current=onError;
  const {roomID,identity,sessionToken}=session;
  useEffect(()=>{
    const controller=new AbortController();
    let timer:ReturnType<typeof setTimeout>;
    const poll=async()=>{
      try{
        const result=await request<{members:Member[]}>(roomPath(roomID,'members'),sessionToken,undefined,undefined,controller.signal);
        if(controller.signal.aborted)return;
        setMembers(result.members);
        // A host who is alone has somebody to invite. Show the code without being asked, once.
        if(!greeted.current){
          greeted.current=true;
          if(result.members.length===1 && result.members[0].role==='host')void show();
        }
      }catch{/* The study frame's own poll reports lost access. */}
      if(!controller.signal.aborted)timer=setTimeout(poll,POLL_MS);
    };
    void poll();
    return ()=>{controller.abort();clearTimeout(timer);};
  },[roomID,sessionToken]);
  const role=members.find(m=>m.identity===identity)?.role;
  if(role!=='host' && role!=='cohost')return null;
  const waiting=members.filter(m=>m.admission==='waiting');
  const link=code&&meetingURL(location.origin,code);
  async function show(replace=false){
    setBusy(true);setCopied(false);setReplacing(false);
    try{
      const result=await request<{meetingCode:string}>(roomPath(roomID,'code'),sessionToken,replace?{}:undefined);
      setCode(result.meetingCode);setOpen(true);
    }catch(e){report.current(safeMessage(e,locale));}
    finally{setBusy(false);}
  }
  async function copy(){
    // Without clipboard permission the link stays visible for manual copying.
    try{await navigator.clipboard.writeText(link);setCopied(true);}catch{report.current(t('clipboardError'));}
  }
  async function decide(member:Member,action:'admit'|'remove'){
    try{
      await request(roomPath(roomID,'members/'+encodeURIComponent(member.identity)+'/'+action),sessionToken,{});
      setMembers(previous=>previous.filter(m=>m.identity!==member.identity || m.admission!=='waiting'));
    }catch(e){report.current(safeMessage(e,locale));}
  }
  return <>
    <button type="button" className="button small" data-testid="room-invite" aria-expanded={open} disabled={busy} onClick={()=>open?setOpen(false):void show()}><UserPlus size={15}/>{t('invite')}</button>
    {open && <div className="invite-strip" role="status">
      <span>{t('codeForGuests')} <b className="meeting-code" dir="ltr">{showMeetingCode(code)}</b></span>
      <input readOnly dir="ltr" aria-label={t('inviteCopyManually')} value={link} onFocus={e=>e.target.select()}/>
      <button type="button" className="button primary small" onClick={()=>void copy()}>{copied?<Check size={15}/>:<Copy size={15}/>}{copied?t('copied'):t('copyMeetingLink')}</button>
      {replacing?<><small>{t('replaceCodeConfirm')}</small><button type="button" className="button small" disabled={busy} onClick={()=>void show(true)}>{t('replaceCode')}</button><button type="button" className="text-button" onClick={()=>setReplacing(false)}>{t('cancel')}</button></>:
        <button type="button" className="text-button" onClick={()=>setReplacing(true)}>{t('replaceCode')}</button>}
      <button type="button" className="icon-button" aria-label={t('close')} onClick={()=>setOpen(false)}><X size={15}/></button>
    </div>}
    {waiting.map(member=><div className="invite-strip waiting" role="alert" key={member.identity}>
      <span><b dir="auto">{member.displayName}</b> {t('wantsToJoin')}</span>
      <button type="button" className="button primary small" data-testid="admit" onClick={()=>void decide(member,'admit')}>{t('admit')}</button>
      <button type="button" className="button small" onClick={()=>void decide(member,'remove')}>{t('declineEntry')}</button>
    </div>)}
  </>;
}
