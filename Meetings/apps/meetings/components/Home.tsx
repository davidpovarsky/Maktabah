'use client';
import React,{useState} from 'react';
import {ArrowLeft,ArrowRight,Plus} from 'lucide-react';
import type {Account,Locale} from '@itorah/web/api';
import {readMeetingCode,showMeetingCode} from '@itorah/web/meetingCode';
import {tr} from '../../../packages/design-system/i18n';

export type Entry={kind:'new';title:string;admission:'hostApproval'|'open';hostCode:string}|{kind:'join';code:string;oneTime:boolean};
export type HomeView='start'|'new'|'join';
type Props={locale:Locale;account:Account|null;view:HomeView;setView:(view:HomeView)=>void;code:string;setCode:(code:string)=>void;
 name:string;setName:(name:string)=>void;busy:boolean;error:string;setError:(error:string)=>void;onNew:()=>void;onEnter:(entry:Entry)=>void;onSignOut:()=>void};

/** One button starts a meeting, one field joins one. Everything else waits until it is needed. */
export default function Home({locale,account,view,setView,code,setCode,name,setName,busy,error,setError,onNew,onEnter,onSignOut}:Props){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const [title,setTitle]=useState(''),[approval,setApproval]=useState(true),[hostCode,setHostCode]=useState('');
 const found=readMeetingCode(code),named=!!name.trim(),needsHostCode=!account?.canHost;
 const Forward=locale==='he'?ArrowLeft:ArrowRight,Back=locale==='he'?ArrowRight:ArrowLeft;
 const go=(next:HomeView)=>{setError('');setView(next);};
 const back=<button type="button" className="text-button" disabled={busy} onClick={()=>{setCode('');go('start');}}><Back size={16}/>{t('back')}</button>;
 const alert=error&&<p className="entry-error" role="alert">{error}</p>;
 const nameField=<label>{t('name')}<input dir="auto" name="displayName" value={name} onChange={e=>setName(e.target.value)} required maxLength={80} autoComplete="nickname" autoFocus={!named}/></label>;
 function join(event:React.FormEvent){
  event.preventDefault();
  if(!found){setError(t('badMeetingCode'));return;}
  if(view==='start'&&!named){go('join');return;}
  onEnter({kind:'join',...found});
 }
 if(view==='new')return <section className="join-card" aria-labelledby="entry-title">{back}<h1 id="entry-title">{t('newMeeting')}</h1>
  <form onSubmit={e=>{e.preventDefault();onEnter({kind:'new',title,admission:approval?'hostApproval':'open',hostCode:hostCode.trim()});}}>
   {nameField}
   {needsHostCode&&<label>{account?.enabled?t('firstHostCode'):t('hostCode')}<input name="hostCode" type="password" autoComplete="off" value={hostCode} onChange={e=>setHostCode(e.target.value)} required maxLength={64} dir="ltr"/></label>}
   <label>{t('title')}<input dir="auto" name="title" value={title} onChange={e=>setTitle(e.target.value)} maxLength={160}/></label>
   <label className="check-row"><input type="checkbox" checked={approval} onChange={e=>setApproval(e.target.checked)}/><span>{t('approval')}</span></label>
   {alert}
   <button type="submit" className="button primary wide" disabled={busy||!named||(needsHostCode&&!hostCode.trim())}>{busy?t('opening'):t('openMeeting')}<Forward size={18}/></button>
  </form></section>;
 if(view==='join')return <section className="join-card" aria-labelledby="entry-title">{back}<h1 id="entry-title">{t('joinMeeting')}</h1>
  {found&&!found.oneTime&&<p className="meeting-code" dir="ltr">{showMeetingCode(found.code)}</p>}
  <form onSubmit={join}>{nameField}{alert}
   <button type="submit" className="button primary wide" disabled={busy||!named||!found}>{busy?t('joining'):t('joinNow')}<Forward size={18}/></button>
  </form></section>;
 return <section className="join-card" aria-labelledby="entry-title"><h1 id="entry-title">{t('homeTitle')}</h1>
  <button type="button" className="button primary wide" data-testid="new-meeting" disabled={busy||!account} onClick={onNew}><Plus size={19}/>{busy?t('opening'):t('newMeeting')}</button>
  {account?.enabled&&!account.signedIn&&<p className="entry-note">{t('newMeetingHint')}</p>}
  {named&&account?.canHost&&<p className="entry-note"><span>{t('enteringAs')} <b dir="auto">{name.trim()}</b></span><button type="button" className="text-button" disabled={busy} onClick={()=>go('new')}>{t('changeOptions')}</button></p>}
  <p className="entry-or"><span>{t('or')}</span></p>
  <form onSubmit={join}><label>{t('meetingCode')}<span className="code-row"><input name="invitation" data-testid="invitation-code" value={code} onChange={e=>{setError('');setCode(e.target.value);}} placeholder="123 456 789 012" inputMode="numeric" autoComplete="off" maxLength={2048} dir="ltr"/><button type="submit" className="button secondary" disabled={busy||!code.trim()}>{t('joinNow')}</button></span></label></form>
  {alert}
  {account?.signedIn&&<p className="account-line">{t('signedIn')}<button type="button" className="text-button" disabled={busy} onClick={onSignOut}>{t('signOut')}</button></p>}
 </section>;
}
