// A member chooses what their card shows; others click the tile. Needs the private stack from deploy/pnm/README.md.
// Usage: node tests/e2e/participant-card-ui.mjs <file with an unused one-time host code> [origin] [folder for screenshots]
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin='https://localhost:18496',shots]=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--allow-loopback-in-peer-connection']});
const open=async()=>{
  const context=await browser.newContext({ignoreHTTPSErrors:true,locale:'he-IL',viewport:{width:1440,height:900},deviceScaleFactor:shots?2:1,permissions:['camera','microphone']});
  const page=await context.newPage();page.setDefaultTimeout(15000);return page;
};
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  for(let step=0;step<2;step++){await page.locator('button.primary-button').first().click();await page.waitForTimeout(1800);}
  await page.locator('.external-display-link-wrapper iframe').waitFor();
  return page.frameLocator('.external-display-link-wrapper iframe');
};
const shot=async(page,name)=>{if(shots)await page.screenshot({path:shots+'/'+name+'.png'});};
const tile=(page,name)=>page.locator('.video-camera-item-inner').filter({hasText:name}).first();
try{
  const host=await open();
  await host.goto(origin);
  await host.getByRole('button',{name:'פתיחת חדר'}).click();
  await host.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('מרים');
  await host.locator('.check-row input').uncheck();
  await host.locator('button[type=submit]').click();
  const hostTools=await enter(host);
  await hostTools.getByTestId('room-invite').click();
  const link=await hostTools.locator('.invite-strip input').inputValue();
  const guest=await open();
  await guest.goto(link);
  await guest.locator('input[name=displayName]').fill('יעקב');
  await guest.locator('button[type=submit]').click();
  const guestTools=await enter(guest);

  const segments=[{locationID:'1:1',text:'מאימתי קורין את שמע בערבית'},{locationID:'1:2',text:'מאימתי קורין את שמע בשחרית'}];
  const contentHash=createHash('sha256').update(JSON.stringify(segments)).digest('hex');
  await host.evaluate(async body=>{
    const {roomID,sessionToken}=JSON.parse(sessionStorage.getItem('itorah.meeting'));
    const res=await fetch('/api/meetings/v2/rooms/'+roomID+'/shares',{method:'POST',headers:{Authorization:'Bearer '+sessionToken,'Content-Type':'application/json'},body:JSON.stringify(body)});
    if(!res.ok)throw Error(await res.text());
  },{clientID:crypto.randomUUID(),title:'משנה ברכות, פרק א',segments,rights:{canShare:true,canCopy:true,license:'Public Domain'},
    anchor:{contentEngineID:'e2e',bookID:'berakhot',editionID:'1',sourceVersion:'1',contentHash,locationID:'1:1',contentType:'text'}});
  await hostTools.locator('select option',{hasText:'משנה ברכות'}).waitFor({state:'attached'});
  await hostTools.locator('select').first().selectOption({label:'משנה ברכות, פרק א'});

  // Opening a source shows nothing to others by itself.
  const card=guest.locator('.itorah-card');
  await tile(guest,'מרים').click();
  await card.getByText('אין כאן מקורות').waitFor();
  await guest.keyboard.press('Escape');
  assert.equal(await card.count(),0);

  await hostTools.getByTestId('my-card').click();
  await hostTools.getByRole('checkbox',{name:'משנה ברכות, פרק א'}).check();
  await hostTools.getByTestId('card-link').fill('http://example.invalid');
  await hostTools.getByRole('button',{name:'הוספת קישור'}).click();
  await hostTools.getByText('כתובת https תקינה').waitFor();
  await hostTools.getByTestId('card-link').fill('https://example.invalid/article');
  await hostTools.getByLabel('שם הקישור').fill('מאמר על זמן קריאת שמע');
  await hostTools.getByRole('button',{name:'הוספת קישור'}).click();
  await host.waitForTimeout(1500);
  await shot(host,'my-card');

  await tile(guest,'מרים').click();
  await card.getByText('משנה ברכות, פרק א').waitFor();
  await shot(guest,'participant-card');
  const anchor=card.locator('a');
  assert.equal(await anchor.getAttribute('href'),'https://example.invalid/article');
  assert.equal(await anchor.getAttribute('rel'),'noopener noreferrer');
  assert.match(await card.innerText(),/example\.invalid/);
  await card.getByText('משנה ברכות, פרק א').click();
  await guestTools.locator('.reading-workspace').getByText('מאימתי קורין את שמע בערבית').first().waitFor();
  assert.equal(await card.count(),0,'the card closes once the source opens');
  await shot(guest,'opened-from-card');

  // Own tile shows the outside view, and leads to the choices.
  await tile(guest,'יעקב').click();
  await card.getByRole('button',{name:'לבחור מה להציג'}).click();
  await guestTools.locator('.my-card').waitFor();
  // The keyboard path from the study area opens the same card.
  await guestTools.locator('.my-card').getByRole('button',{name:'מרים'}).click();
  await card.getByText('משנה ברכות, פרק א').waitFor();
  // Hiding reaches a card that is already open.
  await hostTools.getByRole('checkbox',{name:'משנה ברכות, פרק א'}).uncheck();
  await card.getByText('משנה ברכות, פרק א').waitFor({state:'detached'});
  console.log('participant card: PASS');
}catch(error){
  for(const [i,context] of browser.contexts().entries())await context.pages()[0]?.screenshot({path:'/tmp/card-fail-'+i+'.png'});
  throw error;
}finally{await browser.close();}
