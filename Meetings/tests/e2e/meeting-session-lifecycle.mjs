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
const hash=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const report={kind:'Actual MeetingsApp session cleanup regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),fixtureSHA256:hash(fs.readFileSync(fixture)),boundarySHA256:hash(fs.readFileSync(boundary)),actualMeetingsApp:true,actualReact:true,originalRequestAPI:true,controlledRTC:true,controlledPrejoin:true,controlledUnrelatedPanels:true,syntheticHTTPOnly:true,liveRoom:false,sharedWrites:false,tests:[],pageErrors:[],cleanup:{}};
const save=()=>fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2)+'\n');
await build({entryPoints:[fixture],outfile:path.join(out,'component.js'),bundle:true,platform:'browser',format:'iife',jsx:'automatic',nodePaths:[path.join(root,'node_modules'),path.join(path.resolve(args.dependencies),'node_modules')],define:{'process.env.NODE_ENV':'"development"'},alias:{
 '@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts'),'@itorah/web/SourceCapabilityBridge':path.join(root,'packages/communication-web/SourceCapabilityBridge.ts')},
 plugins:[{name:'controlled-session-boundaries',setup(b){
  b.onResolve({filter:/^(livekit-client|@livekit\/components-react|react-aria-components)$/},a=>({path:a.path,namespace:'session-boundary'}));
  b.onResolve({filter:/(AccessiblePreJoin|SourceReader|ShareDialog|StudyParticipantTile|ChatPanel|usePerfomanceOptimiser|KeyboardShortcuts)$/},a=>({path:a.path,namespace:'session-boundary'}));
  b.onLoad({filter:/.*/,namespace:'session-boundary'},a=>({contents:a.path.endsWith('AccessiblePreJoin')?'export {PreJoin as default} from '+JSON.stringify(boundary):/(SourceReader|ShareDialog|StudyParticipantTile|ChatPanel)$/.test(a.path)?'export {Empty as default} from '+JSON.stringify(boundary):'export * from '+JSON.stringify(boundary),loader:'tsx',resolveDir:root}));
 }}]});
