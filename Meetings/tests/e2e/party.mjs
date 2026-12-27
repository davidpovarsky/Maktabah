// Several people with cameras in one room, watched for a while. Break something meanwhile and see that everybody returns.
// Usage: node tests/e2e/party.mjs <file with an unused one-time host code> <origin> <people> <seconds>
// One computer encodes every camera here, so this checks behaviour. It does not measure how many people a server holds.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin,people,seconds]=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--no-proxy-server',...(process.env.CHROMIUM_FLAGS?.split('|')??[])]});
const started=Date.now();
const say=text=>console.log(String(Math.round((Date.now()-started)/1000)).padStart(4)+'s '+text);
const open=async name=>{
  const context=await browser.newContext({locale:'he-IL',viewport:{width:1280,height:800},permissions:['camera','microphone']});
  await context.addInitScript(()=>{
    const Original=RTCPeerConnection;window.peers=[];
    window.RTCPeerConnection=class extends Original{constructor(...args){super(...args);window.peers.push(this);}};
  });
  const page=await context.newPage();page.setDefaultTimeout(30000);
  page.on('response',answer=>{if(answer.status()>=429)say(name+' got '+answer.status()+' '+new URL(answer.url()).pathname);});
  return page;
};
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  for(let step=0;step<2;step++){await page.locator('button.primary-button').first().click();await page.waitForTimeout(1800);}
  await page.locator('.external-display-link-wrapper iframe').waitFor();
};
// How many cameras delivered new pictures since the last look.
const moving=page=>page.evaluate(async()=>{
  const before=window.pictures??{};window.pictures={};let count=0;
  for(const [index,peer] of window.peers.entries()){
    if(peer.connectionState==='closed')continue;
    for(const item of (await peer.getStats()).values())if(item.type==='inbound-rtp' && item.kind==='video'){
      const key=index+item.id;window.pictures[key]=item.framesDecoded??0;
      if(window.pictures[key]>(before[key]??0))count++;
    }
  }
  return count;
});
const pages=[];
try{
  const host=await open('host');pages.push(host);
  await host.goto(origin);
  await host.getByRole('button',{name:'פתיחת חדר'}).click();
  await host.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('Host');
  await host.locator('.check-row input').uncheck();
  await host.locator('button[type=submit]').click();
  await enter(host);say('host is in');
  const tools=host.frameLocator('.external-display-link-wrapper iframe');
  let used;
  for(let index=1;index<Number(people);index++){
    const link=tools.locator('.invite-strip input');
    if(!await link.isVisible())await tools.getByTestId('room-invite').click();
    let address;
    do{await host.waitForTimeout(200);address=await link.inputValue().catch(()=>used);}while(address===used);
    used=address;
    const guest=await open('guest '+index);pages.push(guest);
    await guest.goto(address);
    await guest.locator('input[name=displayName]').fill('Guest '+index);
    await guest.locator('button[type=submit]').click();
    await enter(guest);say('guest '+index+' is in');
  }
  const end=Date.now()+Number(seconds)*1000;let seen;
  do{
    await host.waitForTimeout(5000);
    seen=await Promise.all(pages.map(moving));say('cameras each person sees: '+seen.join(' '));
  }while(Date.now()<end);
  assert.ok(seen.every(count=>count>=Number(people)-1),'everybody sees everybody at the end');
  console.log('party of '+people+': PASS');
}catch(error){
  for(const [index,page] of pages.entries())await page.screenshot({path:(process.env.SHOTS??'/tmp')+'/party-'+index+'.png'}).catch(()=>{});
  throw error;
}finally{await browser.close();}
