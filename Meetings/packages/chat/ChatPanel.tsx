'use client';
import React,{useCallback,useEffect,useMemo,useRef,useState} from 'react';
import {Virtuoso,VirtuosoHandle} from 'react-virtuoso';
import {useRoomContext} from '@livekit/components-react';
import {RoomEvent,ConnectionState} from 'livekit-client';
import {CHAT_CHANGED_TOPIC,readChatChangedHint,publishPublicChatChange} from './ChatStreamHints';
import {ArrowUp,BookOpen,Check,Copy,CornerUpLeft,MessageCircle,Paperclip,Pin,Search,Smile,Trash2,X,Pencil,RotateCcw,LockKeyhole} from 'lucide-react';
import type {ChatPage,Locale,Member,Message,Session,Share} from '../communication-web/api';
import {request,roomPath,safeMessage} from '../communication-web/api';
import {tr} from '../design-system/i18n';
import type {StudyAnchorV2} from '@itorah/core';
type Pending={clientID:string;text:string;recipientIdentity?:string;replyTo?:string;attachments?:string[];source?:{shareID:string;anchor:StudyAnchorV2};failed:boolean};
export default function ChatPanel({session,locale,members,currentShare,currentAnchor,onOpen,onShare,shares}:{session:Session;locale:Locale;members:Member[];currentShare?:Share;currentAnchor?:StudyAnchorV2;onOpen:(id:string,anchor?:StudyAnchorV2)=>void;onShare:(recipient?:string)=>void;shares:Share[]}){
 const t=(key:Parameters<typeof tr>[1])=>tr(locale,key);
 const room=useRoomContext();
 const [messages,setMessages]=useState<Message[]>([]),[searchMessages,setSearchMessages]=useState<Message[]>([]),[next,setNext]=useState<string|null>(null),[searchNext,setSearchNext]=useState<string|null>(null),[recipient,setRecipient]=useState(''),[draft,setDraft]=useState(''),[query,setQuery]=useState(''),[pinned,setPinned]=useState(false),[reply,setReply]=useState<Message|null>(null),[editing,setEditing]=useState<Message|null>(null),[attach,setAttach]=useState(false),[pending,setPending]=useState<Pending[]>([]),[typing,setTyping]=useState<string[]>([]),[error,setError]=useState(''),[busy,setBusy]=useState(false),[unread,setUnread]=useState(0),[emojiFor,setEmojiFor]=useState<string|null>(null);
 const bottom=useRef(true),virtuoso=useRef<VirtuosoHandle>(null),typingAt=useRef(0),alive=useRef(true),revisionCursor=useRef<number|null>(null),refreshNow=useRef<()=>void>(()=>{});
 const self=members.find(member=>member.identity===session.identity),canModerate=self?.admission==='admitted'&&(self.role==='host'||self.role==='cohost');
 const historyScope=JSON.stringify([session.roomID,session.sessionToken,session.identity,query]);
 const latestHistoryScope=useRef(historyScope);latestHistoryScope.current=historyScope;
 const earlierRequest=useRef<{scope:string;controller:AbortController}|null>(null),searchSnapshot=useRef<{scope:string;revision:number}|null>(null);
 const name=(id:string)=>members.find(m=>m.identity===id)?.displayName??(id===session.identity?t('you'):t('participant'));
 const draftKey='itorah.draft.'+session.roomID+'.'+session.identity+'.'+(recipient||'room');
 const draftGeneration=useRef(new Map<string,number>()),composerState=useRef({draftKey,draft,editing,session});
 composerState.current={draftKey,draft,editing,session};
 function touchDraft(){draftGeneration.current.set(draftKey,(draftGeneration.current.get(draftKey)??0)+1);}
 useEffect(()=>{try{setDraft(sessionStorage.getItem(draftKey)??'');}catch{setDraft('');}setReply(null);setEditing(null);setAttach(false);},[draftKey]);
 useEffect(()=>{alive.current=true;return()=>{alive.current=false;};},[]);
 useEffect(()=>{
  searchSnapshot.current=null;setBusy(false);
  return()=>{earlierRequest.current?.controller.abort();earlierRequest.current=null;};
 },[historyScope]);
 function acceptSearchSnapshot(scope:string,revision:number|undefined){
  if(!Number.isSafeInteger(revision)||revision!<0)throw new Error('history-cursor');
  if(latestHistoryScope.current!==scope)return false;
  const previous=searchSnapshot.current;
  if(previous?.scope===scope&&revision!<previous.revision)return false;
  searchSnapshot.current={scope,revision:revision!};return true;
 }
 const merge=useCallback((rows:Message[],delta=false)=>setMessages(previous=>{
  const map=new Map(previous.map(message=>[message.id,message])),earliest=previous[0]?.sequence??0;
  for(const row of rows){const old=map.get(row.id);if(delta&&!old&&row.sequence<earliest)continue;if(!old||row.revision>=old.revision)map.set(row.id,row);}
  return [...map.values()].sort((a,b)=>a.sequence-b.sequence);
 }),[]);
 useEffect(()=>{
  const controller=new AbortController();let running=false,queued=false;
  const refresh=async()=>{
   if(controller.signal.aborted)return;if(running){queued=true;return;}running=true;
   try{
    if(query){
     const result=await request<ChatPage>(roomPath(session.roomID,'chat?limit=50&query='+encodeURIComponent(query)),session.sessionToken,undefined,undefined,controller.signal);
     if(!controller.signal.aborted&&acceptSearchSnapshot(historyScope,result.revisionCursor)){setSearchMessages(result.messages);setSearchNext(result.nextCursor);}
    }else{
     if(revisionCursor.current===null){
      const initial=await request<ChatPage>(roomPath(session.roomID,'chat?limit=50'),session.sessionToken,undefined,undefined,controller.signal);
      if(controller.signal.aborted)return;
      if(!Number.isSafeInteger(initial.revisionCursor)||initial.revisionCursor!<0)throw new Error('history-cursor');
      merge(initial.messages);setNext(initial.nextCursor);setUnread(initial.unread);revisionCursor.current=initial.revisionCursor!;
     }
     // The cursor is a server snapshot, never max(revision) of the latest page.
     // Apply every mutation page before advancing, including old deletions.
     for(let page=0;page<10;page++){
      const current:number=revisionCursor.current!;
      const delta:ChatPage=await request<ChatPage>(roomPath(session.roomID,'chat?limit=100&afterRevision='+current),session.sessionToken,undefined,undefined,controller.signal);
      if(controller.signal.aborted)return;
      if(!Number.isSafeInteger(delta.nextRevision)||delta.nextRevision!<current)throw new Error('history-cursor');
      merge(delta.messages,true);setUnread(delta.unread);revisionCursor.current=delta.nextRevision!;
      if(!delta.hasMore||delta.nextRevision===current)break;
     }
    }
    const state=await request<{identities:string[]}>(roomPath(session.roomID,'typing'),session.sessionToken,undefined,undefined,controller.signal);
    if(!controller.signal.aborted){setTyping(state.identities.filter(id=>id!==session.identity));setError('');}
   }catch(err){if(!controller.signal.aborted)setError(safeMessage(err,locale));}finally{running=false;if(queued&&!controller.signal.aborted){queued=false;queueMicrotask(()=>void refresh());}}
  };
  const trigger=()=>void refresh();refreshNow.current=trigger;
  void refresh();const timer=setInterval(refresh,2400);return()=>{controller.abort();clearInterval(timer);if(refreshNow.current===trigger)refreshNow.current=()=>{};};
 },[session.roomID,session.sessionToken,session.identity,query,merge,locale]);

 useEffect(()=>{
  let active=true,timer:ReturnType<typeof setTimeout>|undefined,lastRefresh=0;
  const readers=new Set<AbortController>();
  const schedule=()=>{
   if(!active||timer)return;
   timer=setTimeout(()=>{timer=undefined;if(active){lastRefresh=Date.now();refreshNow.current();}},Math.max(200,1000-(Date.now()-lastRefresh)));
  };
  room.registerTextStreamHandler(CHAT_CHANGED_TOPIC,async(reader,sender)=>{
   const controller=new AbortController();
   const allowed=active&&room.state===ConnectionState.Connected&&room.name===session.roomID&&
    room.localParticipant.identity===session.identity&&room.remoteParticipants.has(sender.identity)&&readers.size<4;
   if(!allowed)controller.abort();
   else readers.add(controller);
   const timeout=setTimeout(()=>controller.abort(),3000);
   try{
    const hint=await readChatChangedHint(reader,session.roomID,controller.signal);
    if(hint&&active&&room.state===ConnectionState.Connected&&room.remoteParticipants.has(sender.identity))schedule();
   }finally{clearTimeout(timeout);readers.delete(controller);}
  });
  room.on(RoomEvent.Reconnected,schedule);
  return()=>{active=false;if(timer)clearTimeout(timer);for(const controller of readers)controller.abort();readers.clear();room.unregisterTextStreamHandler(CHAT_CHANGED_TOPIC);room.off(RoomEvent.Reconnected,schedule);};
 },[room,session.roomID,session.identity]);
 const changed=(message:Message)=>{void publishPublicChatChange(room,session.roomID,session.identity,message);};
 const cursor=query?searchNext:next;
 const visible=useMemo(()=>(query?searchMessages:messages).filter(message=>{
  const audience=recipient?(message.recipientIdentity!==null&&((message.senderIdentity===session.identity&&message.recipientIdentity===recipient)||(message.senderIdentity===recipient&&message.recipientIdentity===session.identity))):message.recipientIdentity===null;
  return audience&&(!pinned||message.pinned);
 }),[messages,searchMessages,query,recipient,session.identity,pinned]);
 useEffect(()=>{const latest=visible.at(-1);if(latest&&bottom.current){void request(roomPath(session.roomID,'chat/read'),session.sessionToken,{messageID:latest.id}).then(()=>setUnread(0)).catch(()=>{});}},[visible,session.roomID,session.sessionToken]);
 async function earlier(){
  if(!cursor||earlierRequest.current)return;
  const ticket={scope:historyScope,controller:new AbortController()};earlierRequest.current=ticket;
  const current=()=>alive.current&&!ticket.controller.signal.aborted&&latestHistoryScope.current===ticket.scope;
  try{
   setBusy(true);
   const data=await request<ChatPage>(roomPath(session.roomID,'chat?limit=50&before='+encodeURIComponent(cursor)+(query?'&query='+encodeURIComponent(query):'')),session.sessionToken,undefined,undefined,ticket.controller.signal);
   if(!current()||earlierRequest.current!==ticket)return;
   if(query){
    if(!acceptSearchSnapshot(ticket.scope,data.revisionCursor))return;
    setSearchMessages(previous=>{
     if(!current())return previous;
     const map=new Map(previous.map(message=>[message.id,message]));
     for(const row of data.messages){const old=map.get(row.id);if(!old||row.revision>=old.revision)map.set(row.id,row);}
     return [...map.values()].sort((a,b)=>a.sequence-b.sequence);
    });setSearchNext(data.nextCursor);
   }else{merge(data.messages);setNext(data.nextCursor);}
   // Search snapshots are scoped separately; they never advance the live
   // mutation cursor or let an older response replace a newer source card.
  }catch(err){if(current()&&earlierRequest.current===ticket)setError(safeMessage(err,locale));}
  finally{if(earlierRequest.current===ticket){earlierRequest.current=null;if(current())setBusy(false);}}
 }
 function change(value:string){touchDraft();setDraft(value);try{sessionStorage.setItem(draftKey,value);}catch{}if(!recipient&&Date.now()-typingAt.current>2000){typingAt.current=Date.now();void request(roomPath(session.roomID,'typing'),session.sessionToken,{active:!!value}).catch(()=>{});}}
 async function dispatch(item:Pending){
  setPending(previous=>previous.map(p=>p.clientID===item.clientID?{...p,failed:false}:p));
  try{const {failed,...body}=item;const row=await request<Message>(roomPath(session.roomID,'chat'),session.sessionToken,body);if(alive.current){merge([row]);changed(row);setPending(previous=>previous.filter(p=>p.clientID!==item.clientID));setError('');}}
  catch(err){if(alive.current){setPending(previous=>previous.map(p=>p.clientID===item.clientID?{...p,failed:true}:p));setError(safeMessage(err,locale));}}
 }
 async function submit(event?:React.FormEvent){event?.preventDefault();if(!draft.trim()&&!(attach&&currentShare))return;
  if(editing){
   const message=editing,text=draft,generation=draftGeneration.current.get(draftKey)??0;
   const sameSession=()=>alive.current&&composerState.current.session.roomID===session.roomID&&composerState.current.session.identity===session.identity&&composerState.current.session.sessionToken===session.sessionToken;
   const ownsEditor=()=>sameSession()&&composerState.current.draftKey===draftKey&&composerState.current.editing?.id===message.id;
   try{
    const row=await request<Message>(roomPath(session.roomID,'chat/'+message.id+'/edit'),session.sessionToken,{text,expectedRevision:message.revision});
    if(!sameSession())return;merge([row]);changed(row);
    // A committed edit still updates history. It may consume only the draft
    // generation that submitted it, never newer typing or another recipient.
    if((draftGeneration.current.get(draftKey)??0)===generation){
     try{if(sessionStorage.getItem(draftKey)===text)sessionStorage.removeItem(draftKey);}catch{}
     if(composerState.current.draftKey===draftKey&&composerState.current.draft===text){
      setEditing(value=>value?.id===message.id?null:value);change('');return;
     }
    }
    // Keep a newer edit open, but use the canonical acknowledgement revision
    // for its next save instead of the stale revision that began this request.
    if(ownsEditor())setEditing(value=>ownsEditor()&&value?.id===message.id&&value.revision===message.revision?row:value);
   }catch(err){if(ownsEditor()&&(draftGeneration.current.get(draftKey)??0)===generation)setError(safeMessage(err,locale));}
   return;
  }
  const item:Pending={clientID:crypto.randomUUID(),text:draft.trim(),...(recipient?{recipientIdentity:recipient}:{}),...(reply?{replyTo:reply.id}:{}),...(attach&&currentShare?{source:{shareID:currentShare.id,anchor:currentAnchor??currentShare.anchor},...(currentShare.fileID?{attachments:[currentShare.fileID]}:{})}:{}),failed:false};
  setPending(previous=>[...previous,item]);change('');setReply(null);setAttach(false);if(!recipient)void request(roomPath(session.roomID,'typing'),session.sessionToken,{active:false}).catch(()=>{});void dispatch(item);
 }
 async function action(message:Message,operation:string,body:unknown){try{const row=await request<Message>(roomPath(session.roomID,'chat/'+message.id+'/'+operation),session.sessionToken,body);merge([row]);changed(row);setError('');}catch(err){setError(safeMessage(err,locale));}setEmojiFor(null);}
 return <section className="chat-panel" aria-label={t('chat')}>
  <div className="chat-tools"><label className="search-field"><Search size={16}/><input dir="auto" value={query} onChange={e=>{setSearchMessages([]);setSearchNext(null);setQuery(e.target.value);}} placeholder={t('search')} aria-label={t('search')}/></label><button className={'icon-button '+(pinned?'selected':'')} title={t('pinned')} aria-label={t('pinned')} onClick={()=>setPinned(!pinned)}><Pin size={17}/></button></div>
  <label className="recipient"><LockKeyhole size={14} aria-hidden/><select aria-label={t('privateMessage')} value={recipient} onChange={e=>setRecipient(e.target.value)}><option value="">{t('everyone')}</option>{members.filter(m=>m.identity!==session.identity&&m.admission==='admitted').map(m=><option key={m.identity} value={m.identity}>{t('privateTo')+' '+`⁨${m.displayName}⁩`}</option>)}</select></label>
  {error&&<div className="inline-error" role="alert">{error}<button className="icon-button" onClick={()=>setError('')} aria-label={t('close')}><X size={14}/></button></div>}
  {cursor&&<button className="earlier" disabled={busy} onClick={()=>void earlier()}>{t('earlier')}</button>}
  {visible.length===0?<div className="panel-empty"><MessageCircle size={34}/><p>{t('noMessages')}</p></div>:<Virtuoso ref={virtuoso} className="message-list" data={visible} followOutput={atBottom=>atBottom?'smooth':false} atBottomStateChange={value=>{bottom.current=value;}} initialTopMostItemIndex={visible.length-1} itemContent={(_,message)=>{
   const mine=message.senderIdentity===session.identity;const quoted=[...messages,...searchMessages].find(m=>m.id===message.replyTo);
   return <article className={'message '+(mine?'mine':'')} aria-label={name(message.senderIdentity)}>
    <header><span className="avatar small">{name(message.senderIdentity).slice(0,1)}</span><strong><bdi>{name(message.senderIdentity)}</bdi></strong>{message.recipientIdentity&&<LockKeyhole size={12} aria-label={t('privateMessage')}/>}<time dateTime={new Date(message.createdAt).toISOString()}>{new Date(message.createdAt).toLocaleTimeString(locale==='he'?'he-IL':'en-GB',{hour:'2-digit',minute:'2-digit'})}</time>{message.pinned&&<Pin size={12}/>}</header>
    <div className="message-bubble">{quoted&&<blockquote dir="auto">{quoted.deleted?t('messageDeleted'):quoted.text.slice(0,180)}</blockquote>}<p dir="auto" className={message.deleted?'deleted':''}>{message.deleted?t('messageDeleted'):message.text}</p>
     {!message.deleted&&message.source&&<button className="source-card" onClick={()=>onOpen(message.source!.shareID,message.source!.anchor)}><BookOpen size={20}/><span><bdi>{shares.find(share=>share.id===message.source!.shareID)?.title??t('open')}</bdi> · <bdi>{message.source.anchor.locationID}</bdi></span></button>}
     {!message.deleted&&!message.source&&message.attachments.map(fileID=>{const source=shares.find(share=>share.fileID===fileID);return source?<button className="source-card" key={fileID} onClick={()=>onOpen(source.id,source.anchor)}><Paperclip size={17}/><bdi>{source.title}</bdi></button>:<span key={fileID} className="muted">{t('noSource')}</span>;})}
     {!message.deleted&&message.reactions.length>0&&<div className="message-reactions">{message.reactions.map(r=><button key={r.emoji} className={r.identities.includes(session.identity)?'selected':''} onClick={()=>void action(message,'reaction',{emoji:r.emoji,active:!r.identities.includes(session.identity)})}>{r.emoji} {r.identities.length}</button>)}</div>}
    </div>
    {!message.deleted&&<div className="message-actions">
     <button title={t('reply')} aria-label={t('reply')} onClick={()=>{touchDraft();setReply(message);setRecipient(message.recipientIdentity?(mine?message.recipientIdentity:message.senderIdentity):'');}}><CornerUpLeft size={14}/></button>
     <button title={t('copy')} aria-label={t('copy')} onClick={()=>void navigator.clipboard.writeText(message.text).catch(()=>{})}><Copy size={14}/></button>
     <button title={t('reaction')} aria-label={t('reaction')} onClick={()=>setEmojiFor(emojiFor===message.id?null:message.id)}><Smile size={14}/></button>
     {mine&&<button title={t('edit')} aria-label={t('edit')} onClick={()=>{setEditing(message);change(message.text);}}><Pencil size={14}/></button>}
     {(mine||(canModerate&&message.recipientIdentity===null))&&<button title={t('delete')} aria-label={t('delete')} onClick={()=>void action(message,'delete',{})}><Trash2 size={14}/></button>}
     {canModerate&&message.recipientIdentity===null&&<button title={message.pinned?t('unpin'):t('pin')} aria-label={message.pinned?t('unpin'):t('pin')} onClick={()=>void action(message,'pin',{pinned:!message.pinned})}><Pin size={14}/></button>}
     {emojiFor===message.id&&<div className="emoji-picker">{['👍','❤️','💡','👏','🙏'].map(emoji=><button key={emoji} onClick={()=>void action(message,'reaction',{emoji,active:true})}>{emoji}</button>)}</div>}
    </div>}
   </article>;
  }}/>}
  {unread>0&&!bottom.current&&<button className="new-messages" onClick={()=>virtuoso.current?.scrollToIndex({index:'LAST',behavior:'smooth'})}>{t('newMessages')} ({unread})</button>}
  {pending.filter(item=>(item.recipientIdentity??'')===recipient).map(item=><div className="pending-message" key={item.clientID}><span dir="auto">{item.text}</span><small>{item.failed?t('failed'):t('loading')}</small>{item.failed&&<button onClick={()=>void dispatch(item)}><RotateCcw size={14}/>{t('retry')}</button>}</div>)}
  <div className="typing" aria-live="polite">{!recipient&&typing.length>0&&new Intl.ListFormat(locale).format(typing.map(identity=>`⁨${name(identity)}⁩`))+' '+t('typing')}</div>
  <form className="composer" onSubmit={submit}>
   {(reply||editing||attach)&&<div className="composer-context"><span>{editing?t('edit'):reply?t('replying'):t('attachSource')}{reply&&<> · <bdi>{name(reply.senderIdentity)}</bdi></>}</span><button type="button" className="icon-button" aria-label={t('cancel')} onClick={()=>{touchDraft();setReply(null);setEditing(null);setAttach(false);}}><X size={14}/></button></div>}
   <textarea value={draft} onChange={e=>change(e.target.value)} placeholder={t('message')} aria-label={t('message')} rows={2} maxLength={8000} dir="auto" onKeyDown={e=>{if(e.key==='Enter'&&!e.shiftKey&&!e.nativeEvent.isComposing){e.preventDefault();void submit();}}}/>
   <div className="composer-actions"><button type="button" className="icon-button" title={t('share')} aria-label={t('share')} onClick={()=>onShare(recipient||undefined)}><Paperclip size={18}/></button><button type="button" className={'icon-button '+(attach?'selected':'')} title={t('attachSource')} aria-label={t('attachSource')} disabled={!currentShare} onClick={()=>{touchDraft();setAttach(!attach);}}><BookOpen size={18}/></button><button className="send-button" type="submit" disabled={!draft.trim()&&!(attach&&currentShare)} aria-label={editing?t('save'):t('send')}>{editing?<Check size={19}/>:<ArrowUp size={20}/>}</button></div>
  </form>
 </section>;
}
