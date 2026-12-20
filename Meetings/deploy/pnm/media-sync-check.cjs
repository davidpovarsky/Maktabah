// Run from the private fixture working directory with its QA host file, expected index SHA-256, locale and a separate admitted publisher session file.
// Auth, chat, NATS, LiveKit and study must use the live isolated stack.
const { createHash } = require('node:crypto');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { chromium } = require('playwright');
const origin = 'https://localhost:18496';
assert(Object.keys(require('node:os').networkInterfaces()).every(k => ['lo', 'qapnm0'].includes(k)), 'Expected isolated QA namespace');
const host = JSON.parse(readFileSync(process.argv[2]));
const expected = process.argv[3];
const lang = process.argv[4] || 'en';
const run = Date.now();
(async () => {
  const browser = await chromium.launch({ args: ['--use-fake-device-for-media-stream', '--disable-dev-shm-usage', '--allow-loopback-in-peer-connection'] });
  let publisher;
  try {
    console.log(run, browser.version(), lang);
    const ctx = await browser.newContext({ ignoreHTTPSErrors: true, permissions: [], locale: lang === 'en' ? 'en-US' : 'he-IL' });
    const p = await ctx.newPage();
    const errors = [];
    p.on('pageerror', error => { errors.push(error.name); console.log('page error', error.name); });
    p.on('response', r => { if(r.status() >= 400) console.log('HTTP',r.status(),new URL(r.url()).pathname.split('/').pop()); });
    p.on('requestfailed', r => console.log('failed request',new URL(r.url()).pathname.split('/').pop(),r.failure()?.errorText));
    p.on('websocket', w => console.log('ws', new URL(w.url()).pathname));
    p.setDefaultTimeout(25000);
    const room = origin + '/api/meetings/v2/rooms/' + encodeURIComponent(host.roomID);
    const auth = await p.request.post(room + '/pnm', { data: {}, headers: { Origin: origin, Authorization: 'Bearer ' + host.sessionToken } });
    assert.equal(auth.status(), 200);
    await p.addInitScript(({ session, lang }) => {
      localStorage.setItem('itorah.locale', lang);
      sessionStorage.setItem('itorah.meeting', JSON.stringify({ ...session, token: null, inviteCode: null }));
      window.pc = [];
      window.RTCPeerConnection = class extends RTCPeerConnection {
        constructor(...args) { super(...args); window.pc.push(this); }
      };
    }, { session: host, lang });
    const page = await p.goto(origin + '/pnm/', { waitUntil: 'domcontentloaded' });
    assert.equal(createHash('sha256').update(await page.body()).digest('hex'), expected);
    const enable = p.locator('button.primary-button').first();
    await enable.waitFor();
    const states = await p.evaluate(() => Promise.all(['camera', 'microphone'].map(async name => (await navigator.permissions.query({ name })).state)));
    assert.deepEqual(states, ['denied', 'denied']);
    await enable.click();
    const toast = p.locator('.Toastify__toast--error').first();
    await toast.waitFor({ timeout: 8000 });
    const result = await toast.innerText();
    console.log('toast', result);
    assert.match(result, lang === 'en' ? /Camera or microphone permission denied/ : /אין הרשאה למצלמה או למיקרופון/);
    await p.screenshot({ path: run + '-denied.png' });
    const peer = JSON.parse(readFileSync(process.argv[5]));
    assert.equal(peer.roomID, host.roomID);
    assert.notEqual(peer.identity, host.identity);
    publisher = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--disable-dev-shm-usage', '--allow-loopback-in-peer-connection'] });
    const pub = await publisher.newContext({ ignoreHTTPSErrors: true, permissions: ['camera','microphone'] });
    const pubPage = await pub.newPage();
    const join = await pubPage.request.post(room + '/pnm', { data: {}, headers: { Origin: origin, Authorization: 'Bearer ' + peer.sessionToken } });
    assert.equal(join.status(), 200);
    await pubPage.addInitScript(session => sessionStorage.setItem('itorah.meeting', JSON.stringify({ ...session, token: null, inviteCode: null })), peer);
    await pubPage.goto(origin + '/pnm/', { waitUntil: 'domcontentloaded' });
    const joinBtn = pubPage.locator('button.primary-button').first();
    await joinBtn.click();
    await pubPage.locator('#listenOnlyJoin').waitFor({ state: 'hidden' });
    console.log('publisher ready');
    await pubPage.waitForTimeout(1600);
    await joinBtn.click();
    await p.locator('button.secondary-button').first().click();
    const sync = pubPage.locator('button[aria-label*="Sync chat"], button[aria-label*="סנכרון צ"]');
    await pubPage.waitForTimeout(5500);
    console.log('listener peer states', await p.evaluate(() => window.pc.map(c => [c.connectionState,c.iceGatheringState])));
    if (!await sync.isVisible()) {

      await pubPage.getByRole('button',{ name: /הצג צ'אט|Show Chat/ }).first().click({ timeout:10000 });
      console.log('chat open');
    }
    await sync.waitFor();
    const delta = r => r.url().startsWith(room + '/chat?') && r.url().includes('afterRevision=') && r.status() === 200;
    await pubPage.waitForResponse(delta);
    const start = Date.now();
    const [response] = await Promise.all([pubPage.waitForResponse(delta, { timeout: 1500 }), sync.click()]);
    console.log('manual refresh', response.status(), Date.now() - start, 'ms');
    console.log('listener peer states', await p.evaluate(() => window.pc.map(c => [c.connectionState,c.iceGatheringState])));
    await p.waitForFunction(() => window.pc.some(c => c.connectionState === 'connected'), null, { timeout: 45000 });
    const tracks = await p.evaluate(() => window.pc.flatMap(c => c.getSenders().filter(s => s.track).map(s => s.track.kind)));
    assert.deepEqual(tracks, []);
    console.log('listener connected without local tracks');
    assert.deepEqual(errors, []);
    console.log('PASS');
  } finally {
    await publisher?.close();
    await browser.close();
  }
})().catch(error => { console.error('FAIL', error.name, error.message.split('\n')[0].slice(0, 100)); process.exitCode = 1; });
