import {chromium,expect} from '@playwright/test';
import {writeFile} from 'node:fs/promises';
const out='docs/evidence/ui/after-final315923-label';
const browser=await chromium.launch({headless:true});
const observations=[];
try{for(const theme of ['light','dark']){
 const context=await browser.newContext({viewport:{width:390,height:844},reducedMotion:'reduce'});
 await context.addInitScript(t=>{localStorage.setItem('itorah.locale','en');localStorage.setItem('itorah.theme',t);},theme);
 const page=await context.newPage(),requests=[];
 await page.route('**/api/meetings/**',r=>{requests.push(new URL(r.request().url()).pathname);return r.abort();});
 await page.goto('http://127.0.0.1:4317/',{waitUntil:'networkidle'});
 await page.getByLabel('Invitation link or code',{exact:true}).fill('layout-only-unredeemed');
 await page.getByLabel('Your name',{exact:true}).fill('Layout acceptance');
 await page.getByRole('button',{name:'Check devices and continue',exact:true}).click();
 await expect(page.getByRole('heading',{name:'Before you join',exact:true})).toBeVisible();
 await expect(page.locator('.prejoin-visible-label')).toBeVisible();
 const b=page.getByRole('button',{name:'Enter session',exact:true});
 async function take(state){
  await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
  const data=await b.evaluate(e=>{let s=getComputedStyle(e),rules=[];
   for(const sheet of document.styleSheets){try{for(const rule of sheet.cssRules){if(rule.selectorText&&rule.selectorText.includes('lk-button')&&e.matches(rule.selectorText))rules.push(rule.cssText);}}catch{}}
   const r=e.getBoundingClientRect();
   return {hover:e.matches(':hover'),focus:e===document.activeElement,disabled:e.disabled,color:s.color,background:s.backgroundColor,outline:s.outline,rect:{x:r.x,y:r.y,width:r.width,height:r.height},rules};
  });
  const shot='hover-probe-'+theme+'-'+state+'.png';await page.screenshot({path:out+'/'+shot,fullPage:true});
  observations.push({theme,state,...data,screenshot:shot});
 }
 await take('after-navigation');
 await page.mouse.move(0,0);await take('pointer-away');
 await b.hover();await take('explicit-hover');
 await page.mouse.move(0,0);await b.focus();await take('keyboard-focus');
 if(requests.length)throw new Error('Unexpected API');
 await context.close();
}
await writeFile(out+'/hover-probe.json',JSON.stringify({buildID:'pIDvknSfB4Dqyxif8-msH',observations},null,2)+'\n');
console.log(JSON.stringify(observations.map(({rules,...o})=>o)));
}finally{await browser.close();}
