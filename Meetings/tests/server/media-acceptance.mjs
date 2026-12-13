#!/usr/bin/env node
/**
 * Bounded real-media acceptance against the owned, private loopback stack.
 * No production URL, identity, credential, hardware capture or external service.
 * Requires parent-owned tests/e2e/local-stack.py stack already running.
 *
 * node tests/server/media-acceptance.mjs --participants 2
 * Run 5 and 10 only after reviewing the preceding wave.
 */
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import {execFileSync} from 'node:child_process';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {performance} from 'node:perf_hooks';
import crypto from 'node:crypto';
const require=createRequire(import.meta.url);
const {chromium}=require('@playwright/test');
const here=path.dirname(fileURLToPath(import.meta.url));
const root=path.resolve(here,'../..'), runtime=path.join(root,'.runtime/acceptance');
const args=process.argv.slice(2);
const count=Number(args[args.indexOf('--participants')+1]);
if(![2,5,10].includes(count))throw new Error('Explicit --participants 2, 5 or 10 required');
const config=JSON.parse(fs.readFileSync(path.join(runtime,'broker.json'),'utf8'));
if(config.mode!=='private-staging'||config.url!=='wss://localhost:18496'||
 config.adminURL!=='http://127.0.0.1:18497')throw new Error('Expected private loopback stack only');
const owned=JSON.parse(fs.readFileSync(path.join(runtime,'processes.json'),'utf8'));
const lk=owned.find(p=>p.name==='livekit');
if(!lk)throw new Error('Missing parent-owned LiveKit receipt');
const processStat=()=> {
 const parts=fs.readFileSync('/proc/'+lk.pid+'/stat','utf8').trim().split(/\s+/);
 if(parts[21]!==lk.start)throw new Error('LiveKit PID no longer matches receipt');
 const mem=fs.readFileSync('/proc/'+lk.pid+'/status','utf8').match(/^VmRSS:\s+(\d+)\s+kB/m);
 return {cpuTicks:Number(parts[13])+Number(parts[14]),rssKiB:mem?Number(mem[1]):null};
};
const hz=Number(execFileSync('getconf',['CLK_TCK'],{encoding:'utf8'}).trim());
const broker='http://127.0.0.1:4318';
const safe=e=>String(e?.message||e).replace(/https?:\/\/\S+|wss?:\/\/\S+/g,'[URL omitted]')
 .replace(/[A-Za-z0-9_-]{30,}/g,'[redacted]').slice(0,1000);
const delay=ms=>new Promise(r=>setTimeout(r,ms));
async function api(method, route, body, token, expect=200){
 const response=await fetch(broker+'/v2'+route,{method,headers:{
  ...(token?{Authorization:'Bearer '+token}:{}),...(body!==undefined?{'Content-Type':'application/json'}:{})},
  ...(body!==undefined?{body:JSON.stringify(body)}:{}),signal:AbortSignal.timeout(10000)});
 const value=await response.json();
 if(response.status!==expect)throw new Error('Broker '+method+' '+route.replace(/guest-[^/]+/g,'guest')+
  ' status '+response.status+' expected '+expect+' code '+(value.error||'unknown'));
 return value;
}
function check(ok,message){if(!ok)throw new Error(message);}
function complete(s,n){return s.state==='connected'&&s.remoteParticipants===n-1&&s.localPublications===2&&
 s.tracks.filter(t=>t.kind==='video'&&t.framesDecoded>0&&t.displayedFrames>0).length===n-1&&
 s.tracks.filter(t=>t.kind==='audio'&&t.packets>0&&t.decodedAmplitude>0.0001).length===n-1&&s.errors.length===0;}
const clients=[], contexts=[];
let browser, server, host, roomID, ended=false;
const evidence={gate:'MEDIA_LOOPBACK_'+count,startedAt:new Date().toISOString(),status:'RUNNING',
 scope:'Isolated normal-mode LiveKit 1.14.0, Chromium loopback, generated media. No physical device or public network acceptance.',
 versions:{livekitServer:'1.14.0',livekitClient:JSON.parse(fs.readFileSync(path.join(root,'node_modules/livekit-client/package.json'))).version,
 playwright:require('@playwright/test/package.json').version},
 conditions:{participants:count,video:{width:160,height:90,fps:5,codec:'vp8',maxBitrate:80000,simulcast:false},
 audio:{source:'oscillator',sampleRate:48000,maxBitrate:16000},TLS:'self-signed loopback certificate ignored in isolated browser contexts only',
 tokenAuthority:'Original producer owner-ticket CLI and single-use v2 invitation redemption',normalServerMode:true,cpuScope:'Owned LiveKit process; concurrent app test activity may also contribute',
 reconnectTrigger:'Official SDK internal testing hook full-reconnect; actual reconnect and media forwarding measured',
 roomModeration:'Real LiveKit RoomService RemoveParticipant and DeleteRoom through authenticated broker',
 existingJWTRevocation:'NOT ACCEPTED: LiveKit documents that self-hosted removal does not invalidate already-issued JWTs; this test verifies disconnection and denial of new broker grants only'},
 backendSourceHashes:Object.fromEntries(['broker.py','store.py','upstream_broker.py'].map(name=>[name,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,'server',name))).digest('hex')])),
 assertions:{},participants:[],measurements:{},failures:[]};
