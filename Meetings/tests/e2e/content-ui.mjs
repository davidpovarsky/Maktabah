import {chromium,expect} from '@playwright/test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {deflateSync} from 'node:zlib';
import {execFileSync} from 'node:child_process';

/** Finite, explicit UI acceptance in its own authorized local room.
 * Does not build/start services, activate media, record traces, or print credentials.
 * All fixtures are original labelled test documents, never corpus/product content.
 */
const focusedUTF8=process.argv.includes('--focus=utf8-file');
const root=process.cwd(),origin='http://127.0.0.1:4317',run='content-ui-'+Date.now();
const out=path.join(root,'docs/evidence/ui',run),fixtureDir=path.join(out,'fixtures');
fs.mkdirSync(fixtureDir,{recursive:true});
const hash=b=>crypto.createHash('sha256').update(b).digest('hex');
const secrets=new Set(),contexts=[],network=new Map();
const report={run,startedAt:new Date().toISOString(),environment:'isolated-loopback',buildID:fs.readFileSync('apps/meetings/.next/BUILD_ID','utf8').trim(),browser:'Chromium',physicalDevice:false,publicInternet:false,ephemeralTestCertificateOnly:true,syntheticTestFixtures:true,scope:focusedUTF8?'UTF-8 file transfer and raw-byte observer correction only':'PDF/image/UTF-8 content acceptance',notIsolatedPerformanceBaseline:true,setup:{countedAsAcceptanceTests:false},steps:[],screenshots:[],fixtures:[],errors:[],cleanup:{}};
let browser,host,guest,late,hs,gs,ls,pdfShare,imageShare,textShare,ownerTicketPath,current='setup',roomEnded=false;
function clean(value){let s=String(value);for(const secret of secrets)if(secret)s=s.split(secret).join('[redacted]');return s.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/Bearer\s+[^\s"'<>]+/gi,'Bearer [redacted]').replace(/#invite=[^\s"']+/g,'#invite=[redacted]').slice(0,1200);}
const save=()=>fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2)+'\n');
function remember(session){for(const k of ['token','sessionToken','inviteCode'])if(session?.[k])secrets.add(session[k]);return session;}
async function step(name,fn){current=name;try{const details=await fn();report.steps.push({name,status:'PASS',...(details?{details}:{})});save();console.log(JSON.stringify({name,status:'PASS'}));return true;}catch(e){report.steps.push({name,status:'FAIL',error:clean(e.message)});save();console.log(JSON.stringify({name,status:'FAIL',error:clean(e.message)}));if(host)await snap(host,'failure-'+report.steps.length).catch(()=>{});return false;}}
function notRun(name,reason){report.steps.push({name,status:'NOT_RUN',reason});save();}
async function snap(page,name){const dest=path.join(out,name+'.png');await page.screenshot({path:dest,fullPage:true,mask:[page.locator('input[type=password]'),page.locator('.invite-modal')]});report.screenshots.push({path:path.relative(root,dest),sha256:hash(fs.readFileSync(dest))});save();}
function fixture(name,bytes,mime){const dest=path.join(fixtureDir,name);fs.writeFileSync(dest,bytes);const entry={name,path:path.relative(root,dest),mime,bytes:bytes.length,sha256:hash(bytes),purpose:'Original acceptance fixture; not a source book or product data'};report.fixtures.push(entry);return {...entry,buffer:bytes};}
function makePDF(){
 const streams=[
  'BT /F1 16 Tf 28 480 Td (iTorah Meetings acceptance fixture) Tj 0 -25 Td /F1 11 Tf (TEST ONLY - not corpus or product content.) Tj 0 -40 Td /F1 18 Tf (Page one - ALPHA-FIXTURE) Tj 0 -35 Td /F1 11 Tf (Exact bytes, real PDF canvas and text layer.) Tj ET',
  'BT /F1 16 Tf 28 480 Td (iTorah Meetings acceptance fixture) Tj 0 -25 Td /F1 11 Tf (TEST ONLY - not corpus or product content.) Tj 0 -40 Td /F1 18 Tf (Page two - BETA-FIXTURE) Tj 0 -35 Td /F1 11 Tf (Late joining readers should reach this page.) Tj ET'
 ];
 const objects=[
  '<< /Type /Catalog /Pages 2 0 R >>',
  '<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>',
  '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 520] /Resources << /Font << /F1 7 0 R >> >> /Contents 4 0 R >>',
  '<< /Length '+Buffer.byteLength(streams[0])+' >>\nstream\n'+streams[0]+'\nendstream',
  '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 520] /Resources << /Font << /F1 7 0 R >> >> /Contents 6 0 R >>',
  '<< /Length '+Buffer.byteLength(streams[1])+' >>\nstream\n'+streams[1]+'\nendstream',
  '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'
 ];
 let data='%PDF-1.4\n% Original isolated acceptance fixture\n';const offsets=[0];
 objects.forEach((obj,i)=>{offsets.push(Buffer.byteLength(data));data+=(i+1)+' 0 obj\n'+obj+'\nendobj\n';});
 const xref=Buffer.byteLength(data);data+='xref\n0 '+(objects.length+1)+'\n0000000000 65535 f \n'+offsets.slice(1).map(n=>String(n).padStart(10,'0')+' 00000 n \n').join('')+'trailer\n<< /Size '+(objects.length+1)+' /Root 1 0 R >>\nstartxref\n'+xref+'\n%%EOF\n';return Buffer.from(data);
}
function makePNG(){
 const width=128,height=96,raw=Buffer.alloc(height*(width*3+1));
 for(let y=0;y<height;y++)for(let x=0;x<width;x++){const rgb=((x>>4)+(y>>4))%2?[46,104,85]:[248,246,238];for(let c=0;c<3;c++)raw[y*(width*3+1)+1+x*3+c]=rgb[c];}
 const crc32=b=>{let n=0xffffffff;for(const v of b){n^=v;for(let k=0;k<8;k++)n=(n>>>1)^((n&1)?0xedb88320:0);}return(n^0xffffffff)>>>0;};
 const chunk=(type,body)=>{const t=Buffer.from(type),len=Buffer.alloc(4),crc=Buffer.alloc(4);len.writeUInt32BE(body.length);crc.writeUInt32BE(crc32(Buffer.concat([t,body])));return Buffer.concat([len,t,body,crc]);};
 const header=Buffer.alloc(13);header.writeUInt32BE(width);header.writeUInt32BE(height,4);header[8]=8;header[9]=2;
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}
const pdfFixture=fixture('itorah-acceptance-two-page.pdf',makePDF(),'application/pdf');
const imageFixture=fixture('itorah-acceptance-checkerboard.png',makePNG(),'image/png');
const textFixture=fixture('itorah-acceptance-text.txt',Buffer.from('מִסְמַךְ קבלה מקורי — בדיקה בלבד, לא ספר מקור ולא נתוני מוצר.\nUTF-8 FILE MARKER: GAMMA-FIXTURE.\nText file bytes must reach the original web reader intact.\n'),'text/plain');
const titles={pdf:'TEST ONLY — two-page PDF acceptance',image:'TEST ONLY — checkerboard image acceptance',text:'TEST ONLY — UTF-8 file acceptance'};
save();
async function api(session,suffix,body,method){
 const response=await fetch('http://127.0.0.1:4318/v2/rooms/'+session.roomID+'/'+suffix,{method:method??(body===undefined?'GET':'POST'),headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
 const result=await response.json();if(!response.ok)throw new Error('Owned-room fixture API failed: HTTP '+response.status);return result;
}
async function newPage(label){
 const context=await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});contexts.push(context);
 await context.addInitScript(()=>{
  window.__contentRawReceipts=[];window.__contentRawReceiptTasks=[];
  const original=window.fetch.bind(window);
  window.fetch=async(...args)=>{
   const response=await original(...args),url=new URL(response.url,location.href);
   if(/\/api\/meetings\/v2\/rooms\/[^/]+\/files\/[^/]+$/.test(url.pathname)){
    // Observe the same fetch bytes in the browser. Debugger text bodies may be decoded.
    const copy=response.clone();const task=copy.arrayBuffer().then(async bytes=>{
     const digest=await crypto.subtle.digest('SHA-256',bytes);
     window.__contentRawReceipts.push({id:url.pathname.split('/').at(-1),status:response.status,bytes:bytes.byteLength,sha256:Array.from(new Uint8Array(digest)).map(b=>b.toString(16).padStart(2,'0')).join(''),contentType:response.headers.get('content-type')});
    }).catch(()=>{});window.__contentRawReceiptTasks.push(task);
   }
   return response;
  };
 });
 const page=await context.newPage();page.setDefaultTimeout(15000);const stats={requests:[],receipts:[],pending:[]};network.set(page,stats);
 page.on('pageerror',e=>report.errors.push({client:label,message:clean(e.message)}));
 page.on('request',request=>{const u=new URL(request.url());if(request.method()==='GET'&&/\/api\/meetings\/v2\/rooms\/[^/]+\/files\/[^/]+$/.test(u.pathname))stats.requests.push({id:u.pathname.split('/').at(-1)});});
 page.on('response',response=>{const u=new URL(response.url());if(response.request().method()==='GET'&&/\/api\/meetings\/v2\/rooms\/[^/]+\/files\/[^/]+$/.test(u.pathname)){const pending=(async()=>{const bytes=await response.body();stats.receipts.push({id:u.pathname.split('/').at(-1),status:response.status(),bytes:bytes.length,sha256:hash(bytes)});})().catch(()=>{});stats.pending.push(pending);}});
 await page.goto(origin,{waitUntil:'networkidle'});await page.getByRole('button',{name:'English',exact:true}).click();return page;
}
async function join(page,role,code,name){
 secrets.add(code);if(role==='host')await page.getByRole('button',{name:'Start a session',exact:true}).click();
 await page.locator('[data-testid=invitation-code]').fill(code);await page.locator('input[name=displayName]').fill(name);
 if(role==='host')await page.getByLabel('Session title',{exact:true}).fill('Isolated PDF and file acceptance');
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 const pending=page.waitForResponse(r=>new URL(r.url()).pathname==='/api/meetings/v2/redeem'&&r.request().method()==='POST');
 await page.getByRole('button',{name:'Enter session',exact:true}).click();const response=await pending;assert.equal(response.status(),200,'Authorized join setup failed');return remember(await response.json());
}
async function connected(page){await expect(page.locator('.room-shell')).toBeVisible({timeout:25000});await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:25000});}
async function admit(name,page){if(!await host.locator('.people-list').isVisible())await host.locator('.rail').getByRole('button',{name:/^People/}).click();await host.locator('.people-list article').filter({hasText:name}).getByRole('button',{name:'Admit',exact:true}).click();await connected(page);}
async function fileDialog(file,title){
 if(await host.locator('.share-modal').isVisible()){const close=host.locator('.share-modal').getByRole('button',{name:'Close',exact:true});if(await close.isEnabled())await close.click();else await host.locator('.share-modal').getByRole('button',{name:'Cancel',exact:true}).click();}
 await host.locator('.rail').getByRole('button',{name:'Share a source',exact:true}).click();const dialog=host.getByRole('dialog');
 await dialog.getByRole('button',{name:'File',exact:true}).click();await dialog.getByLabel('Source title',{exact:true}).fill(title);
 await dialog.locator('input[type=file]').setInputFiles({name:file.name,mimeType:file.mime,buffer:file.buffer});
 await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Original test fixture. Permitted only for this isolated acceptance room.');
 await dialog.getByLabel('I have permission to share this content with this room.',{exact:true}).check();return dialog;
}
async function submitFile(dialog){
 const pending=host.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/shares')&&r.request().method()==='POST');
 await dialog.getByRole('button',{name:'Share a source',exact:true}).click();const response=await pending;assert.equal(response.status(),200);const share=await response.json();await expect(host.locator('.share-modal')).toHaveCount(0);return share;
}
function getCount(page,id){return network.get(page).requests.filter(x=>x.id===id).length;}
async function receipt(page,id,expectedHash){
 const stats=network.get(page);await Promise.all(stats.pending);
 const raw=await page.evaluate(async id=>{await Promise.all(window.__contentRawReceiptTasks);return window.__contentRawReceipts.filter(r=>r.id===id&&r.status===200).at(-1);},id);
 const observed=stats.receipts.filter(r=>r.id===id&&r.status===200).at(-1);
 assert.ok(raw,'No in-browser raw-byte receipt');assert.equal(raw.sha256,expectedHash,'Browser fetch bytes must match the manifest and fixture');
 return {requests:getCount(page,id),bytes:raw.bytes,sha256:raw.sha256,contentType:raw.contentType,measurement:'same browser fetch clone arrayBuffer; no extra GET',automationObserver:observed?{bytes:observed.bytes,sha256:observed.sha256,matchesRaw:observed.sha256===raw.sha256}:null};
}
async function pdfPage(page,number,marker){
 await expect(page.locator('.source-reader')).toHaveAttribute('aria-label',titles.pdf,{timeout:20000});await expect(page.getByRole('spinbutton',{name:'Page',exact:true})).toHaveValue(String(number),{timeout:20000});await expect(page.locator('.textLayer')).toContainText(marker,{timeout:20000});await expect(page.locator('.pdf-page canvas')).toBeVisible();
 const render=await page.locator('.pdf-page canvas').evaluate(canvas=>{const c=canvas.getContext('2d'),b=c.getImageData(0,0,canvas.width,canvas.height).data;let ink=0;for(let i=0;i<b.length;i+=4)if(b[i+3]>0&&b[i]<200&&b[i+1]<200&&b[i+2]<200)ink++;return{width:canvas.width,height:canvas.height,inkPixels:ink,textSpans:document.querySelectorAll('.textLayer span').length};});
 assert.ok(render.width>100&&render.height>100&&render.inkPixels>30&&render.textSpans>0,'PDF must render actual canvas ink and selectable text');return render;
}
async function follow(page){const button=page.getByRole('button',{name:'Follow presenter',exact:true});await expect(button).toBeVisible({timeout:15000});await button.click();}
async function selectTab(page,title){await page.getByRole('tab',{name:title,exact:true}).click();await expect(page.locator('.reader-heading h2')).toHaveText(title);}
try{
 browser=await chromium.launch({headless:true,args:['--autoplay-policy=no-user-gesture-required','--disable-dev-shm-usage','--ignore-certificate-errors']});report.browserVersion=browser.version();
 const ticket=JSON.parse(execFileSync('python3',['tests/e2e/local-stack.py','issue-owner'],{cwd:root,encoding:'utf8'}));ownerTicketPath=ticket.path;const owner=fs.readFileSync(ownerTicketPath,'utf8').trim();secrets.add(owner);
 host=await newPage('host');hs=await join(host,'host',owner,'Content acceptance host');await connected(host);
 guest=await newPage('viewer');gs=await join(guest,'guest',hs.inviteCode,'Content acceptance viewer');await admit('Content acceptance viewer',guest);
 report.setup={countedAsAcceptanceTests:false,completed:true,authorizedHost:true,authorizedViewer:true,roomReceipt:hash(hs.roomID)};save();

 const transferOK=focusedUTF8?false:await step('UI upload cancellation and explicit retry preserve the same scoped file transfer',async()=>{
  const dialog=await fileDialog(pdfFixture,titles.pdf),pattern='**/api/meetings/v2/rooms/*/uploads/*/chunks';
  let signalSeen,release;const seen=new Promise(r=>signalSeen=r),held=new Promise(r=>release=r);let heldOnce=false;
  const handler=async route=>{if(!heldOnce&&route.request().method()==='POST'){heldOnce=true;signalSeen();await held;await route.abort('aborted').catch(()=>{});}else await route.continue();};
  await host.route(pattern,handler);
  let initial;
  try{
   const created=host.waitForResponse(r=>/\/uploads$/.test(new URL(r.url()).pathname)&&r.request().method()==='POST');
   await dialog.getByRole('button',{name:'Share a source',exact:true}).click();const response=await created;assert.equal(response.status(),200);initial=await response.json();
   await Promise.race([seen,new Promise((_,reject)=>setTimeout(()=>reject(new Error('Chunk pause was not reached')),15000))]);
   await expect(dialog.locator('.upload-progress')).toBeVisible();
   const cancelled=host.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/uploads/'+initial.id)&&r.request().method()==='DELETE');
   await dialog.getByRole('button',{name:'Cancel',exact:true}).click();assert.equal((await cancelled).status(),200);
   assert.equal((await api(hs,'uploads/'+initial.id)).state,'cancelled');assert.equal((await api(hs,'shares')).shares.length,0);
  }finally{release?.();await host.unroute(pattern,handler);}
  const retry=host.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/uploads/'+initial.id+'/retry')&&r.request().method()==='POST');
  pdfShare=await submitFile(dialog);const retried=await retry;assert.equal(retried.status(),200);assert.equal((await retried.json()).id,initial.id);
  assert.equal(pdfShare.fileID,initial.id);assert.equal(pdfShare.anchor.contentHash,pdfFixture.sha256);assert.equal(pdfShare.anchor.bookID,'sha256:'+pdfFixture.sha256);assert.equal(pdfShare.rights.canCopy,true);
  return{cancelledBeforePublication:true,retriedSameTransfer:true,sha256:pdfFixture.sha256,bytes:pdfFixture.bytes};
 });
 if(!focusedUTF8&&!transferOK&&!pdfShare){
  await step('independent clean PDF upload after cancelled-transfer failure',async()=>{pdfShare=await submitFile(await fileDialog(pdfFixture,titles.pdf));assert.equal(pdfShare.anchor.contentHash,pdfFixture.sha256);});
 }
 let pdfReady=false;
 if(pdfShare){
  pdfReady=await step('PDF.js renders the real two-page canvas and text layer from the verified local upload cache',async()=>{const render=await pdfPage(host,1,'ALPHA-FIXTURE');await expect(host.locator('.page-control')).toContainText('/ 2');assert.equal(getCount(host,pdfShare.fileID),0,'Uploader must use its verified bytes without another GET');await snap(host,'01-host-real-pdf-page1');return{...render,pages:2,uploaderFileGETs:0,sha256:pdfFixture.sha256};});
  await step('Second client receives the PDF only after explicit follow and verifies the exact transferred bytes',async()=>{await expect(guest.locator('.source-reader')).toHaveCount(0);await follow(guest);const render=await pdfPage(guest,1,'ALPHA-FIXTURE');const received=await receipt(guest,pdfShare.fileID,pdfFixture.sha256);assert.equal(received.requests,1);await snap(guest,'02-viewer-real-pdf-page1');return{render,received};});
  if(pdfReady)await step('PDF page navigation, full-document search and personal zoom use the actual reader',async()=>{
   await host.getByRole('button',{name:'Next',exact:true}).click();await pdfPage(host,2,'BETA-FIXTURE');await pdfPage(guest,2,'BETA-FIXTURE');
   await host.getByRole('button',{name:'Previous',exact:true}).click();await pdfPage(host,1,'ALPHA-FIXTURE');
   await host.getByRole('textbox',{name:'Search this source',exact:true}).fill('BETA-FIXTURE');await host.getByRole('button',{name:'Search',exact:true}).click();await pdfPage(host,2,'BETA-FIXTURE');await expect(host.locator('.search-results')).toContainText('Page 2');await pdfPage(guest,2,'BETA-FIXTURE');
   const viewerZoom=await guest.locator('.zoom-value').innerText(),width=await host.locator('.pdf-page canvas').evaluate(c=>c.width);
   await host.getByRole('button',{name:'Zoom +',exact:true}).click();await expect.poll(async()=>host.locator('.pdf-page canvas').evaluate(c=>c.width)).toBeGreaterThan(width);assert.equal(await guest.locator('.zoom-value').innerText(),viewerZoom);
   await snap(host,'03-pdf-search-page2-personal-zoom');return{pageTwoReached:true,searchFoundPageTwo:true,localZoomChanged:true,remoteZoomUnchanged:true};
  });
 }else if(!focusedUTF8)notRun('PDF rendering and navigation','No successfully published PDF fixture');

 if(!focusedUTF8)await step('PNG image bytes render in the image reader at their actual dimensions',async()=>{imageShare=await submitFile(await fileDialog(imageFixture,titles.image));assert.equal(imageShare.anchor.contentHash,imageFixture.sha256);await expect(host.locator('.shared-image')).toBeVisible();await expect(guest.locator('.shared-image')).toBeVisible({timeout:15000});const dimensions=await guest.locator('.shared-image').evaluate(img=>({width:img.naturalWidth,height:img.naturalHeight,complete:img.complete}));assert.deepEqual(dimensions,{width:128,height:96,complete:true});const received=await receipt(guest,imageShare.fileID,imageFixture.sha256);assert.equal(getCount(host,imageShare.fileID),0);await snap(guest,'04-real-image-reader');return{dimensions,received,uploaderFileGETs:0};});
 await step('UTF-8 text file bytes reach the actual Hebrew and English text reader',async()=>{textShare=await submitFile(await fileDialog(textFixture,titles.text));assert.equal(textShare.anchor.contentHash,textFixture.sha256);await expect(host.locator('.source-text')).toContainText('GAMMA-FIXTURE');if(focusedUTF8)await follow(guest);await expect(guest.locator('.source-text')).toContainText('מִסְמַךְ',{timeout:15000});assert.equal(await guest.locator('.source-text p').textContent(),textFixture.buffer.toString('utf8'));const received=await receipt(guest,textShare.fileID,textFixture.sha256);assert.equal(getCount(host,textShare.fileID),0);await snap(guest,'05-real-utf8-file-reader');return{received,uploaderFileGETs:0};});

 if(pdfShare&&imageShare){
  await step('Reopening the exact PDF from the local content cache causes zero retransfers',async()=>{const independent=guest.getByRole('button',{name:'Read independently',exact:true});if(await independent.isVisible())await independent.click();const before=getCount(guest,pdfShare.fileID);await selectTab(guest,titles.pdf);await pdfPage(guest,1,'ALPHA-FIXTURE');assert.equal(getCount(guest,pdfShare.fileID),before);await selectTab(guest,titles.image);await expect(guest.locator('.shared-image')).toBeVisible();await selectTab(guest,titles.pdf);await pdfPage(guest,1,'ALPHA-FIXTURE');assert.equal(getCount(guest,pdfShare.fileID),before);return{additionalGETs:0,reopens:2,contentHash:pdfFixture.sha256};});
  await step('A controlled corrupted file response is refused before PDF rendering and a clean reopen recovers',async()=>{
   await selectTab(guest,titles.image);await expect(guest.locator('.shared-image')).toBeVisible();await guest.getByRole('button',{name:'Settings',exact:true}).click();await guest.getByRole('button',{name:'Clear content cache',exact:true}).click();await guest.locator('.settings-modal').getByRole('button',{name:'Close',exact:true}).click();
   const pattern='**/api/meetings/v2/rooms/*/files/'+pdfShare.fileID;let corrupted=false;
   const handler=async route=>{const response=await route.fetch();const bytes=Buffer.from(await response.body());assert.equal(hash(bytes),pdfFixture.sha256);bytes[bytes.length-2]^=1;corrupted=true;await route.fulfill({response,body:bytes});};
   await guest.route(pattern,handler);
   try{await selectTab(guest,titles.pdf);await expect(guest.locator('.source-reader [role=alert]')).toBeVisible({timeout:15000});await expect(guest.locator('.pdf-page canvas')).toHaveCount(0);assert.equal(corrupted,true);await snap(guest,'06-integrity-rejection');}finally{await guest.unroute(pattern,handler);}
   await selectTab(guest,titles.image);await expect(guest.locator('.shared-image')).toBeVisible();await selectTab(guest,titles.pdf);await pdfPage(guest,1,'ALPHA-FIXTURE');const received=await receipt(guest,pdfShare.fileID,pdfFixture.sha256);await snap(guest,'07-clean-reopen-after-integrity-error');return{corruptedBytesRejected:true,corruptedBytesNotRendered:true,cleanReopenRecovered:true,cleanSHA256:received.sha256};
  });
 }
 if(pdfShare&&pdfReady)await step('An authorized late join explicitly follows the persisted PDF on page two',async()=>{
  await selectTab(host,titles.pdf);await pdfPage(host,1,'ALPHA-FIXTURE');await host.getByRole('button',{name:'Present to everyone',exact:true}).click();await host.getByRole('button',{name:'Next',exact:true}).click();await pdfPage(host,2,'BETA-FIXTURE');
  await expect.poll(async()=>{const s=await api(hs,'state');return s.study?.shareID===pdfShare.id&&s.study.event.anchor.page===2;}).toBe(true);
  const invite=host.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/invites')&&r.request().method()==='POST');await host.getByRole('button',{name:'Invite',exact:true}).click();const response=await invite;assert.equal(response.status(),200);const code=(await response.json()).inviteCode;secrets.add(code);await host.locator('.invite-modal').getByRole('button',{name:'Close',exact:true}).click();
  late=await newPage('late-viewer');ls=await join(late,'guest',code,'Content acceptance late viewer');await admit('Content acceptance late viewer',late);
  await expect(late.locator('.source-reader')).toHaveCount(0);await follow(late);const render=await pdfPage(late,2,'BETA-FIXTURE');const received=await receipt(late,pdfShare.fileID,pdfFixture.sha256);assert.equal(received.requests,1);await snap(late,'08-late-join-persisted-pdf-page2');return{page:2,explicitFollow:true,render,received};
 });
 current='owned room cleanup';host.once('dialog',d=>d.accept());await host.getByRole('button',{name:'End for everyone',exact:true}).click();await expect(host.getByRole('heading',{name:'Your session has ended',exact:true})).toBeVisible({timeout:20000});roomEnded=true;report.cleanup.roomEndedByUI=true;
}catch(e){if(!report.setup.completed)report.setup.failure=clean(e.message);else report.fatal={stage:current,error:clean(e.message)};report.errors.push({stage:current,error:clean(e.message)});if(host)await snap(host,'fatal-host').catch(()=>{});}
finally{
 if(hs&&!roomEnded){try{await api(hs,'end',{});report.cleanup.roomEndedByScopedAPI=true;}catch(e){report.cleanup.roomEndFailure=clean(e.message);}}
 await Promise.all([...network.values()].flatMap(x=>x.pending));
 for(const context of contexts)await context.close().catch(()=>{});await browser?.close().catch(()=>{});report.cleanup.closedOwnedContexts=contexts.length;
 if(ownerTicketPath){try{fs.unlinkSync(ownerTicketPath);report.cleanup.consumedOwnerTicketRemoved=true;}catch{}}
 report.finishedAt=new Date().toISOString();report.endBuildID=fs.readFileSync('apps/meetings/.next/BUILD_ID','utf8').trim();report.artifactStable=report.buildID===report.endBuildID;
 report.status=!report.setup.failure&&!report.fatal&&report.artifactStable&&report.steps.length>0&&report.steps.every(s=>s.status==='PASS')&&report.errors.length===0?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,steps:report.steps.map(s=>({name:s.name,status:s.status})),report:path.relative(root,path.join(out,'result.json')),artifactStable:report.artifactStable}));
}
process.exitCode=report.status==='PASS'?0:1;
