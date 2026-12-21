import {chromium,expect} from '@playwright/test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {execFileSync} from 'node:child_process';

const root=process.cwd(),origin='http://127.0.0.1:4317',broker='http://127.0.0.1:4318';
const selected=new Set((process.env.LIFECYCLE_CASES??'cancel,denied,waiting,audio,reconnect,end').split(','));
const run='lifecycle-ui-'+Date.now(),out=path.join(root,'docs/evidence/ui',run);
fs.mkdirSync(out,{recursive:true});
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
const secrets=new Set(),contexts=[],hosts=[];
const report={run,startedAt:new Date().toISOString(),environment:'isolated-loopback',physicalDevice:false,publicInternet:false,syntheticIdentities:true,syntheticMedia:true,mediaSource:'Chromium fake device; real LiveKit RTC transport',ephemeralTestCertificateOnly:true,buildID:fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim(),driverSHA256:sha(fs.readFileSync(new URL(import.meta.url))),cases:[...selected],steps:[],screenshots:[],metrics:{},pageErrors:[]};
let browser;
function protect(value){for(const key of ['sessionToken','token','inviteCode','roomID','identity','hostIdentity'])if(typeof value?.[key]==='string')secrets.add(value[key]);return value;}
function clean(value){let text=String(value);for(const secret of secrets)if(secret.length>8)text=text.split(secret).join('[redacted]');return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/(access_token=)[^&\s"'<>]+/gi,'$1[redacted]').replace(/(Bearer\s+)[^\s"'<>]+/gi,'$1[redacted]').replace(/#invite=[^\s"']+/g,'#invite=[redacted]').slice(0,1800);}
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
async function snap(page,name){const file=path.join(out,name+'.png');await page.screenshot({path:file,fullPage:true,mask:[page.locator('input[type=password]')]});report.screenshots.push({path:path.relative(root,file),sha256:sha(fs.readFileSync(file))});save();}
async function diagnostic(page){return {media:await mediaState(page),ui:await page.evaluate(async()=>({permissions:{camera:(await navigator.permissions.query({name:'camera'})).state,microphone:(await navigator.permissions.query({name:'microphone'})).state},buttons:[...document.querySelectorAll('.lk-prejoin button,.media-controls button')].map(button=>({text:button.textContent,disabled:button.disabled,enabled:button.getAttribute('data-lk-enabled'),source:button.getAttribute('data-lk-source'),type:button.type})),alerts:[...document.querySelectorAll('[role=alert]')].map(alert=>alert.textContent)}))};}
async function step(name,fn,pages=[]){const start=performance.now();try{const evidence=await fn();report.steps.push({name,status:'PASS',durationMs:Math.round(performance.now()-start),...(evidence?{evidence}:{})});save();console.log(JSON.stringify(report.steps.at(-1)));return true;}catch(error){report.steps.push({name,status:'FAIL',durationMs:Math.round(performance.now()-start),error:clean(error.message),diagnostics:await Promise.all(pages.map(page=>diagnostic(page).catch(()=>({unavailable:true}))))});for(let index=0;index<pages.length;index++)await snap(pages[index],'failure-'+report.steps.length+'-'+index).catch(()=>{});save();console.log(JSON.stringify(report.steps.at(-1)));return false;}}
function deferred(){let resolve,reject;const promise=new Promise((yes,no)=>{resolve=yes;reject=no;});return {promise,resolve,reject};}
async function bounded(promise,label,timeout=20000){let timer;try{return await Promise.race([promise,new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error(label+' timed out')),timeout);})]);}finally{clearTimeout(timer);}}
function ownerCode(){const receipt=JSON.parse(execFileSync('python3',['tests/e2e/local-stack.py','issue-owner'],{cwd:root,encoding:'utf8'}));const code=fs.readFileSync(receipt.path,'utf8').trim();secrets.add(code);fs.unlinkSync(receipt.path);return code;}
async function rawAPI(session,suffix,body,method){const response=await fetch(broker+'/v2/rooms/'+session.roomID+'/'+suffix,{method:method??(body===undefined?'GET':'POST'),headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});let data;try{data=await response.json();}catch{data={error:'non-json'};}return {status:response.status,data};}
async function api(session,suffix,body,method){const result=await rawAPI(session,suffix,body,method);assert.equal(result.status,200,'Authorized fixture API '+suffix.split('/').at(-1)+' returned '+result.status+' '+(typeof result.data.error==='string'?result.data.error:'failure'));return result.data;}
async function closeRoom(session){if(session)await rawAPI(session,'end',{}).catch(()=>{});}
async function newPage(permissions=[]){
 const context=await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});
 contexts.push(context);await context.grantPermissions(permissions,{origin});
 await context.addInitScript(()=>{
  window.__lifecycle={media:[],signalCreated:0,signalOpened:0,signalClosed:0,sessionRefreshes:0,tracks:[],pcStates:[]};
  window.__lifecycleSockets=[];window.__lifecyclePeers=[];
  const gum=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
  navigator.mediaDevices.getUserMedia=async constraints=>{
   const entry={audio:!!constraints?.audio,video:!!constraints?.video,at:performance.now(),outcome:'pending'};
   window.__lifecycle.media.push(entry);
   try{const stream=await gum(constraints);entry.outcome='granted';entry.kinds=stream.getTracks().map(track=>track.kind);return stream;}
   catch(error){entry.outcome=error?.name??'error';throw error;}
  };
  const NativeSocket=window.WebSocket;
  window.WebSocket=class extends NativeSocket{
   constructor(url,protocols){
    if(protocols===undefined)super(url);else super(url,protocols);
    let signal=false;try{signal=new URL(String(url),location.href).pathname.startsWith('/rtc');}catch{}
    if(signal){window.__lifecycle.signalCreated++;window.__lifecycleSockets.push(this);this.addEventListener('open',()=>window.__lifecycle.signalOpened++);this.addEventListener('close',()=>window.__lifecycle.signalClosed++);}
   }
  };
  const NativePeer=window.RTCPeerConnection;
  window.RTCPeerConnection=class extends NativePeer{
   constructor(...args){super(...args);window.__lifecyclePeers.push(this);this.addEventListener('track',event=>window.__lifecycle.tracks.push({kind:event.track.kind,at:performance.now()}));this.addEventListener('connectionstatechange',()=>window.__lifecycle.pcStates.push({state:this.connectionState,at:performance.now()}));}
  };
  const nativeFetch=window.fetch.bind(window);
  window.fetch=async(...args)=>{const response=await nativeFetch(...args);try{const target=typeof args[0]==='string'?args[0]:args[0] instanceof URL?args[0].href:args[0].url;if(new URL(target,location.href).pathname==='/api/meetings/v2/session'&&response.ok)window.__lifecycle.sessionRefreshes++;}catch{}return response;};
 });
 const page=await context.newPage();page.on('pageerror',error=>{report.pageErrors.push(clean(error.message));save();});
 await page.goto(origin);await page.getByRole('button',{name:'English',exact:true}).click();
 return page;
}
async function prepare(page,role,code,name,admission='hostApproval'){
 if(role==='host')await page.getByRole('button',{name:'Start a session',exact:true}).click();
 await page.locator('[data-testid="invitation-code"]').fill(code);
 await page.locator('input[name=displayName]').fill(name);
 if(role==='host'){await page.getByLabel('Session title',{exact:true}).fill(name+' session');await page.getByLabel('Host approval required',{exact:true}).setChecked(admission==='hostApproval');}
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 await expect(page.getByRole('button',{name:'Enter session',exact:true})).toBeVisible();
 assert.equal(await page.evaluate(()=>window.__lifecycle.media.length),0,'Prejoin requested devices before explicit consent');
}
async function redeem(page){
 const wait=page.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/redeem'&&response.request().method()==='POST');
 await page.getByRole('button',{name:'Enter session',exact:true}).click();
 const response=await wait;const session=protect(await response.json());
 assert.equal(response.status(),200,'Authorized redemption failed: '+(typeof session.error==='string'?session.error:'unknown'));
 if(session.role==='host')hosts.push(session);
 return session;
}
async function connected(page){await expect(page.locator('.room-shell')).toBeVisible({timeout:20000});await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});}
async function ended(page){await expect(page.getByRole('heading',{name:'Your session has ended',exact:true})).toBeVisible({timeout:12000});}
async function panel(page,name,selector){if(!await page.locator(selector).isVisible())await page.locator('.rail').getByRole('button',{name:new RegExp('^'+name)}).click();}
async function endFromUI(page){page.once('dialog',dialog=>dialog.accept());const wait=page.waitForResponse(response=>new URL(response.url()).pathname.endsWith('/end')&&response.request().method()==='POST');await page.getByRole('button',{name:'End for everyone',exact:true}).click();assert.equal((await wait).status(),200);}

