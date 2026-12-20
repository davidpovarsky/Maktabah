import {expect,test,type BrowserContext,type Page} from '@playwright/test';
import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import {writeFileSync} from 'node:fs';

type Member={roomID:string;identity:string;sessionToken:string};
const origin='http://127.0.0.1:4317';

test('five isolated board sessions, late join, reconnect and revision latency',async({browser},info)=>{
  test.setTimeout(540000);
  const server=spawn(process.platform==='win32'?'py':'python3',
    [...(process.platform==='win32'?['-3']:[]),'-u',process.env.BOARD_FIXTURE??'tests/server/board_browser_fixture.py'],
    {stdio:['ignore','pipe','inherit']});
  const contexts:BrowserContext[]=[];
  const pages:Page[]=[];
  const bytes=Array.from({length:5},()=>({requests:0,upload:0,download:0}));
  let boardID='';
  try{
    const first=await createInterface({input:server.stdout})[Symbol.asyncIterator]().next();
    if(first.done)throw Error('Fixture startup failed');
    const {host,presenter,guest,additionalGuests}=JSON.parse(first.value);
    const members:Member[]=[host,presenter,guest,...additionalGuests];
    expect(new Set(members.map(m=>m.identity)).size).toBe(5);
    expect(new Set(members.map(m=>m.sessionToken)).size).toBe(5);
    expect(members.every(m=>m.roomID===host.roomID)).toBe(true);
    async function join(i:number,revision:number){
      const user=members[i];
      const context=await browser.newContext();
      contexts.push(context);
      const page=await context.newPage();
      pages[i]=page;
      await page.addInitScript(()=>performance.setResourceTimingBufferSize(4096));
      await page.route(origin+'/api/meetings/v2/**',route=>route.continue({
        headers:{...route.request().headers(),authorization:'Bearer '+user.sessionToken}
      }));
      page.on('response',response=>{
        const url=new URL(response.url());
        if(url.origin!==origin||!url.pathname.includes('/boards'))return;
        if(url.pathname.endsWith('/share'))boardID=url.pathname.split('/').at(-2)!;
        bytes[i].upload+=response.request().postDataBuffer()?.length??0;
      });
      const params=new URLSearchParams({room:user.roomID,identity:user.identity,...i?{guest:'1'}:{}});
      await page.goto(origin+'/board-proof?'+params,{timeout:160000});
      await page.getByRole('button',{name:i?'לוח 1':'יצירה ושיתוף לוח חדש',exact:true}).click({timeout:60000});
      await expect(page.getByTestId('board-revision')).toHaveText(String(revision),{timeout:45000});
      await expect(page.locator('canvas.interactive')).toBeVisible({timeout:120000});
      if(i>=2){
        await expect(page.getByText('לצפייה')).toBeVisible();
        await expect(page.getByTestId('toolbar-rectangle')).toBeHidden();
      }else await expect(page.getByTestId('toolbar-rectangle')).toBeVisible({timeout:30000});
      console.log('joined',i,'revision',revision);
    }
    async function draw(actor:number,n:number,recipients:number[]){
      const p=pages[actor];
      await p.bringToFront();
      await p.getByTestId(actor?'toolbar-ellipse':'toolbar-rectangle').locator('..').click({timeout:20000});
      const x=310+((n-1)%5)*145,y=n<=5?245:410;
      await p.mouse.move(x,y);
      await p.mouse.down();
      await p.mouse.move(x+88,y+68,{steps:5});
      const start=Date.now();
      await p.mouse.up();
      const results=await Promise.all(recipients.map(async i=>{
        const at=await pages[i].evaluate(target=>new Promise<number>((resolve,reject)=>{
          const el=document.querySelector('[data-testid="board-revision"]')!;
          const timeout=setTimeout(()=>{observer.disconnect();reject(Error('Revision timeout '+target));},45000);
          const observer=new MutationObserver(check);
          function check(){
            if(el.textContent===String(target)){
              clearTimeout(timeout);observer.disconnect();resolve(Date.now());
            }
          }
          observer.observe(el,{subtree:true,childList:true,characterData:true});
          check();
        }),n);
        return {revision:n,actor,receiver:i,ms:at-start};
      }));
      console.log('revision',n,'latencies',results.map(x=>x.ms));
      return results.filter(r=>r.receiver!==actor);
    }
    await join(0,0);
    await draw(0,1,[0]);
    for(let i=1;i<5;i++)await join(i,1);
    expect(boardID).toMatch(/^[a-f0-9-]+$/);
    const path='/api/meetings/v2/rooms/'+host.roomID+'/boards/'+boardID;
    const denied=await pages[2].evaluate(async ({path,boardID})=>(await fetch(path+'/operations',{
      method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({boardID,expectedRevision:1,operationID:crypto.randomUUID(),remove:['denied'],upsert:[]})
    })).status,{path,boardID});
    expect(denied).toBe(403);
    const samples=[];
    for(let n=2;n<=6;n++)samples.push(...await draw(n%2===0?1:0,n,[0,1,2,3,4]));
    await pages[4].context().setOffline(true);
    await expect(pages[4].getByRole('alert').filter({hasText:'אין חיבור ללוח'})).toBeVisible({timeout:15000});
    await draw(0,7,[0,1,2,3]);
    await expect(pages[4].getByTestId('board-revision')).toHaveText('6');
    const reconnectStart=Date.now();
    await pages[4].context().setOffline(false);
    await expect(pages[4].getByTestId('board-revision')).toHaveText('7',{timeout:30000});
    const reconnectMs=Date.now()-reconnectStart;
    samples.push(...await draw(1,8,[0,1,2,3,4]));
    const authors=await pages[0].evaluate(async path=>(await (await fetch(path+'/operations?after=0')).json())
      .changes.map((c:{authorID:string})=>c.authorID),path);
    expect(authors).toEqual([0,1,0,1,0,1,0,1].map(i=>members[i].identity));
    await pages[4].bringToFront();
    await pages[4].screenshot({path:info.outputPath('reconnected.png')});
    await Promise.all(pages.map(async (page,i)=>{
      const sizes=await page.evaluate(()=>performance.getEntriesByType('resource')
        .filter(e=>new URL(e.name).pathname.includes('/boards'))
        .map(e=>(e as PerformanceResourceTiming).encodedBodySize));
      bytes[i].requests=sizes.length;
      bytes[i].download=sizes.reduce((a,b)=>a+b,0);
    }));
    const sorted=samples.map(s=>s.ms).sort((a,b)=>a-b);
    const percentile=(fraction:number)=>sorted[Math.ceil(fraction*sorted.length)-1];
    const summary={clients:5,editors:2,viewers:3,guestPost:denied,reconnectMs,
      measurement:'mouse up to remote revision DOM in ms; nearest rank; excludes late join and offline edit',
      p50:percentile(.5),p95:percentile(.95),sampleCount:sorted.length,
      traffic:'HTTP request body and Resource Timing encoded response body bytes for board calls including initial load and polls, excluding headers',
      bytes,upload:bytes.reduce((s,b)=>s+b.upload,0),download:bytes.reduce((s,b)=>s+b.download,0)};
    console.log(JSON.stringify(summary));
    writeFileSync(info.outputPath('measurements.json'),JSON.stringify({...summary,samples},null,2));
    expect(sorted).toHaveLength(24);
    expect(summary.download).toBeGreaterThan(0);
  }finally{
    server.kill();
    await Promise.allSettled(contexts.map(context=>context.close()));
  }
});
