import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {installRTCStatsMetadata} from './rtc-stats-metadata.mjs';
const {firefox,expect}=createRequire(process.env.MEETINGS_PLAYWRIGHT_PACKAGE)('@playwright/test');
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';

const root=fs.realpathSync(process.env.MEETINGS_SOURCE_ROOT),artifact=fs.realpathSync(process.env.MEETINGS_WEB_ARTIFACT),outputRoot=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..'),origin='http://127.0.0.1:4317',broker='http://127.0.0.1:4318';
const engine=process.argv[2];
assert.ok(engine==='firefox'&&process.argv.length===5&&process.argv[3]==='--binding','Usage: node tests/e2e/study-sync-firefox-v4.mjs firefox --binding <root-approved-build-binding.json>');
const bindingFile=fs.realpathSync(path.resolve(root,process.argv[4]));
assert.ok(bindingFile.startsWith(outputRoot+path.sep),'The explicit binding file must be inside this checkout');
const bindingBytes=fs.readFileSync(bindingFile),binding=JSON.parse(bindingBytes);
assert.equal(binding.schemaVersion,1);assert.equal(binding.kind,'itorah-meetings-final-scroll-binding');
for(const key of ['expectedBuildSourceSHA256','expectedBuildArtifactSHA256','expectedCompiledPageSHA256'])assert.match(binding[key]??'',/^[a-f0-9]{64}$/,key+' must come from the approved new build receipt');
assert.match(binding.expectedProductSourceCommit??'',/^[a-f0-9]{40}$/);
assert.match(binding.expectedBuildID??'',/^[A-Za-z0-9_-]{1,80}$/);assert.notEqual(binding.expectedBuildID,'MjVIBoNvwi3t5QJLTngEJ','The pre-fix build is not accepted for final scroll regression');
assert.ok(Number.isInteger(binding.expectedBuildInvocation)&&binding.expectedBuildInvocation>0);
assert.ok(Number.isInteger(binding.expectedSourceInputCount)&&binding.expectedSourceInputCount>38,'The new inventory must include the added navigation module');
assert.ok(typeof binding.requiredStudyNavigationPath==='string'&&binding.requiredStudyNavigationPath.endsWith('/studyNavigation.ts'));
assert.ok(typeof binding.evidenceDirectory==='string'&&binding.evidenceDirectory.startsWith('docs/evidence/build/'));
assert.ok(path.resolve(root,binding.evidenceDirectory).startsWith(path.join(root,'docs/evidence/build')+path.sep));
const run='study-sync-firefox-v4-'+engine+'-'+Date.now(),out=path.join(outputRoot,'docs/evidence/ui',run);
fs.mkdirSync(out,{recursive:true});
const hash=value=>crypto.createHash('sha256').update(value).digest('hex'),secrets=new Set(),contexts=[],events=[];
const started=performance.now();
const report={run,startedAt:new Date().toISOString(),environment:'isolated-loopback',physicalDevice:false,publicInternet:false,syntheticIdentities:true,mediaEnabled:false,buildID:fs.readFileSync(path.join(artifact,'BUILD_ID'),'utf8').trim(),commit:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),steps:[],screenshots:[],pageErrors:[],studyEvents:events};
const compiledSHA=hash(fs.readFileSync(path.join(artifact,'server/app/page.js')));
const originalDriverPath='tests/e2e/study-sync-ui.mjs',originalDriverSHA='3318d975d1720e6e921c4383ebc68c491405a88f2793d63be4bb59eb1d1db047';
const buildEvidence=binding.evidenceDirectory,buildSourceBytes=fs.readFileSync(path.join(root,buildEvidence,'build-source.json')),buildArtifactBytes=fs.readFileSync(path.join(root,buildEvidence,'build-artifact.json'));
const buildSource=JSON.parse(buildSourceBytes),buildArtifact=JSON.parse(buildArtifactBytes),sourceInputs=Object.keys(buildSource.source);
report.engine=engine;report.originalDriver={path:originalDriverPath,sha256:hash(fs.readFileSync(path.join(root,originalDriverPath)))};
report.buildBinding={evidenceDirectory:buildEvidence,buildInvocation:binding.expectedBuildInvocation,productSourceCommit:binding.expectedProductSourceCommit,buildSourceSHA256:hash(buildSourceBytes),buildArtifactSHA256:hash(buildArtifactBytes),compiledPageSHA256:compiledSHA,headIsNotProductBinding:true,bindingFile:path.relative(root,bindingFile),bindingFileSHA256:hash(bindingBytes),requiredStudyNavigationPath:binding.requiredStudyNavigationPath,sourceInputCount:sourceInputs.length};
report.sourceInputs=Object.fromEntries(sourceInputs.map(rel=>[rel,hash(fs.readFileSync(path.join(root,rel)))]));
report.transports={};report.ownerTicketRequests=0;report.roomCreated=false;
const backendPaths=['server/store.py','server/broker.py'];
report.backendSource=Object.fromEntries(backendPaths.map(rel=>[rel,hash(fs.readFileSync(path.join(root,rel)))]));
report.browserProfile={temporaryPlaywrightProfile:true,firefoxPreferences:{},loopbackFixtureOverride:false,defaultBrowserAcceptanceClaimed:false,firefoxDefaultPreferences:true};
report.diagnosticsPolicy={console:'type, recognized category and error-code metadata only',network:'known endpoint templates, scheme and status only',ice:'state, candidate type/protocol/address class only',excluded:['raw console text','query strings','tokens','SDP','WebSocket frames','complete IP addresses','candidate strings']};
report.consoleMetadata=[];report.networkMetadata=[];
const fixtures=[
 {path:'upstream/livekit-meet/LICENSE',filename:'LiveKit-Meet-LICENSE.txt',title:'LiveKit Meet · Apache license',license:'Apache-2.0'},
 {path:'node_modules/livekit-client/LICENSE',filename:'LiveKit-Client-LICENSE.txt',title:'LiveKit Client · Apache license',license:'Apache-2.0'}
].map((source,index)=>({...source,bytes:fs.readFileSync(index===0?path.join(root,source.path):process.env.MEETINGS_LIVEKIT_CLIENT_LICENSE)}));
report.selectedFiles=fixtures.map(source=>({path:source.path,filename:source.filename,title:source.title,license:source.license,sha256:hash(source.bytes),bytes:source.bytes.length,contentModified:false}));
assert.notEqual(report.selectedFiles[0].sha256,report.selectedFiles[1].sha256);
let browser,host,guest,hs,gs,shareA,shareB;
function clean(value){let text=String(value);for(const secret of secrets)if(secret.length>8)text=text.split(secret).join('[redacted]');if(/(?:^|\n)(?:v=0|a=(?:ice|candidate|fingerprint)|m=(?:audio|video|application))|["']sdp["']\s*:/.test(text))return '[redacted media negotiation detail]';return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/(access_token=)[^&\s"'<>]+/gi,'$1[redacted]').replace(/(Bearer\s+)[^\s"'<>]+/gi,'$1[redacted]').replace(/\b(?:https?|wss?):\/\/[^\s"'<>]+/gi,'[redacted endpoint]').replace(/\b(?:\d{1,3}\.){3}\d{1,3}\b/g,'[redacted IP]').replace(/(?<![A-Za-z0-9])(?:[A-Fa-f0-9]{0,4}:){2,}[A-Fa-f0-9:.]{0,39}(?![A-Za-z0-9])/g,'[redacted IP]').slice(0,2600);}
function protect(value){for(const key of ['sessionToken','token','inviteCode','roomID','identity','hostIdentity','id'])if(typeof value?.[key]==='string')secrets.add(value[key]);return value;}
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
function logMetadata(value){
 const text=String(value),categories=[];
 for(const [name,pattern] of [
  ['peer-connection-establishment',/could not establish pc connection|peer connection.*(?:fail|error)|connection state.*failed/i],
  ['signal-connection',/signal(?:ing)? connection|websocket/i],
  ['ice-failure',/\bice\b.*(?:fail|error|timeout)|(?:fail|error).*\bice\b/i],
  ['connection-timeout',/connection.*timed? ?out|connection.*timeout|server ping timed out/i],
  ['certificate',/certificate|\bssl\b|\btls\b/i],
  ['permission',/permission|notallowed/i]
 ])if(pattern.test(text))categories.push(name);
 const codes=[...new Set(text.match(/\b(?:NS_ERROR_[A-Z0-9_]+|ERR_[A-Z0-9_]+|(?:Connection|Network|Timeout|NotSupported|Security|Type|InvalidState|NotAllowed)Error)\b/g)??[])].slice(0,8);
 return {categories:categories.length?categories:['other'],codes,characters:text.length};
}
function networkTarget(raw){
 try{
  const value=new URL(raw),pathname=value.pathname;
  const scheme=['http:','https:','ws:','wss:'].includes(value.protocol)?value.protocol:'other';
  if(pathname==='/rtc'||pathname==='/rtc/v1')return {channel:'livekit-signal',route:pathname,scheme};
  const prefix='/api/meetings/v2';
  if(!pathname.startsWith(prefix+'/'))return null;
  const rest=pathname.slice(prefix.length);
  if(['/redeem','/session','/media-token'].includes(rest))return {channel:'canonical-api',route:prefix+rest,scheme};
  const room=rest.match(/^\/rooms\/[^/]+(?:\/(.*))?$/);
  if(!room)return {channel:'canonical-api',route:prefix+'/:resource',scheme};
  const known=new Set(['state','members','admit','remove','role','presenter','invites','end','leave','shares','study','uploads','chunks','complete','retry','files','notes','chat','typing','read','edit','delete','reaction','pin']);
  const tail=(room[1]??'').split('/').filter(Boolean).map(part=>known.has(part)?part:':id').join('/');
  return {channel:'canonical-api',route:prefix+'/rooms/:room'+(tail?'/'+tail:''),scheme};
 }catch{return null;}
}
function recordNetwork(actor,kind,raw,extra={}){
 const target=networkTarget(raw);if(target&&report.networkMetadata.length<200)report.networkMetadata.push({actor,kind,atMs:Math.round(performance.now()-started),...target,...extra});
}
function remainingCapacity(){
 const script="import sqlite3,time,json,sys,pathlib; p=pathlib.Path(sys.argv[1]); db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True); now=int(time.time()); used=db.execute('SELECT count(*) FROM rooms WHERE issued>=?',(now-86400,)).fetchone()[0]; db.close(); print(json.dumps({'observedUnix':now,'cap':16,'windowSeconds':86400,'used':used,'remaining':16-used,'readOnly':True}))";
 return JSON.parse(execFileSync('python3',['-c',script,path.join(root,'.runtime/acceptance/meetings.sqlite3')],{encoding:'utf8'}));
}
function verifyOwnedStack(){
 const receipt=fs.realpathSync(process.env.MEETINGS_OWNED_STACK_RECEIPT);
 assert.ok(receipt.startsWith(path.join(outputRoot,'.runtime/firefox-v4')+path.sep),'Fresh owned stack proof required');
 const proof=JSON.parse(fs.readFileSync(receipt));
 assert.equal(proof.kind,'orly-v4-owned-firefox-stack');assert.equal(proof.state,'active');
 assert.equal(proof.sourceRoot,root);assert.equal(proof.artifactRoot,artifact);
 assert.equal(proof.databasePath,path.join(root,'.runtime/acceptance/meetings.sqlite3'));
 assert.equal(proof.roomLimit,16);assert.equal(proof.windowSeconds,86400);
 assert.equal(proof.driverSHA256,report.driverSHA256);
 const age=Date.now()-Date.parse(proof.createdAtUTC);assert.ok(age>=0&&age<240000,'Owned stack proof expired');
 assert.deepEqual(proof.processes.map(x=>x.name).sort(),['broker','livekit','tls','web']);
 for(const row of proof.processes){
  assert.ok(Number.isInteger(row.pid)&&row.pid>1);
  const stat=fs.readFileSync('/proc/'+row.pid+'/stat','utf8').replace(/^[\s\S]*\) /,'').trim().split(/\s+/);
  assert.equal(stat[19],row.start);assert.notEqual(stat[0],'Z');
  assert.equal(hash(fs.readFileSync('/proc/'+row.pid+'/cmdline')),row.commandSHA256);
 }
 return {verified:true,createdAtUTC:proof.createdAtUTC,processes:proof.processes.map(x=>({name:x.name,pid:x.pid,start:x.start}))};
}
function ownerCode(){
 report.ownedStack=verifyOwnedStack();
 assert.equal(report.ownerTicketRequests,0,'At most one owner ticket may be issued per engine run');
 report.capacityBeforeIssue=remainingCapacity();save();assert.ok(report.capacityBeforeIssue.remaining>=1,'Original room capacity is exhausted; no ticket or room created');
 report.ownerTicketRequests++;save();
 const ticket=path.join(outputRoot,'.runtime/firefox-v4','owner-'+crypto.randomUUID()+'.txt');
 execFileSync('python3',[path.join(root,'server/broker.py'),'--db',path.join(root,'.runtime/acceptance/meetings.sqlite3'),'issue-owner','--output',ticket],{encoding:'utf8'});
 report.ownerTicketIssued=true;save();
 const code=fs.readFileSync(ticket,'utf8').trim();secrets.add(code);fs.unlinkSync(ticket);return code;
}
async function rawAPI(session,suffix,body,method,signal){
 const response=await fetch(broker+'/v2/rooms/'+session.roomID+'/'+suffix,{method:method??(body===undefined?'GET':'POST'),headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body),signal});
 let data;try{data=await response.json();}catch{data={error:'non-json'};}return {status:response.status,data};
}
async function api(session,suffix,body,method){const result=await rawAPI(session,suffix,body,method);assert.equal(result.status,200,'Canonical fixture API '+suffix.split('/').at(-1)+' returned '+result.status+' '+(typeof result.data.error==='string'?result.data.error:'failure'));return result.data;}
async function state(){return api(hs,'state');}
const count=actor=>events.filter(event=>!actor||event.actor===actor).length;
async function snap(page,name){const file=path.join(out,name+'.png');await page.screenshot({path:file,fullPage:true,mask:[page.locator('input[type=password]')]});report.screenshots.push({path:path.relative(root,file),sha256:hash(fs.readFileSync(file))});save();}
async function scrollState(page){
 return page.locator('.reader-scroll').evaluate(element=>({top:element.scrollTop,height:element.scrollHeight,client:element.clientHeight,fraction:element.scrollTop/Math.max(1,element.scrollHeight-element.clientHeight)}));
}
async function diagnostics(page){
 const heading=page.locator('.reader-heading h2'),scroller=page.locator('.reader-scroll');
 return {rtcStats:await page.evaluate(()=>window.__studyRTCStatsMetadata?.()).catch(()=>null),transport:await page.evaluate(()=>window.__studyEngineTransport?.()).catch(()=>null),deviceRequests:await page.evaluate(()=>window.__studySyncGUM).catch(()=>null),heading:await heading.count()?await heading.textContent({timeout:1000}).catch(()=>null):null,scroll:await scroller.count()?await scrollState(page).catch(()=>null):null,following:await page.getByRole('button',{name:'Read independently',exact:true}).count(),selectedTabs:await page.getByRole('tab',{selected:true}).allTextContents(),pointer:await page.locator('.study-pointer').evaluateAll(elements=>elements.map(element=>({left:element.style.left,top:element.style.top})))};
}
async function safeState(){
 if(!hs)return null;try{const value=await state();return {sequence:value.studySequence,presenterEpoch:value.presenterEpoch,selectedSourceHash:value.study?.event.anchor.contentHash??null,scroll:value.study?.event.anchor.scroll??null,pointer:value.study?.event.anchor.pointer??null};}catch{return null;}
}
async function step(name,fn){
 const start=performance.now();
 try{const evidence=await fn();report.steps.push({name,status:'PASS',durationMs:Math.round(performance.now()-start),evidence});save();console.log(JSON.stringify(report.steps.at(-1)));return true;}
 catch(error){report.steps.push({name,status:'FAIL',durationMs:Math.round(performance.now()-start),error:clean(error.message),diagnostics:{host:host?await diagnostics(host).catch(()=>null):null,guest:guest?await diagnostics(guest).catch(()=>null):null,canonical:await safeState()}});for(const [page,label] of [[host,'host'],[guest,'guest']])if(page&&!page.isClosed())await snap(page,'failure-'+report.steps.length+'-'+label).catch(()=>{});save();console.log(JSON.stringify(report.steps.at(-1)));return false;}
}
async function newPage(actor){
 const context=await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});contexts.push(context);
 await context.addInitScript(installRTCStatsMetadata);
  await context.addInitScript(()=>{window.__studySyncGUM=0;const gum=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);navigator.mediaDevices.getUserMedia=(...args)=>{window.__studySyncGUM++;return gum(...args);};});
 await context.addInitScript(()=>{
  const NativePC=window.RTCPeerConnection,NativeWS=window.WebSocket,peers=[],signals=[],began=performance.now();
  const stamp=()=>Math.round(performance.now()-began),append=(items,value)=>{if(items.length<100)items.push({atMs:stamp(),...value});};
  const addressClass=value=>{
   if(!value)return 'unavailable';const address=String(value).toLowerCase();
   if(address==='::1'||/^127\./.test(address))return 'loopback';
   if(address.endsWith('.local'))return 'mdns';
   if(/^10\.|^192\.168\.|^172\.(1[6-9]|2[0-9]|3[01])\.|^(?:fc|fd|fe80):/i.test(address))return 'private-or-local';
   return 'other';
  };
  if(NativePC)window.RTCPeerConnection=new Proxy(NativePC,{construct(target,args,newTarget){
   const pc=Reflect.construct(target,args,newTarget),record={pc,events:[],candidates:[],errors:[]};peers.push(record);
   const state=kind=>append(record.events,{kind,connection:pc.connectionState,ice:pc.iceConnectionState,signalling:pc.signalingState,gathering:pc.iceGatheringState});
   state('created');
   for(const kind of ['connectionstatechange','iceconnectionstatechange','signalingstatechange','icegatheringstatechange'])pc.addEventListener(kind,()=>state(kind));
   pc.addEventListener('icecandidate',event=>{
    if(!event.candidate){append(record.events,{kind:'candidate-gathering-complete'});return;}
    const candidate=event.candidate;
    append(record.candidates,{type:['host','srflx','prflx','relay'].includes(candidate.type)?candidate.type:'unknown',protocol:['udp','tcp'].includes(candidate.protocol)?candidate.protocol:'unknown',tcpType:['active','passive','so'].includes(candidate.tcpType)?candidate.tcpType:null,addressClass:addressClass(candidate.address)});
   });
   pc.addEventListener('icecandidateerror',event=>append(record.errors,{code:Number.isInteger(event.errorCode)?event.errorCode:null}));
   return pc;
  }});
  if(NativeWS)window.WebSocket=new Proxy(NativeWS,{construct(target,args,newTarget){
   const ws=Reflect.construct(target,args,newTarget);
   try{
    const route=new URL(String(args[0]),location.href).pathname;
    if(route==='/rtc'||route==='/rtc/v1'){
     const record={ws,route,events:[]};signals.push(record);append(record.events,{kind:'created'});
     ws.addEventListener('open',()=>append(record.events,{kind:'open'}));
     ws.addEventListener('close',event=>append(record.events,{kind:'close',code:event.code,wasClean:event.wasClean}));
     ws.addEventListener('error',()=>append(record.events,{kind:'error'}));
    }
   }catch{}
   return ws;
  }});
  const observerIntegrity={nativePeerConnectionAvailable:typeof NativePC==='function',nativeWebSocketAvailable:typeof NativeWS==='function',peerConnectionPrototypePreserved:!NativePC||window.RTCPeerConnection.prototype===NativePC.prototype,peerConnectionStaticPreserved:!NativePC||window.RTCPeerConnection.generateCertificate===NativePC.generateCertificate,webSocketPrototypePreserved:!NativeWS||window.WebSocket.prototype===NativeWS.prototype,webSocketConstantsPreserved:!NativeWS||['CONNECTING','OPEN','CLOSING','CLOSED'].every(key=>window.WebSocket[key]===NativeWS[key])};
  window.__studyEngineTransport=()=>({observerIntegrity,peerConnections:peers.length,states:peers.map(({pc,events,candidates,errors})=>({connection:pc.connectionState,ice:pc.iceConnectionState,signalling:pc.signalingState,gathering:pc.iceGatheringState,events,candidates,errors})),liveConnectedPeers:peers.filter(({pc})=>pc.connectionState==='connected'||['connected','completed'].includes(pc.iceConnectionState)).length,signalConnections:signals.length,signalStates:signals.map(({ws,route,events})=>({route,readyState:ws.readyState,events})),openSignals:signals.filter(({ws})=>ws.readyState===NativeWS.OPEN).length});
 });
 const page=await context.newPage();page.on('pageerror',error=>{report.pageErrors.push({actor,name:error.name,...logMetadata(error.message)});save();});
 page.on('console',message=>{if(report.consoleMetadata.length<100&&['error','warning'].includes(message.type()))report.consoleMetadata.push({actor,type:message.type(),atMs:Math.round(performance.now()-started),...logMetadata(message.text())});});
 page.on('requestfailed',request=>recordNetwork(actor,'failed',request.url(),{method:request.method(),failure:logMetadata(request.failure()?.errorText??'unavailable')}));
 page.on('response',response=>{if(response.status()>=400)recordNetwork(actor,'http-error',response.url(),{method:response.request().method(),status:response.status()});});
 page.on('request',request=>{
  if(request.method()!=='POST'||!new URL(request.url()).pathname.endsWith('/study'))return;
  const value=request.postDataJSON(),event=value.event;
  events.push({actor,atMs:Math.round(performance.now()-started),eventHash:hash(event.eventID),sequence:event.sequence,presenterEpoch:event.presenterEpoch,kind:event.kind,contentHash:event.anchor.contentHash,locationID:event.anchor.locationID,scroll:event.anchor.scroll??null,pointer:event.anchor.pointer??null,tabID:event.anchor.tabID??null,status:null});
 });
 page.on('response',response=>{
  const request=response.request();if(request.method()!=='POST'||!new URL(response.url()).pathname.endsWith('/study'))return;
  const event=request.postDataJSON().event,item=events.find(item=>item.actor===actor&&item.eventHash===hash(event.eventID));if(item)item.status=response.status();
 });
 await page.goto(origin);await page.getByRole('button',{name:'English',exact:true}).click();return page;
}
async function join(page,role,code,name){
 if(role==='host')await page.getByRole('button',{name:'Start a session',exact:true}).click();
 await page.getByTestId('invitation-code').fill(code);await page.locator('input[name=displayName]').fill(name);
 if(role==='host'){await page.getByLabel('Session title',{exact:true}).fill('Selected-source synchronization acceptance');await page.getByLabel('Host approval required',{exact:true}).uncheck();}
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 const wait=page.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/redeem'&&response.request().method()==='POST');
 await page.getByRole('button',{name:'Enter session',exact:true}).click();const response=await wait,session=protect(await response.json());assert.equal(response.status(),200,'Authorized redemption failed: '+(typeof session.error==='string'?session.error:'unknown'));
 if(role==='host'){hs=session;report.roomCreated=true;save();}else gs=session;
 await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});
 await expect.poll(async()=>{const state=await page.evaluate(()=>window.__studyEngineTransport());return state.liveConnectedPeers>0&&state.openSignals>0;},{timeout:20000}).toBe(true);
 report.transports[role]=await page.evaluate(()=>window.__studyEngineTransport());
 const integrity=report.transports[role].observerIntegrity;
 assert.ok(integrity.nativePeerConnectionAvailable&&integrity.nativeWebSocketAvailable&&integrity.peerConnectionPrototypePreserved&&integrity.peerConnectionStaticPreserved&&integrity.webSocketPrototypePreserved&&integrity.webSocketConstantsPreserved,'Observer changed constructor capabilities');
 if(role==='host')await expect(page.getByRole('button',{name:'End for everyone',exact:true})).toBeVisible();
 return session;
}
async function shareFile(source){
 await host.locator('.rail').getByRole('button',{name:'Share a source',exact:true}).click();const modal=host.locator('.share-modal');
 await modal.getByRole('button',{name:'File',exact:true}).click();
 await modal.getByLabel('Source title',{exact:true}).fill(source.title);
 await modal.locator('input[type=file]').setInputFiles({name:source.filename,mimeType:'text/plain',buffer:source.bytes});
 await modal.getByLabel('Sharing permission or license',{exact:true}).fill(source.license);await modal.getByLabel('I have permission to share this content with this room.',{exact:true}).check();
 const wait=host.waitForResponse(response=>new URL(response.url()).pathname.endsWith('/shares')&&response.request().method()==='POST');
 await modal.getByRole('button',{name:'Share a source',exact:true}).click();const response=await wait,value=protect(await response.json());assert.equal(response.status(),200);assert.equal(value.anchor.contentHash,hash(source.bytes));assert.ok(value.fileID);assert.equal(value.anchor.contentType,'text');
 await expect(modal).toHaveCount(0);await reader(host,source);
 await expect.poll(async()=>(await state()).study?.shareID,{timeout:10000}).toBe(value.id);return value;
}
async function reader(page,source){await expect(page.locator('.reader-heading h2')).toHaveText(source.title,{timeout:12000});await expect.poll(()=>page.locator('.source-text > p').textContent(),{timeout:12000}).toBe(source.bytes.toString('utf8'));}
async function present(source,share){
 await host.getByRole('tab',{name:source.title,exact:true}).click();await reader(host,source);
 await host.getByRole('button',{name:'Present to everyone',exact:true}).click();
 await expect.poll(async()=>(await state()).study?.shareID,{timeout:10000}).toBe(share.id);
}
async function wheel(page,delta){
 const before=await scrollState(page);await page.locator('.reader-scroll').hover();await page.mouse.wheel(0,delta);
 await expect.poll(async()=>Math.abs((await scrollState(page)).top-before.top),{timeout:5000}).toBeGreaterThan(100);
 const observationStart=performance.now();let plateau=await scrollState(page);
 let stableSince=performance.now(),lastSampleAt=stableSince;const samples=[];
 await expect.poll(async()=>{
  const current=await scrollState(page),now=performance.now();lastSampleAt=now;
  if(Math.abs(current.top-plateau.top)>.5){plateau=current;stableSince=now;}
  if(samples.length<120)samples.push({elapsedMs:Math.round(now-observationStart),top:current.top});
  return now-stableSince;
 },{timeout:5000,intervals:[50]}).toBeGreaterThanOrEqual(500);
 const after=await scrollState(page);assert.ok(Math.abs(after.top-before.top)>100,'The settled wheel movement must still exceed the unchanged 100px threshold');
 return {before,after,settled:{requiredStableMs:500,observedStableMs:Math.round(lastSampleAt-stableSince),positionTolerancePx:.5,samples}};
}
async function canonicalScroll(){
 const settledHost=await scrollState(host);let canonical;
 await expect.poll(async()=>{
  const current=await scrollState(host),candidate=(await state()).study?.event.anchor.scroll;
  if(Math.abs(current.top-settledHost.top)>.5||!candidate||candidate.fraction<=0)return Number.POSITIVE_INFINITY;
  const mismatch=Math.abs(current.top-candidate.fraction*Math.max(1,current.height-current.client));
  if(mismatch<=2)canonical=candidate;
  return mismatch;
 },{timeout:10000}).toBeLessThanOrEqual(2);
 assert.ok(canonical,'A canonical scroll matching the settled host must be observed');
 return canonical;
}
async function matchesScroll(page,target){
 await expect.poll(async()=>{const current=await scrollState(page);return Math.abs(current.top-target.fraction*(current.height-current.client));},{timeout:8000}).toBeLessThanOrEqual(2);
 return scrollState(page);
}

