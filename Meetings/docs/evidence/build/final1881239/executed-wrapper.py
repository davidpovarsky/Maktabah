import pathlib,subprocess,json,hashlib,os,time,datetime,shutil,signal
r=pathlib.Path('/mnt/development/projects/meetings-aviv-v5-0357ceb2');m=r/'Meetings'
expected='d3a3534e4161670863ab698b2d488243952fcd9c'
def run(args,cwd=m):return subprocess.check_output(args,cwd=cwd,text=True).strip()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(p,v):p.write_text(json.dumps(v,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
assert run(['git','rev-parse','HEAD'],r)==expected
assert not run(['git','diff','--name-only'],r) and not run(['git','diff','--cached','--name-only'],r)
mem=int(next(x.split()[1] for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')))*1024
disk=shutil.disk_usage(r).free
assert mem>3*1024**3 and disk>3*1024**3
template=json.loads((m/'docs/evidence/build/final410485/build-source.json').read_text())
tracked=run(['git','ls-files','--','apps/meetings','packages'],m).splitlines()
assert set(tracked)<=set(template['source']), 'unreviewed source inventory additions'
def snapshot():
 package=json.loads((m/'package.json').read_text())
 dependencies={**package['dependencies'],**package['devDependencies']}
 assert set(dependencies)==set(template['dependencies'])
 values={}
 for name in dependencies:
  f=m/'node_modules'/name/'package.json';d=json.loads(f.read_bytes())
  values[name]={'metadataSHA256':sha(f),'version':d['version']}
 pristine=not run(['git','status','--porcelain'],m/'upstream/livekit-meet')
 return {'sourceCommit':run(['git','rev-parse','HEAD'],r),'source':{p:sha(m/p) for p in template['source']},'dependencies':values,'nodeVersion':run(['/usr/local/bin/node','--version']),'pdfWorkerSHA256':sha(m/'node_modules/pdfjs-dist/build/pdf.worker.mjs'),'upstream':{'commit':run(['git','rev-parse','HEAD'],m/'upstream/livekit-meet'),'tree':run(['git','rev-parse','HEAD^{tree}'],m/'upstream/livekit-meet'),'pristine':pristine}}
before=snapshot();assert before['upstream']['pristine']
assert before['upstream']['commit']==template['upstream']['commit']
log=m/'.runtime/next-build-v5-worker-bound.log';assert not log.exists()
old=m/'apps/meetings/.next';retained=m/'.runtime/unqualified-build1876637-next'
assert old.is_dir() and not retained.exists();old.rename(retained)
(old/'cache').parent.mkdir(parents=True)
if (retained/'cache').exists():shutil.copytree(retained/'cache',old/'cache',symlinks=True)
assert not pathlib.Path('/proc/1876637').exists(), 'prior build parent still alive'
assert before['pdfWorkerSHA256']=='43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9'
assert "pdf.worker.mjs" in (m/'apps/meetings/app/pdf-worker/route.ts').read_text()
env=dict(os.environ,NEXT_TELEMETRY_DISABLED='1')
command=['/usr/local/bin/node','/opt/sentinelx-cloud-core/.npm/_npx/27a6cec73a281694/node_modules/pnpm/bin/pnpm.cjs','build']
started=now();begin=time.monotonic();timeout=False
with log.open('w') as out:
 proc=subprocess.Popen(command,cwd=m,env=env,stdout=out,stderr=subprocess.STDOUT,start_new_session=True)
 evidence=m/'docs/evidence/build'/('final'+str(proc.pid));evidence.mkdir()
 write(evidence/'build-source.json',before)
 write(m/'.runtime/build-v5-active.json',{'pid':proc.pid,'evidence':str(evidence),'sourceCommit':expected,'startedAt':started,'resources':{'memAvailable':mem,'diskFree':disk}})
 try:rc=proc.wait(timeout=300)
 except subprocess.TimeoutExpired:
  timeout=True;os.killpg(proc.pid,signal.SIGTERM)
  try:rc=proc.wait(timeout=8)
  except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);rc=proc.wait(timeout=5)
after=snapshot();write(evidence/'build-source-after.json',after)
shutil.copyfile(log,evidence/'next-build.log')
result={'startedAt':started,'finishedAt':now(),'durationSeconds':round(time.monotonic()-begin,3),'returncode':rc,'timedOut':timeout,'sourceUnchanged':before==after,'sourceFiles':len(before['source']),'dependencies':len(before['dependencies']),'pristineUpstream':after['upstream']['pristine'],'sourceCommit':expected,'buildPID':proc.pid,'buildLogSHA256':sha(log),'buildID':(m/'apps/meetings/.next/BUILD_ID').read_text().strip() if (m/'apps/meetings/.next/BUILD_ID').exists() else None,'command':command,'resourcesBefore':{'memAvailable':mem,'diskFree':disk}}
write(evidence/'next-build-result.json',result);print(json.dumps(result))
if rc==0 and before==after and after['upstream']['pristine']:
 capture=subprocess.run(['/usr/bin/python3','deploy/package-candidate.py','capture-build','--expected-build-id',result['buildID'],'--build-evidence',str(evidence.relative_to(m)),'--build-pid',str(proc.pid)],cwd=m,capture_output=True,text=True,timeout=45)
 (evidence/'capture-build.log').write_text(capture.stdout+capture.stderr)
 print('CAPTURE',capture.returncode,capture.stdout,capture.stderr)
 assert capture.returncode==0
else:
 print(log.read_text()[-8000:]);raise SystemExit(1)
print('EVIDENCE',str(evidence))
