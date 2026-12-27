// Invite and admit through the real room. Needs the private stack from deploy/pnm/README.md.
// Usage: node tests/e2e/room-invite-ui.mjs <file with an unused one-time host code> [origin]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin='https://localhost:18496']=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--allow-loopback-in-peer-connection',...(process.env.CHROMIUM_FLAGS??'').split('|').filter(Boolean)]});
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
  await host.getByTestId('new-meeting').click();
  assert.equal(await host.locator('.check-row input').isChecked(),true,'approval is on by default');
  await host.locator('input[name=hostCode]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('Host');
  await host.locator('button[type=submit]').click();
  await enter(host);
  const tools=await study(host);
  const link=await tools.locator('.invite-strip input').inputValue();

  const guest=await open({width:390,height:844});
  await guest.goto(link);
  await guest.locator('input[name=displayName]').fill('Guest');
  await guest.locator('button[type=submit]').click();
  await tools.getByTestId('admit').click();
  await enter(guest);
  const guestTools=await study(guest);
  await guestTools.locator('.study-status').waitFor();
  await tools.getByTestId('admit').waitFor({state:'detached'});
  assert.equal(await guestTools.getByTestId('room-invite').count(),0,'guests cannot invite');

  const second=await open({width:900,height:700});
  await second.goto(link);
  await second.locator('input[name=displayName]').fill('Second');
  await second.locator('button[type=submit]').click();
  await tools.getByTestId('admit').click();
  await second.waitForURL('**/pnm/');

  // The host can replace the code. The old one stops working for whoever is not inside yet.
  if(!await tools.locator('.invite-strip input').isVisible())await tools.getByTestId('room-invite').click();
  await tools.getByRole('button',{name:'החלפת קוד'}).click();
  await tools.getByText('יפסיקו לעבוד').waitFor();
  await tools.getByRole('button',{name:'החלפת קוד'}).click();
  let fresh=link;
  for(let i=0;i<50&&fresh===link;i++){await host.waitForTimeout(100);fresh=await tools.locator('.invite-strip input').inputValue();}
  assert.notEqual(fresh,link);
  const late=await open({width:900,height:700});
  await late.goto(link);
  await late.locator('input[name=displayName]').fill('Late');
  await late.locator('button[type=submit]').click();
  await late.getByText('לא נמצאה פגישה פתוחה').waitFor();
  console.log('room invite and admit: PASS');
}finally{await browser.close();}
