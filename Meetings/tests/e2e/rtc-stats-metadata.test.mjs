import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {installRTCStatsMetadata} from './rtc-stats-metadata.mjs';

test('RTC metadata projects safe enums/counts and never retains raw addresses, IDs, URLs or unknown fields',async()=>{
 const rows=new Map([
  ['local-secret',{id:'local-secret',type:'local-candidate',candidateType:'host',protocol:'udp',address:'192.0.2.25',url:'https://secret.example.test',usernameFragment:'private'}],
  ['remote-secret',{id:'remote-secret',type:'remote-candidate',candidateType:'srflx',protocol:'udp',address:'127.0.0.1'}],
  ['pair-secret',{id:'pair-secret',type:'candidate-pair',state:'failed',localCandidateId:'local-secret',remoteCandidateId:'remote-secret',requestsSent:7,responsesReceived:0,bytesSent:Infinity,secret:'never-copy'}],
  ['transport-secret',{type:'transport',selectedCandidatePairId:'pair-secret'}]
 ]);
 const prior=globalThis.window;
 try{
  globalThis.window={RTCPeerConnection:class {connectionState='failed';iceConnectionState='failed';addEventListener(){}async getStats(){return rows}}};
  installRTCStatsMetadata();new window.RTCPeerConnection();
  const result=await window.__studyRTCStatsMetadata(),text=JSON.stringify(result);
  assert.equal(result[0].snapshot.pairs[0].state,'failed');
  assert.equal(result[0].snapshot.pairs[0].remote.addressClass,'loopback');
  assert.equal(result[0].snapshot.pairs[0].requestsSent,7);
  assert.equal(result[0].snapshot.pairs[0].responsesReceived,0);
  assert.equal(result[0].snapshot.pairs[0].bytesSent,null);
  for(const value of ['192.0.2.25','127.0.0.1','secret','https:','private','never-copy'])assert.equal(text.includes(value),false,value);
 }finally{globalThis.window=prior;}
});
test('unavailable statistics preserve a bounded failure count without copying exception details',async()=>{
 const prior=globalThis.window;
 try{
  globalThis.window={RTCPeerConnection:class {connectionState='closed';iceConnectionState='closed';addEventListener(){}async getStats(){throw Error('private credential')}}};
  installRTCStatsMetadata();new window.RTCPeerConnection();
  const result=await window.__studyRTCStatsMetadata();
  assert.equal(result[0].statsFailures,1);assert.equal(result[0].snapshot,null);
  assert.equal(JSON.stringify(result).includes('credential'),false);
 }finally{globalThis.window=prior;}
});


