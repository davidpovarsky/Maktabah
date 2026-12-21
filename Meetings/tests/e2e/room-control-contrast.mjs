import {chromium,expect} from '@playwright/test';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const root=process.cwd(),origin='http://127.0.0.1:4317',broker='http://127.0.0.1:4318';
const run='room-control-contrast-'+Date.now(),out=path.join(root,'docs/evidence/ui',run);
fs.mkdirSync(out,{recursive:true});
const hash=value=>crypto.createHash('sha256').update(value).digest('hex'),secrets=new Set();
const report={run,startedAt:new Date().toISOString(),kind:'focused-stable-color-probe',environment:'isolated-loopback',physicalDevice:false,publicInternet:false,syntheticIdentity:true,mediaEnabled:false,buildID:fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim(),driverSHA256:hash(fs.readFileSync(new URL(import.meta.url))),samples:[],screenshots:[],pageErrors:[]};
const compiledSHA=hash(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
let browser,context,page,session;
function clean(value){let text=String(value);for(const secret of secrets)if(secret.length>8)text=text.split(secret).join('[redacted]');return text.replace(/eyJ[A-Za-z0-9_.-]{30,}/g,'[redacted token]').replace(/(access_token=)[^&\s"'<>]+/gi,'$1[redacted]').replace(/(Bearer\s+)[^\s"'<>]+/gi,'$1[redacted]').slice(0,2200);}
function protect(value){for(const key of ['sessionToken','token','inviteCode','roomID','identity','hostIdentity'])if(typeof value?.[key]==='string')secrets.add(value[key]);return value;}
function save(){fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(report,null,2));}
function ownerCode(){const receipt=JSON.parse(execFileSync('python3',['tests/e2e/local-stack.py','issue-owner'],{cwd:root,encoding:'utf8'}));const code=fs.readFileSync(receipt.path,'utf8').trim();secrets.add(code);fs.unlinkSync(receipt.path);return code;}
async function sample(button){
 return button.evaluate(async element=>{
  const parse=value=>{const match=value.match(/rgba?\(([^)]+)\)/);if(!match)throw new Error('Observed unsupported color '+value);const parts=match[1].split(/[,\s/]+/).filter(Boolean).map(Number);return [parts[0],parts[1],parts[2],parts[3]??1];};
  const composite=(front,back)=>{const alpha=front[3]+back[3]*(1-front[3]);return [0,1,2].map(i=>(front[i]*front[3]+back[i]*back[3]*(1-front[3]))/alpha).concat(alpha);};
  const background=node=>{const own=parse(getComputedStyle(node).backgroundColor);return own[3]===1?own:composite(own,node.parentElement?background(node.parentElement):[255,255,255,1]);};
  const lum=rgb=>rgb.slice(0,3).map(channel=>{const n=channel/255;return n<=.04045?n/12.92:Math.pow((n+.055)/1.055,2.4);}).reduce((sum,n,index)=>sum+n*[.2126,.7152,.0722][index],0);
  const start=performance.now();let stableSince=start,last='',frames=0,transitionsObserved=false;
  while(performance.now()-start<3500){
   await new Promise(resolve=>requestAnimationFrame(resolve));frames++;
   const style=getComputedStyle(element),signature=[style.color,style.backgroundColor,style.opacity,style.outlineColor,style.outlineWidth].join('|');
   const running=element.getAnimations({subtree:true}).some(animation=>animation.playState==='running'||animation.playState==='pending');
   if(running)transitionsObserved=true;
   if(signature!==last||running){last=signature;stableSince=performance.now();}
   if(!running&&performance.now()-stableSince>=250){
    const bg=background(element),fg=composite(parse(style.color),bg),a=lum(fg),b=lum(bg);
    return {foreground:style.color,background:style.backgroundColor,effectiveBackground:bg,effectiveForeground:fg,opacity:style.opacity,contrast:(Math.max(a,b)+.05)/(Math.min(a,b)+.05),fontSize:style.fontSize,transition:style.transition,hover:element.matches(':hover'),focusVisible:element.matches(':focus-visible'),outline:style.outline,settledMs:Math.round(performance.now()-start),stableMs:Math.round(performance.now()-stableSince),frames,transitionsObserved,disabled:element.disabled};
   }
  }
  throw new Error('Button colors did not stabilize in the bounded observation window');
 });
}
async function tabTo(button){for(let presses=0;presses<90;presses++){if(await button.evaluate(element=>element===document.activeElement))return presses;await page.keyboard.press('Tab');}throw new Error('Actual Tab could not reach the action');}
async function resetPointerAndFocus(){await page.locator('.room-title h1').click();await page.mouse.move(400,35);}
async function screenshot(name){const file=path.join(out,name+'.png');await page.screenshot({path:file,fullPage:true,mask:[page.locator('input[type=password]')]});report.screenshots.push({path:path.relative(root,file),sha256:hash(fs.readFileSync(file))});}
try{
 browser=await chromium.launch({channel:'chromium',headless:true,args:['--ignore-certificate-errors']});report.browser=browser.version();
 context=await browser.newContext({viewport:{width:1440,height:1000},ignoreHTTPSErrors:true});
 await context.addInitScript(()=>{window.__contrastProbeGUM=0;const gum=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);navigator.mediaDevices.getUserMedia=(...args)=>{window.__contrastProbeGUM++;return gum(...args);};});
 page=await context.newPage();page.on('pageerror',error=>{report.pageErrors.push(clean(error.message));save();});
 await page.goto(origin);await page.getByRole('button',{name:'English',exact:true}).click();await page.getByRole('button',{name:'Start a session',exact:true}).click();
 await page.getByTestId('invitation-code').fill(ownerCode());await page.locator('input[name=displayName]').fill('Stable color observer');await page.getByLabel('Session title',{exact:true}).fill('Stable room-action color acceptance');await page.getByLabel('Host approval required',{exact:true}).uncheck();
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 const wait=page.waitForResponse(response=>new URL(response.url()).pathname==='/api/meetings/v2/redeem'&&response.request().method()==='POST');
 await page.getByRole('button',{name:'Enter session',exact:true}).click();const response=await wait;session=protect(await response.json());assert.equal(response.status(),200,'Authorized host redemption failed');
 await expect(page.getByText('Connected',{exact:true})).toBeVisible({timeout:20000});
 for(const theme of ['light','dark']){
  await page.getByRole('button',{name:'Settings',exact:true}).click();await page.locator('.settings-modal').getByLabel('Dark mode',{exact:true}).setChecked(theme==='dark');await page.keyboard.press('Escape');
  await expect(page.locator('html')).toHaveAttribute('data-theme',theme);
  for(const [action,button] of [
   ['invite',page.locator('.room-header-actions').getByRole('button',{name:'Invite',exact:true})],
   ['share',page.locator('.empty-reader').getByRole('button',{name:'Share a source',exact:true})]
  ]){
   for(const state of ['normal','hover','focus']){
    await resetPointerAndFocus();let tabPresses=0;
    if(state==='hover')await button.hover();if(state==='focus')tabPresses=await tabTo(button);
    const measured=await sample(button),status=measured.contrast>=4.5&&measured.opacity==='1'&&!measured.disabled&&(state!=='hover'||measured.hover)&&(state!=='focus'||measured.focusVisible)?'PASS':'FAIL';
    const item={theme,action,state,status,tabPresses,...measured};report.samples.push(item);await screenshot(theme+'-'+action+'-'+state);save();console.log(JSON.stringify(item));
   }
  }
 }
 report.deviceRequests=await page.evaluate(()=>window.__contrastProbeGUM);assert.equal(report.deviceRequests,0);
}catch(error){report.error=clean(error.message);if(page)await screenshot('probe-error').catch(()=>{});save();}
finally{
 if(session?.sessionToken)await fetch(broker+'/v2/rooms/'+session.roomID+'/end',{method:'POST',headers:{Authorization:'Bearer '+session.sessionToken,'Content-Type':'application/json'},body:'{}'}).catch(()=>{});
 await context?.close().catch(()=>{});await browser?.close().catch(()=>{});
 report.buildUnchanged=fs.readFileSync(path.join(root,'apps/meetings/.next/BUILD_ID'),'utf8').trim()===report.buildID&&compiledSHA===hash(fs.readFileSync(path.join(root,'apps/meetings/.next/server/app/page.js')));
 report.finishedAt=new Date().toISOString();report.status=!report.error&&report.samples.length===12&&report.samples.every(item=>item.status==='PASS')&&report.pageErrors.length===0&&report.buildUnchanged?'PASS':'FAIL';save();
 console.log(JSON.stringify({status:report.status,samples:report.samples.length,pageErrors:report.pageErrors.length,buildUnchanged:report.buildUnchanged,report:path.relative(root,path.join(out,'result.json'))}));
}
process.exitCode=report.status==='PASS'?0:1;
