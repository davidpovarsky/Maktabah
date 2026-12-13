import {webkit} from '@playwright/test';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const root=process.cwd(),hash=value=>crypto.createHash('sha256').update(value).digest('hex');
const out=path.join(root,'docs/evidence/ui','webkit-wheel-dom-'+Date.now());fs.mkdirSync(out,{recursive:true});
const inputs=['apps/meetings/components/SourceReader.tsx','apps/meetings/components/MeetingsApp.tsx','apps/meetings/app/globals.css'];
const report={kind:'DOM-only-wheel-isolation',actualApplicationInvoked:false,reactRuntimeInvoked:false,brokerRoomRTCAndMediaUsed:false,profileOverrides:[],driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),sourceBinding:Object.fromEntries(inputs.map(rel=>[rel,hash(fs.readFileSync(path.join(root,rel)))])),startedAt:new Date().toISOString(),cases:[],unexpectedDocumentRequests:0,pageErrors:[],cleanup:{contextClosed:false,browserDisconnected:false}};
const license=fs.readFileSync(path.join(root,'node_modules/livekit-client/LICENSE'),'utf8');
report.textFixture={path:'node_modules/livekit-client/LICENSE',bytes:Buffer.byteLength(license),sha256:hash(license)};
const html='<!doctype html><html lang="en"><meta charset="utf-8"><title>DOM wheel isolation</title><style>body{margin:20px}.reader-scroll{height:603px;width:740px;overflow:auto;padding:25px;box-sizing:border-box}.source-text{font:23px/1.9 Georgia,serif;white-space:pre-wrap;margin:0;padding-bottom:70px}</style><div class="reader-scroll"><p class="source-text">'+license.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')+'</p></div></html>';
let browser,context,page;
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
try{
 browser=await webkit.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1440,height:1000}});
 await context.route('**/*',route=>{report.unexpectedDocumentRequests++;return route.abort();});
 page=await context.newPage();page.on('pageerror',error=>report.pageErrors.push({name:error.name,characters:error.message.length}));
 for(const deltaY of [800,550])for(const mode of ['native-control','local-echo']){
  await page.setContent(html);
  await page.evaluate(({mode})=>{
   const el=document.querySelector('.reader-scroll'),began=performance.now(),state={mode,scrollEvents:[],effects:[]};
   window.__wheelModel=state;let last=0,remote=false,timer;
   el.addEventListener('scroll',()=>{
    const atMs=Math.round(performance.now()-began);if(state.scrollEvents.length<150)state.scrollEvents.push({atMs,top:el.scrollTop});
    if(mode!=='local-echo'||remote||Date.now()-last<350)return;
    last=Date.now();const fraction=el.scrollTop/Math.max(1,el.scrollHeight-el.clientHeight);
    setTimeout(()=>{
     remote=true;const before=el.scrollTop,requested=fraction*Math.max(0,el.scrollHeight-el.clientHeight);
     el.scrollTop=requested;state.effects.push({atMs:Math.round(performance.now()-began),before,requested,after:el.scrollTop});
     clearTimeout(timer);timer=setTimeout(()=>{remote=false;},200);
    },0);
   });
  },{mode});
  const initial=await page.locator('.reader-scroll').evaluate(el=>({top:el.scrollTop,height:el.scrollHeight,client:el.clientHeight}));
  await page.locator('.reader-scroll').hover();const began=performance.now();await page.mouse.wheel(0,deltaY);
  const samples=[];for(let i=0;i<20;i++){await page.waitForTimeout(100);samples.push({atMs:Math.round(performance.now()-began),top:await page.locator('.reader-scroll').evaluate(el=>el.scrollTop)});}
  const data=await page.evaluate(()=>window.__wheelModel),final=samples.at(-1).top,tail=samples.slice(-5).map(s=>s.top);
  const item={mode,deltaY,initial,final,displacement:final-initial.top,settledLastFiveSamples:Math.max(...tail)-Math.min(...tail)<=1,unchangedRoomMovementThresholdSatisfied:Math.abs(final-initial.top)>100,samples,...data};
  report.cases.push(item);save();
 }
 assert.equal(report.cases.length,4);assert.ok(report.cases.every(c=>c.settledLastFiveSamples),'Animation did not settle in the fixed observation interval');
 report.mechanismSupported=[800,550].every(delta=>{
  const control=report.cases.find(c=>c.mode==='native-control'&&c.deltaY===delta),echo=report.cases.find(c=>c.mode==='local-echo'&&c.deltaY===delta);
  return control.displacement>100&&echo.displacement<=100&&echo.effects.length>0&&echo.displacement<control.displacement*.2;
 });
 report.observationComplete=true;
}catch(error){report.error={name:error.name,message:String(error.message).slice(0,1200)};}
finally{
 if(context){try{await context.close();report.cleanup.contextClosed=context.pages().length===0;}catch(error){report.cleanup.error=error.name;}}
 if(browser){try{await browser.close();}catch(error){report.cleanup.browserError=error.name;}report.cleanup.browserDisconnected=!browser.isConnected();}
 report.sourceUnchanged=inputs.every(rel=>report.sourceBinding[rel]===hash(fs.readFileSync(path.join(root,rel))));
 report.finishedAt=new Date().toISOString();report.status=report.observationComplete&&!report.error&&report.pageErrors.length===0&&report.unexpectedDocumentRequests===0&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected&&report.sourceUnchanged?'COMPLETED':'INCOMPLETE';save();
 console.log(JSON.stringify({status:report.status,mechanismSupported:report.mechanismSupported,cases:report.cases.map(c=>({mode:c.mode,deltaY:c.deltaY,displacement:c.displacement,settled:c.settledLastFiveSamples,effects:c.effects})),requests:report.unexpectedDocumentRequests,sourceUnchanged:report.sourceUnchanged,cleanup:report.cleanup,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='COMPLETED'?0:1;
