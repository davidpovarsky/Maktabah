import {test,expect,type Page} from '@playwright/test';
import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import {randomUUID} from 'node:crypto';
import {once} from 'node:events';
import type {BoardDocument} from '../../apps/meetings/components/board/board';

async function appleEdit(session:{roomID:string;sessionToken:string},boardID:string){
  const directory=process.env.BOARD_MAC_MODULE;
  if(!directory||!/^~\/[A-Za-z0-9_/-]+$/.test(directory))throw Error('Set BOARD_MAC_MODULE to the test module on scaleway-mac');
  const command='cd '+directory+' && .build/debug/BoardLiveTest';
  const child=spawn('ssh',['-T','-o','BatchMode=yes','-o','ExitOnForwardFailure=yes','-o','ConnectTimeout=20',
    '-R','127.0.0.1:54318:127.0.0.1:4318','scaleway-mac',command],
    {stdio:['pipe','ignore','ignore'],timeout:90000});
  const done=once(child,'close');
  child.stdin.on('error',()=>{ /* Non-zero helper exit is checked below. */ });
  child.stdin.end(JSON.stringify({roomID:session.roomID,boardID,sessionToken:session.sessionToken})+'\n');
  const [status]=await done;
  expect(status,'BoardLiveTest exit code').toBe(0);
}

test('room share, write and late join through Meetings broker',async({page,context},info)=>{
  test.setTimeout(360000);
  const origin='http://127.0.0.1:4317';
  const processHandle=spawn(process.platform==='win32'?'py':'python3',
    [...(process.platform==='win32'?['-3']:[]),'-u',process.env.BOARD_FIXTURE??'tests/server/board_browser_fixture.py'],
    {stdio:['ignore','pipe','inherit']});
  try {
    const line=await createInterface({input:processHandle.stdout})[Symbol.asyncIterator]().next();
    if(line.done)throw Error('Broker startup failed');
    const {host,guest,presenter}=JSON.parse(line.value);
    let snapshot:BoardDocument|undefined;
    page.on('response',async response=>{
      if(response.ok()&&response.request().method()==='GET'&&/\/boards\/[a-f0-9-]+$/.test(response.url())){
        const result=await response.json().catch(()=>null);
        if(result?.document&&result.document.revision>(snapshot?.revision??-1))snapshot=result.document;
      }
    });
    let race:'separate'|'same'|undefined;
    async function open(p:Page,user:typeof host,viewer:boolean){
      await p.route(origin+'/api/meetings/v2/**',async route=>{
        const request=route.request();
        const headers={...request.headers(),authorization:'Bearer '+user.sessionToken};
        if(!viewer&&race&&request.method()==='POST'&&request.url().endsWith('/operations')){
          // Force a deterministic race against another operation from this same
          // authenticated host. The real broker performs every CAS and journal read.
          const op=request.postDataJSON();
          const separate=race==='separate';
          race=undefined;
          const other={...op,operationID:randomUUID(),upsert:[{...op.upsert[0],
            id:separate?'other-shape':op.upsert[0].id,x:0.1}]};
          const response=await route.fetch({headers,postData:other});
          expect(response.status()).toBe(200);
        }
        await route.continue({headers});
      });
      const query=new URLSearchParams({room:user.roomID,identity:user.identity,...viewer?{guest:'1'}:{}});
      await p.goto(origin+'/board-proof?'+query,{timeout:90000});
    }
    await open(page,host,false);
    await page.getByRole('button',{name:'יצירה ושיתוף לוח חדש'}).click();
    await expect(page.getByTestId('board-revision')).toHaveText('0',{timeout:30000});
    await page.locator('[data-testid="toolbar-rectangle"]').locator('..').click({timeout:45000});
    await page.mouse.move(340,350);
    await page.mouse.down();
    await page.mouse.move(500,470,{steps:8});
    await page.mouse.up();
    await expect(page.getByTestId('board-revision')).toHaveText('1',{timeout:15000});
    const native=process.env.BOARD_NATIVE==='1';
    const offset=native?1:0;
    if(native){
      await expect.poll(()=>snapshot?.revision).toBe(1);
      const before=snapshot!;
      expect(before.elements[0].kind).toBe('rectangle');
      await page.screenshot({path:info.outputPath('web-before-native.png')});
      expect(new Set([host.identity,guest.identity,presenter.identity]).size).toBe(3);
      await appleEdit(presenter,before.id);
      await expect(page.getByTestId('board-revision')).toHaveText('2',{timeout:30000});
      await expect.poll(()=>snapshot?.revision).toBe(2);
      const after=snapshot!;
      expect(after.id).toBe(before.id);
      expect(after.elements[0].id).toBe(before.elements[0].id);
      expect(after.elements[0].x).toBeCloseTo(before.elements[0].x+0.01,6);
      await page.screenshot({path:info.outputPath('web-after-native.png')});
      console.log('Verified native edit in browser',before.id,before.elements[0].id,before.elements[0].x,after.elements[0].x);
    }
    const viewer=await context.newPage();
    await open(viewer,guest,true);
    await viewer.getByRole('button',{name:'לוח 1'}).click();
    await expect(viewer.getByTestId('board-revision')).toHaveText(String(1+offset));
    await expect(viewer.locator('canvas.interactive')).toBeVisible({timeout:120000});
    await expect(viewer.getByText('לצפייה')).toBeVisible();
    await viewer.screenshot({path:info.outputPath('guest.png')});
    await page.locator('[data-testid="toolbar-ellipse"]').locator('..').click();
    await page.mouse.move(650,240);
    await page.mouse.down();
    await page.mouse.move(790,340,{steps:7});
    await page.mouse.up();
    await expect(viewer.getByTestId('board-revision')).toHaveText(String(2+offset),{timeout:15000});
    if(native){
      await expect.poll(()=>snapshot?.revision).toBe(3);
      expect(snapshot!.elements.map(e=>e.kind)).toEqual(['rectangle','ellipse']);
      const journal=await page.evaluate(async ({roomID,id})=>{
        const response=await fetch('/api/meetings/v2/rooms/'+roomID+'/boards/'+id+'/operations?after=0');
        const {changes}=await response.json();
        return changes.map(({revision,authorID}:{revision:number;authorID:string})=>[revision,authorID]);
      },{roomID:host.roomID,id:snapshot!.id});
      expect(journal).toEqual([[1,host.identity],[2,presenter.identity],[3,host.identity]]);
      console.log('Journal actors verified: 1 host, 2 native presenter, 3 host; guest read only');
      await page.screenshot({path:info.outputPath('web-edited-again.png')});
    }
    for(const mode of ['separate','same'] as const){
      race=mode;
      await page.locator('[data-testid="toolbar-rectangle"]').locator('..').click();
      await page.mouse.move(880,450);
      await page.mouse.down();
      await page.mouse.move(990,530,{steps:5});
      await page.mouse.up();
      if(mode==='separate'){
        await expect(page.getByTestId('board-revision')).toHaveText(String(4+offset),{timeout:30000});
      }else{
        await expect(page.getByText('התנגשות בעריכה')).toBeVisible({timeout:30000});
        await expect(page.getByText('ייצוא טיוטה')).toBeVisible();
        await expect(page.getByTestId('board-revision')).toHaveText(String(4+offset));
        await expect(viewer.getByTestId('board-revision')).toHaveText(String(5+offset),{timeout:15000});
        await page.screenshot({path:info.outputPath('conflict.png')});
      }
    }
  } finally { processHandle.kill(); }
});
