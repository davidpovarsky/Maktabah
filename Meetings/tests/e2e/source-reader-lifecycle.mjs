import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const root=process.cwd(),args=process.argv.slice(2);
assert.equal(args.length,4,'--dependencies <isolated npm root> --output <evidence directory>');
assert.equal(args[0],'--dependencies');assert.equal(args[2],'--output');
const dependencies=path.resolve(args[1]),out=path.resolve(args[3]);
assert.ok(out.startsWith(root+path.sep),'Evidence must be in this worktree');
const require=createRequire(path.join(dependencies,'package.json'));
const {build}=require('esbuild'),{chromium}=require('playwright');
const hash=value=>crypto.createHash('sha256').update(value).digest('hex');
fs.mkdirSync(out,{recursive:true});
const source=path.join(root,'apps/meetings/components/SourceReader.tsx');
const fixture=path.join(root,'tests/e2e/fixtures/source-reader-lifecycle.tsx');
const report={kind:'SourceReader async search and StrictMode regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),harnessSHA256:hash(fs.readFileSync(fixture)),actualComponent:true,actualReact:true,reactMode:'development',actualPDFJS:true,workerBoundaryInjection:'One GetTextContent request may be held or rejected; no fabricated PDF results',syntheticSelectedFiles:true,roomOrRTC:false,fullApp:false,physicalDevice:false,tests:[],pageErrors:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[fixture],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"development"'},alias:{'reader-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts')},external:['node:*'],logLevel:'silent'});
report.bundleSHA256=hash(fs.readFileSync(bundle));
function pdf(){
 const labels=['alpha','needle','omega'],font=3+2*labels.length;
 const kids=labels.map((_,index)=>(3+2*index)+' 0 R').join(' ');
 const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids ['+kids+'] /Count '+labels.length+' >>'];
 labels.forEach((label,index)=>{
  const content='0.95 g 0 0 600 2200 re f\n0 g BT /F1 28 Tf 40 2100 Td ('+label+' fixture page '+(index+1)+') Tj ET';
  objects.push('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 2200] /Resources << /Font << /F1 '+font+' 0 R >> >> /Contents '+(objects.length+2)+' 0 R >>');
  objects.push('<< /Length '+Buffer.byteLength(content)+' >>\nstream\n'+content+'\nendstream');
 });
 objects.push('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
 let result='%PDF-1.4\n';const offsets=[0];
 objects.forEach((value,index)=>{offsets.push(Buffer.byteLength(result));result+=(index+1)+' 0 obj\n'+value+'\nendobj\n';});
 const start=Buffer.byteLength(result);result+='xref\n0 '+(objects.length+1)+'\n0000000000 65535 f \n';
 for(const offset of offsets.slice(1))result+=String(offset).padStart(10,'0')+' 00000 n \n';
 result+='trailer\n<< /Size '+(objects.length+1)+' /Root 1 0 R >>\nstartxref\n'+start+'\n%%EOF\n';return Buffer.from(result);
}
const bytes=pdf();report.fixture={bytes:bytes.length,sha256:hash(bytes)};
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
const worker=path.join(dependencies,'node_modules/pdfjs-dist/build/pdf.worker.min.mjs');
let browser,context,page;
const server=http.createServer((req,res)=>{
 if(req.url==='/'){res.setHeader('Content-Type','text/html');res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style><style>html,body,#root{height:740px;margin:0}#root{display:flex}.source-reader{height:740px}body{background:white}</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');}
 else if(req.url==='/component.js'){res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(bundle));}
 else if(req.url?.startsWith('/pdf-worker')){res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(worker));}
 else{res.statusCode=404;res.end();}
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
async function state(){return page.locator('.reader-scroll').evaluate(el=>({top:el.scrollTop,height:el.scrollHeight,client:el.clientHeight,fraction:el.scrollTop/Math.max(1,el.scrollHeight-el.clientHeight)}));}
async function mount(options={}){await page.evaluate(value=>window.mountReader(value),{base64:bytes.toString('base64'),...options});await page.waitForFunction(()=>document.querySelector('canvas')?.height>2000&&document.querySelector('.textLayer')?.childElementCount>0);await pause(250);}
async function results(){return page.locator('.search-results button').allTextContents();}
async function search(query,gate){await page.locator('.search-field input').fill(query);if(gate)await page.evaluate(mode=>window.armTextGate(mode),gate);await page.locator('.search-field input').press('Enter');if(gate==='hold')await page.waitForFunction(()=>window.gate.held);}
async function finished(){await page.waitForFunction(()=>!document.querySelector('button[aria-label="Search"]')?.disabled);await pause(200);}
async function release(){await page.evaluate(()=>window.releaseTextGate());await pause(200);}
async function test(name,fn){const start=performance.now();try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-start),evidence});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-start),error:String(error.message).slice(0,1200)});}finally{await page.evaluate(()=>window.releaseTextGate()).catch(()=>{});}save();}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1100,height:800}});page=await context.newPage();
 page.on('pageerror',error=>report.pageErrors.push(error.message));
 await page.goto('http://127.0.0.1:'+server.address().port);
 await test('StrictMode effect replay preserves pending PDF scroll restore',async()=>{await mount({strict:true,fraction:.65});const observed=await state();assert.ok(Math.abs(observed.fraction-.65)<.004,'Expected .65 after StrictMode replay; '+JSON.stringify(observed));assert.equal(await page.evaluate(()=>window.events.length),0);return observed;});
 await test('changed query discards old results and automatic navigation',async()=>{await mount();await search('needle','hold');await page.locator('.search-field input').fill('missing');await release();await finished();assert.deepEqual(await results(),[]);assert.equal(await page.evaluate(()=>window.currentAnchor.page),1);assert.equal(await page.evaluate(()=>window.events.length),0);return {query:'missing',results:[],page:1};});
 await test('newer search keeps its results after older request completes',async()=>{await mount();await search('needle','hold');await search('omega');await finished();assert.deepEqual(await results(),['Page 3']);await release();await finished();assert.deepEqual(await results(),['Page 3']);assert.equal(await page.evaluate(()=>window.currentAnchor.page),3);return {results:await results(),publishedPages:await page.evaluate(()=>window.events.map(event=>event.page))};});
 await test('navigation during pending search preserves independent reading',async()=>{await mount();await search('needle','hold');await page.evaluate(()=>window.navigate(3,.25));await page.waitForFunction(()=>document.querySelector('.textLayer')?.textContent?.includes('omega'));await pause(250);const before=await state();await release();await finished();assert.equal(await page.evaluate(()=>window.currentAnchor.page),3);assert.equal(await page.evaluate(()=>window.events.length),0);const after=await state();assert.ok(Math.abs(after.fraction-.25)<.004,'Independent place changed: '+JSON.stringify(after));return {before,after,results:await results()};});
 await test('active extraction failure is handled without an unhandled rejection',async()=>{await mount();const errors=report.pageErrors.length;await search('needle','reject');await finished();assert.equal(report.pageErrors.length,errors);assert.ok(await page.locator('[role="alert"]').count()>0,'A current extraction failure must be visible');assert.equal(await page.evaluate(()=>window.events.length),0);return {newPageErrors:0,errorShown:true};});
 await test('ordinary successful search still navigates and exposes result buttons',async()=>{await mount();await search('needle');await finished();assert.deepEqual(await results(),['Page 2']);assert.equal(await page.evaluate(()=>window.currentAnchor.page),2);return {results:await results(),page:2};});
 await test('unmount invalidates a pending search callback',async()=>{await mount();await search('needle','hold');const errors=report.pageErrors.length;await page.evaluate(()=>{window.releaseTextGate();window.unmountReader();});await pause(350);assert.equal(await page.locator('.source-reader').count(),0);assert.equal(await page.evaluate(()=>window.events.length),0);assert.equal(report.pageErrors.length,errors);return {readers:0,callbacks:0,newPageErrors:0};});
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 try{await context?.close();report.cleanup.contextClosed=true;}catch(e){report.cleanup.contextError=String(e.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(e){report.cleanup.browserError=String(e.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.finishedAt=new Date().toISOString();
 report.status=!report.error&&report.tests.length===7&&report.tests.every(t=>t.status==='PASS')&&report.pageErrors.length===0&&report.sourceUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,tests:report.tests.map(t=>({name:t.name,status:t.status,error:t.error})),pageErrors:report.pageErrors,cleanup:report.cleanup,sourceSHA256:report.sourceSHA256,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
