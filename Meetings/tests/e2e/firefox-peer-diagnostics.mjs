import {createRequire} from 'node:module';
import {createServer} from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import {installRTCStatsMetadata} from './rtc-stats-metadata.mjs';
const {firefox}=createRequire(process.env.MEETINGS_PLAYWRIGHT_PACKAGE)('@playwright/test');
const output=process.argv[2];
const report={kind:'firefox-peer-diagnostics',startedAt:new Date().toISOString(),liveKitRoomCreated:false,brokerUsed:false,roomCapUnchanged:true,mediaRequested:false,publicInternet:false,productAcceptance:false,iceServers:[]};
const server=createServer((_request,response)=>{response.setHeader('Content-Type','text/html');response.end('<!doctype html><meta charset="utf-8"><title>Local RTC diagnostic</title>');});
let browser;
try{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 browser=await firefox.launch({headless:true});report.browser=browser.version();
 const context=await browser.newContext();await context.addInitScript(installRTCStatsMetadata);
 const page=await context.newPage();await page.goto('http://127.0.0.1:'+server.address().port);
 report.result=await page.evaluate(async()=>{
  const first=new RTCPeerConnection({iceServers:[]}),second=new RTCPeerConnection({iceServers:[]});
  const errors=[],data=first.createDataChannel('fixture');
  const transfer=(from,to)=>from.addEventListener('icecandidate',event=>{
   if(event.candidate)void to.addIceCandidate(event.candidate).catch(()=>errors.push('candidate-not-accepted'));
  });
  transfer(first,second);transfer(second,first);
  let received=false,opened=false,timeout=false;
  const complete=new Promise(resolve=>{
   const timer=setTimeout(()=>{timeout=true;resolve();},12000);
   second.addEventListener('datachannel',event=>{event.channel.addEventListener('message',message=>{if(message.data==='fixture'){received=true;clearTimeout(timer);resolve();}});});
   data.addEventListener('open',()=>{opened=true;data.send('fixture');});
  });
  try{
   await first.setLocalDescription(await first.createOffer());
   await second.setRemoteDescription(first.localDescription);
   await second.setLocalDescription(await second.createAnswer());
   await first.setRemoteDescription(second.localDescription);
   await complete;
   const metadata=await window.__studyRTCStatsMetadata();
   return {opened,received,timeout,candidateErrors:errors.length,metadata};
  }finally{data.close();first.close();second.close();}
 });
 report.status=report.result.received?'PASS':'FAIL';
} catch(error){report.status='FAIL';report.errorName=error?.name??'Error';}
finally{
 if(browser){await browser.close();report.browserClosed=true;}
 await new Promise(resolve=>server.close(resolve));
 report.finishedAt=new Date().toISOString();
 fs.mkdirSync(path.dirname(output),{recursive:true});fs.writeFileSync(output,JSON.stringify(report,null,2)+'\n');
 console.log(JSON.stringify(report));
}
process.exitCode=report.status==='PASS'?0:1;
