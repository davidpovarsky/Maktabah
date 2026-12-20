import {test,expect,type Page} from '@playwright/test';
import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';

test('room share, write and late join through Meetings broker',async({page,context},info)=>{
  test.setTimeout(210000);
  const origin='http://127.0.0.1:4317';
  const processHandle=spawn(process.platform==='win32'?'py':'python3',
    [...(process.platform==='win32'?['-3']:[]),'-u',process.env.BOARD_FIXTURE??'tests/server/board_browser_fixture.py'],
    {stdio:['ignore','pipe','inherit']});
  try {
    const line=await createInterface({input:processHandle.stdout})[Symbol.asyncIterator]().next();
    if(line.done)throw Error('Broker startup failed');
    const {host,guest}=JSON.parse(line.value);
    async function open(p:Page,user:typeof host,viewer:boolean){
      await p.route(origin+'/api/meetings/v2/**',route=>route.continue({
        headers:{...route.request().headers(),authorization:'Bearer '+user.sessionToken}
      }));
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
    await expect(viewer.locator('canvas.interactive')).toBeVisible({timeout:30000});
    await expect(viewer.getByText('לצפייה')).toBeVisible();
    await viewer.screenshot({path:info.outputPath('guest.png')});
    await page.locator('[data-testid="toolbar-ellipse"]').locator('..').click();
    await page.mouse.move(650,240);
    await page.mouse.down();
    await page.mouse.move(790,340,{steps:7});
    await page.mouse.up();
    await expect(viewer.getByTestId('board-revision')).toHaveText('2',{timeout:15000});
  } finally { processHandle.kill(); }
});
