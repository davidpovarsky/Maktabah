import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const root=process.cwd(),args=process.argv.slice(2);
assert.equal(args.length,4,'--dependencies <existing isolated runtime> --output <new evidence directory>');
assert.equal(args[0],'--dependencies');assert.equal(args[2],'--output');
const dependencies=path.resolve(args[1]),out=path.resolve(args[3]);
assert.ok(out.startsWith(root+path.sep),'Evidence must stay in this worktree');
assert.ok(!fs.existsSync(out),'Do not overwrite earlier evidence');
fs.mkdirSync(out,{recursive:true});
const require=createRequire(path.join(dependencies,'package.json'));
const {build}=require('esbuild'),{chromium}=require('playwright');
const hash=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const source=path.join(root,'apps/meetings/components/SourceReader.tsx'),fixture=path.join(root,'tests/e2e/fixtures/notes-panel-lifecycle.tsx');
const report={kind:'Notes lifecycle component regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),fixtureSHA256:hash(fs.readFileSync(fixture)),actualSourceReader:true,actualReact:true,originalRequestAPI:true,syntheticHTTPOnly:true,liveRoom:false,sharedWrites:false,tests:[],pageErrors:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[fixture],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"production"'},alias:{'reader-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts')},external:['node:*'],logLevel:'silent'});
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
let state,browser,context,page;
const clone=value=>JSON.parse(JSON.stringify(value));
const note=(id,share,body,version=1)=>({id,room:'notes-fixture-room',share_id:share,author:'fixture-self',body,version,created:1000,updated:1000+version,deleted:0});
function respond(res,status,body){if(!res.destroyed){res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(body));}}
const server=http.createServer(async(req,res)=>{
 if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style><style>html,body,#root{height:740px;margin:0}#root{display:flex}.source-reader{height:740px}body{background:white}</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');return;}
 if(req.url==='/component.js'){res.writeHead(200,{'Content-Type':'text/javascript'});res.end(fs.readFileSync(bundle));return;}
 const match=req.url?.match(/^\/api\/meetings\/v2\/rooms\/notes-fixture-room\/shares\/([^/]+)\/notes(?:\/([^/]+))?$/);
 if(!match){res.writeHead(404);res.end();return;}
 const current=state,share=match[1];
 if(req.headers.authorization!=='Bearer synthetic-not-a-live-token'){respond(res,403,{error:'fixture_scope'});return;}
 if(req.method==='GET'){
  current.reads.push({share});const snapshot={notes:clone(current.notes[share]??[])};
  const held={share,res,release:()=>respond(res,200,snapshot)};
  if(current.holdReads)current.pendingReads.push(held);else held.release();return;
 }
 let bytes='';for await(const part of req)bytes+=part;
 const body=JSON.parse(bytes),record={share,method:req.method,id:match[2]??null,body};current.writes.push(record);
 const held={res,record,release:(failure=false)=>{
  if(failure){respond(res,409,{error:'revision_conflict'});return;}
  const rows=current.notes[share]??=[];let result;
  if(req.method==='PATCH'){
   const old=rows.find(row=>row.id===match[2]);
   if(!old||old.version!==body.expectedVersion){respond(res,409,{error:'revision_conflict'});return;}
   result={...old,body:body.text,version:old.version+1,updated:old.updated+1};rows[rows.indexOf(old)]=result;
  }else{result=note('created-'+current.writes.length,share,body.text);rows.push(result);}
  respond(res,200,result);
 }};
 if(current.holdWrites)current.pendingWrites.push(held);else held.release(current.failWrites);
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const saveReport=()=>fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2)+'\n');
async function until(predicate,label,timeout=6000){const end=Date.now()+timeout;while(!predicate()){assert.ok(Date.now()<end,'Timed out: '+label);await pause(20);}}
async function start(notes={}){
 await page?.evaluate(()=>window.unmountNotes?.()).catch(()=>{});
 for(const held of [...(state?.pendingWrites??[]),...(state?.pendingReads??[])])respond(held.res,503,{error:'fixture_closed'});
 state={notes:clone(notes),reads:[],writes:[],pendingReads:[],pendingWrites:[],holdReads:false,holdWrites:false,failWrites:false};
 await page.goto('http://127.0.0.1:'+server.address().port);
 await page.evaluate(()=>window.mountNotes());
 await page.getByRole('button',{name:'Shared notes',exact:true}).click();
 await page.getByRole('textbox',{name:'Add a note',exact:true}).waitFor();
 await until(()=>state.reads.length>0,'initial notes request');
 await pause(60);
}
const editor=()=>page.getByRole('textbox',{name:'Add a note',exact:true});
const form=()=>page.locator('.notes-panel form');
const texts=()=>page.locator('.notes-panel .note > p').allTextContents();
async function submit(){await form().evaluate(el=>el.requestSubmit());}
async function test(name,fn){const begin=performance.now();try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-begin),evidence});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-begin),error:String(error.message).slice(0,1200)});}saveReport();}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1100,height:800}});page=await context.newPage();page.setDefaultTimeout(5000);
 page.on('pageerror',error=>report.pageErrors.push(error.message));
 await test('new typing survives an earlier note creation acknowledgement',async()=>{
  await start();state.holdWrites=true;await editor().fill('First note');await submit();await until(()=>state.pendingWrites.length===1,'held save');
  await editor().fill('New unsaved draft');state.pendingWrites[0].release();await page.getByText('First note',{exact:true}).waitFor();await pause(80);
  assert.equal(await editor().inputValue(),'New unsaved draft');return {draft:await editor().inputValue(),requests:state.writes.length};
 });
 await test('source replacement isolates note history and draft from a late save',async()=>{
  await start({'source-a':[note('a','source-a','Original A')],'source-b':[note('b','source-b','Original B')]});
  state.holdWrites=true;await editor().fill('A save');await submit();await until(()=>state.pendingWrites.length===1,'held A save');
  await page.evaluate(()=>window.selectNotesSource('source-b'));await page.getByText('Original B',{exact:true}).waitFor();
  const sourceBoundaryDraft=await editor().inputValue();await editor().fill('Private B draft');state.pendingWrites[0].release();await pause(180);
  assert.equal(sourceBoundaryDraft,'','A draft leaked into source B');assert.equal(await editor().inputValue(),'Private B draft');assert.deepEqual(await texts(),['Original B']);
  return {sourceBoundaryDraft,draft:await editor().inputValue(),notes:await texts()};
 });
 await test('a second submit cannot duplicate an in-flight note creation',async()=>{
  await start();state.holdWrites=true;await editor().fill('One note');await submit();await until(()=>state.pendingWrites.length===1,'first save');
  await submit();await pause(120);const requestCount=state.writes.length;
  for(const held of state.pendingWrites)held.release();await pause(100);
  assert.equal(requestCount,1);assert.equal(await editor().inputValue(),'');return {requests:requestCount};
 });
 await test('continued edit uses the acknowledgement version while retaining newer text',async()=>{
  await start({'source-a':[note('a','source-a','Original')]});await page.locator('.notes-panel .note').getByRole('button',{name:'Edit',exact:true}).click();
  state.holdWrites=true;await editor().fill('First edit');await submit();await until(()=>state.pendingWrites.length===1,'first edit');
  await editor().fill('Continued edit');state.pendingWrites[0].release();await page.getByText('First edit',{exact:true}).waitFor();await pause(80);
  assert.equal(await editor().inputValue(),'Continued edit');await submit();await until(()=>state.pendingWrites.length===2,'second edit');assert.equal(state.writes[1].method,'PATCH');assert.equal(state.writes[1].body.expectedVersion,2);
  state.pendingWrites[1].release();await page.getByText('Continued edit',{exact:true}).waitFor();await pause(60);assert.equal(await editor().inputValue(),'');return {versions:state.writes.map(row=>row.body.expectedVersion)};
 });
 await test('a stale polling response cannot roll back a committed note revision',async()=>{
  await start({'source-a':[note('a','source-a','Before edit')]});state.holdReads=true;await until(()=>state.pendingReads.length>=1,'normal four-second poll',5500);
  const stale=state.pendingReads[0];state.holdReads=false;
  await page.locator('.notes-panel .note').getByRole('button',{name:'Edit',exact:true}).click();await editor().fill('Committed version two');await submit();await page.getByText('Committed version two',{exact:true}).waitFor();
  stale.release();await pause(160);assert.deepEqual(await texts(),['Committed version two']);return {notes:await texts(),writes:state.writes.length,staleSnapshotVersion:1};
 });
 await test('current save failure preserves the draft and reports the canonical error',async()=>{
  await start();state.failWrites=true;await editor().fill('Preserve failed draft');await submit();await page.locator('.notes-panel [role="alert"]').waitFor();assert.equal(await editor().inputValue(),'Preserve failed draft');return {draft:await editor().inputValue(),requests:state.writes.length};
 });
 await test('unmount fences a late save without another history request',async()=>{
  await start();state.holdWrites=true;await editor().fill('Closing note');await submit();await until(()=>state.pendingWrites.length===1,'held final save');
  const reads=state.reads.length;await page.evaluate(()=>window.unmountNotes());state.pendingWrites[0].release();await pause(180);
  assert.equal(await page.locator('.notes-panel').count(),0);assert.equal(state.reads.length,reads);return {readsBeforeUnmount:reads,readsAfterResponse:state.reads.length};
 });
 report.mediaRequests=await page.evaluate(()=>window.mediaRequests);
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 await page?.evaluate(()=>window.unmountNotes?.()).catch(()=>{});
 for(const held of [...(state?.pendingWrites??[]),...(state?.pendingReads??[])])respond(held.res,503,{error:'fixture_closed'});
 try{await context?.close();report.cleanup.contextClosed=true;}catch(error){report.cleanup.contextError=String(error.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(error){report.cleanup.browserError=String(error.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;
 report.sourceUnchanged=hash(fs.readFileSync(source))===report.sourceSHA256;report.finishedAt=new Date().toISOString();
 report.status=!report.error&&report.tests.length===7&&report.tests.every(test=>test.status==='PASS')&&report.pageErrors.length===0&&report.sourceUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected&&report.mediaRequests?.length===0?'PASS':'FAIL';
 saveReport();console.log(JSON.stringify({status:report.status,tests:report.tests,pageErrors:report.pageErrors,cleanup:report.cleanup,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
