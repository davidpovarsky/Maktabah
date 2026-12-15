import test from 'node:test';
import assert from 'node:assert/strict';
import type {Room,TextStreamReader} from 'livekit-client';
import {CHAT_CHANGED_TOPIC,encodeChatChangedHint,parseChatChangedHint,readChatChangedHint,publishPublicChatChange} from '../../packages/chat/ChatStreamHints';
const roomID='contract-study-room';
const hint=encodeChatChangedHint(roomID);
function stream(chunks:string[],size?:number,topic=CHAT_CHANGED_TOPIC,wait=false){
 const state={reads:0,cancelled:0};
 const reader={
  info:{topic,size},signal:undefined as AbortSignal|undefined,
  [Symbol.asyncIterator](){
   let index=0;
   return {
    next:async():Promise<IteratorResult<string>>=>{
     state.reads++;
     if(reader.signal?.aborted)throw reader.signal.reason;
     if(index<chunks.length)return {done:false,value:chunks[index++]};
     if(wait)return new Promise((_,reject)=>reader.signal?.addEventListener('abort',()=>reject(reader.signal?.reason),{once:true}));
     return {done:true,value:undefined};
    },
    return:async():Promise<IteratorResult<string>>=>{state.cancelled++;return {done:true,value:undefined};},
   };
  },
 };
 return {reader:reader as unknown as TextStreamReader,state};
}
function connected(){
 const calls:{text:string;options:unknown}[]=[];
 const room={state:'connected',name:roomID,localParticipant:{identity:'local',sendText:async(text:string,options:unknown)=>{calls.push({text,options});}}};
 return {room:room as unknown as Room,calls};
}
test('wire payload contains exactly protocolVersion and canonical roomID',()=>{
 assert.deepEqual(parseChatChangedHint(hint,roomID),{protocolVersion:1,roomID});
 assert.deepEqual(Object.keys(JSON.parse(hint)).sort(),['protocolVersion','roomID']);
 assert.ok(new TextEncoder().encode(hint).byteLength<=256);
});
test('wrong room, version, extra content, malformed JSON and nonobjects are refused',()=>{
 for(const value of [
  '{"protocolVersion":1,"roomID":"another-room"}',
  '{"protocolVersion":2,"roomID":"contract-study-room"}',
  '{"protocolVersion":1,"roomID":"contract-study-room","text":"private"}',
  '{"protocolVersion":1,"roomID":"contract-study-room","recipientIdentity":"someone"}',
  '[]','null','"text"','{',
 ])assert.equal(parseChatChangedHint(value,roomID),null);
});
test('UTF8 byte limit is enforced independently of JavaScript string length',()=>{
 const value=JSON.stringify({protocolVersion:1,roomID:'א'.repeat(120)});
 assert.ok(value.length<256);assert.ok(new TextEncoder().encode(value).byteLength>256);
 assert.equal(parseChatChangedHint(value,'א'.repeat(120)),null);
 assert.throws(()=>encodeChatChangedHint('א'.repeat(120)));
});
test('chunked finite stream is read and validated without an inventory payload',async()=>{
 const data=stream([hint.slice(0,11),hint.slice(11)],new TextEncoder().encode(hint).byteLength);
 assert.deepEqual(await readChatChangedHint(data.reader,roomID,new AbortController().signal),{protocolVersion:1,roomID});
 assert.equal(data.state.cancelled,0);
});
test('declared oversized stream is cancelled without reading its body',async()=>{
 const data=stream(['unused'],257);
 assert.equal(await readChatChangedHint(data.reader,roomID,new AbortController().signal),null);
 assert.equal(data.state.reads,0);assert.equal(data.state.cancelled,1);
});
test('unknown-sized stream is cancelled as soon as cumulative UTF8 bytes exceed256',async()=>{
 const data=stream(['א'.repeat(100),'א'.repeat(29),'unused']);
 assert.equal(await readChatChangedHint(data.reader,roomID,new AbortController().signal),null);
 assert.equal(data.state.reads,2);assert.equal(data.state.cancelled,1);
});
test('wrong topic and incomplete declared length are refused',async()=>{
 const wrong=stream([hint],hint.length,'another.topic');
 assert.equal(await readChatChangedHint(wrong.reader,roomID,new AbortController().signal),null);
 assert.equal(wrong.state.reads,0);assert.equal(wrong.state.cancelled,1);
 const incomplete=stream([hint],hint.length+1);
 assert.equal(await readChatChangedHint(incomplete.reader,roomID,new AbortController().signal),null);
});
test('aborted or stalled stream is cancelled without a refresh result',async()=>{
 const controller=new AbortController(),data=stream([],undefined,CHAT_CHANGED_TOPIC,true);
 const pending=readChatChangedHint(data.reader,roomID,controller.signal);
 controller.abort();
 assert.equal(await pending,null);assert.equal(data.state.cancelled,1);
 const before=new AbortController();before.abort();const unused=stream([hint],hint.length);
 assert.equal(await readChatChangedHint(unused.reader,roomID,before.signal),null);
 assert.equal(unused.state.reads,0);assert.equal(unused.state.cancelled,1);
});
test('only an authenticated public canonical mutation produces a hint',async()=>{
 const {room,calls}=connected();
 assert.equal(await publishPublicChatChange(room,roomID,'local',{roomID,recipientIdentity:null}),true);
 assert.deepEqual(calls,[{text:hint,options:{topic:CHAT_CHANGED_TOPIC,compress:false}}]);
 assert.equal(await publishPublicChatChange(room,roomID,'local',{roomID,recipientIdentity:'private-peer'}),false);
 assert.equal(await publishPublicChatChange(room,roomID,'local',{roomID:'other-room',recipientIdentity:null}),false);
 assert.equal(await publishPublicChatChange(room,roomID,'other-local',{roomID,recipientIdentity:null}),false);
 assert.equal(calls.length,1);
});
test('disconnected transport and send failure preserve the committed REST result',async()=>{
 const {room,calls}=connected();
 (room as unknown as {state:string}).state='reconnecting';
 assert.equal(await publishPublicChatChange(room,roomID,'local',{roomID,recipientIdentity:null}),false);
 assert.equal(calls.length,0);
 (room as unknown as {state:string}).state='connected';
 room.localParticipant.sendText=async()=>{throw new Error('isolated transport unavailable');};
 assert.equal(await publishPublicChatChange(room,roomID,'local',{roomID,recipientIdentity:null}),false);
});