const token='synthetic-cleanup-session',roomID='cleanup-room',identity='cleanup-self';
const member={identity,displayName:'Fixture participant',role:'host',admission:'admitted',joinedAt:Date.now()};
const session={apiVersion:2,sessionToken:token,sessionExpiresAt:Date.now()+3600000,serverURL:'wss://fixture.invalid',token:'synthetic-media-unused',roomID,identity,hostIdentity:identity,inviteCode:null,admission:'admitted',role:'host'};
let current,server,browser;const contexts=[];
function reset(){current={leaves:[],requests:[],heldRedeem:null,holdRedeem:false};return current;}
function send(res,status,value){res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(value));}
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
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/state'){send(res,200,{roomID,title:'Cleanup fixture',hostIdentity:identity,admissionPolicy:'open',presenterIdentity:identity,presenterEpoch:'1',studySequence:'0',study:null,ended:false,expiresAt:Date.now()+3600000,recordingEnabled:false,self:member});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/members'){send(res,200,{members:[member]});return;}
 if(req.url==='/api/meetings/v2/rooms/'+roomID+'/shares'){send(res,200,{shares:[]});return;}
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
async function one(name,options,fn){
 const started=performance.now();let c;
 try{c=await pageFor(options);const evidence=await fn(c);assert.equal(c.errors.length,0,'No unhandled lifecycle rejection');report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-started),evidence});}
 catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-started),error:String(error.message).slice(0,1800),state:c?await c.page.evaluate(()=>window.sessionTest.state()).catch(()=>null):null,leaveCount:c?.state.leaves.length,pageErrors:c?.errors});}
 finally{if(c){c.state.heldRedeem?.();await c.page.evaluate(()=>{window.sessionTest.unmount();window.sessionTest.releaseConnect();}).catch(()=>{});await c.context.close();contexts.splice(contexts.indexOf(c.context),1);}save();}
}
try{
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 await one('unmount releases the original active canonical session',{},async({page,state})=>{
  await join(page);await page.evaluate(()=>window.sessionTest.unmount());await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);
  const rtc=await page.evaluate(()=>window.sessionTest.state());assert.equal(rtc.connected,false);return {canonicalLeave:state.leaves,rtc};
 });
 await one('unmount during connect drains the late connection before canonical release',{holdConnect:true},async({page,state})=>{
  await join(page,{pending:true});await expect.poll(()=>page.evaluate(()=>window.sessionTest.state().pendingConnect)).toBe(true);
  await page.evaluate(()=>window.sessionTest.unmount());assert.equal(state.leaves.length,0);
  await page.evaluate(()=>window.sessionTest.releaseConnect());await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);
  const rtc=await page.evaluate(()=>window.sessionTest.state());assert.equal(rtc.connected,false);assert.ok(!rtc.trace.some(x=>x.endsWith('-request')));return {canonicalLeave:state.leaves,rtc};
 });
 await one('explicit leave still releases membership when the first RTC disconnect rejects',{},async({page,state})=>{
  await join(page);await page.evaluate(()=>window.sessionTest.failNextDisconnect());await page.locator('.leave-button').click();
  await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);await expect(page.getByRole('button',{name:'Back to home',exact:true})).toBeEnabled();
  const rtc=await page.evaluate(()=>window.sessionTest.state());assert.equal(rtc.connected,false);return {canonicalLeave:state.leaves,rtc};
 });
 await one('unmount fences a rejected disconnect and still releases the original session',{},async({page,state})=>{
  await join(page);await page.evaluate(()=>{window.sessionTest.failNextDisconnect();window.sessionTest.unmount();});
  await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);const rtc=await page.evaluate(()=>window.sessionTest.state());assert.equal(rtc.connected,false);return {canonicalLeave:state.leaves,rtc};
 });
 await one('ordinary explicit leave sends one original scoped request',{},async({page,state})=>{
  await join(page);await page.locator('.leave-button').click();await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);
  await page.evaluate(()=>window.sessionTest.unmount());assert.equal(state.leaves.length,1);return {canonicalLeave:state.leaves,rtc:await page.evaluate(()=>window.sessionTest.state())};
 });
 await one('a redemption that completes after unmount retains its existing scoped cleanup',{},async({page,state})=>{
  state.holdRedeem=true;await join(page,{pending:true});await expect.poll(()=>!!state.heldRedeem).toBe(true);
  await page.evaluate(()=>window.sessionTest.unmount());state.heldRedeem();state.heldRedeem=null;
  await expect.poll(()=>state.leaves.length,{timeout:1500}).toBe(1);const rtc=await page.evaluate(()=>window.sessionTest.state());assert.ok(!rtc.trace.includes('connect-start'));return {canonicalLeave:state.leaves,rtc};
 });
 await one('StrictMode cleanup without an acquired session creates no membership request',{strict:true},async({page,state})=>{
  await page.evaluate(()=>window.sessionTest.unmount());assert.equal(state.leaves.length,0);return {canonicalLeaveRequests:state.leaves.length,rtc:await page.evaluate(()=>window.sessionTest.state())};
 });
}finally{
 for(const context of contexts)await context.close();report.cleanup.contextsClosed=true;
 if(browser){await browser.close();report.cleanup.browserDisconnected=!browser.isConnected();}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=!server.listening;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.finishedAt=new Date().toISOString();
 report.status=report.tests.length===7&&report.tests.every(x=>x.status==='PASS')&&report.pageErrors.length===0&&report.sourceUnchanged?'PASS':'FAIL';save();
}
console.log(JSON.stringify({status:report.status,tests:report.tests,pageErrors:report.pageErrors,cleanup:report.cleanup,result:path.join(out,'result.json')}));
process.exitCode=report.status==='PASS'?0:1;