async function publications(session){
 const config=JSON.parse(fs.readFileSync(path.join(root,'.runtime/acceptance/broker.json'),'utf8'));
 assert.equal(config.allowLocalhost,true);assert.equal(config.adminURL,'http://127.0.0.1:18497');
 secrets.add(config.key);secrets.add(config.secret);
 const now=Math.floor(Date.now()/1000),b64=value=>Buffer.from(value).toString('base64url');
 const unsigned=b64('{"alg":"HS256","typ":"JWT"}')+'.'+b64(JSON.stringify({iss:config.key,sub:'lifecycle-readonly-observer',nbf:now-2,exp:now+30,video:{roomAdmin:true,room:session.roomID}}));
 const token=unsigned+'.'+crypto.createHmac('sha256',config.secret).update(unsigned).digest('base64url');secrets.add(token);
 const response=await fetch(config.adminURL+'/twirp/livekit.RoomService/GetParticipant',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify({room:session.roomID,identity:session.identity}),redirect:'error'});
 assert.equal(response.status,200,'Isolated read-only SFU observation must succeed');
 const participant=await response.json();assert.equal(participant.identity,session.identity);
 return (participant.tracks??[]).map(track=>({type:track.type??'AUDIO',source:track.source??'UNKNOWN',muted:!!track.muted}));
}
async function transportStats(page){
 return page.evaluate(async()=>{
  const result={outboundAudioBytes:0,outboundVideoBytes:0,inboundAudioBytes:0,inboundVideoBytes:0,videoFramesEncoded:0,videoFramesDecoded:0,liveAudioSenders:0,liveVideoSenders:0};
  for(const peer of window.__lifecyclePeers){
   for(const sender of peer.getSenders()){
    if(sender.track?.readyState==='live'){if(sender.track.kind==='video')result.liveVideoSenders++;else if(sender.track.kind==='audio')result.liveAudioSenders++;}
   }
   try{const stats=await peer.getStats();stats.forEach(row=>{
    const kind=row.kind??row.mediaType;
    if(row.type==='outbound-rtp'&&kind==='audio')result.outboundAudioBytes+=row.bytesSent??0;
    if(row.type==='outbound-rtp'&&kind==='video'){result.outboundVideoBytes+=row.bytesSent??0;result.videoFramesEncoded+=row.framesEncoded??0;}
    if(row.type==='inbound-rtp'&&kind==='audio')result.inboundAudioBytes+=row.bytesReceived??0;
    if(row.type==='inbound-rtp'&&kind==='video'){result.inboundVideoBytes+=row.bytesReceived??0;result.videoFramesDecoded+=row.framesDecoded??0;}
   });}catch{}
  }
  return result;
 });
}
async function mediaState(page){return page.evaluate(()=>({media:window.__lifecycle.media.map(({audio,video,outcome,kinds})=>({audio,video,outcome,kinds})),signalCreated:window.__lifecycle.signalCreated,signalOpened:window.__lifecycle.signalOpened,signalClosed:window.__lifecycle.signalClosed,sessionRefreshes:window.__lifecycle.sessionRefreshes,tracks:window.__lifecycle.tracks.map(item=>item.kind)}));}

