import {test,expect,type Page} from '@playwright/test';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {createInterface} from 'node:readline';
import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import sample from '../../apps/meetings/components/viz/mavoy.json';
import type {BoardDocument} from '../../apps/meetings/components/board/board';

test('Three scene, authorized edit, late viewer and reload',async({page,context,browserName})=>{
  test.setTimeout(360000);
  const origin='http://127.0.0.1:4317';
  const dst=process.env.VIZ_RESULTS||'test-results/viz';
  mkdirSync(dst,{recursive:true});
  const child=spawn(process.platform==='win32'?'py':'python3',
    [...(process.platform==='win32'?['-3']:[]),'-u',process.env.BOARD_FIXTURE??'tests/server/board_browser_fixture.py'],
    {stdio:['ignore','pipe','inherit']});
  try{
    const line=await createInterface({input:child.stdout})[Symbol.asyncIterator]().next();
    if(line.done)throw Error('Broker failed');
    const {host,guest,presenter}=JSON.parse(line.value);
    const errors:string[]=[];
    async function open(p:Page,user:typeof host,viewer:boolean){
      p.on('pageerror',e=>errors.push(e.name));
      await p.route(origin+'/api/meetings/v2/**',route=>route.continue({
        headers:{...route.request().headers(),authorization:'Bearer '+user.sessionToken}
      }));
      const query=new URLSearchParams({room:user.roomID,identity:user.identity,...viewer?{guest:'1'}:{}});
      await p.goto(origin+'/viz-proof?'+query,{timeout:120000});
    }
    await open(page,host,false);
    let snapshot:BoardDocument|undefined;
    page.on('response',async response=>{
      if(response.ok()&&response.request().method()==='GET'&&/\/boards\/[a-f0-9-]+$/.test(response.url())){
        const result=await response.json().catch(()=>null);
        if(result?.document)snapshot=result.document;
      }
      if(!response.ok())console.log('status',response.status(),response.request().method());
    });
    const surface=page.getByTestId('viewport').locator('canvas,svg');
    let sent=0;
    page.on('request',request=>{if(request.method()==='POST'&&request.url().endsWith('/share'))sent++});
    const local=structuredClone(sample);
    local.elements[0].properties.metadata!.title='סצנה מיובאת';
    await page.getByLabel('ייבוא מודל').setInputFiles({name:'local.json',mimeType:'application/json',
      buffer:Buffer.from(JSON.stringify(local))});
    await expect(surface).toBeVisible({timeout:120000});
    expect(sent).toBe(0);
    const start=Date.now();
    await page.getByText('שיתוף עותק בחדר').click({timeout:60000});
    await expect(page.getByText('סצנה מיובאת')).toBeVisible({timeout:60000});
    expect(sent).toBe(1);
    await expect(surface).toBeVisible({timeout:120000});
    const previewMS=Date.now()-start;
    const engine=await surface.evaluate(el=>el.tagName);
    const glVersion=await surface.evaluate(el=>{
      if(!(el instanceof HTMLCanvasElement))return null;
      const gl=el.getContext('webgl2');
      return gl&&!gl.isContextLost()?String(gl.getParameter(gl.VERSION)):null;
    });
    expect(glVersion).toMatch(/^WebGL 2/);
    async function rendered(name:string,marker=false){
      await expect(surface).toBeVisible({timeout:60000});
      await expect.poll(async()=>{
        const shot=await surface.screenshot();
        return page.evaluate(async({base64,marker})=>{
          const img=new Image();
          img.src='data:image/png;base64,'+base64;
          await img.decode();
          const canvas=document.createElement('canvas');
          canvas.width=img.width;canvas.height=img.height;
          const ctx=canvas.getContext('2d')!;
          ctx.drawImage(img,0,0);
          const pixels=ctx.getImageData(0,0,img.width,img.height).data;
          let model=0,pink=0;
          for(let i=0;i<pixels.length;i+=4){
            const r=pixels[i],g=pixels[i+1],b=pixels[i+2];
            if(r<220&&g<220&&b<220)model++;
            if(r>100&&r>2*g&&b>g+15) pink++;
          }
          return model>1000&&(!marker||pink>8);
        },{base64:shot.toString('base64'),marker});
      },{timeout:30000,message:'Expected visible geometry and current marker'}).toBe(true);
      await page.screenshot({path:join(dst,browserName+'-'+name+'.png')});
    }
    await rendered('model');
    const rect=(await surface.boundingBox())!;
    const x=rect.x+rect.width/2,y=rect.y+rect.height/2;
    await page.mouse.click(x,y);
    await expect(page.getByLabel('רכיב',{exact:true})).not.toHaveValue('');
    await page.mouse.move(x,y);
    await page.mouse.down();
    await page.mouse.move(x+96,y-28,{steps:7});
    await page.mouse.up();
    await page.mouse.wheel(0,-120);
    for(const label of ['מבט על','חזית','איפוס'])await page.getByText(label,{exact:true}).click();
    await page.getByLabel('גרסה').selectOption('open');
    await page.getByLabel('גרסה').selectOption('');
    await page.getByText('הבא',{exact:true}).click();
    await expect(page.getByLabel('זמן')).toHaveValue('4');
    await page.getByText('הקודם',{exact:true}).click();
    await page.getByText('ניגון',{exact:true}).click();
    const metrics=await page.evaluate(async()=>{
      const frames:number[]=[];
      const start=performance.now();
      while(performance.now()-start<850)frames.push(await new Promise<number>(resolve=>requestAnimationFrame(resolve)));
      const heap=(performance as Performance&{memory?:{usedJSHeapSize:number}}).memory?.usedJSHeapSize;
      return {fps:Math.round(1000*frames.length/(performance.now()-start)),heap};
    });
    await page.getByText('השהיה',{exact:true}).click();
    await page.getByText('התחלה',{exact:true}).click();
    await page.getByLabel('רכיב',{exact:true}).selectOption('beam');
    const before=snapshot!;
    expect(before.id).not.toEqual(local.id);
    expect(before.ownerID).toEqual(host.identity);
    expect(before.workspaceID).toEqual(host.roomID);
    const editStart=Date.now();
    await page.getByLabel('גובה',{exact:true}).press('End');
    await expect(page.getByTestId('revision')).toHaveText('1',{timeout:30000});
    const ackMS=Date.now()-editStart;
    const after=snapshot!;
    expect(after.elements.filter(e=>!['scene','beam'].includes(e.id))).toEqual(before.elements.filter(e=>!['scene','beam'].includes(e.id)));
    expect(after.elements.find(e=>e.id==='beam')?.properties.node).toMatchObject({size:[4,1,.2]});
    await rendered('edited');
    const viewer=await context.newPage();
    await open(viewer,guest,true);
    await viewer.getByText('מודל 1').click();
    await expect(viewer.getByTestId('revision')).toHaveText('1');
    await viewer.getByLabel('רכיב',{exact:true}).selectOption('beam');
    await expect(viewer.getByLabel('גובה',{exact:true})).toBeDisabled();
    const syncStart=Date.now();
    await page.getByLabel('X',{exact:true}).fill('0.4');
    await page.getByLabel('X',{exact:true}).press('Enter');
    await expect(viewer.getByTestId('revision')).toHaveText('2',{timeout:30000});
    const syncMS=Date.now()-syncStart;
    await expect(viewer.getByLabel('X',{exact:true})).toHaveValue('0.4');
    await page.reload();
    await page.getByText('מודל 1').click();
    await expect(page.getByTestId('revision')).toHaveText('2');
    const native=process.env.SCENE_NATIVE==='1';
    if(native){
      const helper=spawn('ssh',['-T','-o','BatchMode=yes','-o','ExitOnForwardFailure=yes',
        '-R','127.0.0.1:54319:127.0.0.1:4318','scaleway-mac',
        'cd ~/codex-work/viz-8936/Modules/iTorah3DKit && .build/debug/SceneExchange'],
        {stdio:['pipe','ignore','ignore'],timeout:90000});
      const done=once(helper,'close');
      helper.stdin.on('error',()=>{});
      helper.stdin.end(JSON.stringify({roomID:presenter.roomID,sessionToken:presenter.sessionToken,sceneID:after.id})+'\n');
      const [status]=await done;
      expect(status,'SceneExchange exit').toBe(0);
      await expect(page.getByTestId('revision')).toHaveText('3',{timeout:30000});
      await expect(viewer.getByTestId('revision')).toHaveText('3',{timeout:30000});
      expect(snapshot!.elements.find(e=>e.id==='marker')?.properties.node).toMatchObject({color:'#BB2255'});
      await rendered('native',true);
    }
    await page.getByLabel('רכיב',{exact:true}).selectOption('beam');
    const seq=native?3:2;
    await page.getByLabel('X',{exact:true}).fill('0.55');
    await page.getByLabel('X',{exact:true}).press('Enter');
    await expect(page.getByTestId('revision')).toHaveText(String(seq+1),{timeout:30000});
    await page.getByText('ביטול שינוי').click();
    await expect(page.getByTestId('revision')).toHaveText(String(seq+2),{timeout:30000});
    await expect(page.getByLabel('X',{exact:true})).toHaveValue('0.4');
    await page.getByText('ביצוע חוזר').click();
    await expect(page.getByTestId('revision')).toHaveText(String(seq+3),{timeout:30000});
    await expect(page.getByLabel('X',{exact:true})).toHaveValue('0.55');
    // Simulate a lost acknowledgment after a successful broker commit.
    await page.route('**/operations',async route=>{
      const response=await route.fetch({headers:{...route.request().headers(),authorization:'Bearer '+host.sessionToken}});
      expect(response.ok()).toBeTruthy();
      await route.abort();
    },{times:1});
    await page.getByLabel('X',{exact:true}).fill('0.6');
    await page.getByLabel('X',{exact:true}).press('Enter');
    await expect(page.getByText('ניסיון חוזר')).toBeVisible({timeout:30000});
    await page.getByTestId('toggle').click();
    await page.getByTestId('toggle').click();
    await page.getByText('ניסיון חוזר').click();
    await expect(page.getByText('ניסיון חוזר')).toHaveCount(0);
    await expect(page.getByTestId('revision')).toHaveText(String(seq+4),{timeout:30000});
    await expect(page.getByText('ביטול שינוי')).toBeEnabled({timeout:30000});
    expect(errors).toEqual([]);
    const receipt={browserName,engine,glVersion,previewMS,ackMS,syncMS,native,...metrics};
    writeFileSync(join(dst,browserName+'.json'),JSON.stringify(receipt));
    console.log(receipt);
  }finally{child.kill()}
})
