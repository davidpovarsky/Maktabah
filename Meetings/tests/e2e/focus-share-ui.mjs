import {chromium,expect} from '@playwright/test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {execFileSync} from 'node:child_process';

const root=process.cwd(),origin='http://127.0.0.1:4317',broker='http://127.0.0.1:4318';
const run='focus-share-ui-'+Date.now(),out=path.join(root,'docs/evidence/ui',run);
fs.mkdirSync(out,{recursive:true});
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
const secrets=new Set(),contexts=[],holds=[],counts=new WeakMap();
let browser,host,guest,hostSession,guestSession,roomEnded=false;
const report={run,startedAt:new Date().toISOString(),environment:'isolated-loopback',physicalDevice:false,publicInternet:false,syntheticIdentities:true,mediaEnabled:false,ephemeralTestCertificateOnly:true,buildID:fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim(),driverSHA256:sha(fs.readFileSync(new URL(import.meta.url))),steps:[],screenshots:[],pageErrors:[]};
const manifestBefore=sha(fs.readFileSync(path.join(root,'apps/meetings/.qa/build-source.json')));
const pageBefore=sha(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
function clean(value){let text=String(value);for(const secret of secrets)if(secret.length>8)text=text.split(secret).join('[redacted]');return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/(access_token=)[^&\s"'<>]+/gi,'$1[redacted]').replace(/(Bearer\s+)[^\s"'<>]+/gi,'$1[redacted]').replace(/#invite=[^\s"']+/g,'#invite=[redacted]').slice(0,2200);}
function protect(value){for(const key of ['sessionToken','token','inviteCode','roomID','identity','hostIdentity','id'])if(typeof value?.[key]==='string')secrets.add(value[key]);return value;}
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
function deferred(){let resolve;const promise=new Promise(yes=>{resolve=yes;});return {promise,resolve};}
async function bounded(promise,label,timeout=20000){let timer;try{return await Promise.race([promise,new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error(label+' timed out')),timeout);})]);}finally{clearTimeout(timer);}}
async function snap(page,name){const file=path.join(out,name+'.png');await page.screenshot({path:file,fullPage:true,mask:[page.locator('input[type=password]')]});report.screenshots.push({path:path.relative(root,file),sha256:sha(fs.readFileSync(file))});save();}
async function step(name,fn){
 const start=performance.now();
 try{const evidence=await fn();report.steps.push({name,status:'PASS',durationMs:Math.round(performance.now()-start),evidence});save();console.log(JSON.stringify(report.steps.at(-1)));}
 catch(error){report.steps.push({name,status:'FAIL',durationMs:Math.round(performance.now()-start),error:clean(error.message)});for(const [page,label] of [[host,'host'],[guest,'guest']])if(page&&!page.isClosed())await snap(page,'failure-'+report.steps.length+'-'+label).catch(()=>{});save();console.log(JSON.stringify(report.steps.at(-1)));error.recorded=true;throw error;}
}
function ownerCode(){
 if(process.env.OWNER_CODE_FILE){
  const file=fs.realpathSync(process.env.OWNER_CODE_FILE);
  assert.ok(file.startsWith(path.join(root,'.runtime/acceptance')+path.sep),'Owner file must belong to the current isolated fixture');
  assert.equal(fs.statSync(file).mode&0o077,0,'Owner file must be private');
  const code=fs.readFileSync(file,'utf8').trim();secrets.add(code);return code;
 }
 const receipt=JSON.parse(execFileSync('python3',['tests/e2e/local-stack.py','issue-owner'],{cwd:root,encoding:'utf8'}));
 const code=fs.readFileSync(receipt.path,'utf8').trim();secrets.add(code);fs.unlinkSync(receipt.path);return code;
}
async function rawAPI(session,suffix,body,method){
 const response=await fetch(broker+'/v2/rooms/'+session.roomID+'/'+suffix,{method:method??(body===undefined?'GET':'POST'),headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
 let data;try{data=await response.json();}catch{data={error:'non-json'};}
 return {status:response.status,data};
}
async function api(session,suffix,body,method){
 const result=await rawAPI(session,suffix,body,method);
 assert.equal(result.status,200,'Authorized fixture API '+suffix.split('/').at(-1)+' returned '+result.status+' '+(typeof result.data.error==='string'?result.data.error:'failure'));
 return result.data;
}
async function newPage(){
 const context=await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});
 contexts.push(context);
 await context.addInitScript(()=>{
  window.__focusAcceptance={gum:0,focus:[]};
  const gum=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
  navigator.mediaDevices.getUserMedia=(...args)=>{window.__focusAcceptance.gum++;return gum(...args);};
  document.addEventListener('focusin',event=>{
   const element=event.target;
   window.__focusAcceptance.focus.push({at:performance.now(),tag:element.tagName,room:!!element.closest?.('.room-shell'),dialog:!!element.closest?.('[role=dialog]'),connected:element.isConnected});
  });
 });
 const page=await context.newPage();counts.set(page,{studyPosts:0});
 page.on('pageerror',error=>{report.pageErrors.push(clean(error.message));save();});
 page.on('request',request=>{if(request.method()==='POST'&&new URL(request.url()).pathname.endsWith('/study'))counts.get(page).studyPosts++;});
 await page.goto(origin);await page.getByRole('button',{name:'English',exact:true}).click();
 return page;
}
async function join(page,role,code,name){
 if(role==='host')await page.getByRole('button',{name:'Start a session',exact:true}).click();
 await page.getByTestId('invitation-code').fill(code);
 await page.locator('input[name=displayName]').fill(name);
 if(role==='host'){await page.getByLabel('Session title',{exact:true}).fill('Keyboard and participant acceptance');await page.getByLabel('Host approval required',{exact:true}).uncheck();}
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 await expect(page.getByRole('button',{name:'Enter session',exact:true})).toBeVisible();
 const wait=page.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/redeem'&&response.request().method()==='POST');
 await page.getByRole('button',{name:'Enter session',exact:true}).click();
 const response=await wait,session=protect(await response.json());
 assert.equal(response.status(),200,'Authorized redemption failed');
 await expect(page.locator('.room-shell')).toBeVisible({timeout:20000});
 await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});
 const claims=JSON.parse(Buffer.from(session.token.split('.')[1],'base64url').toString());
 assert.equal(claims.name,name,'Fresh media token must carry only the stored display name');
 assert.equal(await page.evaluate(()=>window.__focusAcceptance.gum),0);
 return session;
}
async function tabUntil(page,target,limit=90){
 for(let presses=0;presses<=limit;presses++){
  if(await target.evaluate(element=>element===document.activeElement).catch(()=>false))return presses;
  await page.keyboard.press('Tab');
 }
 throw new Error('Tab did not reach the visible target within the bounded keyboard path');
}
async function shareForm(page,title){
 const dialog=page.locator('.share-modal');
 await expect(dialog).toBeVisible();
 await dialog.getByLabel('Source title',{exact:true}).fill(title);
 await dialog.getByLabel('Text you chose to share',{exact:true}).fill(fs.readFileSync(path.join(root,'upstream/livekit-meet/LICENSE'),'utf8'));
 await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Apache-2.0');
 await dialog.getByLabel('I have permission to share this content with this room.',{exact:true}).check();
 return dialog;
}
async function holdNextShare(page){
 const committed=deferred(),release=deferred(),settled=deferred();let used=false;
 const pattern='**/api/meetings/v2/rooms/*/shares';
 const handler=async route=>{
  if(route.request().method()!=='POST'||used){await route.continue();return;}
  used=true;
  try{
   const response=await route.fetch();
   const value=protect(await response.json());
   committed.resolve({status:response.status(),share:value});
   await release.promise;
   try{await route.fulfill({response});settled.resolve({lateResponse:'fulfilled'});}
   catch{settled.resolve({lateResponse:'client already cancelled'});}
  }catch(error){committed.resolve({status:0,error:clean(error.message)});settled.resolve({lateResponse:'request failed'});}
 };
 await page.route(pattern,handler);
 const hold={page,committed,release,settled,pattern,handler};
 holds.push(hold);return hold;
}
async function releaseShare(hold){
 hold.release.resolve();const result=await bounded(hold.settled.promise,'late response drain',7000);
 await hold.page.unroute(hold.pattern,hold.handler);return result;
}
async function tileMeasurement(page){
 return page.locator('.video-card').evaluateAll(cards=>{
  const rgb=value=>{const match=value.match(/rgba?\(([^)]+)\)/);if(!match)throw new Error('Unsupported observed color '+value);return match[1].split(/[,\s/]+/).filter(Boolean).map(Number).slice(0,3);};
  const luminance=value=>rgb(value).map(channel=>{const n=channel/255;return n<=.04045?n/12.92:Math.pow((n+.055)/1.055,2.4);}).reduce((sum,n,index)=>sum+n*[.2126,.7152,.0722][index],0);
  const contrast=(foreground,background)=>{const a=luminance(foreground),b=luminance(background);return (Math.max(a,b)+.05)/(Math.min(a,b)+.05);};
  return cards.map(card=>{
   const tile=card.querySelector('.lk-participant-tile'),placeholder=card.querySelector('.study-participant-placeholder'),metadata=card.querySelector('.lk-participant-metadata');
   const samples=[
    ['name',card.querySelector('[data-testid=participant-display-name]'),metadata],
    ['camera-state',card.querySelector('.participant-camera-state'),placeholder],
    ['avatar',card.querySelector('.participant-avatar'),card.querySelector('.participant-avatar')],
    ['self',card.querySelector('.participant-self'),metadata]
   ].filter(([,element])=>element).map(([label,element,background])=>{
    const style=getComputedStyle(element),back=getComputedStyle(background);
    return {label,foreground:style.color,background:back.backgroundColor,opacity:style.opacity,ratio:contrast(style.color,back.backgroundColor),fontSize:style.fontSize};
   });
   return {displayName:card.querySelector('[data-testid=participant-display-name]').textContent.trim(),videoMuted:tile.getAttribute('data-lk-video-muted'),placeholderOpacity:getComputedStyle(placeholder).opacity,placeholderVisible:placeholder.getBoundingClientRect().width>0,avatarText:card.querySelector('.participant-avatar').textContent,qualityPresent:!!card.querySelector('.lk-connection-quality'),samples};
  });
 });
}
try{
 browser=await chromium.launch({channel:'chromium',headless:true,args:['--ignore-certificate-errors']});report.browser=browser.version();
 host=await newPage();hostSession=await join(host,'host',ownerCode(),'Focus host');
 const invitation=protect(await api(hostSession,'invites',{expiresIn:600}));
 guest=await newPage();guestSession=await join(guest,'guest',invitation.inviteCode,'Hadar · הדס');
 await expect(host.getByTestId('participant-tile')).toHaveCount(2,{timeout:15000});
 await expect(guest.getByTestId('participant-tile')).toHaveCount(2,{timeout:15000});

 await step('two real camera-off participants have public names and readable Light/Dark tiles',async()=>{
  const themes=[];
  for(const theme of ['light','dark']){
   await host.getByRole('button',{name:'Settings',exact:true}).click();
   await host.locator('.settings-modal').getByLabel('Dark mode',{exact:true}).setChecked(theme==='dark');
   await host.keyboard.press('Escape');
   await expect(host.locator('.settings-modal')).toHaveCount(0);
   await expect(host.locator('html')).toHaveAttribute('data-theme',theme);
   const measurement=await tileMeasurement(host);
   assert.equal(measurement.length,2);
   assert.ok(measurement.some(tile=>tile.displayName.includes('Focus host')));
   assert.ok(measurement.some(tile=>tile.displayName.includes('Hadar · הדס')));
   for(const tile of measurement){
    assert.equal(tile.videoMuted,'true');assert.equal(tile.placeholderOpacity,'1');assert.ok(tile.placeholderVisible);assert.ok(tile.avatarText.trim());assert.ok(tile.qualityPresent);
    assert.ok(!/(?:host|guest)-[0-9a-f-]{12,}/i.test(tile.displayName),'Opaque identities must not become the public caption');
    for(const sample of tile.samples){assert.equal(sample.opacity,'1');assert.ok(sample.ratio>=4.5,theme+' '+sample.label+' contrast '+sample.ratio);}
   }
   themes.push({theme,tiles:measurement});await snap(host,'tiles-'+theme);
  }
  await host.getByRole('button',{name:'Settings',exact:true}).click();await host.locator('.settings-modal').getByLabel('Dark mode',{exact:true}).uncheck();await host.keyboard.press('Escape');
  return {themes,freshJWTDisplayNames:2,deviceRequests:await host.evaluate(()=>window.__focusAcceptance.gum)+await guest.evaluate(()=>window.__focusAcceptance.gum)};
 });

 await step('Settings traps actual Tab and panels return focus on keyboard Close and Escape',async()=>{
  const settings=host.getByRole('button',{name:'Settings',exact:true}),settingsTabs=await tabUntil(host,settings);
  await host.keyboard.press('Enter');const modal=host.locator('.settings-modal');await expect(modal).toBeVisible();
  let trapped=0;
  for(const key of [...Array(18).fill('Tab'),...Array(6).fill('Shift+Tab')]){
   await host.keyboard.press(key);assert.ok(await modal.evaluate(element=>element.contains(document.activeElement)),'Modal focus escaped on '+key);trapped++;
  }
  await snap(host,'settings-keyboard-focus');
  await host.keyboard.press('Escape');await expect(modal).toHaveCount(0);await expect(settings).toBeFocused();
  const panels=[];
  for(const [key,label] of [['chat','Chat'],['people','People'],['sources','Sources']]){
   const rail=host.locator('.rail').getByRole('button',{name:new RegExp('^'+label)}),panel=host.locator('#room-panel-'+key);
   if(!await panel.isVisible())await rail.click();
   await expect(rail).toHaveAttribute('aria-expanded','true');
   const close=panel.getByRole('button',{name:'Close',exact:true}),closeTabs=await tabUntil(host,close);
   await host.keyboard.press('Enter');await expect(panel).toHaveCount(0);await expect(rail).toBeFocused();await expect(rail).toHaveAttribute('aria-expanded','false');
   await host.keyboard.press('Enter');await expect(panel).toBeVisible();const escapeTabs=await tabUntil(host,panel.getByRole('button',{name:'Close',exact:true}));
   await host.keyboard.press('Escape');await expect(panel).toHaveCount(0);await expect(rail).toBeFocused();
   panels.push({panel:key,closeTabs,escapeTabs,returnedToRail:true});
  }
  return {settingsTabs,trappedKeyPresses:trapped,settingsReturnedToOpener:true,panels};
 });

 await step('busy Share blocks Escape and explicit Cancel fences a committed delayed response',async()=>{
  const opener=host.locator('.empty-reader').getByRole('button',{name:'Share a source',exact:true});
  await opener.click();const modal=await shareForm(host,'LiveKit Meet license — cancelled local action');
  const hold=await holdNextShare(host),beforeStudy=counts.get(host).studyPosts;
  await modal.getByRole('button',{name:'Share a source',exact:true}).click();
  const committed=await bounded(hold.committed.promise,'canonical share commit');assert.equal(committed.status,200);
  assert.ok((await api(hostSession,'shares')).shares.some(share=>share.id===committed.share.id),'The test must observe a real committed server response');
  await expect(modal.getByRole('button',{name:'Close',exact:true})).toBeDisabled();
  await host.keyboard.press('Escape');await expect(modal).toBeVisible();
  const cancel=modal.getByRole('button',{name:'Cancel',exact:true}),cancelTabs=await tabUntil(host,cancel);
  await host.keyboard.press('Enter');
  await expect(modal.getByRole('button',{name:'Close',exact:true})).toBeEnabled({timeout:6500});
  await expect(modal.getByRole('status')).toContainText('If the source was already shared');
  await snap(host,'share-cancelled-pending-response');
  await host.keyboard.press('Escape');await expect(modal).toHaveCount(0);await expect(opener).toBeFocused();
  const drained=await releaseShare(hold);
  await host.waitForTimeout(400);
  await expect(host.locator('.source-text')).toHaveCount(0);
  await expect(host.locator('.empty-reader')).toBeVisible();
  assert.equal(counts.get(host).studyPosts,beforeStudy,'Cancelled late response must not invoke onShared/publish');
  assert.equal((await api(hostSession,'state')).study,null);
  const stillStored=(await api(hostSession,'shares')).shares.some(share=>share.id===committed.share.id);assert.equal(stillStored,true);
  await api(hostSession,'shares/'+committed.share.id,undefined,'DELETE');
  return {escapeWhileBusy:'remained open',cancelTabs,lateResponse:drained.lateResponse,onSharedStudyPosts:0,localReaderOpened:false,serverCommitObserved:true,rollbackClaimed:false,explicitFixtureCleanup:true};
 });

 await step('Share restores a replacement target and unmount fences late callbacks and focus',async()=>{
  await host.locator('.empty-reader').getByRole('button',{name:'Share a source',exact:true}).click();
  const title='LiveKit Meet license — selected source',modal=await shareForm(host,title);
  const posted=host.waitForResponse(response=>new URL(response.url()).pathname.endsWith('/shares')&&response.request().method()==='POST');
  await modal.getByRole('button',{name:'Share a source',exact:true}).click();const result=await posted;assert.equal(result.status(),200);
  const shared=protect(await result.json());await expect(modal).toHaveCount(0);
  const heading=host.locator('.reader-heading h2');await expect(heading).toHaveText(title);await expect(heading).toBeFocused();
  await expect.poll(async()=>(await api(hostSession,'state')).study?.shareID,{timeout:10000}).toBe(shared.id);
  await guest.getByRole('button',{name:'Follow presenter',exact:true}).click();
  await expect(guest.locator('.reader-heading h2')).toHaveText(title);
  await guest.getByRole('button',{name:'Close '+title,exact:true}).click();await expect(guest.locator('.empty-reader')).toBeVisible();
  const guestOpener=guest.locator('.empty-reader').getByRole('button',{name:'Share a source',exact:true});await guestOpener.click();await expect(guest.locator('.share-modal')).toBeVisible();
  await host.getByRole('button',{name:'Present to everyone',exact:true}).click();
  await expect(guest.locator('.reader-heading h2')).toHaveText(title,{timeout:10000});
  assert.equal(await guestOpener.count(),0,'Canonical source change must really replace the opener');
  await guest.keyboard.press('Escape');await expect(guest.locator('.share-modal')).toHaveCount(0);
  await expect(guest.locator('.rail').getByRole('button',{name:'Share a source',exact:true})).toBeFocused();
  await snap(guest,'share-cancel-fallback-focus');

  await host.locator('.rail').getByRole('button',{name:'Share a source',exact:true}).click();
  const last=await shareForm(host,'LiveKit Meet license — pending at room end'),hold=await holdNextShare(host),beforeStudy=counts.get(host).studyPosts;
  await last.getByRole('button',{name:'Share a source',exact:true}).click();
  const committed=await bounded(hold.committed.promise,'share committed before unmount');assert.equal(committed.status,200);
  await api(hostSession,'end',{});roomEnded=true;
  for(const page of [host,guest])await expect(page.getByRole('heading',{name:'Your session has ended',exact:true})).toBeVisible({timeout:15000});
  const focusAtEnd=await host.evaluate(()=>window.__focusAcceptance.focus.length);
  const drained=await releaseShare(hold);await host.waitForTimeout(450);
  await expect(host.locator('.share-modal')).toHaveCount(0);await expect(host.locator('.room-shell')).toHaveCount(0);
  assert.equal(counts.get(host).studyPosts,beforeStudy,'Late unmounted Share must not publish a study event');
  const lateFocus=await host.evaluate(index=>window.__focusAcceptance.focus.slice(index),focusAtEnd);
  assert.ok(lateFocus.every(event=>!event.room&&!event.dialog&&event.connected),'Late callback must not restore focus to a discarded room');
  await snap(host,'share-unmounted-room-ended');
  return {successfulShareFocus:'reader heading',cancelledReplacedOpenerFocus:'Share rail',actualOpenerReplacement:true,unmountedLateResponse:drained.lateResponse,lateStudyPosts:0,lateFocusEvents:lateFocus};
 });
 assert.equal(await host.evaluate(()=>window.__focusAcceptance.gum)+await guest.evaluate(()=>window.__focusAcceptance.gum),0);
}catch(error){if(!error.recorded)report.steps.push({name:'focused UI harness',status:'FAIL',error:clean(error.message)});save();}
finally{
 for(const hold of holds){hold.release.resolve();await bounded(hold.settled.promise,'cleanup response drain',5000).catch(()=>{});await hold.page.unroute(hold.pattern,hold.handler).catch(()=>{});}
 if(hostSession&&!roomEnded)await rawAPI(hostSession,'end',{}).catch(()=>{});
 for(const context of contexts)await context.close().catch(()=>{});
 await browser?.close().catch(()=>{});
 report.finishedAt=new Date().toISOString();
 report.buildUnchanged=fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim()===report.buildID&&manifestBefore===sha(fs.readFileSync(path.join(root,'apps/meetings/.qa/build-source.json')))&&pageBefore===sha(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
 report.status=report.steps.length===4&&report.steps.every(item=>item.status==='PASS')&&report.pageErrors.length===0&&report.buildUnchanged?'PASS':'FAIL';
 save();console.log(JSON.stringify({status:report.status,steps:report.steps.length,pageErrors:report.pageErrors.length,buildUnchanged:report.buildUnchanged,report:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
