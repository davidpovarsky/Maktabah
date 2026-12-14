import test from 'node:test';
import assert from 'node:assert/strict';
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
