import {chromium,firefox,webkit,expect} from '@playwright/test';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
const baseURL='http://127.0.0.1:4317',expectedBuild='cs4hQ39elNJpy4OI3dSMV';
const out='docs/evidence/ui/after-final333773-hover';
const sha=b=>createHash('sha256').update(b).digest('hex');
await mkdir(out,{recursive:true});
async function artifact(){
 const names=['apps/meetings/.next/BUILD_ID','apps/meetings/.next/server/app/page.js','apps/meetings/app/globals.css'];
 return Object.fromEntries(await Promise.all(names.map(async n=>{const b=await readFile(n);return[n,n.endsWith('BUILD_ID')?b.toString().trim():sha(b)];})));
}
const report={scope:'Only six original EN390 prejoin hover failures: three browser engines, light/dark; normal/hover/keyboard focus',
 expectedBuild,startedAt:new Date().toISOString(),artifactStart:await artifact(),cases:[],limitations:[
 'No repeat of 24 label cases or 108 baseline layout cases.',
 'Browser engines are not branded Chrome/Edge or physical Safari/iPhone/iPad.',
 'No room redemption, media activation, functional room or performance acceptance.']};
if(report.artifactStart['apps/meetings/.next/BUILD_ID']!==expectedBuild)throw Error('Unexpected frontend build');
async function measure(button){
 return button.evaluate(e=>{
  const s=getComputedStyle(e),rect=e.getBoundingClientRect();
  const parse=c=>{
   const v=c.match(/[\d.]+/g)?.map(Number);if(!v||v.length<3)return null;
   if(c.startsWith('color(srgb '))return[v[0]*255,v[1]*255,v[2]*255,v[3]??1];
   if(c.startsWith('rgb'))return[v[0],v[1],v[2],v[3]??1];return null;
  };
  const blend=(a,b)=>[0,1,2].map(i=>a[i]*a[3]+b[i]*(1-a[3])).concat(1);
  const lum=c=>c.slice(0,3).map(x=>{const n=x/255;return n<=.04045?n/12.92:((n+.055)/1.055)**2.4;})
   .reduce((a,v,i)=>a+v*[.2126,.7152,.0722][i],0);
  const ratio=(a,b)=>{const x=lum(a),y=lum(b);return(Math.max(x,y)+.05)/(Math.min(x,y)+.05);};
  let layers=[],node=e;
  while(node instanceof HTMLElement){const c=getComputedStyle(node),bg=parse(c.backgroundColor);if(bg)layers.push(bg);node=node.parentElement;}
  let bg=[255,255,255,1];for(const layer of layers.reverse())bg=blend(layer,bg);
  const fg=parse(s.color);
  return {hover:e.matches(':hover'),focused:e===document.activeElement,focusVisible:e.matches(':focus-visible'),
   disabled:e.disabled,color:s.color,background:s.backgroundColor,effectiveBackground:bg,
   contrast:fg?ratio(blend(fg,bg),bg):null,hoverVariable:s.getPropertyValue('--lk-control-hover-bg').trim(),
   outlineStyle:s.outlineStyle,outlineWidth:s.outlineWidth,outlineColor:s.outlineColor,boxShadow:s.boxShadow,
   rect:{x:rect.x,y:rect.y,width:rect.width,height:rect.height},text:e.textContent?.trim()};
 });
}
for(const [name,kind] of Object.entries({chromium,firefox,webkit})){
 let browser;
 try{
  browser=await kind.launch({headless:true});
  for(const theme of ['light','dark']){
   const row={engine:name,version:browser.version(),locale:'en',theme,width:390,states:[],errors:[],requests:[],status:'running'};
   report.cases.push(row);
   const context=await browser.newContext({viewport:{width:390,height:844},locale:'en-US',colorScheme:theme,reducedMotion:'reduce'});
   try{
    await context.addInitScript(t=>{localStorage.setItem('itorah.locale','en');localStorage.setItem('itorah.theme',t);},theme);
    const page=await context.newPage();page.setDefaultTimeout(10000);page.on('pageerror',e=>row.errors.push(e.message));
    await page.route('**/api/meetings/**',r=>{row.requests.push({method:r.request().method(),path:new URL(r.request().url()).pathname});return r.abort();});
    const response=await page.goto(baseURL,{waitUntil:'networkidle'});expect(response?.status()).toBe(200);
    await page.getByLabel('Invitation link or code',{exact:true}).fill('layout-only-unredeemed');
    await page.getByLabel('Your name',{exact:true}).fill('Layout acceptance');
    await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
    await expect(page.getByRole('heading',{name:'Before you join',exact:true})).toBeVisible();
    await expect(page.locator('.prejoin-visible-label')).toBeVisible();
    await page.evaluate(async()=>{await document.fonts.ready;await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));});
    const button=page.getByRole('button',{name:'Enter session',exact:true});
    await expect(button).toBeEnabled();
    row.afterNavigation=await measure(button);
    for(const state of ['normal','hover','keyboard-focus']){
     await page.mouse.move(0,0);
     if(state==='hover')await button.hover();
     if(state==='keyboard-focus'){
      await page.getByLabel('Your name',{exact:true}).focus();
      await page.keyboard.press('Tab');
      await expect(button).toBeFocused();
     }
     await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
     const value=await measure(button),screenshot=name+'-'+theme+'-'+state+'.png';
     await page.screenshot({path:out+'/'+screenshot,fullPage:true,animations:'disabled'});
     const screenshotSHA256=sha(await readFile(out+'/'+screenshot));
     const failures=[];
     if(value.disabled||value.rect.width<=0||value.rect.height<=0)failures.push('button-not-enabled-visible');
     if(value.contrast===null||value.contrast<4.5)failures.push('text-contrast-below4.5');
     if(state==='hover'&&(!value.hover||!value.hoverVariable))failures.push('hover-state-or-variable-missing');
     if(state==='keyboard-focus'&&(!value.focused||!value.focusVisible||
       ((value.outlineStyle==='none'||parseFloat(value.outlineWidth)<=0)&&value.boxShadow==='none')))failures.push('keyboard-focus-indicator-missing');
     row.states.push({state,...value,screenshot,screenshotSHA256,failures,status:failures.length?'fail':'pass'});
    }
    if(row.requests.length)row.errors.push('Layout test attempted a room API request; blocked.');
    row.status=row.errors.length||row.states.some(s=>s.status==='fail')?'fail':'pass';
   }catch(e){row.errors.push(String(e));row.status='fail';}
   finally{await context.close();}
  }
 }catch(e){report.cases.push({engine:name,status:'fail',errors:[String(e)]});}
 finally{if(browser)await browser.close();}
}
report.artifactEnd=await artifact();report.artifactStable=JSON.stringify(report.artifactStart)===JSON.stringify(report.artifactEnd);
report.finishedAt=new Date().toISOString();
report.summary={cases:report.cases.length,passed:report.cases.filter(c=>c.status==='pass').length,failed:report.cases.filter(c=>c.status==='fail').length,
 states:report.cases.reduce((n,c)=>n+(c.states?.length??0),0),artifactStable:report.artifactStable};
await writeFile(out+'/report.json',JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report.summary));
process.exitCode=report.summary.failed||!report.artifactStable?1:0;
