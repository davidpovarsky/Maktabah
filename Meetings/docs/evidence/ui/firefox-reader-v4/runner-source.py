import pathlib,subprocess,json,hashlib,os,shutil,time,signal
source=pathlib.Path('/mnt/development/projects/meetings-web-avigail-v4-472ffadb/Meetings')
root=pathlib.Path('/mnt/development/projects/meetings-orly-v4-472ffadb/Meetings')
expected='bc24cbf21f51069372670da9a7b402fbbcf9ac894ba7cc04da60f561e078a2ca'
sourcefile=source/'apps/meetings/components/SourceReader.tsx'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(sourcefile)==expected
mem=int([x.split()[1] for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')][0])*1024
assert mem>3*1024**3 and shutil.disk_usage(root).free>256*1024**2
runtime=root/'.runtime/firefox-reader-v4';runtime.mkdir(parents=True,exist_ok=True)
(runtime/'.storage-pin').write_text('Orly V4 owned Firefox reader validation; retain original inputs/evidence.\n')
env=os.environ.copy();env['PLAYWRIGHT_BROWSERS_PATH']='/opt/sentinelx-cloud-core/.cache/ms-playwright'
results=[]
for kind in ['readiness','lifecycle']:
 name='source-reader-'+kind+'.mjs';original=source/'tests/e2e'/name;s=original.read_text()
 originalGit=subprocess.check_output(['git','show','52ba527408703ca41e353e062fde0198b19e2eea:Meetings/tests/e2e/'+name],cwd=source)
 assert original.read_bytes()==originalGit
 assert s.count("{chromium}=require('playwright')")==1
 assert s.count('chromium.launch(')==1
 changed=s.replace("{chromium}=require('playwright')","{firefox}=require('playwright')").replace('chromium.launch(','firefox.launch(')
 driver=runtime/name;driver.write_text(changed)
 evidence=source/'.runtime/root-firefox-reader-v4'/kind;assert not evidence.exists()
 final=root/'docs/evidence/ui/firefox-reader-v4'/kind;final.mkdir(parents=True,exist_ok=False)
 start=time.time()
 with (final/'driver.txt').open('w') as log:
  proc=subprocess.Popen(['/usr/local/bin/node',str(driver),'--dependencies',str(source/'.runtime/readiness-harness'),'--output',str(evidence)],cwd=source,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  try:rc=proc.wait(timeout=60)
  except subprocess.TimeoutExpired:
   os.killpg(proc.pid,signal.SIGTERM);rc=proc.wait(timeout=8)
 try:os.killpg(proc.pid,0);groupAbsent=False
 except ProcessLookupError:groupAbsent=True
 receipt={'kind':kind,'baseDriverCommit':'52ba527408703ca41e353e062fde0198b19e2eea','baseDriverSHA256':sha(original),'executedDriverSHA256':sha(driver),'sourceSHA256':expected,'sourceUnchanged':sha(sourcefile)==expected,'exit':rc,'durationSeconds':time.time()-start,'processGroupAbsent':groupAbsent,'onlyChanges':["{chromium}=require('playwright') -> {firefox}=require('playwright')","chromium.launch( -> firefox.launch("],'roomOrRTC':False,'fullApp':False}
 if (evidence/'result.json').exists():
  for f in evidence.iterdir():
   if f.suffix=='.png' or f.name=='result.json':shutil.copy2(f,final/f.name)
  actual=json.loads((evidence/'result.json').read_text())
  receipt['status']=actual['status'];receipt['tests']=[{'name':x['name'],'status':x['status'],'error':x.get('error')} for x in actual['tests']]
  receipt['browser']=actual.get('browser');receipt['pageErrors']=actual.get('pageErrors')
 (final/'ROOT-RECEIPT.json').write_text(json.dumps(receipt,indent=2)+'\n')
 results.append(receipt)
 print(json.dumps(receipt),flush=True)