const output=path.join(here,'media-acceptance-'+count+'-'+Date.now()+'.json');
function phase(name){evidence.phase=name;fs.writeFileSync(output,JSON.stringify(evidence,null,2)+'\n',{mode:0o644});}
phase('starting');
const snapshotAll=()=>Promise.all(clients.map(c=>c.page.evaluate(()=>window.mediaAcceptance.snapshot())));
async function waitMedia(n, timeout=20000){
 const deadline=performance.now()+timeout;let last;
 while(performance.now()<deadline){
  last=await snapshotAll();
  if(last.every(s=>complete(s,n)))return last;
  await delay(300);
 }
 evidence.lastMediaState=last;
 throw new Error('Decoded full-mesh audio/video deadline exceeded for '+n+' participants');
}
try{
 const before=processStat(), cpuStart=performance.now();
 phase('launching-browser');
 const sdk=fs.readFileSync(require.resolve('livekit-client'));
 const browserJS=fs.readFileSync(path.join(here,'media-acceptance-browser.js'));
 server=http.createServer((req,res)=>{
  if(req.url==='/sdk.js'){res.writeHead(200,{'Content-Type':'application/javascript'});res.end(sdk);}
  else if(req.url==='/driver.js'){res.writeHead(200,{'Content-Type':'application/javascript'});res.end(browserJS);}
  else if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});
   res.end('<!doctype html><meta charset="UTF-8"><title>Generated media acceptance</title><script src="/sdk.js"></script><script src="/driver.js"></script>');}
  else {res.writeHead(404);res.end();}
 });
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 const origin='http://127.0.0.1:'+server.address().port;
 browser=await chromium.launch({headless:true,args:['--autoplay-policy=no-user-gesture-required',
  '--disable-background-timer-throttling','--disable-renderer-backgrounding','--disable-backgrounding-occluded-windows']});
 evidence.versions.chromium=browser.version();
 const ticket=path.join(runtime,'media-owner-'+crypto.randomBytes(8).toString('hex')+'.txt');
 try {
  execFileSync('python3',[path.join(root,'server/broker.py'),'--db',path.join(runtime,'meetings.sqlite3'),
   'issue-owner','--output',ticket],{stdio:'pipe',timeout:10000});
  check((fs.statSync(ticket).mode&0o777)===0o600,'Owner ticket is not mode 0600');
  const code=fs.readFileSync(ticket,'utf8').trim();
  host=await api('POST','/redeem',{code,role:'host',displayName:'Generated host',
   title:'Synthetic loopback acceptance '+count,admission:'hostApproval'});
 } finally {if(fs.existsSync(ticket))fs.unlinkSync(ticket);}
 roomID=host.roomID;check(host.admission==='admitted'&&!!host.token,'Host was not admitted');
 evidence.assertions.originalOwnerAuthority=true;
 async function startClient(grant,index){
  phase('joining-participant-'+index);
  const context=await browser.newContext({ignoreHTTPSErrors:true,viewport:{width:960,height:720}});
  contexts.push(context);
  const page=await context.newPage();
  page.on('pageerror',()=>evidence.failures.push('browser_page_error'));
  await page.goto(origin,{waitUntil:'load',timeout:10000});
  const started=performance.now();
  const timing=await page.evaluate(p=>window.mediaAcceptance.start(p),{url:grant.serverURL,token:grant.token,index});
  clients.push({page,context,grant,index});
  evidence.participants.push({index,...timing,startCallMs:Math.round(performance.now()-started)});
  phase('published-participant-'+index);
 }
 await startClient(host,0);
 for(let i=1;i<count;i++){
  if(i===count-1){
   if(count>2)await waitMedia(count-1);
   else await delay(500);
   evidence.measurements.beforeLateJoinReady=true;
  }
  const invite=i===1?{inviteCode:host.inviteCode}:await api('POST','/rooms/'+roomID+'/invites',{},host.sessionToken);
  const guest=await api('POST','/redeem',{code:invite.inviteCode,role:'guest',displayName:'Generated peer '+i});
  check(guest.admission==='waiting'&&guest.token===null,'Waiting guest received media credential');
  await api('POST','/media-token',{},guest.sessionToken,403);
  await api('POST','/rooms/'+roomID+'/members/'+guest.identity+'/admit',{},host.sessionToken);
  const media=await api('POST','/media-token',{},guest.sessionToken);
  await startClient({...guest,...media},i);
 }
 evidence.assertions.waitingGuestHasNoMediaToken=true;
 phase('waiting-full-mesh');
 const meshStart=performance.now();let mesh=await waitMedia(count);
 evidence.measurements.fullMeshAfterLastPublishMs=Math.round(performance.now()-meshStart);
 evidence.assertions.allParticipantsPublishedTwoTracks=true;
 evidence.assertions.everyRemoteVideoDecodedAndDisplayed=true;
 evidence.assertions.everyRemoteAudioDecodedNonzeroWaveform=true;
 evidence.assertions.lateJoinReceivedExistingPublishers=true;
 evidence.measurements.videoSubscriptions=count*(count-1);
 evidence.measurements.audioSubscriptions=count*(count-1);
 for(let i=0;i<mesh.length;i++){
  evidence.participants[i].firstAudioMs=mesh[i].firstAudioMs;
  evidence.participants[i].firstVideoMs=mesh[i].firstVideoMs;
 }
 // A finite five-second forwarding sample after all receivers report decoded media.
 phase('sampling-forwarding');
 const mediaBefore=mesh;const sampleStart=performance.now();await delay(5000);
 mesh=await snapshotAll();
 check(mesh.every(s=>complete(s,count)),'Full mesh did not remain healthy during sample');
 const sum=(arr,key)=>arr.reduce((a,s)=>a+s.tracks.reduce((b,t)=>b+(t[key]||0),0),0);
 const sampleMs=performance.now()-sampleStart;
 evidence.measurements.forwardingSample={durationMs:Math.round(sampleMs),
  receivedBytes:sum(mesh,'bytes')-sum(mediaBefore,'bytes'),
  decodedVideoFrames:sum(mesh,'framesDecoded')-sum(mediaBefore,'framesDecoded'),
  audioSamples:sum(mesh,'samples')-sum(mediaBefore,'samples')};
 check(evidence.measurements.forwardingSample.receivedBytes>0&&evidence.measurements.forwardingSample.decodedVideoFrames>0,
  'No continuing forwarded bytes/frames');
 phase('reconnecting-last-participant');
 const reconnectClient=clients[count-1], reconnectStart=performance.now();
 await reconnectClient.page.evaluate(()=>window.mediaAcceptance.reconnect());
 const reconnectDeadline=performance.now()+20000;let reconnected=false;
 while(performance.now()<reconnectDeadline){
  const s=await reconnectClient.page.evaluate(()=>window.mediaAcceptance.snapshot());
  if(s.events.some(e=>e.type==='Reconnected')){reconnected=true;break;}
  await delay(200);
 }
 check(reconnected,'SDK did not report actual reconnect completion');
 await waitMedia(count);
 evidence.measurements.fullReconnectAndMediaMs=Math.round(performance.now()-reconnectStart);
 evidence.assertions.sdkFullReconnectRestoredActualMedia=true;
 phase('removing-last-participant');
 const removeStart=performance.now();
 await api('POST','/rooms/'+roomID+'/members/'+reconnectClient.grant.identity+'/remove',{},host.sessionToken);
 await reconnectClient.page.waitForFunction(()=>window.mediaAcceptance.snapshot().then(s=>s.state==='disconnected'),null,{timeout:10000});
 await api('POST','/media-token',{},reconnectClient.grant.sessionToken,401);
 evidence.measurements.authorizedRemovalToDisconnectMs=Math.round(performance.now()-removeStart);
 evidence.assertions.realRoomServiceRemovalDisconnectedParticipant=true;
 evidence.assertions.removedSessionCannotMintToken=true;
 phase('ending-room');
 const endStart=performance.now();
 await api('POST','/rooms/'+roomID+'/end',{},host.sessionToken);ended=true;
 await Promise.all(clients.slice(0,-1).map(c=>c.page.waitForFunction(
  ()=>window.mediaAcceptance.snapshot().then(s=>s.state==='disconnected'),null,{timeout:10000})));
 evidence.measurements.authorizedEndToAllDisconnectMs=Math.round(performance.now()-endStart);
 evidence.assertions.realRoomServiceEndDisconnectedRemainingParticipants=true;
 const after=processStat(), cpuMs=performance.now()-cpuStart;
 evidence.measurements.livekitProcess={elapsedMs:Math.round(cpuMs),
  cpuSeconds:Math.round((after.cpuTicks-before.cpuTicks)/hz*1000)/1000,
  averagePercentOfOneCPU:Math.round(((after.cpuTicks-before.cpuTicks)/hz)/(cpuMs/1000)*1000)/10,
  rssBeforeKiB:before.rssKiB,rssAfterKiB:after.rssKiB};
 evidence.status='PASS';
} catch(error) {
 evidence.status='FAIL';evidence.failures.push(safe(error));
} finally {
 if(host&&roomID&&!ended){
  try{await api('POST','/rooms/'+roomID+'/end',{},host.sessionToken);evidence.cleanupRoomEnded=true;}
  catch(error){evidence.cleanupFailure=safe(error);}
 }
 for(const client of clients){try{await client.page.evaluate(()=>window.mediaAcceptance.stop());}catch{}}
 if(browser)await browser.close();
 if(server)await new Promise(resolve=>server.close(resolve));
 evidence.finishedAt=new Date().toISOString();
 fs.writeFileSync(output,JSON.stringify(evidence,null,2)+'\n',{mode:0o644});
 console.log(JSON.stringify({gate:evidence.gate,status:evidence.status,evidence:path.relative(root,output),
  assertions:evidence.assertions,measurements:evidence.measurements,failures:evidence.failures}));
 if(evidence.status!=='PASS')process.exitCode=1;
}
