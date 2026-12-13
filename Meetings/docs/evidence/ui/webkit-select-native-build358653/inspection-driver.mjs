import {webkit} from '@playwright/test';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {resolve,join} from 'node:path';
import {createHash} from 'node:crypto';
const root=process.cwd(),phase=process.argv[2];
if(!['before','after'].includes(phase))throw new Error('Explicit fixture phase required');
const out=resolve(root,'docs/evidence/ui/webkit-select-native-build358653',phase);
await mkdir(out,{recursive:false});
const hash=b=>createHash('sha256').update(b).digest('hex');
const cssPaths=['apps/meetings/.next/static/css/0b1416496fdc238b.css','apps/meetings/.next/static/css/dfa58a6cc5cb4461.css'];
if(phase==='after')cssPaths.push('apps/meetings/app/globals.css');
const styles=[];
for(const p of cssPaths){const bytes=await readFile(join(root,p));styles.push({path:p,sha256:hash(bytes),text:bytes.toString()});}
const html='<!doctype html><html lang="en" dir="ltr" data-theme="light"><head><meta charset="utf-8"><title>CSS-only native select inspection fixture</title></head><body><div id="room" class="room-shell" data-lk-theme="default"><p>CSS inspection fixture — no room, account, source or participant data.</p><section class="source-reader"><div class="reader-tools"><select id="line-height" aria-label="Line spacing"><option value="1.6">1.6</option><option value="1.9" selected>1.9</option><option value="2.2">2.2</option></select></div></section><section class="chat-panel" aria-label="Chat"><label class="recipient"><select id="recipient" aria-label="Private message to"><option value="">Everyone</option></select></label></section></div></body></html>';
await writeFile(join(out,'fixture.html'),html);
const result={scope:'One isolated WebKit context; copied select markup with exact accepted stylesheet order. No application JavaScript, network, room, media or authority. After phase overlays the real unbuilt downstream globals.css; it is not a built-product acceptance.',phase,buildID:(await readFile('apps/meetings/.next/BUILD_ID','utf8')).trim(),styles:styles.map(({path,sha256})=>({path,sha256})),fixtureSHA256:hash(html),startedAt:new Date().toISOString(),cases:[],networkRequestsAllowed:0,networkRequestsBlocked:0,contextCount:0};
let browser,context,timer;
try{
 browser=await webkit.launch({headless:true,timeout:10000});
 result.browserVersion=browser.version();
 timer=setTimeout(()=>{result.deadlineExceeded=true;void browser.close();},35000);
 context=await browser.newContext({viewport:{width:900,height:420},locale:'en-US',colorScheme:'light',reducedMotion:'reduce'});
 result.contextCount=1;
 await context.route('**/*',async route=>{result.networkRequestsBlocked++;await route.abort();});
 const page=await context.newPage();
 page.setDefaultTimeout(5000);
 await page.setContent(html,{waitUntil:'domcontentloaded',timeout:5000});
 for(const style of styles)await page.addStyleTag({content:style.text});
 for(const theme of ['light','dark']){
  await page.emulateMedia({colorScheme:theme});
  await page.evaluate(theme=>{document.documentElement.dataset.theme=theme;},theme);
  const computed=await page.evaluate(()=>{
   const properties=['color','backgroundColor','backgroundImage','colorScheme','appearance','webkitAppearance','webkitTextFillColor','opacity','fontSize'];
   function read(el){const c=getComputedStyle(el);return {tag:el.tagName,id:el.id,className:el.className,...Object.fromEntries(properties.map(p=>[p,c[p]])),variables:{text:c.getPropertyValue('--text').trim(),paper:c.getPropertyValue('--paper').trim(),surface:c.getPropertyValue('--surface').trim()}};}
   function rulesFor(el){const out=[];function walk(rules,sheet){for(const r of rules){if(r.type===CSSRule.MEDIA_RULE&&!matchMedia(r.conditionText).matches)continue;if(r.type===CSSRule.SUPPORTS_RULE&&!CSS.supports(r.conditionText))continue;if(r.selectorText&&r.style&&el.matches(r.selectorText)){const values={};for(const name of ['color-scheme','color','background','background-color','appearance','-webkit-appearance']){if(r.style.getPropertyValue(name))values[name]=r.style.getPropertyValue(name);}if(Object.keys(values).length)out.push({sheet,selector:r.selectorText,values});}if(r.cssRules)walk(r.cssRules,sheet);}}for(const [i,s]of [...document.styleSheets].entries())walk(s.cssRules,i);return out;}
   const room=document.getElementById('room');
   return {ancestors:[read(document.documentElement),read(document.body),read(room)],roomRules:rulesFor(room),selects:['line-height','recipient'].map(id=>{const el=document.getElementById(id);return {...read(el),parent:read(el.parentElement),selectedOption:read(el.selectedOptions[0]),matchedAuthorRules:rulesFor(el)};})};
  });
  const screenshot=theme+'-controls.png';await page.screenshot({path:join(out,screenshot),fullPage:false,animations:'disabled',timeout:5000});
  const image=await readFile(join(out,screenshot));result.cases.push({theme,computed,screenshot,screenshotSHA256:hash(image)});
 }
 result.status='INSPECTION_COMPLETE';
}catch(e){result.status='INSPECTION_FAILED';result.safeErrorClass=e.name;}
finally{
 if(timer)clearTimeout(timer);
 if(context){await context.close().then(()=>result.contextClosed=true).catch(()=>result.contextClosed=false);}
 if(browser){await browser.close().then(()=>result.browserClosed=true).catch(()=>result.browserClosed=false);}
 result.finishedAt=new Date().toISOString();
 await writeFile(join(out,'result.json'),JSON.stringify(result,null,2)+'\n');
 console.log(JSON.stringify({status:result.status,out,resultSHA256:hash(await readFile(join(out,'result.json'))),networkRequestsAllowed:result.networkRequestsAllowed,networkRequestsBlocked:result.networkRequestsBlocked,contextCount:result.contextCount,contextClosed:result.contextClosed,browserClosed:result.browserClosed,cases:result.cases}));
}
if(result.status!=='INSPECTION_COMPLETE'||!result.contextClosed||!result.browserClosed)process.exitCode=1;
