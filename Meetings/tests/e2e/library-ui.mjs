// The host picks a book from the library and the guest sees it. Needs the private stack from deploy/pnm/README.md and access to sefaria.org.
// Usage: node tests/e2e/library-ui.mjs <file with an unused one-time host code> [origin] [folder for screenshots]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin='https://localhost:18496',shots]=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--allow-loopback-in-peer-connection']});
const open=async viewport=>{
  const context=await browser.newContext({ignoreHTTPSErrors:true,locale:'he-IL',viewport,deviceScaleFactor:shots?2:1,permissions:['camera','microphone']});
  const page=await context.newPage();page.setDefaultTimeout(20000);return page;
};
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  for(let step=0;step<2;step++){await page.locator('button.primary-button').first().click();await page.waitForTimeout(1800);}
  await page.locator('.external-display-link-wrapper iframe').waitFor();
  return page.frameLocator('.external-display-link-wrapper iframe');
};
const shot=async(page,name)=>{if(shots)await page.screenshot({path:shots+'/'+name+'.png'});};
try{
  const host=await open({width:1440,height:900});
  await host.goto(origin);
  await host.getByRole('button',{name:'פתיחת חדר'}).click();
  await host.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('מרים');
  await host.locator('.check-row input').uncheck();
  await host.locator('button[type=submit]').click();
  const tools=await enter(host);
  await tools.getByTestId('room-invite').click();
  const link=await tools.locator('.invite-strip input').inputValue();
  const guest=await open({width:390,height:844});
  await guest.goto(link);
  await guest.locator('input[name=displayName]').fill('יעקב');
  await guest.locator('button[type=submit]').click();
  const guestTools=await enter(guest);

  await tools.getByTestId('library').click();
  await tools.getByRole('searchbox').fill('משנה ברכות');
  await tools.locator('.library-hits button').first().waitFor();
  await shot(host,'library-search');
  await tools.locator('.library-hits').getByRole('button',{name:'משנה ברכות',exact:true}).click();
  await tools.locator('.library-text').getByText('מאימתי קורין את שמע בערבית').waitFor();
  assert.match(await tools.locator('.library-edition').innerText(),/Public Domain/);
  await shot(host,'library-preview');
  assert.equal(await guestTools.locator('.source-text').count(),0,'looking at a book shows nothing to the room');
  await tools.getByRole('button',{name:'הבא'}).click();
  await tools.getByRole('heading',{name:'משנה ברכות ב'}).waitFor();
  await tools.getByTestId('library-open').click();
  await tools.locator('.source-text').waitFor();
  await tools.getByText('ב, א',{exact:true}).waitFor();
  await shot(host,'library-opened');
  await guestTools.locator('select option',{hasText:'משנה ברכות ב'}).waitFor({state:'attached'});
  await guestTools.getByRole('button',{name:'חזרה למציג'}).click();
  await guestTools.locator('.source-text').waitFor();
  await shot(guest,'library-guest-phone');
  console.log('library: PASS');
}catch(error){
  for(const [i,context] of browser.contexts().entries())await context.pages()[0]?.screenshot({path:'/tmp/lib-fail-'+i+'.png'});
  throw error;
}finally{await browser.close();}
