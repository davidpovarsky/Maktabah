import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const root=process.cwd(),args=process.argv.slice(2);
assert.ok(args.length===6||args.length===8,'--dependencies <runtime root> --ui-dependencies <UI root> --output <evidence directory> [--case <exact test name>]');
const onlyCase=args.length===8?args[7]:null;if(onlyCase)assert.equal(args[6],'--case');
assert.equal(args[0],'--dependencies');assert.equal(args[2],'--ui-dependencies');assert.equal(args[4],'--output');
const dependencies=path.resolve(args[1]),uiDependencies=path.resolve(args[3]),out=path.resolve(args[5]);
assert.ok(out.startsWith(root+path.sep),'Evidence must be in this worktree');
const require=createRequire(path.join(dependencies,'package.json'));
const {build}=require('esbuild'),{chromium}=require('playwright');
const hash=value=>crypto.createHash('sha256').update(value).digest('hex');
fs.mkdirSync(out,{recursive:true});
const source=path.join(root,'packages/chat/ChatPanel.tsx'),fixture=path.join(root,'tests/e2e/fixtures/chat-panel-context.tsx');
const report={kind:'ChatPanel query ownership and canonical permission UI regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),serverSHA256:hash(fs.readFileSync(path.join(root,'server/store.py'))),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),harnessSHA256:hash(fs.readFileSync(fixture)),actualComponent:true,actualReact:true,actualVirtuoso:true,actualLiveKitRoomContext:true,roomConnection:false,api:'Loopback HTTP fixtures through the original request function; no live authority or user messages',fullApp:false,physicalDevice:false,tests:[],onlyCase,pageErrors:[],requests:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[fixture],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(uiDependencies,'node_modules'),path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"production"'},alias:{'chat-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts')},external:['node:*'],logLevel:'silent'});
report.bundleSHA256=hash(fs.readFileSync(bundle));
const sourceAnchor=page=>({contentEngineID:'fixture-engine',bookID:'fixture-book',editionID:'fixture-edition',sourceVersion:'1',contentHash:'a'.repeat(64),contentType:'pdf',locationID:'page:'+page,page});
function message(id,text,sequence,{sender='fixture-peer',recipient=null,revision=sequence,source=null}={}){
 return {id,clientID:'client-'+id,roomID:'component-room',senderIdentity:sender,recipientIdentity:recipient,text,replyTo:null,attachments:[],source,sequence,revision,createdAt:1797206400000,updatedAt:1797206400000,deleted:false,pinned:false,reactions:[]};
}
const publicMessage=message('public-peer','Public fixture message',10);
const ownMessage=message('public-own','Own fixture message',11,{sender:'fixture-self'});
const privateMessage=message('private-peer','Private fixture message',12,{recipient:'fixture-self'});
const ownPrivate=message('private-own','Own private fixture message',13,{sender:'fixture-self',recipient:'fixture-peer'});
const alphaCurrent=message('alpha-current','alpha current result',100);
const alphaOlder=message('alpha-older','alpha older result',80);
const betaCurrent=message('beta-current','beta current result',200);
const betaOlder=message('beta-older','beta older result',180);
const oldSnapshot=message('snapshot-row','alpha stale snapshot',70,{revision:90,source:{shareID:'fixture-source',anchor:sourceAnchor(1)}});
const newSnapshot=message('snapshot-row','alpha newest canonical snapshot',70,{revision:120,source:{shareID:'fixture-source',anchor:sourceAnchor(9)}});
let browser,context,page,gate=null,holdMode=null,snapshotNew=false,fixtureMode='query';
function reply(res,value,status=200){if(res.destroyed||res.writableEnded)return;res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(value));}
function chatPage(messages,nextCursor=null,revisionCursor=100){return {messages,nextCursor,unread:0,revisionCursor};}
function release(){
 if(!gate)return null;const saved=gate;gate=null;
 reply(saved.res,saved.mode==='error'?{error:'service_unavailable'}:saved.body,saved.mode==='error'?503:200);
 return {query:saved.query,aborted:saved.aborted,mode:saved.mode};
}
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
const server=http.createServer((req,res)=>{
 const url=new URL(req.url,'http://127.0.0.1');
 if(url.pathname==='/'){res.setHeader('Content-Type','text/html');res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style><style>html,body,#root{height:740px;margin:0}#root{width:480px}.chat-panel{height:740px}body{background:white}</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');return;}
 if(url.pathname==='/component.js'){res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(bundle));return;}
 if(!url.pathname.startsWith('/api/meetings/v2/rooms/component-room/')){res.statusCode=404;res.end();return;}
 const query=url.searchParams.get('query'),before=url.searchParams.get('before'),after=url.searchParams.get('afterRevision');
 report.requests.push({method:req.method,path:url.pathname,query,before,after});
 if(url.pathname.endsWith('/typing')){reply(res,{identities:[]});return;}
 if(url.pathname.endsWith('/chat/read')){reply(res,{readThrough:200});return;}
 if(!url.pathname.endsWith('/chat')||req.method!=='GET'){reply(res,{error:'fixture_mutation_not_allowed'},403);return;}
 if(after!==null){reply(res,{messages:[],nextCursor:null,unread:0,nextRevision:Number(after),hasMore:false});return;}
 if(query==='alpha'){
  const body=before?chatPage(fixtureMode==='snapshot'?[oldSnapshot]:[alphaOlder],'70',100):snapshotNew?chatPage([newSnapshot,alphaCurrent],null,120):chatPage([alphaCurrent],'90',100);
  if(before&&holdMode){const mode=holdMode;holdMode=null;gate={res,body,query,mode,aborted:false};res.on('close',()=>{if(!res.writableEnded&&gate?.res===res)gate.aborted=true;});return;}
  reply(res,body);return;
 }
 if(query==='beta'){reply(res,before?chatPage([betaOlder],null,200):chatPage([betaCurrent],'190',200));return;}
 if(query){reply(res,chatPage([],null,200));return;}
 reply(res,chatPage([publicMessage,ownMessage,privateMessage,ownPrivate],null,100));
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
async function mount(role='participant'){
 release();holdMode=null;snapshotNew=false;fixtureMode='query';
 await page.evaluate(role=>window.mountChat(role),role);
 await page.getByText('Public fixture message',{exact:true}).waitFor();
}
async function query(value){await page.locator('.chat-tools input').fill(value);await page.getByText(value+' current result',{exact:true}).waitFor();}
async function olderHeld(mode='hold'){holdMode=mode;await page.getByRole('button',{name:'Earlier messages',exact:true}).click();for(let n=0;n<100&&!gate;n++)await pause(10);assert.ok(gate,'Expected a real earlier-page HTTP request to be held');}
async function rows(){return page.locator('.message-bubble > p').allTextContents();}
async function test(name,fn){if(onlyCase&&name!==onlyCase)return;const start=performance.now(),requestStart=report.requests.length;try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-start),evidence,requests:report.requests.slice(requestStart)});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-start),error:String(error.message).slice(0,1200),requests:report.requests.slice(requestStart)});}finally{release();holdMode=null;}save();}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:900,height:800}});page=await context.newPage();page.setDefaultTimeout(5000);
 page.on('pageerror',error=>report.pageErrors.push(error.message));
 await page.goto('http://127.0.0.1:'+server.address().port);
 await test('participant and presenter see no moderator-only public actions',async()=>{await mount();const row=page.locator('.message').filter({hasText:'Public fixture message'});assert.equal(await row.getByRole('button',{name:'Pin',exact:true}).count(),0);assert.equal(await row.getByRole('button',{name:'Delete',exact:true}).count(),0);await page.evaluate(()=>window.setRole('presenter'));await pause(40);assert.equal(await row.getByRole('button',{name:'Pin',exact:true}).count(),0);const own=page.locator('.message').filter({hasText:'Own fixture message'});assert.equal(await own.getByRole('button',{name:'Edit',exact:true}).count(),1);assert.equal(await own.getByRole('button',{name:'Delete',exact:true}).count(),1);return {participantPin:0,presenterPin:0,ownEdit:1,ownDelete:1};});
 await test('host and cohost get canonical public pin and moderation delete',async()=>{await mount('host');const row=page.locator('.message').filter({hasText:'Public fixture message'});assert.equal(await row.getByRole('button',{name:'Pin',exact:true}).count(),1);assert.equal(await row.getByRole('button',{name:'Delete',exact:true}).count(),1);await page.evaluate(()=>window.setRole('cohost'));await pause(40);assert.equal(await row.getByRole('button',{name:'Delete',exact:true}).count(),1);await page.evaluate(()=>window.setRole('participant'));await pause(40);assert.equal(await row.getByRole('button',{name:'Delete',exact:true}).count(),0);return {hostDelete:1,cohostDelete:1,afterDemotionDelete:0};});
 await test('private audience never exposes moderator pin or other-author delete',async()=>{await mount('host');await page.locator('.recipient select').selectOption('fixture-peer');await page.getByText('Private fixture message',{exact:true}).waitFor();const other=page.locator('.message').filter({has:page.getByText('Private fixture message',{exact:true})});assert.equal(await other.getByRole('button',{name:'Pin',exact:true}).count(),0);assert.equal(await other.getByRole('button',{name:'Delete',exact:true}).count(),0);const own=page.locator('.message').filter({hasText:'Own private fixture message'});assert.equal(await own.getByRole('button',{name:'Delete',exact:true}).count(),1);return {privatePin:0,otherPrivateDelete:0,ownPrivateDelete:1};});
 await test('late earlier page cannot enter a different query or replace its cursor',async()=>{await mount();await query('alpha');await olderHeld();await query('beta');const releaseEvidence=release();await pause(250);assert.deepEqual(await rows(),['beta current result']);await page.getByRole('button',{name:'Earlier messages',exact:true}).click();await page.getByText('beta older result',{exact:true}).waitFor();const last=report.requests.filter(request=>request.query==='beta'&&request.before).at(-1);assert.equal(last.before,'190');return {rows:await rows(),lateRequest:releaseEvidence,currentCursor:last.before};});
 await test('late earlier-page failure does not show an error for a new query',async()=>{await mount();await query('alpha');await olderHeld('error');await query('beta');const releaseEvidence=release();await pause(250);assert.equal(await page.locator('[role="alert"]').count(),0);assert.deepEqual(await rows(),['beta current result']);return {alerts:0,lateRequest:releaseEvidence};});
 await test('older search snapshot cannot overwrite a newer revision or source location',async()=>{await mount();fixtureMode='snapshot';await query('alpha');await olderHeld();snapshotNew=true;await page.evaluate(()=>window.refreshChat());await page.getByText('alpha newest canonical snapshot',{exact:true}).waitFor();const releaseEvidence=release();await pause(250);assert.equal(await page.getByText('alpha newest canonical snapshot',{exact:true}).count(),1,'A late older snapshot replaced the accepted newer row');assert.equal(await page.getByText('alpha stale snapshot',{exact:true}).count(),0);const row=page.locator('.message').filter({hasText:'alpha newest canonical snapshot'});assert.ok((await row.locator('.source-card').innerText()).includes('page:9'));assert.equal(await page.getByRole('button',{name:'Earlier messages',exact:true}).count(),0);return {rows:await rows(),sourceLocation:'page:9',lateRequest:releaseEvidence};});
 await test('current query still accepts an ordinary earlier page',async()=>{await mount();await query('alpha');await page.getByRole('button',{name:'Earlier messages',exact:true}).click();await page.getByText('alpha older result',{exact:true}).waitFor();assert.deepEqual(await rows(),['alpha older result','alpha current result']);return {rows:await rows()};});
 report.mediaRequests=await page.evaluate(()=>window.mediaRequests);report.roomState=await page.evaluate(()=>window.unmountChat());
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 release();
 try{await context?.close();report.cleanup.contextClosed=true;}catch(e){report.cleanup.contextError=String(e.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(e){report.cleanup.browserError=String(e.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.serverUnchanged=report.serverSHA256===hash(fs.readFileSync(path.join(root,'server/store.py')));report.finishedAt=new Date().toISOString();
 report.mutationRequests=report.requests.filter(request=>request.method!=='GET'&&!request.path.endsWith('/chat/read'));
 report.status=!report.error&&report.tests.length===(onlyCase?1:7)&&report.tests.every(t=>t.status==='PASS')&&report.pageErrors.length===0&&report.mediaRequests?.length===0&&report.mutationRequests.length===0&&report.sourceUnchanged&&report.serverUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,tests:report.tests.map(t=>({name:t.name,status:t.status,error:t.error})),pageErrors:report.pageErrors,mediaRequests:report.mediaRequests,mutationRequests:report.mutationRequests,cleanup:report.cleanup,sourceSHA256:report.sourceSHA256,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
