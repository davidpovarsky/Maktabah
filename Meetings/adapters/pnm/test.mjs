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
