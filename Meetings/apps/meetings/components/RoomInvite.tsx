'use client';
import React,{useEffect,useRef,useState} from 'react';
import {Check,Copy,UserPlus,X} from 'lucide-react';
import {type Member,type Session,request,roomPath,safeMessage,roomInvitationURL} from '@itorah/web/api';
import {tr} from '../../../packages/design-system/i18n';

const POLL_MS=2000;
// Codes are single use and expire after ten minutes, so every copy asks for a new one.
const INVITE_SECONDS=600;

/** Host and co-host tools that the original Plug-N-Meet room does not have:
 * inviting people, and letting in guests who wait for approval. */
export default function RoomInvite({session,he,onError}:{session:Session;he:boolean;onError:(message:string)=>void}){
  const locale=he?'he':'en';
  const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
  const [members,setMembers]=useState<Member[]>([]);
  const [link,setLink]=useState('');
  const [copied,setCopied]=useState(false);
  const [busy,setBusy]=useState(false);
  const known=useRef<number|undefined>(undefined);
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
        // A code works once, so stop showing the link as soon as somebody used it.
        if(known.current!==undefined && result.members.length>known.current)setLink('');
        known.current=result.members.length;
      }catch{/* The study frame's own poll reports lost access. */}
      if(!controller.signal.aborted)timer=setTimeout(poll,POLL_MS);
    };
    void poll();
    return ()=>{controller.abort();clearTimeout(timer);};
  },[roomID,sessionToken]);
  const role=members.find(m=>m.identity===identity)?.role;
  if(role!=='host' && role!=='cohost')return null;
  const waiting=members.filter(m=>m.admission==='waiting');
  async function invite(){
    setBusy(true);setCopied(false);
    try{
      const {inviteCode}=await request<{inviteCode:string}>(roomPath(roomID,'invites'),sessionToken,{expiresIn:INVITE_SECONDS});
      const url=roomInvitationURL(location.origin,inviteCode);
      setLink(url);
      // Without clipboard permission the link stays visible for manual copying.
      try{await navigator.clipboard.writeText(url);setCopied(true);}catch{}
    }catch(e){report.current(safeMessage(e,locale));}
    finally{setBusy(false);}
  }
  async function decide(member:Member,action:'admit'|'remove'){
    try{
      await request(roomPath(roomID,'members/'+encodeURIComponent(member.identity)+'/'+action),sessionToken,{});
      setMembers(previous=>previous.filter(m=>m.identity!==member.identity || m.admission!=='waiting'));
    }catch(e){report.current(safeMessage(e,locale));}
  }
  return <>
    <button type="button" className="button small" data-testid="room-invite" disabled={busy} onClick={()=>void invite()}><UserPlus size={15}/>{t('invite')}</button>
    {link && <div className="invite-strip" role="status">
      <span>{copied?<Check size={15}/>:<Copy size={15}/>}{copied?t('inviteCopied'):t('inviteCopyManually')}</span>
      <input readOnly dir="ltr" aria-label={t('invite')} value={link} onFocus={e=>e.target.select()}/>
      <small>{t('inviteOnce')}</small>
      <button type="button" className="icon-button" aria-label={t('close')} onClick={()=>setLink('')}><X size={15}/></button>
    </div>}
    {waiting.map(member=><div className="invite-strip waiting" role="alert" key={member.identity}>
      <span><b dir="auto">{member.displayName}</b> {t('wantsToJoin')}</span>
      <button type="button" className="button primary small" data-testid="admit" onClick={()=>void decide(member,'admit')}>{t('admit')}</button>
      <button type="button" className="button small" onClick={()=>void decide(member,'remove')}>{t('declineEntry')}</button>
    </div>)}
  </>;
}
