// The whole way a meeting is opened: sign in once, one button, a code to say or send, and guests without an account.
// Needs the private stack with "accounts" pointing at fake-account-server.py and hosting "any".
// Usage: node tests/e2e/account-ui.mjs [origin] [screenshot folder]
import assert from 'node:assert/strict';
import {chromium} from '@playwright/test';
const [,,origin='https://localhost:18496',shots]=process.argv;
const flags=(process.env.CHROMIUM_FLAGS??'').split('|').filter(Boolean);
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--allow-loopback-in-peer-connection',...flags]});
const open=async viewport=>{
  const context=await browser.newContext({ignoreHTTPSErrors:true,locale:'he-IL',viewport,permissions:['camera','microphone','clipboard-read','clipboard-write'],deviceScaleFactor:shots?2:1});
  const page=await context.newPage();page.setDefaultTimeout(20000);return page;
};
const shot=(page,name)=>shots?page.screenshot({path:`${shots}/${name}.png`}):undefined;
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  // Whoever has chosen their devices before is asked for less.
  const study=page.locator('.external-display-link-wrapper iframe'),next=page.locator('button.primary-button').first();
  for(let step=0;step<20&&!await study.isVisible();step++){if(await next.isVisible())await next.click().catch(()=>{});await page.waitForTimeout(1500);}
  await study.waitFor();
  return page.frameLocator('.external-display-link-wrapper iframe');
};
const session=page=>page.evaluate(()=>JSON.parse(sessionStorage.getItem('itorah.meeting')));
try{
  const host=await open({width:1280,height:800});
  await host.goto(origin);
  await host.getByText('נכנסים פעם אחת עם חשבון iTorah').waitFor();
  await shot(host,'1-home');
  // The account server sends the person back, and the meeting they asked for goes on by itself.
  await host.getByTestId('new-meeting').click();
  await host.getByRole('heading',{name:'פגישה חדשה'}).waitFor();
  assert.equal(new URL(host.url()).hash,'','the address is clean after sign-in');
  assert.equal(await host.evaluate(()=>document.cookie),'','scripts cannot read the account cookie');
  assert.equal(await host.locator('input[name=hostCode]').count(),0,'no host code');
  assert.equal(await host.locator('.check-row input').isChecked(),true,'approval is on by default');
  await host.locator('input[name=displayName]').fill('דנה');
  await shot(host,'2-first-meeting');
  await host.locator('button[type=submit]').click();
  const tools=await enter(host);
  const link=await tools.locator('.invite-strip input').inputValue();
  const code=(await tools.locator('.invite-strip .meeting-code').innerText()).trim();
  assert.match(code,/^\d{3} \d{3} \d{3} \d{3}$/);
  assert.equal(link,origin+'/'+code.replaceAll(' ','-'));
  await host.waitForTimeout(1500);await shot(host,'3-code-in-room');

  // One guest types the code at the home page, another opens the link. Neither has an account.
  const typed=await open({width:1280,height:800});
  await typed.goto(origin);
  const field=typed.locator('input[name=invitation]');
  await field.fill('000 000 000 000');await typed.getByRole('button',{name:'הצטרפות'}).click();
  await typed.locator('input[name=displayName]').fill('אורי');
  await typed.getByRole('button',{name:'הצטרפות'}).click();
  await typed.getByText('לא נמצאה פגישה פתוחה').waitFor();
  await typed.getByRole('button',{name:'חזרה'}).click();
  await field.fill('12345');await typed.getByRole('button',{name:'הצטרפות'}).click();
  await typed.getByText('12 ספרות').waitFor();
  await field.fill(code);await shot(typed,'4-guest-types-code');
  await typed.getByRole('button',{name:'הצטרפות'}).click();
  await typed.getByText('ממתינים לאישור המארח').waitFor();
  await shot(typed,'5-guest-waits');
  await tools.getByTestId('admit').waitFor();await host.waitForTimeout(500);await shot(host,'6-host-admits');
  await tools.getByTestId('admit').click();
  await enter(typed);

  const phone=await open({width:390,height:844});
  await phone.goto(link);
  await phone.getByRole('heading',{name:'הצטרפות לפגישה'}).waitFor();
  assert.equal((await phone.locator('.meeting-code').innerText()).trim(),code);
  await phone.locator('input[name=displayName]').fill('נועה');
  await shot(phone,'7-link-on-phone');
  await phone.locator('button[type=submit]').click();
  await tools.getByTestId('admit').click();
  await enter(phone);

  // The owner closes the window and comes back through the same link, still as the host.
  const first=await session(host);
  await host.goto(link);
  await host.getByRole('button',{name:'הצטרפות'}).click();
  const back=await enter(host);
  const again=await session(host);
  assert.deepEqual([again.role,again.identity,again.roomID],['host',first.identity,first.roomID]);
  await back.getByTestId('room-invite').waitFor();

  // From the second time on, one press opens a meeting.
  await host.goto(origin);
  await host.getByText('נכנסים בשם').waitFor();
  await shot(host,'8-home-next-time');
  await host.getByTestId('new-meeting').click();
  await host.waitForURL('**/pnm/');
  assert.notEqual((await session(host)).roomID,first.roomID);

  // A link that claims a finished sign-in does not open a meeting by itself.
  const requests=[];host.on('request',request=>{if(request.method()==='POST'&&request.url().includes('/api/meetings/'))requests.push(request.url());});
  await host.goto(origin+'/#signin=done');await host.getByText('נכנסים בשם').waitFor();await host.waitForTimeout(500);
  assert.deepEqual(requests,[]);
  await host.getByRole('button',{name:'יציאה מהחשבון'}).click();
  await host.getByText('נכנסים פעם אחת עם חשבון iTorah').waitFor();
  await host.goto(origin+'/#signin=failed');await host.reload();
  await host.getByRole('alert').getByText('הכניסה לא הושלמה').waitFor();
  console.log('sign in, open, join by code and link: PASS');
}catch(error){
  for(const [i,context] of browser.contexts().entries())await context.pages()[0]?.screenshot({path:'/tmp/account-fail-'+i+'.png'});
  throw error;
}finally{await browser.close();}
