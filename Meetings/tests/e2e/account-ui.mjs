// Sign in, open a first room with a host code and a second one without it. Needs the private stack from
// deploy/pnm/README.md, with "accounts" pointing at fake-account-server.py and hosting "invited".
// Usage: node tests/e2e/account-ui.mjs <file with an unused one-time host code> [origin] [screenshot folder]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin='https://localhost:18496',shots]=process.argv;
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream']});
try{
  const context=await browser.newContext({ignoreHTTPSErrors:true,locale:'he-IL',viewport:{width:1280,height:800},deviceScaleFactor:shots?2:1});
  const page=await context.newPage();page.setDefaultTimeout(15000);
  const shot=name=>shots?page.screenshot({path:`${shots}/${name}.png`}):undefined;
  const host=()=>page.getByRole('button',{name:'פתיחת חדר'}).click();
  await page.goto(origin);
  await page.locator('input[name=invitation]').waitFor();
  assert.equal(await page.getByText('כניסה עם חשבון iTorah').count(),0,'a guest is not asked for an account');
  await host();
  const signIn=page.getByRole('link',{name:'כניסה עם חשבון iTorah'});
  await signIn.waitFor();
  assert.equal(await page.locator('input[name=invitation]').count(),0,'no form before sign-in');
  await shot('1-sign-in');
  await signIn.click();
  await page.getByText('מחוברים עם חשבון iTorah').waitFor();
  assert.equal(new URL(page.url()).hash,'','the address is clean after sign-in');
  assert.equal(await page.evaluate(()=>document.cookie),'','scripts cannot read the account cookie');
  await page.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await shot('2-first-room');
  await page.locator('input[name=displayName]').fill('דנה');
  await page.locator('button[type=submit]').click();
  await page.waitForURL('**/pnm/');

  await page.goto(origin);await host();
  await page.getByText('מחוברים עם חשבון iTorah').waitFor();
  assert.equal(await page.locator('input[name=invitation]').count(),0,'the host code is asked for only once');
  await shot('3-next-room');
  await page.locator('input[name=displayName]').fill('דנה');
  await page.locator('button[type=submit]').click();
  await page.waitForURL('**/pnm/');

  await page.goto(origin);await host();
  await page.getByRole('button',{name:'יציאה מהחשבון'}).click();
  await signIn.waitFor();
  await page.goto(origin+'/#signin=failed');await page.reload();
  await page.getByRole('alert').getByText('הכניסה לא הושלמה').waitFor();
  console.log('account sign-in: PASS');
}finally{await browser.close();}
