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
assert.ok(!fs.existsSync(out),'Do not overwrite earlier evidence');fs.mkdirSync(out,{recursive:true});
const require=createRequire(path.join(dependencies,'package.json'));
const {build}=require('esbuild'),{chromium}=require('playwright');
const hash=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const source=path.join(root,'apps/meetings/components/ShareDialog.tsx'),fixture=path.join(root,'tests/e2e/fixtures/share-rights-retry.tsx');
const report={kind:'Share-dialog rights and retry component regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),fixtureSHA256:hash(fs.readFileSync(fixture)),apiSHA256:hash(fs.readFileSync(path.join(root,'packages/communication-web/api.ts'))),storeSHA256:hash(fs.readFileSync(path.join(root,'server/store.py'))),actualShareDialog:true,actualReact:true,actualReactAria:true,originalRequestAndUploadAPI:true,syntheticHTTPOnly:true,liveRoom:false,sharedWrites:false,tests:[],pageErrors:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[fixture],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"production"'},alias:{'share-dialog-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts')},external:['node:*'],logLevel:'silent'});
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
const fileBytes=Buffer.from('Authorized synthetic file for the rights/retry component check.\n');
let state,browser,context,page;
const clone=value=>JSON.parse(JSON.stringify(value));
const uploadView=row=>({id:row.id,filename:row.filename,mimeType:row.mimeType,size:row.size,sha256:row.sha256,received:row.received,state:row.state,expiresAt:row.expiresAt,maxChunkBytes:16384});
function respond(res,status,body){if(!res.destroyed){res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(body));}}
const server=http.createServer(async(req,res)=>{
 if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');return;}
 if(req.url==='/component.js'){res.writeHead(200,{'Content-Type':'text/javascript'});res.end(fs.readFileSync(bundle));return;}
 const prefix='/api/meetings/v2/rooms/share-rights-fixture-room/';
 if(!req.url?.startsWith(prefix)||req.headers.authorization!=='Bearer synthetic-not-a-live-token'){respond(res,403,{error:'fixture_scope'});return;}
 const current=state,route=req.url.slice(prefix.length);
 let raw='';for await(const part of req)raw+=part;const body=raw?JSON.parse(raw):null;
 if(route==='uploads'&&req.method==='POST'){
  const row={...clone(body),id:'fixture-upload-'+(current.created.length+1),received:0,state:'uploading',expiresAt:Date.now()+60000,bytes:Buffer.alloc(0)};
  current.uploads.set(row.id,row);current.created.push(clone(body));respond(res,200,uploadView(row));return;
 }
 const match=route.match(/^uploads\/([^/]+)(?:\/(retry|chunks|complete))?$/);
 if(match){
  const row=current.uploads.get(match[1]);if(!row){respond(res,404,{error:'file_unavailable'});return;}
  if(!match[2]&&req.method==='GET'){current.statusReads.push(row.id);respond(res,200,uploadView(row));return;}
  if(!match[2]&&req.method==='DELETE'){row.state='cancelled';row.received=0;row.bytes=Buffer.alloc(0);current.cancelled.push(row.id);respond(res,200,{cancelled:true});return;}
  if(match[2]==='retry'){current.retried.push(row.id);row.state='uploading';row.received=0;row.bytes=Buffer.alloc(0);respond(res,200,uploadView(row));return;}
  if(match[2]==='chunks'){
   const release=()=>{if(row.state!=='uploading'){respond(res,409,{error:'upload_cancelled'});return;}const bytes=Buffer.from(body.bytesBase64,'base64');assert.equal(body.offset,row.received);row.bytes=Buffer.concat([row.bytes,bytes]);row.received=row.bytes.length;respond(res,200,uploadView(row));};
   if(current.holdChunks)current.pendingChunks.push({res,release});else release();return;
  }
  if(match[2]==='complete'){if(row.received!==row.size||hash(row.bytes)!==row.sha256){respond(res,409,{error:'content_hash_mismatch'});return;}row.state='complete';respond(res,200,uploadView(row));return;}
 }
 if(route==='shares'&&req.method==='POST'){
  current.publications.push(clone(body));
  if(current.failPublications){respond(res,503,{error:'service_unavailable'});return;}
  const upload=current.uploads.get(body.fileID);
  if(!upload||upload.state!=='complete'){respond(res,403,{error:'file_unavailable'});return;}
  // Original store.publish_share requires exact equality with upload rights.
  if(JSON.stringify(upload.rights)!==JSON.stringify(body.rights)){respond(res,409,{error:'rights_mismatch'});return;}
  const shared={...body,id:'fixture-share-'+current.publications.length,ownerIdentity:'fixture-owner',createdAt:Date.now(),expiresAt:upload.expiresAt};
  current.accepted.push(clone(shared));respond(res,200,shared);return;
 }
 respond(res,404,{error:'fixture_route'});
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const save=()=>fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2)+'\n');
async function until(predicate,label,timeout=6000){const end=Date.now()+timeout;while(!predicate()){assert.ok(Date.now()<end,'Timed out: '+label);await pause(20);}}
async function start(){
 await page?.evaluate(()=>window.unmountShare?.()).catch(()=>{});
 for(const pending of state?.pendingChunks??[])respond(pending.res,503,{error:'fixture_closed'});
 state={uploads:new Map(),created:[],statusReads:[],cancelled:[],retried:[],publications:[],accepted:[],pendingChunks:[],holdChunks:false,failPublications:false};
 await page.goto('http://127.0.0.1:'+server.address().port);await page.evaluate(()=>window.mountShare());
 const dialog=page.getByRole('dialog');await dialog.getByRole('button',{name:'File',exact:true}).click();
 await dialog.getByLabel('Source title',{exact:true}).fill('Synthetic selected file');
 await dialog.locator('input[type=file]').setInputFiles({name:'authorized-fixture.txt',mimeType:'text/plain',buffer:fileBytes});
 await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Original fixture permission');
 await dialog.getByLabel('I have permission to share this content with this room.',{exact:true}).check();return dialog;
}
async function submit(dialog){await dialog.locator('form').evaluate(form=>form.requestSubmit());}
async function failedPublication(dialog){state.failPublications=true;await submit(dialog);await dialog.getByRole('alert').waitFor();assert.equal(state.created.length,1);assert.equal(state.publications.length,1);assert.equal([...state.uploads.values()][0].state,'complete');state.failPublications=false;}
async function shared(dialog){await submit(dialog);await page.waitForFunction(()=>window.shared.length===1);assert.equal(state.accepted.length,1);return state.accepted[0];}
async function test(name,fn){const begin=performance.now();try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-begin),evidence});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-begin),error:String(error.message).slice(0,1000)});}save();}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1100,height:900}});page=await context.newPage();page.setDefaultTimeout(2500);page.on('pageerror',error=>report.pageErrors.push(error.message));
 await test('retry after a license edit uploads with the new explicit rights',async()=>{
  const dialog=await start();await failedPublication(dialog);
  await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Corrected fixture permission');
  const result=await shared(dialog);assert.equal(state.created.length,2);assert.equal(result.fileID,'fixture-upload-2');assert.equal(result.rights.license,'Corrected fixture permission');assert.equal(state.retried.length,0);
  return {uploadCount:state.created.length,publishedFileID:result.fileID,license:result.rights.license};
 });
 await test('retry after disabling copy uses the same newly chosen restriction for upload and share',async()=>{
  const dialog=await start();await failedPublication(dialog);await dialog.getByLabel('Allow text copying',{exact:true}).uncheck();
  const result=await shared(dialog);assert.equal(state.created.length,2);assert.equal(result.rights.canCopy,false);assert.equal(state.uploads.get(result.fileID).rights.canCopy,false);
  return {uploadCount:state.created.length,canCopy:result.rights.canCopy};
 });
 await test('unchanged publication retry reuses the original file and client ID',async()=>{
  const dialog=await start();await failedPublication(dialog);const result=await shared(dialog);
  assert.equal(state.created.length,1);assert.equal(result.fileID,'fixture-upload-1');assert.equal(state.publications[0].clientID,state.publications[1].clientID);
  return {uploadCount:state.created.length,statusReads:state.statusReads,clientIDRetained:true};
 });
 await test('a cancelled transfer is not revived after its sharing rights change',async()=>{
  const dialog=await start();state.holdChunks=true;await submit(dialog);await until(()=>state.pendingChunks.length===1,'held upload chunk');
  await dialog.getByRole('button',{name:'Cancel',exact:true}).click();await until(()=>state.cancelled.length===1,'original upload cancellation');
  await dialog.getByRole('button',{name:'Share a source',exact:true}).waitFor({state:'visible'});
  await page.waitForFunction(()=>!document.querySelector('.share-modal button[type="submit"]')?.disabled&&!(document.querySelector('.share-modal input[type="checkbox"]')?.disabled));
  for(const pending of state.pendingChunks)pending.release();state.holdChunks=false;
  await dialog.getByLabel('Sharing permission or license',{exact:true}).fill('Revised permission after cancel');
  const result=await shared(dialog);assert.equal(state.created.length,2);assert.equal(state.retried.length,0);assert.equal(state.uploads.get('fixture-upload-1').state,'cancelled');
  return {uploadCount:state.created.length,oldTransfer:'cancelled',retried:state.retried,publishedFileID:result.fileID};
 });
 report.mediaRequests=await page.evaluate(()=>window.mediaRequests);
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 await page?.evaluate(()=>window.unmountShare?.()).catch(()=>{});for(const pending of state?.pendingChunks??[])respond(pending.res,503,{error:'fixture_closed'});
 try{await context?.close();report.cleanup.contextClosed=true;}catch(error){report.cleanup.contextError=String(error.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(error){report.cleanup.browserError=String(error.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;report.sourceUnchanged=hash(fs.readFileSync(source))===report.sourceSHA256;report.finishedAt=new Date().toISOString();
 report.status=!report.error&&report.tests.length===4&&report.tests.every(test=>test.status==='PASS')&&report.pageErrors.length===0&&report.mediaRequests?.length===0&&report.sourceUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected&&report.cleanup.serverClosed?'PASS':'FAIL';
 save();console.log(JSON.stringify({status:report.status,tests:report.tests,pageErrors:report.pageErrors,cleanup:report.cleanup,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
