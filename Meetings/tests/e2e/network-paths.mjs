// Two people with cameras, and which network path their video really takes.
// Usage: node tests/e2e/network-paths.mjs <file with an unused one-time host code> <origin> <direct|tcp|relay>
// "tcp" and "relay" need a firewall that blocks UDP, and for "relay" TCP 7881 too. See deploy/site/README.md.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chromium} from '@playwright/test';
const [,,ticket,origin,expected]=process.argv;
// Without UDP the browser takes whichever answers first, so TURN is a correct answer too.
const accepted=expected==='tcp'?['tcp','relay']:[expected];
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--no-proxy-server',...(process.env.CHROMIUM_FLAGS?.split('|')??[])]});
const open=async()=>{
  const context=await browser.newContext({locale:'he-IL',viewport:{width:1280,height:800},permissions:['camera','microphone']});
  await context.addInitScript(()=>{
    const Original=RTCPeerConnection;window.peers=[];
    window.RTCPeerConnection=class extends Original{constructor(...args){super(...args);window.peers.push(this);}};
  });
  const page=await context.newPage();page.setDefaultTimeout(30000);return page;
};
const enter=async page=>{
  await page.waitForURL('**/pnm/');
  for(let step=0;step<2;step++){await page.locator('button.primary-button').first().click();await page.waitForTimeout(1800);}
  await page.locator('.external-display-link-wrapper iframe').waitFor();
};
const paths=page=>page.evaluate(async()=>{
  const out={paths:[],received:0,servers:[]};
  for(const peer of window.peers){
    out.servers.push(...(peer.getConfiguration().iceServers??[]).flatMap(server=>server.urls));
    const stats=new Map([...(await peer.getStats())]);
    for(const item of stats.values()){
      if(item.type==='inbound-rtp' && item.kind==='video')out.received+=item.framesDecoded??0;
      if(item.type==='transport' && item.selectedCandidatePairId){
        const local=stats.get(stats.get(item.selectedCandidatePairId).localCandidateId);
        // Behind our relay Chrome may report the candidate as peer reflexive; relayProtocol tells the truth.
        out.paths.push(local.relayProtocol?'relay':local.protocol==='tcp'?'tcp':'direct');
      }
    }
  }
  return out;
});
try{
  const host=await open();
  await host.goto(origin);
  await host.getByRole('button',{name:'פתיחת חדר'}).click();
  await host.locator('input[name=invitation]').fill(readFileSync(ticket,'utf8').trim());
  await host.locator('input[name=displayName]').fill('Host');
  await host.locator('.check-row input').uncheck();
  await host.locator('button[type=submit]').click();
  await enter(host);
  const tools=host.frameLocator('.external-display-link-wrapper iframe');
  await tools.getByTestId('room-invite').click();
  const guest=await open();
  await guest.goto(await tools.locator('.invite-strip input').inputValue());
  await guest.locator('input[name=displayName]').fill('Guest');
  await guest.locator('button[type=submit]').click();
  await enter(guest);
  let seen;
  for(let attempt=0;attempt<30;attempt++){
    seen=[await paths(host),await paths(guest)];
    if(seen.every(side=>side.received>30))break;
    await host.waitForTimeout(1000);
  }
  console.log(JSON.stringify(seen));
  for(const side of seen){
    assert.ok(side.received>30,'video arrives');
    assert.ok(side.paths.length && side.paths.every(path=>accepted.includes(path)),'path is '+accepted.join(' or '));
    assert.ok(side.servers.length && side.servers.every(url=>url.includes(new URL(origin).hostname.replace(/^[^.]+/,'')) || /^turns?:\d+(\.\d+){3}:/.test(url)),'only our own servers are asked');
  }
  console.log('network path '+expected+': PASS');
}finally{await browser.close();}
