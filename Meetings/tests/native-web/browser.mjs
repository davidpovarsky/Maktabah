import {chromium, expect} from '@playwright/test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {execFileSync} from 'node:child_process';

const directory = process.env.ITC_NATIVE_WEB_RUN_DIRECTORY;
assert.ok(directory?.startsWith('/Users/m1/builds/itorah-meetings-contract-f3696f61/native-web/'));
const root = process.cwd(), origin = 'http://127.0.0.1:4317';
const sourcePath = '/Users/m1/builds/itorah-meetings-contract-f3696f61/SwiftPackage/Sources/iTorahCommunicationKit/StudyAnchor.swift';
const source = fs.readFileSync(sourcePath, 'utf8');
const sourceHash = crypto.createHash('sha256').update(Buffer.from(source)).digest('hex');
const report = {scope: 'Actual original Swift SDK and browser UI; isolated localhost authority and source fixtures',
  physicalDevice: false, publicInternet: false, fullOtzariaApp: false, startedAt: new Date().toISOString(),
  buildID: fs.readFileSync(path.join(root, 'apps/meetings/.next/BUILD_ID'), 'utf8').trim(),
  driverSHA256: crypto.createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex'),
  steps: [], screenshots: [], errors: [], status: 'RUNNING'};
let browser, page, session, nativeSession, shared, current = 'setup';
const privateValues = new Set();
function rememberSecret(value) { if (typeof value === 'string' && value.length >= 8) privateValues.add(value); }
function rememberSession(value) {
  for (const key of ['sessionToken', 'inviteCode', 'token', 'mediaToken']) rememberSecret(value?.[key]);
}
const clean = value => {
  let text = String(value);
  for (const secret of [...privateValues].sort((a,b)=>b.length-a.length)) text = text.replaceAll(secret, '[redacted]');
  return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g, '[redacted]')
    .replace(/(Bearer\s+)[^\s"'<>]+/gi, '$1[redacted]').slice(0,2000);
};
function save() { fs.writeFileSync(path.join(directory, 'browser-result.json'), JSON.stringify(report, null, 2)); }
function signal(name) { fs.writeFileSync(path.join(directory, name + '.json'), '{"ready":true}'); }
async function phase(name, seconds = 35) {
  const started = Date.now();
  while (Date.now() - started < seconds * 1000) {
    if (fs.existsSync(path.join(directory, 'native-failure.json'))) throw new Error('Native acceptance reported a failure');
    const file = path.join(directory, name + '.json');
    if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  throw new Error('Native phase deadline: ' + name);
}
async function step(name, operation) {
  current = name; const start = performance.now();
  try { await operation(); report.steps.push({name, status:'PASS', durationMs: Math.round(performance.now()-start)}); }
  catch (error) { report.steps.push({name, status:'FAIL', error:clean(error.message), durationMs:Math.round(performance.now()-start)}); throw error; }
  finally { save(); }
}
async function capture(name) {
  const file = path.join(directory, name + '.png');
  await page.screenshot({path:file, fullPage:true, mask:[page.locator('input[type=password]')]});
  report.screenshots.push({file:path.basename(file), sha256:crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')}); save();
}
async function api(session, suffix, body) {
  const response = await fetch('http://127.0.0.1:4318/v2/rooms/' + session.roomID + '/' + suffix,
    {method:body === undefined?'GET':'POST', headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},
      body:body === undefined?undefined:JSON.stringify(body)});
  const value = await response.json();
  if (!response.ok) throw new Error('Local canonical request HTTP' + response.status + ' ' + (value.error?.code ?? value.error ?? 'failure'));
  return value;
}
async function select(start, end) {
  await page.locator('.source-text p').first().evaluate((element, positions) => {
    function point(offset) {
      const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT); let node;
      while ((node = walker.nextNode())) { if (offset <= node.textContent.length) return [node,offset]; offset -= node.textContent.length; }
      throw new Error('Selection is outside the real displayed source');
    }
    const [a, ai] = point(positions.start), [b, bi] = point(positions.end), range = document.createRange();
    range.setStart(a,ai); range.setEnd(b,bi); const selection = window.getSelection();
    selection.removeAllRanges(); selection.addRange(range); element.dispatchEvent(new MouseEvent('mouseup',{bubbles:true}));
  }, {start,end});
}
async function people() {
  if (!await page.locator('.people-list').isVisible()) await page.locator('.rail').getByRole('button',{name:/^People/}).click();
}
try {
  browser = await chromium.launch({headless:true,args:['--autoplay-policy=no-user-gesture-required']});
  const context = await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});
  await context.addInitScript(() => {window.__mediaCalls=0;const original=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
    navigator.mediaDevices.getUserMedia=(...args)=>{window.__mediaCalls++;return original(...args);};});
  page = await context.newPage(); page.on('pageerror', error=>report.errors.push(clean(error.message)));
  const ownerFile = path.join(directory,'owner-code.txt');
  execFileSync(process.env.ITC_NATIVE_WEB_PYTHON ?? 'python3',['server/broker.py','--db',path.join(directory,'state.sqlite3'),'issue-owner','--output',ownerFile],{cwd:root,stdio:['ignore','pipe','pipe']});
  const code = fs.readFileSync(ownerFile,'utf8').trim(); rememberSecret(code); fs.unlinkSync(ownerFile);
  await page.goto(origin); await page.getByRole('button',{name:'English',exact:true}).click();
  await page.getByRole('button',{name:'Start a session',exact:true}).click();
  await page.getByTestId('invitation-code').fill(code); await page.locator('input[name=displayName]').fill('Browser acceptance');
  await page.getByLabel('Session title',{exact:true}).fill('Native and browser — isolated acceptance');
  await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
  const redeemed = page.waitForResponse(r=>new URL(r.url()).pathname==='/api/meetings/v2/redeem'&&r.request().method()==='POST');
  await page.getByRole('button',{name:'Enter session',exact:true}).click(); const redemption=await redeemed;
  assert.equal(redemption.status(),200); session=await redemption.json(); rememberSession(session);
  await expect(page.locator('.room-shell')).toBeVisible({timeout:20000});
  await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});
  assert.equal(await page.evaluate(()=>window.__mediaCalls),0);
  await page.locator('.rail').getByRole('button',{name:'Share a source',exact:true}).click();
  const dialog=page.getByRole('dialog'); await dialog.getByLabel('Source title',{exact:true}).fill('StudyAnchor.swift — actual selected source');
  await dialog.getByLabel('Text you chose to share',{exact:true}).fill(source);
  await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Existing project source; explicitly selected for isolated acceptance');
  await dialog.getByLabel('I have permission to share this content with this room.',{exact:true}).check();
  const published=page.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/shares')&&r.request().method()==='POST');
  await dialog.getByRole('button',{name:'Share a source',exact:true}).click(); const publication=await published;
  assert.equal(publication.status(),200); shared=await publication.json(); assert.equal(shared.anchor.contentHash,sourceHash);
  await expect(page.locator('.source-text')).toContainText('import Foundation');
  const nativeRedemption=await fetch('http://127.0.0.1:4318/v2/redeem',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({code:session.inviteCode,role:'guest',displayName:'Native acceptance'})});
  assert.equal(nativeRedemption.status,200); nativeSession=await nativeRedemption.json(); rememberSession(nativeSession);
  assert.equal(nativeSession.admission,'waiting'); assert.equal(nativeSession.token,null);
  await people(); await page.locator('.people-list article').filter({hasText:'Native acceptance'}).getByRole('button',{name:'Admit',exact:true}).click();
  await expect.poll(async()=>{try{return (await api(nativeSession,'state')).self?.admission;}catch{return 'waiting';}},{timeout:15000}).toBe('admitted');
  const mediaResponse=await fetch('http://127.0.0.1:4318/v2/media-token',{method:'POST',headers:{Authorization:'Bearer '+nativeSession.sessionToken,'Content-Type':'application/json'},body:'{}'});
  assert.equal(mediaResponse.status,200); const media=await mediaResponse.json(); rememberSession(media);
  assert.equal(media.serverURL,'wss://localhost:18496');
  fs.writeFileSync(path.join(directory,'native-config.json'),JSON.stringify({roomID:session.roomID,identity:nativeSession.identity,
    hostIdentity:session.identity,sessionToken:nativeSession.sessionToken,mediaToken:media.token,
    serverURL:'ws://127.0.0.1:18497',canonicalServerURL:media.serverURL,
    shareID:shared.id,anchor:shared.anchor,localSourcePath:sourcePath}),{mode:0o600});
  report.setup='One authorized browser host and one admitted native SDK client; camera and microphone remain off.';save();

  await step('Native late join opens the exact preexisting source without content transfer',async()=>{
    const native=await phase('native-ready',60);assert.equal(native.sourceSHA256,sourceHash);assert.equal(native.localSourceTransfers,0);
    assert.equal(native.camera,false);assert.equal(native.microphone,false);assert.equal(native.chatHintsAttached,true);
  });
  await step('Browser presenter checks only the selected source through actual native RPC',async()=>{
    await people();const row=page.locator('.people-list article').filter({hasText:'Native acceptance'});
    await row.getByTestId('check-source-availability').click();
    await expect(row.getByTestId('source-availability-result')).toHaveAttribute('data-status','exact',{timeout:20000});
  });
  await step('Browser selection reaches native; independent reading and explicit return are preserved',async()=>{
    await select(0,8);await phase('native-followed-selection');signal('request-opt-out');await phase('native-opted-out');
    await select(8,16);await phase('native-returned-to-shared-source');
  });
  await step('Presenter handover and opt-in capability work across Swift and browser',async()=>{
    await people();await page.locator('.people-list article').filter({hasText:'Native acceptance'}).getByRole('button',{name:'Make presenter',exact:true}).click();
    await phase('native-browser-consent-declined');
    await page.getByRole('button',{name:'Settings',exact:true}).click();
    await page.getByTestId('source-availability-consent').check();
    await page.getByRole('dialog').getByRole('button',{name:'Close',exact:true}).click();
    await page.getByRole('button',{name:'Follow presenter',exact:true}).click();signal('browser-capability-consent');
    const published=await phase('native-published-source');assert.equal(published.capability,'exact');assert.equal(published.realtimeDelivered,true);
    await expect(page.locator('.shared-selection')).not.toHaveCount(0,{timeout:15000});
    await expect.poll(async()=>(await api(session,'state')).study.event.anchor.selection,{timeout:15000}).toEqual({startUTF16:16,endUTF16:24});
    await capture('native-presenter-and-shared-source');
  });
  await step('Durable chat, reply, source card and edit flow between actual native and browser clients',async()=>{
    if(!await page.locator('.chat-panel').isVisible())await page.locator('.rail').getByRole('button',{name:/^Chat/}).click();
    await page.getByRole('textbox',{name:'Write a message…',exact:true}).fill('Browser to Swift acceptance');
    await page.getByRole('button',{name:'Send',exact:true}).click();await phase('native-chat-sent');
    const row=page.getByRole('article',{name:'Native acceptance',exact:true}).filter({hasText:'Swift to browser acceptance'});
    await expect(row).toBeVisible({timeout:20000});await expect(row).toContainText('Browser to Swift acceptance');
    await row.locator('.source-card').click();await expect(page.locator('.reader-heading h2')).toHaveText(shared.title);
    signal('browser-chat-observed');await phase('native-chat-edited');
    await expect(page.getByRole('article',{name:'Native acceptance',exact:true}).filter({hasText:'Swift edited canonical message'})).toBeVisible({timeout:20000});
    await capture('native-browser-rich-chat');
  });
  await step('Deleting a selected source clears shared access and preserves native independent reading and call',async()=>{
    signal('request-native-independent-before-delete');await phase('native-independent-before-delete');
    await page.locator('.rail').getByRole('button',{name:/^Sources/}).click();
    await page.getByRole('button',{name:'Delete '+shared.title,exact:true}).click();
    await expect.poll(async()=>(await api(session,'state')).study,{timeout:15000}).toBeNull();
    const native=await phase('native-share-revoked');assert.equal(native.sharedCleared,true);
    assert.equal(native.privateReadingPreserved,true);assert.equal(native.callConnected,true);assert.equal(native.chatActive,true);
    await expect(page.locator('.source-text')).toHaveCount(0,{timeout:15000});
  });
  await step('Host end disconnects real RTC and clears native study, chat and drafts',async()=>{
    page.once('dialog',dialog=>dialog.accept());await page.getByRole('button',{name:'End for everyone',exact:true}).click();
    await expect(page.getByRole('heading',{name:'Your session has ended',exact:true})).toBeVisible({timeout:15000});
    const native=await phase('native-complete');assert.equal(native.studyRevoked,true);assert.equal(native.chatRevoked,true);assert.equal(native.roomDisconnected,true);
    assert.equal(await page.evaluate(()=>window.__mediaCalls),0);await capture('native-browser-clean-end');
  });
  assert.equal(report.errors.length,0,'Browser page errors prevent acceptance');
  report.status='PASS';
}catch(error){report.status='FAIL';report.failure={step:current,error:clean(error.message)};if(page)await capture('failure-browser').catch(()=>{});}
finally{
  if(session&&report.status!=='PASS')await api(session,'end',{}).catch(()=>{});
  await browser?.close().catch(()=>{});
  if(report.errors.length && report.status==='PASS') {
    report.status='FAIL';report.failure={step:'browser runtime',error:'Browser page errors prevent acceptance'};
  }
  report.finishedAt=new Date().toISOString();save();
  console.log(JSON.stringify({status:report.status,stepCount:report.steps.length,report:'browser-result.json',failure:report.failure}));
}
process.exitCode=report.status==='PASS'?0:1;