try{
 assert.equal(report.driverSHA256,binding.approvedDriverSHA256);assert.deepEqual(report.backendSource,binding.expectedBackendSource);report.ownedStack=verifyOwnedStack();
 assert.equal(report.buildID,binding.expectedBuildID);assert.equal(buildArtifact.buildID,report.buildID);assert.equal(buildArtifact.buildInvocation.pid,binding.expectedBuildInvocation);
 assert.deepEqual(report.selectedFiles.map(file=>({sha256:file.sha256,bytes:file.bytes})),[{sha256:'cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30',bytes:11358},{sha256:'09e8a9bcec8067104652c168685ab0931e7868f9c8284b66f5ae6edae5f1130b',bytes:10142}]);
 assert.equal(report.originalDriver.sha256,originalDriverSHA,'Original Chromium driver changed');
 assert.equal(report.buildBinding.buildSourceSHA256,binding.expectedBuildSourceSHA256);
 assert.equal(report.buildBinding.buildArtifactSHA256,binding.expectedBuildArtifactSHA256);assert.equal(compiledSHA,binding.expectedCompiledPageSHA256);
 assert.equal(sourceInputs.length,binding.expectedSourceInputCount);assert.ok(sourceInputs.includes(binding.requiredStudyNavigationPath),'The new navigation module is missing from the exact inventory');assert.deepEqual(report.sourceInputs,buildSource.source,'Product inputs differ from the explicitly approved new build');
 assert.equal(compiledSHA,buildArtifact.roots.standalone.entries.find(entry=>entry.path==='apps/meetings/.next/server/app/page.js').sha256,'Served compiled page differs from captured artifact');
 report.capacityAtStart=remainingCapacity();assert.ok(report.capacityAtStart.remaining>=1,'Original room capacity unavailable');
 const launchOptions={headless:true};
 browser=await firefox.launch(launchOptions);report.browser=browser.version();
 const joined=await step('authorized two-client join establishes real RTC with both devices off',async()=>{
  host=await newPage('host');hs=await join(host,'host',ownerCode(),'Source sync presenter');
  const invitation=protect(await api(hs,'invites',{expiresIn:600}));guest=await newPage('guest');gs=await join(guest,'guest',invitation.inviteCode,'Source sync follower');
  assert.equal(await host.evaluate(()=>window.__studySyncGUM)+await guest.evaluate(()=>window.__studySyncGUM),0);
  const members=(await api(hs,'members')).members;assert.equal(members.filter(member=>member.admission==='admitted').length,2);
  return {redeemedClients:2,admittedMembers:2,deviceRequests:0,transports:report.transports};
 });
 if(!joined)throw new Error('Join/RTC gate failed; later gates were not executed');
 const setup=await step('selected file sources and explicitly presented tabs reach the following reader',async()=>{
  shareA=await shareFile(fixtures[0]);await guest.getByRole('button',{name:'Follow presenter',exact:true}).click();await reader(guest,fixtures[0]);await expect(guest.getByRole('button',{name:'Read independently',exact:true})).toBeVisible();
  shareB=await shareFile(fixtures[1]);await reader(guest,fixtures[1]);await expect(guest.getByRole('tab',{name:fixtures[1].title,exact:true})).toHaveAttribute('aria-selected','true');
  const before=(await state()).studySequence,posts=count('host');
  await host.getByRole('tab',{name:fixtures[0].title,exact:true}).click();await reader(host,fixtures[0]);await host.waitForTimeout(400);
  assert.equal((await state()).study.shareID,shareB.id,'Private tab navigation must not silently replace the shared source');assert.equal(count('host'),posts);
  await host.getByRole('button',{name:'Present to everyone',exact:true}).click();await expect.poll(async()=>(await state()).study?.shareID).toBe(shareA.id);await reader(guest,fixtures[0]);await expect(guest.getByRole('tab',{name:fixtures[0].title,exact:true})).toHaveAttribute('aria-selected','true');
  const afterA=(await state()).studySequence;assert.equal(BigInt(afterA),BigInt(before)+1n);
  await present(fixtures[1],shareB);await reader(guest,fixtures[1]);await expect(guest.getByRole('tab',{name:fixtures[1].title,exact:true})).toHaveAttribute('aria-selected','true');
  await expect(guest.getByRole('button',{name:'Read independently',exact:true})).toBeVisible();assert.equal(count('guest'),0);
  await snap(guest,'01-followed-second-source-tab');return {realFiles:report.selectedFiles,privateTabPosts:0,explicitSourceSwitches:2,guestSourceTabs:await guest.getByRole('tab').allTextContents(),guestStudyPosts:0};
 });
 if(setup){
  await step('presenter scroll is applied to the following source without a receiver echo',async()=>{
   const before=count('host'),moved=await wheel(host,800),target=await canonicalScroll();
   const hostFinal=await matchesScroll(host,target),guestFinal=await matchesScroll(guest,target);
   await expect(guest.getByRole('button',{name:'Read independently',exact:true})).toBeVisible();assert.equal(count('guest'),0);
   const sent=count('host')-before;assert.ok(sent>=1&&sent<=3,'A single wheel action produced an unbounded study burst');
   await snap(guest,'02-followed-scroll');return {wheelInput:800,host:moved,canonical:target,hostFinal,guestFinal,hostStudyPosts:sent,guestStudyPosts:0};
  });
  await step('an explicit study pointer appears at the canonical location for the follower',async()=>{
   const toggle=host.getByRole('button',{name:'Study pointer',exact:true});await toggle.click();await expect(toggle).toHaveAttribute('aria-pressed','true');
   const point=await host.locator('.source-text').evaluate(element=>{
    const article=element.getBoundingClientRect(),viewport=document.querySelector('.reader-scroll').getBoundingClientRect();
    const x=Math.max(article.left,viewport.left)+Math.min(article.width,viewport.width)*.42,y=Math.max(article.top,viewport.top)+Math.min(150,viewport.height*.35);
    return {x,y,expectedX:(x-article.left)/article.width,expectedY:(y-article.top)/article.height};
   });
   const before=count('host');await host.mouse.move(point.x,point.y,{steps:1});
   await expect.poll(async()=>{const pointer=(await state()).study?.event.anchor.pointer;return pointer?Math.max(Math.abs(pointer.x-point.expectedX),Math.abs(pointer.y-point.expectedY)):1;},{timeout:8000}).toBeLessThan(.002);
   const target=(await state()).study.event.anchor.pointer;
   await expect(guest.locator('.study-pointer')).toBeVisible();await expect(guest.locator('.study-pointer')).toBeInViewport();
   const painted=await guest.locator('.study-pointer').evaluate(element=>({x:parseFloat(element.style.left)/100,y:parseFloat(element.style.top)/100,bounds:{left:element.getBoundingClientRect().left,top:element.getBoundingClientRect().top}}));
   assert.ok(Math.abs(painted.x-target.x)<.00001&&Math.abs(painted.y-target.y)<.00001);assert.equal(count('guest'),0);
   await toggle.click();await expect(toggle).toHaveAttribute('aria-pressed','false');await snap(guest,'03-shared-study-pointer');
   return {canonical:target,painted,hostStudyPosts:count('host')-before,guestStudyPosts:0};
  });
  await step('opt-out preserves private scrolling and returns to the latest presented source and place',async()=>{
   await guest.getByRole('button',{name:'Read independently',exact:true}).click();await expect(guest.getByRole('button',{name:'Follow presenter',exact:true})).toBeVisible();
   const before=(await state()).studySequence,hostBefore=await scrollState(host),privateMove=await wheel(guest,550);
   await guest.waitForTimeout(500);assert.equal((await state()).studySequence,before);assert.equal(count('guest'),0);assert.ok(Math.abs((await scrollState(host)).top-hostBefore.top)<=2);
   const privatePosition=await scrollState(guest);await wheel(host,700);await host.waitForTimeout(500);await canonicalScroll();assert.ok(Math.abs((await scrollState(guest)).top-privatePosition.top)<=2,'Presenter scrolling overwrote independent reading');
   await present(fixtures[0],shareA);await wheel(host,1200);await canonicalScroll();
   const latest=await state();assert.equal(latest.study.shareID,shareA.id);await reader(guest,fixtures[1]);assert.ok(Math.abs((await scrollState(guest)).top-privatePosition.top)<=2);
   await snap(guest,'04-independent-source-preserved');
   await guest.getByRole('button',{name:'Follow presenter',exact:true}).click();await reader(guest,fixtures[0]);
   await expect(guest.getByRole('button',{name:'Read independently',exact:true})).toBeVisible();
   const returned=await matchesScroll(guest,latest.study.event.anchor.scroll);assert.equal(count('guest'),0);
   await snap(guest,'04-returned-to-shared-place');
   return {privateMove,privatePosition,returnSourceHash:latest.study.event.anchor.contentHash,returnTarget:latest.study.event.anchor.scroll,returned,guestStudyPosts:0};
  });
  await step('quiet canonical polling does not echo events or run away the sequence',async()=>{
   await host.mouse.move(400,35);await guest.mouse.move(400,35);await host.waitForTimeout(500);
   const before=await state(),posts=count(),samples=[];
   for(let index=0;index<3;index++){await host.waitForTimeout(2600);const current=await state();samples.push({atMs:Math.round(performance.now()-started),sequence:current.studySequence,hostPosts:count('host'),guestPosts:count('guest')});assert.equal(current.studySequence,before.studySequence);assert.equal(count(),posts);}
   assert.equal(count('guest'),0);assert.equal(new Set(events.map(event=>event.eventHash)).size,events.length);assert.ok(events.length>0&&events.length<30);assert.ok(events.every(event=>event.status===200));
   for(let index=1;index<events.length;index++){assert.equal(events[index].presenterEpoch,events[0].presenterEpoch);assert.equal(BigInt(events[index].sequence),BigInt(events[index-1].sequence)+1n);}
   return {idleObservationMs:7800,quietSamples:samples,uniqueEventIDs:events.length,totalStudyPosts:events.length,receiverEchoPosts:0,sequencesMonotonic:true};
  });
 }
 if(setup&&report.steps.every(item=>item.status==='PASS')){
  await step('public chat round-trip and an exact source card open through the UI',async()=>{
   for(const page of [host,guest])if(!await page.locator('.chat-panel').isVisible())await page.locator('.rail').getByRole('button',{name:'Chat',exact:true}).click();
   const selectedBefore=await state(),beforePosts=count(),text='['+engine+'] Chosen-source message — בדיקת צ׳אט',replyText='['+engine+'] Received the exact source — התקבל';
   await guest.getByRole('tab',{name:fixtures[1].title,exact:true}).click();await reader(guest,fixtures[1]);
   await host.getByRole('textbox',{name:'Write a message…',exact:true}).fill(text);
   await host.getByRole('button',{name:'Attach current source',exact:true}).click();
   const sent=host.waitForResponse(response=>new URL(response.url()).pathname.endsWith('/chat')&&response.request().method()==='POST');
   await host.getByRole('button',{name:'Send',exact:true}).click();const sentResponse=await sent,first=protect(await sentResponse.json());
   assert.equal(sentResponse.status(),200);assert.equal(first.recipientIdentity,null);assert.equal(first.source.shareID,shareA.id);assert.equal(first.source.anchor.contentHash,hash(fixtures[0].bytes));
   const incoming=guest.getByRole('article',{name:'Source sync presenter',exact:true}).filter({hasText:text});
   await expect(incoming).toBeVisible({timeout:15000});await incoming.getByRole('button',{name:'Reply',exact:true}).click();
   await guest.getByRole('textbox',{name:'Write a message…',exact:true}).fill(replyText);
   const replied=guest.waitForResponse(response=>new URL(response.url()).pathname.endsWith('/chat')&&response.request().method()==='POST');
   await guest.getByRole('button',{name:'Send',exact:true}).click();const replyResponse=await replied,reply=protect(await replyResponse.json());
   assert.equal(replyResponse.status(),200);assert.equal(reply.replyTo,first.id);assert.equal(reply.recipientIdentity,null);
   await expect(host.getByRole('article',{name:'Source sync follower',exact:true}).filter({hasText:replyText})).toBeVisible({timeout:15000});
   await incoming.locator('.source-card').click();await reader(guest,fixtures[0]);
   const history=(await api(hs,'chat?limit=50')).messages;
   assert.equal(history.filter(message=>message.clientID===first.clientID).length,1);assert.equal(history.filter(message=>message.clientID===reply.clientID).length,1);
   assert.equal((await state()).studySequence,selectedBefore.studySequence);assert.equal(count(),beforePosts);assert.equal(count('guest'),0);
   await snap(guest,'06-chat-source-card');
   return {sentStatus:sentResponse.status(),replyStatus:replyResponse.status(),messageHash:hash(first.text),replyHash:hash(reply.text),replyLinked:true,durableMessageCount:history.length,sourceHash:first.source.anchor.contentHash,sourceCardOpened:true,studyPostsAdded:0};
  });
 }
 report.deviceRequests=await host.evaluate(()=>window.__studySyncGUM)+await guest.evaluate(()=>window.__studySyncGUM);assert.equal(report.deviceRequests,0);
}catch(error){report.error=clean(error.message);save();}
finally{
 if(report.deviceRequests!==undefined)report.deviceRequestsBeforeCleanup=report.deviceRequests;
 report.deviceMeasurements=[];
 for(const [actor,page] of [['host',host],['guest',guest]]){
  const sample={actor,count:null};
  try{assert.ok(page&&!page.isClosed(),'Page unavailable for final device measurement');const count=await page.evaluate(()=>window.__studySyncGUM);assert.ok(Number.isInteger(count)&&count>=0,'Device counter unavailable');sample.count=count;}
  catch(error){sample.error=clean(error.message);}
  report.deviceMeasurements.push(sample);
 }
 report.deviceMeasurementComplete=report.deviceMeasurements.length===2&&report.deviceMeasurements.every(sample=>sample.count!==null&&!sample.error);
 report.deviceRequests=report.deviceMeasurementComplete?report.deviceMeasurements.reduce((sum,sample)=>sum+sample.count,0):null;
 if(hs){try{const ended=await rawAPI(hs,'end',{},undefined,AbortSignal.timeout(5000));report.cleanup={endStatus:ended.status,endCode:typeof ended.data.error==='string'&&/^[a-z0-9_]{1,80}$/.test(ended.data.error)?ended.data.error:null};if(ended.status===200)report.cleanup.canonicalEnded=(await rawAPI(hs,'state',undefined,undefined,AbortSignal.timeout(5000))).data.ended;}catch(error){report.cleanup={error:clean(error.message)};}}
 report.browserCleanup={contexts:[],browserCloseResolved:false,browserDisconnected:null,verified:false};
 for(const [index,context] of contexts.entries()){
  const closed={index,closeResolved:false,pagesClosed:false};
  try{await context.close();closed.closeResolved=true;closed.pagesClosed=context.pages().length===0;}
  catch(error){closed.error=clean(error.message);}
  report.browserCleanup.contexts.push(closed);
 }
 if(browser){try{await browser.close();report.browserCleanup.browserCloseResolved=true;}catch(error){report.browserCleanup.error=clean(error.message);}report.browserCleanup.browserDisconnected=!browser.isConnected();}
 report.browserCleanup.verified=contexts.length===2&&report.browserCleanup.contexts.every(item=>item.closeResolved&&item.pagesClosed&&!item.error)&&report.browserCleanup.browserCloseResolved&&report.browserCleanup.browserDisconnected===true;
 report.finishedAt=new Date().toISOString();report.buildUnchanged=fs.readFileSync(path.join(artifact,'BUILD_ID'),'utf8').trim()===report.buildID&&compiledSHA===hash(fs.readFileSync(path.join(artifact,'server/app/page.js')));
 report.sourceUnchanged=sourceInputs.every(rel=>report.sourceInputs[rel]===hash(fs.readFileSync(path.join(root,rel))));
 report.backendSourceUnchanged=backendPaths.every(rel=>report.backendSource[rel]===hash(fs.readFileSync(path.join(root,rel))));
 report.status=!report.error&&report.steps.length===7&&report.steps.every(item=>item.status==='PASS')&&report.pageErrors.length===0&&report.deviceRequests===0&&report.deviceMeasurementComplete&&report.browserCleanup.verified&&report.buildUnchanged&&report.sourceUnchanged&&report.backendSourceUnchanged&&report.cleanup?.endStatus===200&&report.cleanup?.canonicalEnded===true?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,steps:report.steps.length,pageErrors:report.pageErrors.length,buildUnchanged:report.buildUnchanged,sourceUnchanged:report.sourceUnchanged,cleanup:report.cleanup,browserCleanup:report.browserCleanup,deviceMeasurementComplete:report.deviceMeasurementComplete,report:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
