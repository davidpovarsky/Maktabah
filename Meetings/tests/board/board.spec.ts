import {expect,test} from '@playwright/test';
import golden from '../../apps/meetings/components/board/board.json';
import {readFileSync,writeFileSync} from 'node:fs';
import asset from '../../apps/meetings/components/board/asset.json';
import type {BoardDocument,BoardOperation} from '../../apps/meetings/components/board/board';

test('read, draw, ACK, reopen and revoke', async({page},info)=>{
  test.setTimeout(240000);
  const origin='http://127.0.0.1:4317';
  const errors:string[]=[],external:string[]=[];
  const initial:BoardDocument=process.env.BOARD_INPUT?JSON.parse(readFileSync(process.env.BOARD_INPUT,'utf8')):golden as BoardDocument;
  const document=structuredClone(initial);
  let canEdit=true;
  const operations:BoardOperation[]=[];
  let offline=true;
  let pendingOperation:string|undefined;
  page.on('pageerror',e=>{console.error(e.message);errors.push(e.message);});
  page.on('console',m=>{if(m.type()==='error')console.error(m.text().slice(0,300));});
  await page.route('**/*',async route=>{
    const req=route.request(),url=new URL(req.url());
    if(url.origin!==origin){external.push(url.origin);return route.abort();}
    const prefix='/api/meetings/v2/rooms/class/boards';
    if(!url.pathname.startsWith(prefix))return route.continue();
    expect(req.headers().authorization).toBe('Bearer local-fixture');
    const suffix=url.pathname.slice(prefix.length);
    if(!suffix)return route.fulfill({json:{boardIDs:[document.id]}});
    if(suffix==='/'+document.id)return route.fulfill({json:{document,canEdit}});
    if(suffix.endsWith('/assets/'+asset.hash))return route.fulfill({json:asset});
    if(!canEdit||!suffix.endsWith('/operations'))return route.fulfill({status:403,json:{}});
    const op=req.postDataJSON() as BoardOperation;
    if(offline){
      pendingOperation=op.operationID;
      return route.fulfill({status:503,json:{error:'offline'}});
    }
    expect(op.operationID).toBe(pendingOperation);
    expect(op.boardID).toBe(document.id);
    expect(op.expectedRevision).toBe(document.revision);
    operations.push(op);
    document.elements=document.elements.filter(e=>!op.remove.includes(e.id));
    for(const item of op.upsert){
      const i=document.elements.findIndex(e=>e.id===item.id);
      if(i<0) document.elements.push(item);
      else document.elements[i]=item;
    }
    document.revision++;
    return route.fulfill({json:{operationID:op.operationID,revision:document.revision}});
  });

  async function open(){
    await page.goto(origin+'/board-proof',{timeout:150000});
    await page.getByRole('button',{name:'לוח 1'}).click({timeout:30000});
    await expect(page.locator('canvas.interactive')).toBeVisible({timeout:60000});
    await expect(page.getByTestId('board-revision')).toHaveText(String(document.revision));
  }
  await open();
  const rectangle=page.locator('[data-testid="toolbar-rectangle"]');
  await rectangle.locator('..').click({timeout:30000});
  await page.screenshot({path:info.outputPath('golden.png')});
  expect(operations).toHaveLength(0);
  const canvas=await page.locator('canvas.interactive').boundingBox();
  if(!canvas)throw Error('No canvas');
  await page.mouse.move(canvas.x+canvas.width*.45,canvas.y+canvas.height*.48);
  await page.mouse.down();
  await page.mouse.move(canvas.x+canvas.width*.55,canvas.y+canvas.height*.55,{steps:6});
  await page.mouse.up();
  await expect(page.getByRole('button',{name:'ניסיון חוזר'})).toBeVisible({timeout:15000});
  const closeGuard=()=>page.evaluate(()=>!window.dispatchEvent(new Event('beforeunload',{cancelable:true})));
  const toggle=page.getByTestId('board-toggle');
  await toggle.click();
  await expect(page.locator('canvas.interactive')).toBeHidden();
  expect(await closeGuard()).toBe(true);
  await toggle.click();
  await expect(page.locator('canvas.interactive')).toBeVisible();
  offline=false;
  await page.getByRole('button',{name:'ניסיון חוזר'}).click();
  await expect(page.getByTestId('board-revision')).toHaveText(String(initial.revision+1),{timeout:20000});
  await expect.poll(closeGuard).toBe(false);
  expect(operations[0].upsert.map(item=>item.kind)).toEqual(['rectangle']);
  expect(document.elements.slice(0,initial.elements.length)).toEqual(initial.elements);
  writeFileSync(process.env.BOARD_OUTPUT??info.outputPath('web-edited.json'),JSON.stringify(document,null,2));
  await open();
  await expect(rectangle).toBeVisible();
  canEdit=false;
  await expect(rectangle).toBeHidden({timeout:10000});
  await page.screenshot({path:info.outputPath('reopened.png')});
  expect(operations).toHaveLength(1);
  expect(errors).toEqual([]);
  expect(external).toEqual([]);
});