// Exercise the serialized installer used by addInitScript, with native
// getStats/event boundaries supplied by Node fixtures. No RTC is started.
function observer(getStats) {
 const timers=new Map();let clock=0,nextTimer=0,calls=0;
 class Peer extends EventTarget {
  connectionState='new';iceConnectionState='new';
  getStats(){calls++;return getStats(this);}
 }
 const window={RTCPeerConnection:Peer};
 vm.runInNewContext('('+installRTCStatsMetadata.toString()+')()',{
  window,performance:{now:()=>clock},
  setTimeout:callback=>{const id=++nextTimer;timers.set(id,callback);return id;},
  clearTimeout:id=>timers.delete(id)
 });
 return {window,timers,Native:Peer,get calls(){return calls;},
  state(pc,connection,ice,event='iceconnectionstatechange'){
   clock++;pc.connectionState=connection;pc.iceConnectionState=ice;
   pc.dispatchEvent(new Event(event));
  },
  expire(){for(const [id,callback] of [...timers]){timers.delete(id);callback();}}
 };
}
function pairRows() {
 return new Map([
  ['local-private-id',{id:'local-private-id',type:'local-candidate',candidateType:'host',protocol:'udp',address:'192.0.2.15',url:'turn:private.example.test',usernameFragment:'private-credential'}],
  ['remote-private-id',{id:'remote-private-id',type:'remote-candidate',candidateType:'host',protocol:'udp',address:'127.0.0.1'}],
  ['pair-private-id',{id:'pair-private-id',type:'candidate-pair',state:'failed',localCandidateId:'local-private-id',remoteCandidateId:'remote-private-id',requestsSent:9,responsesReceived:0,bytesSent:0,candidate:'candidate:private',sdp:'v=0 private-sdp'}]
 ]);
}
test('event samples retain observed pairs after close and bounded later empty reads',async()=>{
 let rows=pairRows();const observed=observer(async()=>rows),pc=new observed.window.RTCPeerConnection();
 assert.equal(observed.window.RTCPeerConnection.prototype,observed.Native.prototype);
 observed.state(pc,'failed','failed');
 await observed.window.__studyRTCStatsMetadata();
 rows=new Map([...rows].filter(([,row])=>row.type!=='candidate-pair'));
 observed.state(pc,'closed','closed','connectionstatechange');
 let result;
 for(let index=0;index<12;index++)result=await observed.window.__studyRTCStatsMetadata();
 const peer=result[0];
 assert.equal(peer.connection,'closed');
 assert.equal(peer.snapshot.pairs.length,0,'the latest sample remains truthful');
 assert.equal(peer.history.length,8,'the recent history is bounded');
 assert.equal(peer.lastWithPairs.connectionAtRequest,'failed');
 assert.equal(peer.lastWithPairs.iceAtRequest,'failed');
 assert.equal(peer.lastWithPairs.trigger,'iceconnectionstatechange');
 assert.equal(peer.lastWithPairs.snapshot.pairs[0].requestsSent,9);
 assert.equal(peer.lastWithPairs.snapshot.pairs[0].remote.addressClass,'loopback');
 assert.equal(peer.lastWithPairs.snapshot.pairs[0].responsesReceived,0);
 assert.equal(observed.timers.size,0);
 const text=JSON.stringify(result);
 for(const secret of ['192.0.2.15','127.0.0.1','private-id','private.example','private-credential','candidate:private','private-sdp'])
  assert.equal(text.includes(secret),false,secret);
});
test('a diagnostic read awaits the in-flight event sample instead of returning stale metadata',async()=>{
 let resolve;const observed=observer(()=>new Promise(done=>{resolve=done;})),pc=new observed.window.RTCPeerConnection();
 observed.state(pc,'failed','failed');
 let settled=false;
 const pending=observed.window.__studyRTCStatsMetadata().then(value=>{settled=true;return value;});
 await new Promise(setImmediate);
 assert.equal(settled,false,'an active getStats result must not be skipped');
 assert.equal(observed.calls,1,'the read shares the existing native sample');
 resolve(pairRows());const result=await pending;
 assert.equal(result[0].snapshot.pairs[0].requestsSent,9);
 assert.equal(observed.timers.size,0);
});
test('a stalled native sample has a finite timeout and ignores a late response',async()=>{
 let resolve;const observed=observer(()=>new Promise(done=>{resolve=done;}));
 new observed.window.RTCPeerConnection();
 const pending=observed.window.__studyRTCStatsMetadata();
 assert.equal(observed.timers.size,1,'a native sample has a bounded deadline');
 observed.expire();
 const result=await pending;
 assert.equal(result[0].statsFailures,1);
 assert.equal(result[0].snapshot,null);
 assert.equal(observed.timers.size,0);
 resolve(pairRows());
 await new Promise(setImmediate);
 assert.equal(result[0].history.length,0,'a timed-out response is not a completed sample');
});
test('retained samples keep peer and candidate caps without copying raw fields',async()=>{
 const rows=pairRows();
 for(let index=0;index<70;index++){
  rows.set('local-'+index,{id:'local-'+index,type:'local-candidate',candidateType:'host',protocol:'udp',address:'10.9.8.7',port:12345,url:'https://private.invalid'});
  rows.set('remote-'+index,{id:'remote-'+index,type:'remote-candidate',candidateType:'relay',protocol:'tcp',address:'192.0.2.66'});
  rows.set('pair-'+index,{id:'pair-'+index,type:'candidate-pair',state:'succeeded',localCandidateId:'local-'+index,remoteCandidateId:'remote-'+index,bytesReceived:13});
 }
 const observed=observer(async()=>rows);
 for(let index=0;index<12;index++)new observed.window.RTCPeerConnection();
 const result=await observed.window.__studyRTCStatsMetadata();
 assert.equal(result.length,8);
 for(const peer of result){
  assert.equal(peer.history.length,1);
  for(const field of ['local','remote','pairs']){
   assert.equal(peer.snapshot[field].length,32);
   assert.equal(peer.lastWithPairs.snapshot[field].length,32);
  }
 }
 const text=JSON.stringify(result);
 for(const secret of ['10.9.8.7','192.0.2.66','private.invalid','12345','local-','remote-','pair-'])
  assert.equal(text.includes(secret),false,secret);
 assert.equal(observed.timers.size,0);
});
