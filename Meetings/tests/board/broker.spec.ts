import {test,expect,type Page} from '@playwright/test';
import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import {randomUUID} from 'node:crypto';

test('room share, write and late join through Meetings broker',async({page,context},info)=>{
  test.setTimeout(360000);
  const origin='http://127.0.0.1:4317';
  const processHandle=spawn(process.platform==='win32'?'py':'python3',
    [...(process.platform==='win32'?['-3']:[]),'-u',process.env.BOARD_FIXTURE??'tests/server/board_browser_fixture.py'],
    {stdio:['ignore','pipe','inherit']});
  try {
    const line=await createInterface({input:processHandle.stdout})[Symbol.asyncIterator]().next();
    if(line.done)throw Error('Broker startup failed');
    const {host,guest}=JSON.parse(line.value);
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
    const viewer=await context.newPage();
    await open(viewer,guest,true);
    await viewer.getByRole('button',{name:'לוח 1'}).click();
    await expect(viewer.getByTestId('board-revision')).toHaveText('1');
    await expect(viewer.locator('canvas.interactive')).toBeVisible({timeout:120000});
    await expect(viewer.getByText('לצפייה')).toBeVisible();
    await viewer.screenshot({path:info.outputPath('guest.png')});
    await page.locator('[data-testid="toolbar-ellipse"]').locator('..').click();
    await page.mouse.move(650,240);
    await page.mouse.down();
    await page.mouse.move(790,340,{steps:7});
    await page.mouse.up();
    await expect(viewer.getByTestId('board-revision')).toHaveText('2',{timeout:15000});
    for(const mode of ['separate','same'] as const){
      race=mode;
      await page.locator('[data-testid="toolbar-rectangle"]').locator('..').click();
      await page.mouse.move(880,450);
      await page.mouse.down();
      await page.mouse.move(990,530,{steps:5});
      await page.mouse.up();
      if(mode==='separate'){
        await expect(page.getByTestId('board-revision')).toHaveText('4',{timeout:30000});
      }else{
        await expect(page.getByText('התנגשות בעריכה')).toBeVisible({timeout:30000});
        await expect(page.getByText('ייצוא טיוטה')).toBeVisible();
        await expect(page.getByTestId('board-revision')).toHaveText('4');
        await expect(viewer.getByTestId('board-revision')).toHaveText('5',{timeout:15000});
        await page.screenshot({path:info.outputPath('conflict.png')});
      }
    }
  } finally { processHandle.kill(); }
});
