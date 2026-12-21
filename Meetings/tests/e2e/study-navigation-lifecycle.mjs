import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
const args=Object.fromEntries(process.argv.slice(2).reduce((rows,value,index,all)=>{if(value.startsWith('--'))rows.push([value.slice(2),all[index+1]]);return rows;},[]));
assert.ok(args.dependencies&&args.output,'--dependencies and --output required');
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..'),out=path.resolve(root,args.output);
assert.ok(out.startsWith(root+path.sep));assert.ok(!fs.existsSync(out),'preserve prior evidence');fs.mkdirSync(out,{recursive:true});
const require=createRequire(path.join(path.resolve(args.dependencies),'package.json'));
const {build}=require('esbuild'),{chromium,expect}=require('@playwright/test');
const source=path.join(root,'apps/meetings/components/MeetingsApp.tsx'),fixture=path.join(root,'tests/e2e/fixtures/meeting-session-lifecycle.tsx'),boundary=path.join(root,'tests/e2e/fixtures/meeting-session-boundaries.tsx');
const actions=path.join(root,'tests/e2e/fixtures/study-navigation-actions.tsx');
const hash=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const report={kind:'Actual StudyRoom source navigation lifecycle regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),fixtureSHA256:hash(fs.readFileSync(fixture)),boundarySHA256:hash(fs.readFileSync(boundary)),actionsSHA256:hash(fs.readFileSync(actions)),actualMeetingsApp:true,actualStudyRoom:true,controlledReader:true,controlledChatActions:true,actualReact:true,originalRequestAPI:true,controlledRTC:true,controlledPrejoin:true,controlledUnrelatedPanels:true,syntheticHTTPOnly:true,liveRoom:false,sharedWrites:false,tests:[],pageErrors:[],cleanup:{}};
const save=()=>fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2)+'\n');
await build({entryPoints:[fixture],outfile:path.join(out,'component.js'),bundle:true,platform:'browser',format:'iife',jsx:'automatic',nodePaths:[path.join(root,'node_modules'),path.join(path.resolve(args.dependencies),'node_modules')],define:{'process.env.NODE_ENV':'"development"'},alias:{
 '@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts'),'@itorah/web/SourceCapabilityBridge':path.join(root,'packages/communication-web/SourceCapabilityBridge.ts')},
 plugins:[{name:'controlled-session-boundaries',setup(b){
  b.onResolve({filter:/^(livekit-client|@livekit\/components-react|react-aria-components)$/},a=>({path:a.path,namespace:'session-boundary'}));
  b.onResolve({filter:/(AccessiblePreJoin|SourceReader|ShareDialog|StudyParticipantTile|ChatPanel|usePerfomanceOptimiser|KeyboardShortcuts)$/},a=>({path:a.path,namespace:'session-boundary'}));
  b.onLoad({filter:/.*/,namespace:'session-boundary'},a=>({contents:a.path.endsWith('ChatPanel')?'export {default} from '+JSON.stringify(actions):a.path.endsWith('AccessiblePreJoin')?'export {PreJoin as default} from '+JSON.stringify(boundary):/(SourceReader|ShareDialog|StudyParticipantTile|ChatPanel)$/.test(a.path)?'export {Empty as default} from '+JSON.stringify(boundary):'export * from '+JSON.stringify(boundary),loader:'tsx',resolveDir:root}));
 }}]});
