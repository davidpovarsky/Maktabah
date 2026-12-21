#!/usr/bin/env node
/**
 * Read-only visual/accessibility smoke against the single existing frontend.
 * No room redemption, authenticated API calls, media activation, server or build.
 * Run from Meetings: node tests/e2e/smoke-visual.mjs
 */
import {chromium,firefox,webkit,expect} from '@playwright/test';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {resolve,relative,join} from 'node:path';
import {createHash} from 'node:crypto';
const options=Object.fromEntries(process.argv.slice(2).map(arg=>{
  const i=arg.indexOf('=');if(!arg.startsWith('--')||i<3)throw new Error('Use --name=value');
  return [arg.slice(2,i),arg.slice(i+1)];
}));
const baseURL=options.url??'http://127.0.0.1:4317';
const base=new URL(baseURL);
if(!['127.0.0.1','localhost'].includes(base.hostname)||base.port!=='4317')throw new Error('Only the coordinated local frontend on port 4317 is allowed.');
const engines=(options.engines??'chromium,firefox,webkit').split(',');
const widths=(options.widths??'320,390,768,1024,1440').split(',').map(Number);
if(engines.some(e=>!['chromium','firefox','webkit'].includes(e))||widths.some(w=>!Number.isInteger(w)||w<320||w>1920))throw new Error('Invalid engine or viewport selection');
const prejoinOnly=options.focus==='prejoin-label';
const focused=options.focus==='changed-accessibility'||prejoinOnly;
const homeWidths=prejoinOnly?[]:focused?[390,1440]:widths;
const formWidths=focused?[390,1024]:widths.filter(w=>[390,1024].includes(w));
const root=resolve(process.cwd());
const out=resolve(root,options.out??'docs/evidence/ui/smoke-visual');
if(!out.startsWith(resolve(root,'docs/evidence/ui')+'/'))throw new Error('Evidence must remain in docs/evidence/ui');
await mkdir(out,{recursive:true});
const report={schemaVersion:1,startedAt:new Date().toISOString(),baseURL,scope:prejoinOnly?'Visible-prejoin-label acceptance only:390/1024':focused?'Changed-area acceptance: home390/1440 and prejoin390/1024, with pressed-state roundtrip':'Unauthenticated home/host/prejoin layout and accessibility smoke only',limitations:['Browser engine results are not physical Safari/iPhone/iPad, branded Chrome/Edge, screen-reader, media, room or production acceptance.','Contrast measurement covers visible text on solid opaque backgrounds; automated structural checks are not a complete accessibility audit.','Layout-only invitation/name strings are unredeemed test inputs, never production content.'],engines:[],cases:[],findings:[],artifactStart:null,artifactEnd:null};
const issues=new Map();
const text={
 he:{language:'English',theme:{light:'מצב כהה',dark:'מצב בהיר'},join:'הצטרפות ללימוד',host:'פתיחת חדר',invitation:'קישור או קוד הזמנה',hostCode:'קוד מארח חד־פעמי',name:'איך קוראים לך?',title:'שם הלימוד',continue:'בדיקת התקנים והמשך',prejoin:'לפני שנכנסים',back:'חזרה'},
 en:{language:'עברית',theme:{light:'Dark mode',dark:'Light mode'},join:'Join a study session',host:'Start a session',invitation:'Invitation link or code',hostCode:'One-time host invitation',name:'Your name',title:'Session title',continue:'Check devices and continue',prejoin:'Before you join',back:'Back'}
};
function issue(type,message,caseID,detail={},severity='error'){
 const key=JSON.stringify([type,message,detail.selector??null,detail.color??null,detail.background??null]);
 const prior=issues.get(key);
 if(prior){if(!prior.cases.includes(caseID))prior.cases.push(caseID);return;}
 issues.set(key,{...detail,type,severity,message,cases:[caseID]});
}
async function artifactStamp(){
 const files=['apps/meetings/.next/BUILD_ID','apps/meetings/.next/server/app/page.js','apps/meetings/components/MeetingsApp.tsx','apps/meetings/components/AccessiblePreJoin.tsx','apps/meetings/app/globals.css','packages/design-system/i18n.ts'];
 return Object.fromEntries(await Promise.all(files.map(async f=>{
  try{const b=await readFile(join(root,f));return[f,f.endsWith('BUILD_ID')?b.toString().trim():createHash('sha256').update(b).digest('hex')];}catch{return[f,null];}
 })));
}
report.artifactStart=await artifactStamp();
if(!report.artifactStart['apps/meetings/.next/BUILD_ID'])throw new Error('A finished production build is required; this driver never starts a build.');
async function settled(page,locale,theme){
 await expect(page.locator('html')).toHaveAttribute('lang',locale);
 await expect(page.locator('html')).toHaveAttribute('dir',locale==='he'?'rtl':'ltr');
 await expect(page.locator('html')).toHaveAttribute('data-theme',theme);
 await page.evaluate(async()=>{await document.fonts.ready;await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));});
}
async function measurements(page){
 return page.evaluate(()=>{
  const visible=e=>{const c=getComputedStyle(e),r=e.getBoundingClientRect();return c.display!=='none'&&c.visibility!=='hidden'&&!e.matches('.sr-only')&&Number(c.opacity)>0&&r.width>0&&r.height>0&&e.getClientRects().length>0;};
  const selector=e=>{if(e.id)return '#'+e.id;const cls=typeof e.className==='string'?e.className.trim().split(/\s+/).filter(Boolean).slice(0,3):[];return e.tagName.toLowerCase()+(cls.length?'.'+cls.join('.'):'')+(e.getAttribute('name')?'[name="'+e.getAttribute('name')+'"]':'');};
  const items=[...document.body.querySelectorAll('*')].filter(e=>e instanceof HTMLElement&&visible(e));
  const overflow=items.filter(e=>{const r=e.getBoundingClientRect();return r.left< -1.5||r.right>innerWidth+1.5;}).map(e=>({selector:selector(e),left:+e.getBoundingClientRect().left.toFixed(2),right:+e.getBoundingClientRect().right.toFixed(2),width:innerWidth})).slice(0,30);
  const clipped=items.filter(e=>{const c=getComputedStyle(e);if(['INPUT','TEXTAREA','SELECT','SVG'].includes(e.tagName)||!e.textContent?.trim()||c.display==='inline')return false;return ((['hidden','clip'].includes(c.overflowX)&&e.scrollWidth>e.clientWidth+2)||(['hidden','clip'].includes(c.overflowY)&&e.scrollHeight>e.clientHeight+2));}).map(e=>({selector:selector(e),text:e.textContent.trim().slice(0,100),scrollWidth:e.scrollWidth,clientWidth:e.clientWidth,scrollHeight:e.scrollHeight,clientHeight:e.clientHeight})).slice(0,20);
  const name=e=>(e.getAttribute('aria-label')||e.getAttribute('aria-labelledby')?.split(/\s+/).map(id=>document.getElementById(id)?.textContent??'').join(' ')||([...e.labels??[]].map(l=>l.textContent).join(' '))||((e.tagName==='BUTTON'||e.tagName==='A'||e.tagName==='SUMMARY')?e.textContent:'')||e.getAttribute('title')||(['INPUT','TEXTAREA'].includes(e.tagName)?e.getAttribute('placeholder'):'')||'').trim();
  const unnamed=items.filter(e=>e.matches('button,a[href],input:not([type=hidden]),textarea,select,[role=button],summary')&&!name(e)).map(e=>({selector:selector(e),tag:e.tagName,controlType:e.getAttribute('type')}));
  const placeholderOnly=items.filter(e=>e.matches('input:not([type=hidden]),textarea,select')&&e.getAttribute('placeholder')&&![...e.labels??[]].some(l=>visible(l)&&l.getBoundingClientRect().width>8&&l.getBoundingClientRect().height>8)).map(e=>({selector:selector(e),placeholder:e.getAttribute('placeholder'),programmaticLabels:[...e.labels??[]].map(l=>({text:l.textContent,className:l.className,width:l.getBoundingClientRect().width,height:l.getBoundingClientRect().height}))}));
  const duplicateIDs=Object.entries(items.reduce((m,e)=>{if(e.id)m[e.id]=(m[e.id]??0)+1;return m;},{})).filter(([,count])=>count>1).map(([id,count])=>({id,count}));
  const color=s=>{
   const v=s.match(/[\d.]+/g)?.map(Number);if(!v||v.length<3)return null;
   if(s.startsWith('color(srgb '))return [v[0]*255,v[1]*255,v[2]*255,v[3]??1];
   if(!s.startsWith('rgb'))return null;
   return [v[0],v[1],v[2],v[3]??1];
  };
  const blend=(a,b)=>[0,1,2].map(i=>a[i]*a[3]+b[i]*(1-a[3])).concat(1);
  const luminance=c=>c.slice(0,3).map(v=>{const x=v/255;return x<=.04045?x/12.92:((x+.055)/1.055)**2.4;}).reduce((s,v,i)=>s+v*[.2126,.7152,.0722][i],0);
  const contrast=[];
  const candidates=items.filter(e=>!e.matches('input,textarea,select,script,style')&&[...e.childNodes].some(n=>n.nodeType===Node.TEXT_NODE&&n.textContent.trim())).map(e=>({e,pseudo:null}));
  candidates.push(...items.filter(e=>e.matches('input[placeholder],textarea[placeholder]')&&!e.value).map(e=>({e,pseudo:'::placeholder'})));
  for(const {e,pseudo} of candidates){
   // WCAG 1.4.3 excludes inactive controls and logotypes.
   if(e.closest('button:disabled,[aria-disabled=true],.brand')||e.matches('.site-footer>span'))continue;
   let node=e,bg=[255,255,255,1],layers=[],complex=false;
   while(node instanceof HTMLElement){
    const c=getComputedStyle(node);if(c.backgroundImage!=='none'||Number(c.opacity)!==1)complex=true;
    const b=color(c.backgroundColor);if(b)layers.push(b);node=node.parentElement;
   }
   if(complex)continue;
   for(const b of layers.reverse())bg=blend(b,bg);
   const c=getComputedStyle(e,pseudo),fg=color(c.color);if(!fg)continue;
   if(pseudo)fg[3]*=Number(c.opacity);
   const paint=blend(fg,bg),l1=luminance(paint),l2=luminance(bg),ratio=(Math.max(l1,l2)+.05)/(Math.min(l1,l2)+.05);
   const fontSize=parseFloat(c.fontSize),weight=parseFloat(c.fontWeight),threshold=fontSize>=24||(fontSize>=18.6667&&weight>=700)?3:4.5;
   if(ratio<threshold)contrast.push({selector:selector(e)+(pseudo??''),text:(pseudo?e.getAttribute('placeholder'):e.textContent.trim()).slice(0,100),ratio,threshold,color:c.color,background:'rgb('+bg.slice(0,3).map(Math.round).join(', ')+')',fontSize,fontWeight:c.fontWeight});
  }
  return {viewport:{width:innerWidth,height:innerHeight},document:{clientWidth:document.documentElement.clientWidth,scrollWidth:document.documentElement.scrollWidth,scrollHeight:document.documentElement.scrollHeight},overflow,clipped,unnamed,placeholderOnly,duplicateIDs,contrast,mainCount:document.querySelectorAll('main').length,h1Count:document.querySelectorAll('h1').length,fontsReady:document.fonts.status==='loaded',heeboAvailable:document.fonts.check('16px Heebo'),direction:getComputedStyle(document.documentElement).direction};
 });
}
async function capture(page,id,meta){
 const result={id,...meta,measurements:await measurements(page),screenshot:id+'.png',status:'pass'};
 const m=result.measurements;
 if(m.document.scrollWidth>m.document.clientWidth+1)issue('horizontal-overflow','Document exceeds its viewport',id,{...m.document});
 for(const d of m.overflow)issue('offscreen-element','Visible element exceeds the horizontal viewport',id,d);
 for(const d of m.clipped)issue('clipped-text','Text container clips its content',id,d);
 for(const d of m.unnamed)issue('accessible-name','Visible interactive control lacks an accessible name',id,d);
 for(const d of m.placeholderOnly)issue('persistent-label','Form control has no visible persistent label; its placeholder disappears when filled',id,d);
 for(const d of m.duplicateIDs)issue('duplicate-id','Visible elements have duplicate IDs',id,d);
 for(const d of m.contrast)issue('text-contrast','Visible text is below the WCAG AA contrast threshold',id,d);
 if(m.mainCount!==1||m.h1Count!==1)issue('landmarks','Expected one main landmark and one primary heading',id,{mainCount:m.mainCount,h1Count:m.h1Count});
 if(!m.fontsReady||!m.heeboAvailable)issue('font-loading','Expected UI font was not ready',id,{fontsReady:m.fontsReady,heeboAvailable:m.heeboAvailable});
 await page.screenshot({path:join(out,result.screenshot),fullPage:true,animations:'disabled'});
 if(meta.width===390)await writeFile(join(out,id+'.aria.txt'),await page.locator('body').ariaSnapshot());
 report.cases.push(result);
}
async function keyboardCheck(page,locale,id){
 const t=text[locale],expected=[
  page.getByRole('button',{name:t.language,exact:true}),
  page.getByRole('button',{name:t.theme.light,exact:true}),
  page.getByRole('button',{name:t.join,exact:true}),
  page.getByRole('button',{name:t.host,exact:true}),
  page.getByLabel(t.invitation,{exact:true}),page.getByLabel(t.name,{exact:true})
 ];
 await page.getByRole('link',{name:'iTorah Meetings',exact:true}).focus();
 const steps=[];
 for(const locator of expected){
  await page.keyboard.press('Tab');await expect(locator).toBeFocused();
  steps.push(await locator.evaluate(e=>{const c=getComputedStyle(e),r=e.getBoundingClientRect();return {name:e.getAttribute('aria-label')||e.textContent?.trim()||e.getAttribute('name'),outlineStyle:c.outlineStyle,outlineWidth:c.outlineWidth,boxShadow:c.boxShadow,withinViewport:r.left>=0&&r.right<=innerWidth&&r.top>=0&&r.bottom<=innerHeight};}));
 }
 if(steps.some(s=>!s.withinViewport))issue('keyboard-focus','Keyboard focus was not scrolled into view',id,{steps});
 if(steps.some(s=>(s.outlineStyle==='none'||parseFloat(s.outlineWidth)===0)&&s.boxShadow==='none'))issue('focus-indicator','Keyboard focus lacks a visible outline or shadow',id,{steps});
 await page.keyboard.press('Shift+Tab');await expect(expected[4]).toBeFocused();
 await page.screenshot({path:join(out,id+'-keyboard.png'),fullPage:false,animations:'disabled'});
 return {status:'pass',steps,reverseTab:true,screenshot:id+'-keyboard.png'};
}
async function saveReport(){
 report.findings=[...issues.values()];
 for(const row of report.cases)row.status=report.findings.some(f=>f.severity==='error'&&f.cases.includes(row.id))?'fail':row.status;
 report.summary={cases:report.cases.length,passed:report.cases.filter(x=>x.status==='pass').length,failed:report.cases.filter(x=>x.status==='fail').length,uniqueFindings:report.findings.length,engines:report.engines.map(x=>({name:x.name,version:x.version,status:x.status}))};
 await writeFile(join(out,'report.json'),JSON.stringify(report,null,2)+'\n');
 const rows=report.cases.map(c=>'| '+[c.id,c.status,c.measurements?.document.scrollWidth+'/'+c.measurements?.document.clientWidth,c.screenshot].join(' | ')+' |');
 const findings=report.findings.map(f=>'- **'+f.type+'**: '+f.message+'; selector '+(f.selector??'n/a')+'; '+f.cases.length+' case(s)'+(f.ratio?' (contrast '+f.ratio+':1; required '+f.threshold+':1)':'')+'.');
 const md=['# Browser-engine visual and accessibility smoke','',report.scope,'','Started: '+report.startedAt,'Finished: '+(report.finishedAt??'running'),'','## Scope limits','',...report.limitations.map(x=>'- '+x),'','## Results','',JSON.stringify(report.summary,null,2),'','| Case | Result | Scroll/client width | Screenshot |','|---|---|---|---|',...rows,'','## Proven findings','',...(findings.length?findings:['No failures detected by the checks in this driver.']),'\n'].join('\n');
 await writeFile(join(out,'README.md'),md);
}
for(const name of engines){
 const engine={name,version:null,status:'running',errors:[]};report.engines.push(engine);
 let browser;
 try{
  browser=await({chromium,firefox,webkit}[name]).launch({headless:true});
  engine.version=browser.version();
  for(const locale of ['he','en'])for(const theme of ['light','dark']){
   const context=await browser.newContext({viewport:{width:1024,height:900},locale:locale==='he'?'he-IL':'en-US',colorScheme:theme,reducedMotion:'reduce'});
   await context.addInitScript(({locale,theme})=>{localStorage.setItem('itorah.locale',locale);localStorage.setItem('itorah.theme',theme);},{locale,theme});
   const page=await context.newPage();page.setDefaultTimeout(10000);
   const pageErrors=[],unexpectedAPI=[];
   page.on('pageerror',e=>pageErrors.push(e.message));
   await page.route('**/api/meetings/**',route=>{unexpectedAPI.push({method:route.request().method(),path:new URL(route.request().url()).pathname});return route.abort('blockedbyclient');});
   const response=await page.goto(baseURL,{waitUntil:'networkidle'});
   if(response?.status()!==200)throw new Error('Home returned '+response?.status());
   await settled(page,locale,theme);
   const t=text[locale];
   await expect(page.getByRole('main')).toBeVisible();
   await expect(page.getByLabel(t.invitation,{exact:true})).toBeVisible();
   await expect(page.getByLabel(t.name,{exact:true})).toBeVisible();
   await expect(page.getByRole('button',{name:t.continue,exact:true})).toBeDisabled();
   for(const width of homeWidths){
    await page.setViewportSize({width,height:width<=390?844:900});await settled(page,locale,theme);
    const id=[name,locale,theme,width,'home'].join('-');
    await capture(page,id,{engine:name,locale,theme,width,screen:'home'});
    if(width===390&&theme==='light')report.cases.at(-1).keyboard=await keyboardCheck(page,locale,id);
   }
   for(const width of formWidths){
    await page.setViewportSize({width,height:width<=390?844:900});
    if(!prejoinOnly){
    await expect(page.getByRole('button',{name:t.join,exact:true})).toHaveAttribute('aria-pressed','true');
    await expect(page.getByRole('button',{name:t.host,exact:true})).toHaveAttribute('aria-pressed','false');
    await page.getByRole('button',{name:t.host,exact:true}).click();
    await expect(page.getByRole('button',{name:t.host,exact:true})).toHaveAttribute('aria-pressed','true');
    await expect(page.getByRole('button',{name:t.join,exact:true})).toHaveAttribute('aria-pressed','false');
    await expect(page.getByLabel(t.hostCode,{exact:true})).toBeVisible();
    await expect(page.getByLabel(t.title,{exact:true})).toBeVisible();
    if(!focused)await capture(page,[name,locale,theme,width,'host'].join('-'),{engine:name,locale,theme,width,screen:'host'});
    await page.getByRole('button',{name:t.join,exact:true}).click();
    await expect(page.getByRole('button',{name:t.join,exact:true})).toHaveAttribute('aria-pressed','true');
    await expect(page.getByRole('button',{name:t.host,exact:true})).toHaveAttribute('aria-pressed','false');
    }
    await page.getByLabel(t.invitation,{exact:true}).fill('layout-only-unredeemed');
    await page.getByLabel(t.name,{exact:true}).fill('בדיקת תצוגה · Layout acceptance');
    await page.getByRole('button',{name:t.continue,exact:true}).click();
    await expect(page.getByRole('heading',{level:1,name:t.prejoin,exact:true})).toBeVisible();
    await settled(page,locale,theme);
    await expect(page.locator('.lk-button-group.audio .lk-button-menu')).toHaveAccessibleName(locale==='he'?'כניסת שמע':'Audio input');
    await expect(page.locator('.lk-button-group.video .lk-button-menu')).toHaveAccessibleName(locale==='he'?'מצלמה':'Video input');
    await expect(page.getByLabel(t.name,{exact:true})).toHaveValue('בדיקת תצוגה · Layout acceptance');
    await capture(page,[name,locale,theme,width,'prejoin'].join('-'),{engine:name,locale,theme,width,screen:'prejoin'});
    await page.getByRole('button',{name:t.back,exact:true}).click();
    await page.getByLabel(t.invitation,{exact:true}).fill('');await page.getByLabel(t.name,{exact:true}).fill('');
   }
   const caseIDs=report.cases.filter(c=>c.engine===name&&c.locale===locale&&c.theme===theme).map(c=>c.id);
   for(const message of pageErrors)for(const id of caseIDs)issue('page-error','Unhandled browser page error',id,{message});
   if(unexpectedAPI.length)for(const id of caseIDs)issue('scope-guard','Layout smoke attempted a room API request; it was blocked',id,{requests:unexpectedAPI});
   if(!prejoinOnly)engine.pressedStateRoundtrip=true;engine.prejoinMenuNames=true;
   await context.close();await saveReport();
  }
  if(!prejoinOnly){
  // Actual preference controls and reload persistence, separately from matrix initialization.
  const context=await browser.newContext({viewport:{width:390,height:844},reducedMotion:'reduce'});
  const page=await context.newPage();await page.goto(baseURL,{waitUntil:'networkidle'});await settled(page,'he','light');
  await page.getByRole('button',{name:'English',exact:true}).focus();await page.keyboard.press('Enter');await settled(page,'en','light');
  await page.getByRole('button',{name:'Dark mode',exact:true}).focus();await page.keyboard.press('Space');await settled(page,'en','dark');
  await page.reload({waitUntil:'networkidle'});await settled(page,'en','dark');
  engine.preferences={keyboardToggle:true,reloadPersistence:true};
  await page.screenshot({path:join(out,name+'-preferences-persist.png'),fullPage:true,animations:'disabled'});
  await context.close();  }
  engine.status='completed';
 }catch(error){engine.status='failed';engine.errors.push(String(error));issue('driver-or-browser-error','Engine smoke did not complete',name,{detail:String(error)});console.error(name+': '+String(error));}
 finally{if(browser)await browser.close();await saveReport();}
}
report.artifactEnd=await artifactStamp();
if(JSON.stringify(report.artifactStart)!==JSON.stringify(report.artifactEnd))issue('artifact-changed','Build or UI source changed while smoke was running','all');
report.finishedAt=new Date().toISOString();await saveReport();
console.log(JSON.stringify({output:relative(root,out),...report.summary}));
process.exitCode=report.findings.some(f=>f.severity==='error')?1:0;