try{
 browser=await chromium.launch({headless:true,channel:'chromium',args:['--use-fake-device-for-media-stream','--autoplay-policy=no-user-gesture-required','--disable-dev-shm-usage','--ignore-certificate-errors']});report.browser='Chromium '+browser.version();report.browserChannel='chromium (full Chromium new-headless; headless-shell cannot capture media in this environment)';
 if(selected.has('cancel')){
  const page=await newPage([]);const committed=deferred(),release=deferred();let captured,held=false,second;
  await page.route('**/api/meetings/v2/redeem',async route=>{
   if(held)return route.continue();held=true;
   try{const response=await route.fetch();captured=protect(await response.json());assert.equal(response.status(),200,'Cancelled request must actually commit before response is held');committed.resolve();await release.promise;await route.fulfill({response});}
   catch(error){committed.reject(error);await route.abort().catch(()=>{});}
  });
  await step('cancel a committed redemption, immediately join fresh, then drain old response',async()=>{
   await prepare(page,'host',ownerCode(),'Lifecycle cancelled host','open');
   await page.getByRole('button',{name:'Enter session',exact:true}).click();await bounded(committed.promise,'Canonical redemption commit');
   const cancelledAt=performance.now();await page.getByRole('button',{name:'Back',exact:true}).click();await expect(page.locator('.join-card')).toBeVisible();const cancelUIms=Math.round(performance.now()-cancelledAt);
   await prepare(page,'host',ownerCode(),'Lifecycle replacement host','open');second=await redeem(page);await connected(page);
   assert.ok(captured.roomID!==second.roomID,'Fresh invitation must create a different session');
   const before=await mediaState(page);
   const leave=page.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/rooms/'+captured.roomID+'/leave'&&response.request().method()==='POST',{timeout:12000});
   release.resolve();assert.equal((await leave).status(),200,'Late cancelled session must be explicitly left');
   const old=await fetch(broker+'/v2/session',{headers:{Authorization:'Bearer '+captured.sessionToken}});
   assert.equal(old.status,401,'Cancelled session must be deleted');
   assert.equal((await old.json()).error,'session_expired');
   const after=await mediaState(page);assert.equal(after.signalCreated,before.signalCreated,'Late result opened a second RTC connection');assert.equal(after.media.length,0);
   await expect(page.locator('.room-title h1')).toHaveText('Lifecycle replacement host session');await connected(page);
   await snap(page,'01-replacement-after-cancel-drain');
   return {cancelUIms,lateSessionLeaveStatus:200,oldSessionStatus:401,signalConnectionsAfterFreshJoin:after.signalCreated,mediaRequests:0};
  },[page]);
  release.resolve();await page.unroute('**/api/meetings/v2/redeem').catch(()=>{});await closeRoom(second);await page.context().close();
 }
 if(selected.has('denied')){
  const page=await newPage([]);let session;
  await step('browser permission denial is handled and user can join with both devices off',async()=>{
   await prepare(page,'host',ownerCode(),'Lifecycle denied devices');
   const permissions=await page.evaluate(async()=>({microphone:(await navigator.permissions.query({name:'microphone'})).state,camera:(await navigator.permissions.query({name:'camera'})).state}));
   assert.deepEqual(permissions,{microphone:'denied',camera:'denied'});
   const prejoin=page.locator('.lk-prejoin');
   for(const device of ['Camera','Microphone']){
    const before=await page.evaluate(()=>window.__lifecycle.media.length);
    await prejoin.getByRole('button',{name:device,exact:true}).click();
    await expect.poll(()=>page.evaluate(index=>window.__lifecycle.media.slice(index).some(entry=>entry.outcome==='NotAllowedError'),before)).toBe(true);
    await expect.poll(()=>page.evaluate(()=>window.__lifecycle.media.length)).toBeGreaterThan(before);
    await expect(page.locator('.inline-error[role=alert]')).toContainText('Device access was not granted');
    await prejoin.getByRole('button',{name:device,exact:true}).click();
   }
   const count=await page.evaluate(()=>window.__lifecycle.media.length);
   session=await redeem(page);await connected(page);
   assert.equal(await page.evaluate(()=>window.__lifecycle.media.length),count,'Joining with choices off requested a device');
   await expect(page.locator('.media-controls').getByRole('button',{name:'Microphone',exact:true})).toHaveAttribute('data-lk-enabled','false');
   await expect(page.locator('.media-controls').getByRole('button',{name:'Camera',exact:true})).toHaveAttribute('data-lk-enabled','false');
   const state=await mediaState(page);
   assert.ok(state.media.every(entry=>!['granted','pending'].includes(entry.outcome)));
   assert.ok(state.media.some(entry=>entry.audio&&!entry.video&&entry.outcome==='NotAllowedError'));
   assert.ok(state.media.some(entry=>entry.video&&!entry.audio&&entry.outcome==='NotAllowedError'));
   await snap(page,'02-denied-devices-room');
   return {permissionState:permissions,explicitDeniedRequests:state.media.filter(entry=>entry.outcome==='NotAllowedError').length,deviceConstraintFallbacks:state.media.filter(entry=>entry.outcome==='OverconstrainedError').length,implicitJoinDeviceRequests:0};
  },[page]);
  await closeRoom(session);await page.context().close();
 }
 if(selected.has('waiting')){
  const host=await newPage([]),guest=await newPage([]);let hs;
  await step('ending a room terminates a guest still waiting for admission',async()=>{
   await prepare(host,'host',ownerCode(),'Lifecycle waiting host');hs=await redeem(host);await connected(host);
   await prepare(guest,'guest',hs.inviteCode,'Lifecycle waiting guest');const gs=await redeem(guest);
   assert.equal(gs.admission,'waiting');assert.equal(gs.token,null);
   await expect(guest.getByRole('heading',{name:'You’re nearly there',exact:true})).toBeVisible();
   const before=await mediaState(guest);assert.equal(before.signalCreated,0);assert.equal(before.media.length,0);
   await endFromUI(host);await ended(host);await ended(guest);
   const canonical=await fetch(broker+'/v2/session',{headers:{Authorization:'Bearer '+gs.sessionToken}});const state=await canonical.json();
   assert.equal(canonical.status,200);assert.equal(state.room.ended,true);
   const protectedRoom=await rawAPI(gs,'members');assert.equal(protectedRoom.status,410);assert.equal(protectedRoom.data.error,'room_ended');
   await snap(guest,'03-waiting-room-ended');
   return {sessionStatus:200,canonicalEnded:true,protectedRoomStatus:410,protectedRoomCode:'room_ended',waitingMediaRequests:0,waitingSignalConnections:0};
  },[host,guest]);
  await closeRoom(hs);await host.context().close();await guest.context().close();
 }
 if(['audio','reconnect','end'].some(item=>selected.has(item))){
  const mic=selected.has('audio')||selected.has('reconnect');
  const host=await newPage(mic?['microphone']:[]),guest=await newPage([]);let hs,gs,ready=false;
  try{
   await prepare(host,'host',ownerCode(),'Lifecycle media host','open');
   if(mic){await host.locator('.lk-prejoin').getByRole('button',{name:'Microphone',exact:true}).click();await expect.poll(()=>host.evaluate(()=>window.__lifecycle.media.some(entry=>entry.outcome==='granted'))).toBe(true);}
   hs=await redeem(host);await connected(host);await prepare(guest,'guest',hs.inviteCode,'Lifecycle media guest');gs=await redeem(guest);await connected(guest);ready=true;
  }catch(error){report.steps.push({name:'authorized setup for media/reconnect/terminal regression',status:'FAIL',error:clean(error.message),diagnostics:await diagnostic(host)});await snap(host,'failure-media-setup');save();}
  if(ready&&selected.has('audio'))await step('explicit audio-only choice sends real RTC audio without camera capture',async()=>{
   await expect(host.locator('.media-controls').getByRole('button',{name:'Microphone',exact:true})).toHaveAttribute('data-lk-enabled','true');
   await expect(host.locator('.media-controls').getByRole('button',{name:'Camera',exact:true})).toHaveAttribute('data-lk-enabled','false');
   await expect.poll(()=>guest.evaluate(()=>window.__lifecycle.tracks.filter(item=>item.kind==='audio').length),{timeout:15000}).toBeGreaterThan(0);
   let received=0;
   await expect.poll(async()=>{received=await guest.evaluate(async()=>{let total=0;for(const peer of window.__lifecyclePeers){try{const stats=await peer.getStats();stats.forEach(row=>{if(row.type==='inbound-rtp'&&(row.kind==='audio'||row.mediaType==='audio'))total+=row.bytesReceived??0;});}catch{}}return total;});return received;},{timeout:15000}).toBeGreaterThan(0);
   const sender=await mediaState(host),receiver=await mediaState(guest);
   assert.ok(sender.media.length>0&&sender.media.every(entry=>entry.audio&&!entry.video&&entry.outcome==='granted'));
   assert.equal(receiver.media.length,0);
   const samples=[],sampleStart=performance.now();
   for(let index=0;index<4;index++){
    if(index)await new Promise(resolve=>setTimeout(resolve,500));
    const [hostStats,guestStats,published]=await Promise.all([transportStats(host),transportStats(guest),publications(hs)]);
    samples.push({offsetMs:Math.round(performance.now()-sampleStart),host:hostStats,guest:guestStats,publications:published});
    assert.equal(published.filter(track=>track.type==='VIDEO'||track.type===1).length,0,'SFU has a video publication in an audio-only room');
    assert.ok(published.some(track=>(track.type==='AUDIO'||track.type===0)&&(track.source==='MICROPHONE'||track.source===2)&&!track.muted),'SFU microphone publication must be active');
    assert.equal(hostStats.liveVideoSenders,0,'No local video track may be owned by an RTC sender');
    assert.equal(hostStats.outboundVideoBytes,0);assert.equal(hostStats.videoFramesEncoded,0);
    assert.equal(guestStats.inboundVideoBytes,0);assert.equal(guestStats.videoFramesDecoded,0);
    await expect(host.locator('.media-controls').getByRole('button',{name:'Camera',exact:true})).toHaveAttribute('data-lk-enabled','false');
   }
   const inboundAudioDelta=samples.at(-1).guest.inboundAudioBytes-samples[0].guest.inboundAudioBytes;
   assert.ok(inboundAudioDelta>0,'Actual audio bytes must continue arriving during the measurement window');
   await snap(host,'04-audio-only');
   return {explicitAudioCaptureRequests:sender.media.length,cameraCaptureRequests:0,remoteInboundAudioBytes:received,remoteRawVideoTrackEvents:receiver.tracks.filter(kind=>kind==='video').length,actualVideoPublications:0,localVideoSenders:0,inboundVideoBytes:0,videoFramesDecoded:0,inboundAudioDeltaBytes:inboundAudioDelta,measurementWindowMs:Math.round(performance.now()-sampleStart),samples,physicalMicrophoneTest:false};
  },[host,guest]);
  if(ready&&selected.has('reconnect'))await step('real signal loss reconnects, refetches canonical session and preserves explicit mute',async()=>{
   const toggle=host.locator('.media-controls').getByRole('button',{name:'Microphone',exact:true});
   if(await toggle.getAttribute('data-lk-enabled')==='true')await toggle.click();
   await expect(toggle).toHaveAttribute('data-lk-enabled','false');
   const before=await mediaState(host);const start=performance.now();
   await host.context().setOffline(true);
   const forcedClosures=await host.evaluate(()=>{let count=0;for(const socket of window.__lifecycleSockets)if(socket.readyState===WebSocket.OPEN){socket.close(4000,'isolated lifecycle transport loss');count++;}return count;});
   await expect.poll(()=>host.evaluate(()=>window.__lifecycle.signalClosed),{timeout:12000}).toBeGreaterThan(before.signalClosed);
   await expect(host.locator('.connection-notice')).toBeVisible({timeout:12000});
   await host.context().setOffline(false);
   await expect.poll(()=>host.evaluate(()=>window.__lifecycle.signalOpened),{timeout:30000}).toBeGreaterThan(before.signalOpened);
   await expect.poll(()=>host.evaluate(()=>window.__lifecycle.sessionRefreshes),{timeout:30000}).toBeGreaterThan(before.sessionRefreshes);
   await connected(host);await expect(toggle).toHaveAttribute('data-lk-enabled','false');
   await expect(host.locator('.media-controls').getByRole('button',{name:'Camera',exact:true})).toHaveAttribute('data-lk-enabled','false');
   const after=await mediaState(host);assert.equal(after.media.length,before.media.length,'Reconnect reopened a device without a new device action');
   const canonical=await api(hs,'state');assert.equal(canonical.self.identity,hs.identity);assert.equal(canonical.self.admission,'admitted');
   await snap(host,'05-reconnected-muted');
   return {transport:'real signalling WebSocket closed and reopened; not a physical network test',forcedSocketClosures:forcedClosures,closedDelta:after.signalClosed-before.signalClosed,openedDelta:after.signalOpened-before.signalOpened,canonicalSessionRefreshDelta:after.sessionRefreshes-before.sessionRefreshes,newDeviceRequests:0,reconnectMs:Math.round(performance.now()-start)};
  },[host,guest]);
  if(ready&&selected.has('end'))await step('host end after presenter transfer terminates both active clients',async()=>{
   await host.context().setOffline(false);
   await panel(host,'People','.people-list');
   await host.locator('.people-list article').filter({hasText:'Lifecycle media guest'}).getByRole('button',{name:'Make presenter',exact:true}).click();
   await expect.poll(async()=>(await api(hs,'state')).presenterIdentity).toBe(gs.identity);
   const guestLeave=guest.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/rooms/'+gs.roomID+'/leave'&&response.request().method()==='POST',{timeout:15000});
   const start=performance.now();await endFromUI(host);await ended(host);await ended(guest);
   assert.equal((await guestLeave).status(),200,'Terminal room cleanup must drain the admitted session');
   const canonical=await fetch(broker+'/v2/session',{headers:{Authorization:'Bearer '+gs.sessionToken}});const state=await canonical.json();
   assert.equal(canonical.status,401);assert.equal(state.error,'session_expired');
   await snap(guest,'06-transferred-presenter-room-ended');
   return {endStatus:200,guestCleanupStatus:200,deletedSessionStatus:401,bothClientsEnded:true,endToGuestUIMs:Math.round(performance.now()-start)};
  },[host,guest]);
  await closeRoom(hs);await host.context().close();await guest.context().close();
 }
}catch(error){report.steps.push({name:'lifecycle harness execution',status:'FAIL',error:clean(error.message)});save();}
finally{
 for(const session of hosts)await closeRoom(session);
 for(const context of contexts)await context.close().catch(()=>{});
 await browser?.close().catch(()=>{});
 report.finishedAt=new Date().toISOString();
 report.buildUnchanged=fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim()===report.buildID;
 report.status=report.steps.every(item=>item.status==='PASS')&&report.pageErrors.length===0&&report.buildUnchanged?'PASS':'FAIL';
 save();console.log(JSON.stringify({status:report.status,steps:report.steps.length,pageErrors:report.pageErrors.length,buildUnchanged:report.buildUnchanged,report:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