const token='synthetic-cleanup-session',roomID='cleanup-room',identity='cleanup-self';
const member={identity,displayName:'Fixture participant',role:'host',admission:'admitted',joinedAt:Date.now()};
const session={apiVersion:2,sessionToken:token,sessionExpiresAt:Date.now()+3600000,serverURL:'wss://fixture.invalid',token:'synthetic-media-unused',roomID,identity,hostIdentity:identity,inviteCode:null,admission:'admitted',role:'host'};
let current,server,browser;const contexts=[];
const sources=Object.fromEntries(['a','b','c'].map(id=>[id,{id:'source-'+id,title:'Source '+id.toUpperCase(),ownerIdentity:identity,clientID:'fixture-'+id,createdAt:Date.now(),expiresAt:Date.now()+3600000,rights:{canShare:true,canCopy:true,license:'Synthetic navigation fixture'},text:'Authorized selected '+id,anchor:{contentEngineID:'synthetic-navigation',bookID:'source-'+id,editionID:'fixture-v1',sourceVersion:'1',contentHash:id.repeat(64),contentType:'text',locationID:'text'}}]));
function reset(){current={leaves:[],requests:[],heldRedeem:null,holdRedeem:false,pending:[],pendingCount:0,list:[sources.a]};return current;}
function send(res,status,value){if(res.destroyed||res.writableEnded)return;res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(value));}
server=http.createServer(async(req,res)=>{
 if(req.url==='/'){res.writeHead(200,{'Content-Type':'text/html'});res.end('<!doctype html><meta charset="utf-8"><div id="root"></div><script src="/component.js"></script>');return;}
 if(req.url==='/component.js'){res.writeHead(200,{'Content-Type':'text/javascript'});res.end(fs.readFileSync(path.join(out,'component.js')));return;}
 if(req.url==='/favicon.ico'){res.writeHead(204);res.end();return;}
 const state=current;state.requests.push({method:req.method,path:req.url});let raw='';for await(const part of req)raw+=part;
 if(req.url==='/api/meetings/v2/redeem'&&req.method==='POST'){
  const reply=()=>send(res,200,session);if(state.holdRedeem)state.heldRedeem=reply;else reply();return;
 }
 if(req.headers.authorization!=='Bearer '+token){send(res,401,{error:'session_required'});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/leave'&&req.method==='POST'){state.leaves.push({roomID,body:JSON.parse(raw)});send(res,200,{left:true});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/state'){send(res,200,{roomID,title:'Navigation fixture',hostIdentity:identity,admissionPolicy:'open',presenterIdentity:identity,presenterEpoch:'1',studySequence:'0',study:null,ended:false,expiresAt:Date.now()+3600000,recordingEnabled:false,self:member});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/members'){send(res,200,{members:[member]});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/shares'){if(state.pendingCount>0){state.pendingCount--;state.list=[sources.a,sources.b,sources.c];state.pending.push({release:(failure=false,shares=state.list)=>send(res,failure?503:200,failure?{error:'service_unavailable'}:{shares})});}else send(res,200,{shares:state.list});return;}
 send(res,404,{error:'fixture_route_missing'});
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));const origin='http://127.0.0.1:'+server.address().port;
async function pageFor(options={}){
 const state=reset(),context=await browser.newContext({viewport:{width:1280,height:900}});contexts.push(context);
 const page=await context.newPage();page.setDefaultTimeout(3500);const errors=[];page.on('pageerror',e=>{errors.push(e.message);report.pageErrors.push(e.message);});
 await page.route('**/*',route=>new URL(route.request().url()).origin===origin?route.continue():route.abort());
 await page.goto(origin);await page.evaluate(options=>window.sessionTest.mount(options),options);
 await page.locator('input[name=displayName]').waitFor();return {state,context,page,errors};
}
async function join(page,{pending=false}={}){
 await page.getByTestId('invitation-code').fill('synthetic-invitation');await page.locator('input[name=displayName]').fill('Fixture participant');
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();await page.getByRole('button',{name:'Join fixture',exact:true}).click();
 if(!pending)await page.locator('.room-shell').waitFor();
}
async function one(name,fn){
 const started=performance.now();let c;
 try{c=await pageFor();await join(c.page);await expect(c.page.locator('.room-title h1')).toHaveText('Navigation fixture');const evidence=await fn(c);assert.equal(c.errors.length,0,'No unhandled navigation rejection');report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-started),evidence});}
 catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-started),error:String(error.message).slice(0,1800),state:c?await c.page.locator('[role=tab][aria-selected=true]').allTextContents().catch(()=>null):null,lookupCount:c?.state.pending.length,pageErrors:c?.errors});}
 finally{if(c){for(const pending of c.state.pending)pending.release();c.state.heldRedeem?.();await c.page.evaluate(()=>{window.sessionTest.unmount();window.sessionTest.releaseConnect();}).catch(()=>{});await c.context.close();contexts.splice(contexts.indexOf(c.context),1);}save();}
}
const selected=(page,title)=>expect(page.getByRole('tab',{name:title,exact:true})).toHaveAttribute('aria-selected','true',{timeout:1500});
const settle=page=>page.waitForTimeout(160);
try{
 browser=await chromium.launch({headless:true});report.browser=browser.version();

 await one('a late lookup cannot replace a newer already-loaded source choice',async({page,state})=>{
  state.pendingCount=1;await page.getByRole('button',{name:'Open source B',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(1);
  await page.getByRole('button',{name:'Open source A',exact:true}).click();await selected(page,'Source A');state.pending[0].release(false,[sources.a,sources.b]);await settle(page);
  await selected(page,'Source A');return {selected:'Source A',obsoleteLookupReleased:true};
 });
 await one('two pending source choices keep the last choice after responses arrive out of order',async({page,state})=>{
  state.pendingCount=2;await page.getByRole('button',{name:'Open source B',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(1);
  await page.getByRole('button',{name:'Open source C',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(2);
  state.pending[1].release(false,[sources.a,sources.b,sources.c]);await selected(page,'Source C');state.pending[0].release(false,[sources.a,sources.b]);await settle(page);
  await selected(page,'Source C');return {selected:'Source C',responseOrder:['C','B']};
 });
 await one('an obsolete lookup failure cannot put an error on a newer selected source',async({page,state})=>{
  state.pendingCount=1;await page.getByRole('button',{name:'Open source B',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(1);
  await page.getByRole('button',{name:'Open source A',exact:true}).click();await selected(page,'Source A');state.pending[0].release(true);await settle(page);
  await selected(page,'Source A');assert.equal(await page.locator('.room-notice[role="alert"]').count(),0);return {selected:'Source A',lateFailureSuppressed:true};
 });
 await one('the current source lookup still opens the authorized selected source',async({page,state})=>{
  state.pendingCount=1;await page.getByRole('button',{name:'Open source B',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(1);state.pending[0].release(false,[sources.a,sources.b]);await selected(page,'Source B');
  return {selected:'Source B'};
 });
 await one('a current source lookup failure still reports its canonical error',async({page,state})=>{
  state.pendingCount=1;await page.getByRole('button',{name:'Open source B',exact:true}).click();await expect.poll(()=>state.pending.length).toBe(1);state.pending[0].release(true);
  await expect(page.locator('.room-notice[role="alert"]')).toContainText('temporarily unavailable');return {currentErrorVisible:true};
 });
}finally{
 for(const context of contexts)await context.close();report.cleanup.contextsClosed=true;
 if(browser){await browser.close();report.cleanup.browserDisconnected=!browser.isConnected();}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=!server.listening;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.finishedAt=new Date().toISOString();
 report.status=report.tests.length===5&&report.tests.every(x=>x.status==='PASS')&&report.pageErrors.length===0&&report.sourceUnchanged?'PASS':'FAIL';save();
}
console.log(JSON.stringify({status:report.status,tests:report.tests,pageErrors:report.pageErrors,cleanup:report.cleanup,result:path.join(out,'result.json')}));
process.exitCode=report.status==='PASS'?0:1;
