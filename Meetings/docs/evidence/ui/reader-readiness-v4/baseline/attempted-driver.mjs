import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import zlib from 'node:zlib';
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
const css=fs.readFileSync(path.join(root,'apps/meetings/app/globals.css'),'utf8');
const report={kind:'SourceReader component regression',startedAt:new Date().toISOString(),sourceSHA256:hash(fs.readFileSync(source)),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),harnessSHA256:hash(fs.readFileSync(path.join(root,'tests/e2e/fixtures/source-reader-readiness.tsx'))),actualComponent:true,actualReact:true,actualPDFJS:true,syntheticSelectedFiles:true,roomOrRTC:false,fullApp:false,physicalDevice:false,tests:[],pageErrors:[],networkErrors:[],cleanup:{}};
const bundle=path.join(out,'component-bundle.js');
await build({entryPoints:[path.join(root,'tests/e2e/fixtures/source-reader-readiness.tsx')],outfile:bundle,bundle:true,format:'iife',platform:'browser',target:'es2022',nodePaths:[path.join(dependencies,'node_modules')],define:{'process.env.NODE_ENV':'"production"'},alias:{'reader-under-test':source,'@itorah/core':path.join(root,'packages/communication-core/index.ts'),'@itorah/content':path.join(root,'packages/content-sharing/index.ts'),'@itorah/web/api':path.join(root,'packages/communication-web/api.ts')},external:['node:*'],logLevel:'silent'});
report.bundleSHA256=hash(fs.readFileSync(bundle));
function pdf(){
 const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>'];
 for(const [page,height] of [[1,2200],[2,3200]]){
  const content='0.95 g 0 0 600 '+height+' re f\n0 g BT /F1 28 Tf 40 '+(height-60)+' Td (Readiness fixture page '+page+') Tj ET';
  objects.push('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 '+height+'] /Resources << /Font << /F1 7 0 R >> >> /Contents '+(objects.length+2)+' 0 R >>');
  objects.push('<< /Length '+Buffer.byteLength(content)+' >>\nstream\n'+content+'\nendstream');
 }
 objects.push('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
 let result='%PDF-1.4\n';const offsets=[0];
 objects.forEach((value,index)=>{offsets.push(Buffer.byteLength(result));result+=(index+1)+' 0 obj\n'+value+'\nendobj\n';});
 const start=Buffer.byteLength(result);result+='xref\n0 '+(objects.length+1)+'\n0000000000 65535 f \n';
 for(const offset of offsets.slice(1))result+=String(offset).padStart(10,'0')+' 00000 n \n';
 result+='trailer\n<< /Size '+(objects.length+1)+' /Root 1 0 R >>\nstartxref\n'+start+'\n%%EOF\n';
 return Buffer.from(result);
}
function png(){
 const width=600,height=2200,raw=Buffer.alloc(height*(width*4+1));
 for(let y=0;y<height;y++)for(let x=0;x<width;x++){const i=y*(width*4+1)+1+x*4;raw[i]=Math.round(y/height*230);raw[i+1]=110;raw[i+2]=170;raw[i+3]=255;}
 const crc=data=>{let c=0xffffffff;for(const b of data){c^=b;for(let n=0;n<8;n++)c=(c>>>1)^((c&1)?0xedb88320:0);}return (c^0xffffffff)>>>0;};
 const chunk=(type,data)=>{const name=Buffer.from(type),size=Buffer.alloc(4),sum=Buffer.alloc(4);size.writeUInt32BE(data.length);sum.writeUInt32BE(crc(Buffer.concat([name,data])));return Buffer.concat([size,name,data,sum]);};
 const header=Buffer.alloc(13);header.writeUInt32BE(width);header.writeUInt32BE(height,4);header[8]=8;header[9]=6;
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}
const fixtures={pdf:pdf(),image:png()};
report.fixtures=Object.fromEntries(Object.entries(fixtures).map(([type,bytes])=>[type,{bytes:bytes.length,sha256:hash(bytes)}]));
const pdfWorker=path.join(dependencies,'node_modules/pdfjs-dist/build/pdf.worker.min.mjs');
let workerDelay=300,browser,context,page;
const server=http.createServer((req,res)=>{
 if(req.url==='/'){res.setHeader('Content-Type','text/html');res.end('<!doctype html><html lang="en"><head><meta charset="utf-8"><style>'+css+'</style><style>html,body,#root{height:740px;margin:0}#root{display:flex}.source-reader{height:740px}body{background:white}</style></head><body><div id="root"></div><script src="/component.js"></script></body></html>');}
 else if(req.url==='/component.js'){res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(bundle));}
 else if(req.url?.startsWith('/pdf-worker')){setTimeout(()=>{res.setHeader('Content-Type','text/javascript');res.end(fs.readFileSync(pdfWorker));},workerDelay);}
 else{res.statusCode=404;res.end();}
});
const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
async function state(){return page.locator('.reader-scroll').evaluate(el=>({top:el.scrollTop,height:el.scrollHeight,client:el.clientHeight,fraction:el.scrollTop/Math.max(1,el.scrollHeight-el.clientHeight)}));}
async function ready(type){await page.waitForFunction(type=>type==='pdf'?document.querySelector('canvas')?.height>2000&&document.querySelector('.textLayer')?.childElementCount>0:document.querySelector('.shared-image')?.naturalHeight===2200,type,{timeout:10000});await pause(350);}
async function mount(type,fraction=.65,copy=true){await page.evaluate(value=>window.mountReader(value),{type,fraction,copy,base64:fixtures[type].toString('base64')});}
async function test(name,fn){const start=performance.now();try{const evidence=await fn();report.tests.push({name,status:'PASS',ms:Math.round(performance.now()-start),evidence});}catch(error){report.tests.push({name,status:'FAIL',ms:Math.round(performance.now()-start),error:String(error.message).slice(0,1000)});}save();}
function close(actual,target){assert.ok(Math.abs(actual.fraction-target)<.004,'Expected fraction '+target+', observed '+JSON.stringify(actual));}
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await chromium.launch({headless:true});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1100,height:800}});page=await context.newPage();
 page.on('pageerror',error=>report.pageErrors.push(error.message));
 page.on('requestfailed',request=>{if(!request.url().startsWith('blob:'))report.networkErrors.push({path:new URL(request.url()).pathname,error:request.failure()?.errorText});});
 await page.goto('http://127.0.0.1:'+server.address().port);
 await test('image initial restore waits for native image dimensions without echo',async()=>{await mount('image');await ready('image');const observed=await state();close(observed,.65);assert.equal(await page.evaluate(()=>window.events.length),0);await page.screenshot({path:path.join(out,'image-restored.png')});return observed;});
 await test('PDF initial restore waits for actual worker, page paint and text layer',async()=>{await mount('pdf');await ready('pdf');const observed=await state();close(observed,.65);assert.equal(await page.evaluate(()=>window.events.length),0);await page.screenshot({path:path.join(out,'pdf-restored.png')});return observed;});
 await test('new remote PDF page restores against new page height',async()=>{await page.evaluate(()=>window.navigate(2,.3));await page.waitForFunction(()=>document.querySelector('canvas')?.height>3000);await pause(400);const observed=await state();close(observed,.3);assert.equal(await page.evaluate(()=>window.events.length),0);return observed;});
 await test('private scroll then local zoom does not replay a consumed remote restore',async()=>{await page.locator('.reader-scroll').evaluate(el=>{el.scrollTop=450;});await pause(450);const before=await state();await page.getByRole('button',{name:'Zoom +',exact:true}).click();await pause(400);const after=await state();assert.ok(Math.abs(after.top-before.top)<3,'Local zoom replayed an earlier remote position');return {before,after};});
 await test('latest navigation wins while the original PDF worker is still loading',async()=>{workerDelay=400;await mount('pdf',.8);await page.waitForFunction(()=>document.querySelector('.reader-scroll'));await page.evaluate(()=>window.navigate(2,.2));await ready('pdf');await pause(350);const observed=await state();close(observed,.2);assert.equal(await page.evaluate(()=>window.events.length),0);return observed;});
 await test('unmount cancels a PDF load without later DOM writes or errors',async()=>{const before=report.pageErrors.length;await mount('pdf');await page.evaluate(()=>window.unmountReader());await pause(800);assert.equal(await page.locator('.source-reader').count(),0);assert.equal(report.pageErrors.length,before);return {readerCount:0,newPageErrors:0};});
 await test('navigation without scroll cancels an earlier pending image restore',async()=>{await mount('image',.9);await page.waitForFunction(()=>document.querySelector('.reader-scroll'));await page.evaluate(()=>window.navigate(1,0,false));await ready('image');const observed=await state();assert.ok(observed.top<2,'Cancelled restore changed the new navigation');return observed;});
 await test('PDF view with copying disabled restores after paint without requiring a text layer',async()=>{await mount('pdf',.4,false);await page.waitForFunction(()=>document.querySelector('canvas')?.height>2000);await pause(600);const observed=await state();close(observed,.4);assert.equal(await page.locator('.textLayer > *').count(),0);return observed;});
}catch(error){report.error=String(error.message).slice(0,1500);}
finally{
 try{await context?.close();report.cleanup.contextClosed=true;}catch(e){report.cleanup.contextError=String(e.message);}
 try{await browser?.close();report.cleanup.browserDisconnected=!browser?.isConnected();}catch(e){report.cleanup.browserError=String(e.message);}
 await new Promise(resolve=>server.close(resolve));report.cleanup.serverClosed=true;
 report.sourceUnchanged=report.sourceSHA256===hash(fs.readFileSync(source));report.finishedAt=new Date().toISOString();
 report.status=!report.error&&report.tests.length===8&&report.tests.every(t=>t.status==='PASS')&&report.pageErrors.length===0&&report.sourceUnchanged&&report.cleanup.contextClosed&&report.cleanup.browserDisconnected?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,tests:report.tests.map(t=>({name:t.name,status:t.status,error:t.error})),pageErrors:report.pageErrors,cleanup:report.cleanup,sourceSHA256:report.sourceSHA256,result:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
