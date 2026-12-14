import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const root=process.cwd(),args=process.argv.slice(2);
assert.equal(args.length,6,'--dependencies <runtime root> --ui-dependencies <UI root> --output <evidence directory>');
assert.equal(args[0],'--dependencies');assert.equal(args[2],'--ui-dependencies');assert.equal(args[4],'--output');
const dependencies=path.resolve(args[1]),uiDependencies=path.resolve(args[3]),out=path.resolve(args[5]);
assert.ok(out.startsWith(root+path.sep),'Evidence must be in this worktree');
const require=createRequire(path.join(dependencies,'package.json'));
const {build}=require('esbuild'),{chromium}=require('playwright');
const hash=value=>crypto.createHash('sha256').update(value).digest('hex');
fs.mkdirSync(out,{recursive:true});
const source=path.join(root,'packages/chat/ChatPanel.tsx'),fixture=path.join(root,'tests/e2e/fixtures/chat-panel-context.tsx');
const report={kind:'ChatPanel late edit acknowledgement and draft ownership regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),serverSHA256:hash(fs.readFileSync(path.join(root,'server/store.py'))),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),harnessSHA256:hash(fs.readFileSync(fixture)),actualComponent:true,actualReact:true,actualVirtuoso:true,actualLiveKitRoomContext:true,roomConnection:false,api:'Synthetic loopback edit acknowledgements through the original request function; no canonical writer or live recipient',fullApp:false,physicalDevice:false,tests:[],pageErrors:[],requests:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[fixture],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(uiDependencies,'node_modules'),path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"production"'},alias:{'chat-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts')},external:['node:*'],logLevel:'silent'});
report.bundleSHA256=hash(fs.readFileSync(bundle));
const initialMessage=()=>({id:'editable-fixture',clientID:'fixture-client',roomID:'component-room',senderIdentity:'fixture-self',recipientIdentity:null,text:'Own editable fixture',replyTo:null,attachments:[],source:null,sequence:1,revision:1,createdAt:1797206400000,updatedAt:1797206400000,deleted:false,pinned:false,reactions:[]});
let row=initialMessage(),browser,context,page,gate=null,holdMode=null;
function reply(res,value,status=200){if(res.destroyed||res.writableEnded)return;res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(value));}
function acknowledge(res,body,mode){
 if(mode==='error'){reply(res,{error:'service_unavailable'},503);return;}
 if(body.expectedRevision!==row.revision){reply(res,{error:'revision_conflict'},409);return;}
 row={...row,text:body.text,revision:row.revision+1,updatedAt:row.updatedAt+1};reply(res,row);
}
function release(){if(!gate)return;const saved=gate;gate=null;acknowledge(saved.res,saved.body,saved.mode);}
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
const server=http.createServer(async(req,res)=>{
 const url=new URL(req.url,'http://127.0.0.1');
 if(url.pathname==='/'){res.setHeader('Content-Type','text/html');res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style><style>html,body,#root{height:740px;margin:0}#root{width:480px}.chat-panel{height:740px}body{background:white}</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');return;}
 if(url.pathname==='/component.js'){res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(bundle));return;}
 if(!url.pathname.startsWith('/api/meetings/v2/rooms/component-room/')){res.statusCode=404;res.end();return;}
 let body;const chunks=[];for await(const chunk of req)chunks.push(chunk);
 if(chunks.length)body=JSON.parse(Buffer.concat(chunks).toString('utf8'));
 report.requests.push({method:req.method,path:url.pathname,query:url.search,body});
 if(url.pathname.endsWith('/typing')){reply(res,{identities:[]});return;}
 if(url.pathname.endsWith('/chat/read')){reply(res,{readThrough:1});return;}
 if(url.pathname.endsWith('/chat/editable-fixture/edit')&&req.method==='POST'){
  if(holdMode){const mode=holdMode;holdMode=null;gate={res,body,mode};return;}
  acknowledge(res,body,'success');return;
 }
 if(url.pathname.endsWith('/chat')&&req.method==='GET'){
  if(url.searchParams.has('afterRevision'))reply(res,{messages:[],nextCursor:null,unread:0,nextRevision:Number(url.searchParams.get('afterRevision')),hasMore:false});
  else reply(res,{messages:[row],nextCursor:null,unread:0,revisionCursor:row.revision});
  return;
 }
 reply(res,{error:'fixture_operation_not_allowed'},403);
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const composer=()=>page.locator('.composer textarea');
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
async function mount(){release();holdMode=null;row=initialMessage();await page.evaluate(()=>window.mountChat('participant'));await page.getByText('Own editable fixture',{exact:true}).waitFor();}
async function edit(text,mode='success'){
 await page.getByRole('button',{name:'Edit',exact:true}).click();
 await composer().fill(text);holdMode=mode;
 await page.getByRole('button',{name:'Save',exact:true}).click();
 for(let n=0;n<100&&!gate;n++)await pause(10);assert.ok(gate,'Expected a held edit POST');
}
async function settle(){release();await pause(200);}
async function test(name,fn){const started=performance.now(),requestStart=report.requests.length;try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-started),evidence,requests:report.requests.slice(requestStart)});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-started),error:String(error.message).slice(0,1200),requests:report.requests.slice(requestStart)});}finally{release();holdMode=null;}save();}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:900,height:800}});page=await context.newPage();page.setDefaultTimeout(5000);
 page.on('pageerror',error=>report.pageErrors.push(error.message));await page.goto('http://127.0.0.1:'+server.address().port);
 await test('late edit acknowledgement preserves a draft in a different recipient context',async()=>{await mount();await edit('Saved public edit');await page.locator('.recipient select').selectOption('fixture-peer');await composer().fill('Private draft written after the edit');await settle();assert.equal(await composer().inputValue(),'Private draft written after the edit');const stored=await page.evaluate(()=>sessionStorage.getItem('itorah.draft.component-room.fixture-self.fixture-peer'));assert.equal(stored,'Private draft written after the edit');assert.equal(await page.evaluate(()=>sessionStorage.getItem('itorah.draft.component-room.fixture-self.room')??''),'');return {currentDraft:await composer().inputValue(),storedPrivateDraft:stored,committedText:row.text};});
 await test('new typing in the same editor survives and uses the acknowledged revision on next save',async()=>{await mount();await edit('First saved edit');await composer().fill('Newer unsaved edit');await settle();assert.equal(await composer().inputValue(),'Newer unsaved edit');assert.equal(await page.getByRole('button',{name:'Save',exact:true}).count(),1);await page.getByRole('button',{name:'Save',exact:true}).click();await pause(200);const edits=report.requests.filter(request=>request.path.endsWith('/edit'));assert.equal(edits.at(-1).body.expectedRevision,2);assert.equal(row.text,'Newer unsaved edit');assert.equal(await composer().inputValue(),'');return {secondExpectedRevision:edits.at(-1).body.expectedRevision,committedText:row.text};});
 await test('late edit failure does not mark a different recipient draft as failed',async()=>{await mount();await edit('Rejected public edit','error');await page.locator('.recipient select').selectOption('fixture-peer');await composer().fill('New private draft');await settle();assert.equal(await page.locator('[role="alert"]').count(),0);assert.equal(await composer().inputValue(),'New private draft');return {alerts:0,currentDraft:await composer().inputValue()};});
 await test('cancel and reopen remains a new edit intent even with identical text',async()=>{await mount();await edit('Repeated edit text');await page.locator('.composer').getByRole('button',{name:'Cancel',exact:true}).click();await page.getByRole('button',{name:'Edit',exact:true}).click();await composer().fill('Repeated edit text');await settle();assert.equal(await composer().inputValue(),'Repeated edit text');assert.equal(await page.evaluate(()=>sessionStorage.getItem('itorah.draft.component-room.fixture-self.room')),'Repeated edit text');assert.equal(await page.getByRole('button',{name:'Save',exact:true}).count(),1);return {currentDraft:await composer().inputValue(),stillEditing:true};});
 await test('unchanged editor clears after its own successful acknowledgement',async()=>{await mount();await edit('Ordinary saved edit');await settle();assert.equal(await composer().inputValue(),'');assert.equal(await page.getByRole('button',{name:'Save',exact:true}).count(),0);await page.getByText('Ordinary saved edit',{exact:true}).waitFor();return {currentDraft:'',committedText:row.text};});
 report.mediaRequests=await page.evaluate(()=>window.mediaRequests);await page.evaluate(()=>window.unmountChat());
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 release();
 try{await context?.close();report.cleanup.contextClosed=true;}catch(e){report.cleanup.contextError=String(e.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(e){report.cleanup.browserError=String(e.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.serverUnchanged=report.serverSHA256===hash(fs.readFileSync(path.join(root,'server/store.py')));report.finishedAt=new Date().toISOString();
 report.messageSendRequests=report.requests.filter(request=>request.method==='POST'&&request.path.endsWith('/chat'));
 report.status=!report.error&&report.tests.length===5&&report.tests.every(t=>t.status==='PASS')&&report.pageErrors.length===0&&report.mediaRequests?.length===0&&report.messageSendRequests.length===0&&report.sourceUnchanged&&report.serverUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,tests:report.tests.map(t=>({name:t.name,status:t.status,error:t.error})),pageErrors:report.pageErrors,mediaRequests:report.mediaRequests,messageSendRequests:report.messageSendRequests,cleanup:report.cleanup,sourceSHA256:report.sourceSHA256,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
