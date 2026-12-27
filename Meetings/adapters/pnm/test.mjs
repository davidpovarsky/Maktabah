import {test} from 'node:test';
import assert from 'node:assert/strict';
import {resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const data=new Map();
globalThis.sessionStorage={setItem:(k,v)=>data.set(k,v),getItem:k=>data.get(k),removeItem:k=>data.delete(k)};
globalThis.window=globalThis.top=globalThis;
globalThis.location=new URL('https://example.invalid/pnm/');
const {transition,consumeTransition,send,subscribe}=await import(resolve('src/helpers/itorah.ts'));
test('breakout stays in the same tab, one time, expires, never URL',()=>{
  assert.equal(transition('private'),location.href);
  assert.equal(consumeTransition(),'private');
  assert.equal(consumeTransition(),undefined);
  data.set('itorah.transition',JSON.stringify({token:'expired',expiry:Date.now()-1}));
  assert.equal(consumeTransition(),null);
  globalThis.top={};
  assert.throws(()=>transition('private'));
  globalThis.top=globalThis;
});
test('study delivery requires the exact room, frame and origin',()=>{
  const session={roomID:'room',sessionToken:'test'};
  data.set('itorah.meeting',JSON.stringify(session));
  const out=[];
  const src=location.origin+'/study?room=room';
  const frame={src,contentWindow:{location:{href:src},postMessage:(...args)=>out.push(args)}};
  let listener;
  runInNewContext(readFileSync(new URL('./config.js',import.meta.url),'utf8'),{URL,location,window:{addEventListener:(_,fn)=>listener=fn},sessionStorage,document:{querySelector:()=>frame}});
  const event={origin:location.origin,source:frame.contentWindow,data:{type:'itorah.study.ready',roomID:'room'}};
  listener({...event,origin:'https://evil.invalid'}); listener({...event,source:{}});
  listener({...event,data:{...event.data,roomID:'other'}});
  frame.contentWindow.location.href=location.origin+'/other';listener(event);
  assert.equal(out.length,0);
  frame.contentWindow.location.href=src;listener(event);
  assert.equal(out.length,1);assert.equal(out[0][1],location.origin);
});
test('chat retry reuses id after lost receipt, ignores foreign room',async()=>{
  data.set('itorah.meeting',JSON.stringify({roomID:'r',identity:'u',sessionToken:'test'}));
  let lost=true,closed=false;
  const ids=[],seen=[];
  globalThis.document={createElement:()=>({content:{textContent:'hi'},innerHTML:'hi'})};
  globalThis.fetch=async(url,req)=>{
    if(req.method==='GET')return Response.json({messages:[],revisionCursor:1});
    const {clientID}=JSON.parse(req.body);ids.push(clientID);
    if(lost){lost=false;throw Error('lost');}
    return Response.json({roomID:'r',id:'1',clientID,senderIdentity:'u',text:'hi',revision:1});
  };
  const subscription=subscribe('r','u',()=>closed,async msg=>seen.push(msg.id));
  const msg={id:'a',message:'hi',fromUserId:'u'};
  await assert.rejects(send(msg,'other','u'));
  await assert.rejects(send(msg,'r','u'));
  await send({...msg,id:'b'},'r','u');
  assert.deepEqual(ids,['a','a']);assert.deepEqual(seen,['1']);
  closed=true;await subscription;
});
test('only current authorized canonical study packets reach v2 and Swift v1',async()=>{
  const {registerHooks}=await import('node:module');
  const hooks=registerHooks({resolve(specifier,context,next){
    return next(['./studyCore','./cards'].includes(specifier)?specifier+'.ts':specifier,context);
  }});
  const {packets,keepStarted}=await import(resolve('src/helpers/study.ts'));
  hooks.deregister();
  // A stale upstream metadata write turned the study link off right after it started.
  let on=false,starts=0,look=0;
  const start=async()=>{starts++;on=true};
  await keepStarted(()=>{if(++look===3)on=false;return on},start,{checks:20,settled:4,delay:1});
  assert.equal(on,true);assert.equal(starts,2);
  const event={protocolVersion:2,eventID:'a',roomID:'r',presenterID:'p',presenterEpoch:'1',sequence:'2',kind:'anchor',
    anchor:{contentEngineID:'otorah',bookID:'book',editionID:'ed',sourceVersion:'1',contentHash:'a'.repeat(64),contentType:'text',locationID:'3'}};
  const state={roomID:'r',self:{identity:'p',admission:'admitted'},presenterIdentity:'p',presenterEpoch:'1',studySequence:'2',study:{event}};
  const result=packets(state,'p','r',event);
  assert.deepEqual(result.map(x=>x.topic),['itorah.study.anchor.v2','itorah.study.anchor.v1']);
  assert.deepEqual(JSON.parse(new TextDecoder().decode(result[1].data)),{version:1,bookID:'book',locationID:'3',sequence:2});
  for(const change of [{ended:true},{presenterIdentity:'b'},{presenterEpoch:'2'},{studySequence:'9'},{self:{identity:'p',admission:'removed'}}]){
    assert.deepEqual(packets({...state,...change},'p','r',event),[]);
  }
  assert.deepEqual(packets(state,'p','r',{...event,sequence:'3'}),[]);
  assert.deepEqual(packets(state,'p','other',event),[]);
});
test('canonical chat roster, history, dedup, edit revision and delete',async()=>{
  data.set('itorah.meeting',JSON.stringify({roomID:'r2',identity:'owner',sessionToken:'test'}));
  const requests=[],seen=[];
  let closed=false;
  const row={roomID:'r2',id:'new',senderIdentity:'owner',text:'new',revision:4,createdAt:1,updatedAt:1};
  globalThis.fetch=async(url,req)=>{
    requests.push([url,req.body]);
    if(url.endsWith('/members'))return Response.json({members:[{identity:'owner',displayName:'Miriam'}]});
    if(url.endsWith('before=2'))return Response.json({messages:[{...row,id:'old',revision:2}]});
    if(url.endsWith('/edit'))return Response.json({...row,revision:5,text:'edited',updatedAt:2});
    if(url.endsWith('/delete'))return Response.json({...row,revision:6,deleted:true});
    return Response.json({messages:[row,row],revisionCursor:4,nextCursor:'2'});
  };
  const subscription=subscribe('r2','owner',()=>closed,async msg=>{seen.push(msg)});
  try{
    for(let i=0;i<20 && seen.length<2;i++)await new Promise(r=>setTimeout(r,5));
    assert.deepEqual(seen.map(m=>[m.id,m.fromName]),[['old','Miriam'],['new','Miriam']]);
    await send({...seen[1],message:'edited',meta:{editedAt:'2'}},'r2','owner');
    assert.equal(JSON.parse(requests.at(-1)[1]).expectedRevision,4);
    await send({...seen[2],meta:{isDeleted:true}},'r2','owner');
    assert.equal(seen.at(-1).meta.isDeleted,true);
    assert.equal(seen.length,4);
  }finally{closed=true;await subscription;}
});
test('revoked, expired and ended sessions terminate polling and release the PNM connection',async()=>{
  for(const [status,error] of [[401,'session_expired'],[403,'membership_revoked'],[410,'room_ended']]){
    data.set('itorah.meeting',JSON.stringify({roomID:'r',identity:'u',sessionToken:'test'}));
    let requests=0,ended=0;
    globalThis.fetch=async()=>{requests++;return Response.json({error},{status})};
    await subscribe('r','u',()=>requests>1,async()=>assert.fail('unexpected message'),async()=>{ended++});
    assert.equal(ended,1);assert.equal(requests,1);assert.equal(data.has('itorah.meeting'),false);
  }
});
test('chat file handoff requires the authenticated reader and keeps a DM private',async()=>{
 const {offerAttachment}=await import(resolve('src/helpers/itorah.ts'));
 const src='https://example.invalid/study?room=r';
 const out=[];
 const frame={src,contentWindow:{location:{href:src},postMessage:(message,target)=>out.push({message,target})}};
 globalThis.document={querySelector:()=>frame};
 data.set('itorah.meeting',JSON.stringify({roomID:'r',identity:'host'}));
 const files=[new File(['source'],'source.txt',{type:'text/plain'})];
 assert.equal(offerAttachment(files,'peer','r','host'),true);
 assert.equal(out[0].message.recipientIdentity,'peer');
 assert.equal(out[0].target,location.origin);
 assert.equal(offerAttachment(files,'public','r','host'),true);
 assert.equal(Object.hasOwn(out[1].message,'recipientIdentity'),false);
 assert.equal(offerAttachment(files,'peer','r','other'),false);
 assert.equal(offerAttachment(files,'','r','host'),false);
 assert.equal(offerAttachment(files,'peer','other','host'),false);
 frame.contentWindow.location.href='https://example.invalid/other';
 assert.equal(offerAttachment(files,'peer','r','host'),false);
 assert.equal(out.length,2);
});
test('manual sync wakes the active authenticated poll without asking peers or duplicating requests',async()=>{
  const {requestChatSync}=await import(resolve('src/helpers/itorah.ts'));
  data.set('itorah.meeting',JSON.stringify({roomID:'room',identity:'user',sessionToken:'test'}));
  const requests=[];
  let closed=false;
  globalThis.fetch=async(url)=>{
    if(url.endsWith('/members'))return Response.json({members:[]});
    requests.push(url);
    if(requests.length===2)closed=true;
    return Response.json({messages:[],revisionCursor:12,nextRevision:13});
  };
  const poll=subscribe('room','user',()=>closed,async()=>assert.fail('unexpected message'));
  await new Promise(r=>setImmediate(r));
  assert.equal(requests.length,1);
  requestChatSync();
  requestChatSync();
  await new Promise(r=>setImmediate(r));
  assert.equal(requests.length,2);
  assert.match(requests[1],/afterRevision=12$/);
  await poll;
  requestChatSync();
  assert.equal(requests.length,2);
  assert.doesNotMatch(readFileSync('src/helpers/nats/ConnectNats.ts','utf8'),/REQ_PUBLIC_CHAT_DATA/);
});

test('a clicked tile leads to its owner by video, and by name only without one',async()=>{
  const {matches}=await import(resolve('src/helpers/cards.ts'));
  const video={};
  const person=(identity,name,elements=[])=>({identity,name,videoTrackPublications:new Map([['v',{track:{attachedElements:elements}}]])});
  const room={localParticipant:person('me','Dan'),remoteParticipants:new Map([['1',person('one','Dan',[video])],['2',person('two','Noa')]])};
  assert.deepEqual(matches(room,video,'Dan'),['one']);
  assert.deepEqual(matches(room,null,'Dan'),['me','one']);
  assert.deepEqual(matches(room,null,'Noa'),['two']);
  assert.deepEqual(matches(room,null,''),[]);
});
test('a network that is gone for a while does not close the room for good',()=>{
  // Upstream closed the connection on "staleConnection", which stops the library's own reconnects.
  const source=readFileSync(resolve('src/helpers/nats/ConnectNats.ts'),'utf8');
  assert.ok(!/=== 'staleConnection'/.test(source));
  assert.match(source,/maxReconnectAttempts: MAX_RECONNECT_ATTEMPTS/);
});
