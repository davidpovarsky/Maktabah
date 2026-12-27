// Invite and admit through the real room. Needs the private stack from deploy/pnm/README.md.
// Usage: node tests/e2e/room-invite-ui.mjs <file with an unused one-time host code> [origin]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin='https://localhost:18496']=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--allow-loopback-in-peer-connection']});
const open=async viewport=>{
  const context=await browser.newContext({ignoreHTTPSErrors:true,locale:'he-IL',viewport,permissions:['camera','microphone']});
  const page=await context.newPage();page.setDefaultTimeout(15000);return page;
};
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  for(let step=0;step<2;step++){await page.locator('button.primary-button').first().click();await page.waitForTimeout(1800);}
};
const study=async page=>{
  await page.locator('.external-display-link-wrapper iframe').waitFor();
  return page.frameLocator('.external-display-link-wrapper iframe');
};
try{
  const host=await open({width:1440,height:900});
  await host.goto(origin);
  const header=await host.locator('.site-header').boundingBox();
  assert.ok(header.y<5,'the entry page header stays at the top');
  await host.getByRole('button',{name:'פתיחת חדר'}).click();
  assert.equal(await host.locator('.check-row input').isChecked(),true,'approval is on by default');
  await host.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('Host');
  await host.locator('button[type=submit]').click();
  await enter(host);
  const tools=await study(host);
  await tools.getByTestId('room-invite').click();
  const link=await tools.locator('.invite-strip input').inputValue();

  const guest=await open({width:390,height:844});
  await guest.goto(link);
  await guest.locator('input[name=displayName]').fill('Guest');
  await guest.locator('button[type=submit]').click();
  await tools.getByTestId('admit').click();
  await enter(guest);
  const guestTools=await study(guest);
  await guestTools.locator('.study-status').waitFor();
  assert.equal(await tools.getByTestId('admit').count(),0,'nobody is waiting any more');
  assert.equal(await tools.locator('.invite-strip').count(),0,'a used link is no longer shown');
  assert.equal(await guestTools.getByTestId('room-invite').count(),0,'guests cannot invite');

  const second=await open({width:900,height:700});
  await second.goto(link);
  await second.locator('input[name=displayName]').fill('Second');
  const answer=second.waitForResponse(response=>response.url().includes('/redeem'));
  await second.locator('button[type=submit]').click();
  assert.equal((await answer).status(),403,'a used link is refused');
  console.log('room invite and admit: PASS');
}finally{await browser.close();}
