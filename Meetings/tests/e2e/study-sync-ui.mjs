import {chromium,expect} from '@playwright/test';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';

const root=process.cwd(),origin='http://127.0.0.1:4317',broker='http://127.0.0.1:4318';
const run='study-sync-ui-'+Date.now(),out=path.join(root,'docs/evidence/ui',run);
fs.mkdirSync(out,{recursive:true});
const hash=value=>crypto.createHash('sha256').update(value).digest('hex'),secrets=new Set(),contexts=[],events=[];
const started=performance.now();
const report={run,startedAt:new Date().toISOString(),environment:'isolated-loopback',physicalDevice:false,publicInternet:false,syntheticIdentities:true,mediaEnabled:false,buildID:fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim(),commit:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),steps:[],screenshots:[],pageErrors:[],studyEvents:events};
const compiledSHA=hash(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
const sourceInputs=['apps/meetings/components/SourceReader.tsx','apps/meetings/components/MeetingsApp.tsx','packages/communication-core/index.ts'];
report.sourceInputs=Object.fromEntries(sourceInputs.map(rel=>[rel,hash(fs.readFileSync(path.join(root,rel)))]));
const fixtures=[
 {path:'upstream/livekit-meet/LICENSE',filename:'LiveKit-Meet-LICENSE.txt',title:'LiveKit Meet · Apache license',license:'Apache-2.0'},
 {path:'node_modules/livekit-client/LICENSE',filename:'LiveKit-Client-LICENSE.txt',title:'LiveKit Client · Apache license',license:'Apache-2.0'}
].map(source=>({...source,bytes:fs.readFileSync(path.join(root,source.path))}));
report.selectedFiles=fixtures.map(source=>({path:source.path,filename:source.filename,title:source.title,license:source.license,sha256:hash(source.bytes),bytes:source.bytes.length,contentModified:false}));
assert.notEqual(report.selectedFiles[0].sha256,report.selectedFiles[1].sha256);
let browser,host,guest,hs,gs,shareA,shareB;
function clean(value){let text=String(value);for(const secret of secrets)if(secret.length>8)text=text.split(secret).join('[redacted]');return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/(access_token=)[^&\s"'<>]+/gi,'$1[redacted]').replace(/(Bearer\s+)[^\s"'<>]+/gi,'$1[redacted]').slice(0,2600);}
function protect(value){for(const key of ['sessionToken','token','inviteCode','roomID','identity','hostIdentity','id'])if(typeof value?.[key]==='string')secrets.add(value[key]);return value;}
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
function ownerCode(){const receipt=JSON.parse(execFileSync('python3',['tests/e2e/local-stack.py','issue-owner'],{cwd:root,encoding:'utf8'}));const code=fs.readFileSync(receipt.path,'utf8').trim();secrets.add(code);fs.unlinkSync(receipt.path);return code;}
async function rawAPI(session,suffix,body,method){
 const response=await fetch(broker+'/v2/rooms/'+session.roomID+'/'+suffix,{method:method??(body===undefined?'GET':'POST'),headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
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
 return {heading:await page.locator('.reader-heading h2').textContent().catch(()=>null),scroll:await scrollState(page).catch(()=>null),following:await page.getByRole('button',{name:'Read independently',exact:true}).count(),selectedTabs:await page.getByRole('tab',{selected:true}).allTextContents(),pointer:await page.locator('.study-pointer').evaluateAll(elements=>elements.map(element=>({left:element.style.left,top:element.style.top})))};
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
 await context.addInitScript(()=>{window.__studySyncGUM=0;const gum=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);navigator.mediaDevices.getUserMedia=(...args)=>{window.__studySyncGUM++;return gum(...args);};});
 const page=await context.newPage();page.on('pageerror',error=>{report.pageErrors.push(clean(error.message));save();});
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
 await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});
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
 await expect.poll(async()=>Math.abs((await scrollState(page)).top-before.top),{timeout:5000}).toBeGreaterThan(100);return {before,after:await scrollState(page)};
}
async function canonicalScroll(){
 await expect.poll(async()=>((await state()).study?.event.anchor.scroll?.fraction??0),{timeout:10000}).toBeGreaterThan(0);
 return (await state()).study.event.anchor.scroll;
}
async function matchesScroll(page,target){
 await expect.poll(async()=>{const current=await scrollState(page);return Math.abs(current.top-target.fraction*(current.height-current.client));},{timeout:8000}).toBeLessThanOrEqual(2);
 return scrollState(page);
}

try{
 assert.equal(report.buildID,'MjVIBoNvwi3t5QJLTngEJ');assert.ok(report.commit.startsWith('46df31d'),'Owner froze source46df31d');
 browser=await chromium.launch({channel:'chromium',headless:true,args:['--ignore-certificate-errors']});report.browser=browser.version();
 host=await newPage('host');hs=await join(host,'host',ownerCode(),'Source sync presenter');
 const invitation=protect(await api(hs,'invites',{expiresIn:600}));guest=await newPage('guest');gs=await join(guest,'guest',invitation.inviteCode,'Source sync follower');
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
 report.deviceRequests=await host.evaluate(()=>window.__studySyncGUM)+await guest.evaluate(()=>window.__studySyncGUM);assert.equal(report.deviceRequests,0);
}catch(error){report.error=clean(error.message);save();}
finally{
 if(hs){try{const ended=await rawAPI(hs,'end',{});report.cleanup={endStatus:ended.status};if(ended.status===200)report.cleanup.canonicalEnded=(await rawAPI(hs,'state')).data.ended;}catch(error){report.cleanup={error:clean(error.message)};}}
 for(const context of contexts)await context.close().catch(()=>{});await browser?.close().catch(()=>{});
 report.finishedAt=new Date().toISOString();report.buildUnchanged=fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim()===report.buildID&&compiledSHA===hash(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
 report.sourceUnchanged=sourceInputs.every(rel=>report.sourceInputs[rel]===hash(fs.readFileSync(path.join(root,rel))));
 report.status=!report.error&&report.steps.length===5&&report.steps.every(item=>item.status==='PASS')&&report.pageErrors.length===0&&report.buildUnchanged&&report.sourceUnchanged&&report.cleanup?.endStatus===200&&report.cleanup?.canonicalEnded===true?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,steps:report.steps.length,pageErrors:report.pageErrors.length,buildUnchanged:report.buildUnchanged,sourceUnchanged:report.sourceUnchanged,cleanup:report.cleanup,report:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
