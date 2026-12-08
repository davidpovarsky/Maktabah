import os,subprocess,sys,json,hashlib,datetime,shutil,time,signal,uuid
from pathlib import Path
assert os.getuid()==501 and os.geteuid()==501
base=Path('/Users/m1/builds/otz-release-components-492f9042');root=base/'source';e=base/'gate02-semantic01'
assert not e.exists();e.mkdir()
for name in ['tmp','runner-temp','target']:(e/name).mkdir()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
stamp=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
intake=base/'gate02-engine-intake01/RESULT.json';assert sha(intake)=='b7a3fcf963bb3ab5f8f3c41c94fc26535c991cf311c980b78be47ac5ef417778'
inputs=json.loads(intake.read_text());assert inputs['status']=='ORIGINAL_SOURCE_AND_NATIVE_ARTIFACT_INTAKE_PASS'
original=Path('/Users/m1/builds/otz-release-preflight-492f9042/archive-original-steps-jsi01/02-otzaria-framework-semantic.sh')
assert sha(original)=='8e7cc908c8e4b37e1205803ad125ad2556b43f631ce65e80d31f6b0999a4a5fd'
script=e/original.name;script.write_bytes(original.read_bytes())
tools=base/'gate02-tools'
env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',GIT_ATTR_NOSYSTEM='1',PYTHONDONTWRITEBYTECODE='1',GIT_TERMINAL_PROMPT='0',RUSTUP_HOME=str(tools/'rustup'),CARGO_HOME=str(tools/'cargo'),CARGO_TARGET_DIR=str(e/'target'),CARGO_BUILD_JOBS='4',TMPDIR=str(e/'tmp')+'/',RUNNER_TEMP=str(e/'runner-temp'),PATH=str(tools/'cargo/bin')+':/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin')
assert subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=env,text=True).strip()=='Xcode 27.2\nBuild version 27B52'
assert subprocess.check_output([str(tools/'cargo/bin/rustc'),'-Vv'],env=env,text=True).splitlines()[0]=='rustc 1.100.1 (20ddd0171 2026-11-25)'
for row in inputs['bridge_inputs']:assert sha(root/row['path'])==row['sha256']
up=root/'Vendor/OtzariaSearchEngine/Checkout/otzaria_search_engine';uprows=json.loads((intake.parent/'UPSTREAM-INPUTS.json').read_text())
for row in uprows:assert sha(up/row['path'])==row['sha256']
paths=[base/'gate02-tools',base/'gate02-rust-install01',base/'gate02-engine-artifacts',root/'Vendor/OtzariaSearchEngine/Checkout',root/'Vendor/OtzariaSearchEngine/OtzariaSearchEngine.xcframework',e]
def allocation():
 return sum(int(subprocess.check_output(['/usr/bin/du','-sk',str(p)],text=True,timeout=15).split()[0])*1024 for p in paths)
budget=3*1024**3;free=shutil.disk_usage(base).free;before=allocation()
assert free>=12*1024**3 and before<budget,(free,before)
record={'started_at':stamp(),'execution_id':'local-'+str(uuid.uuid4()),'uid':os.getuid(),'pid':os.getpid(),'source_sha':subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),'command':['/bin/bash','--noprofile','--norc','-e','-o','pipefail',str(script)],'script_sha256':sha(script),'native_input_receipt':str(intake),'native_input_receipt_sha256':sha(intake),'rust_install_receipt_sha256':sha(base/'gate02-rust-install01/RESULT.json'),'input_environment':{k:env[k] for k in ['DEVELOPER_DIR','RUSTUP_HOME','CARGO_HOME','CARGO_TARGET_DIR','CARGO_BUILD_JOBS','TMPDIR','RUNNER_TEMP']},'free_before':free,'allocation_before':before,'allocation_budget':budget,'framework_builds':0}
(e/'EXECUTION-START.json').write_text(json.dumps(record,sort_keys=True,indent=2)+'\n')
halt=None;started=time.monotonic();peak=before;last=started
with (e/'stdout').open('xb') as out,(e/'stderr').open('xb') as err:
 p=subprocess.Popen(record['command'],cwd=root,env=env,stdout=out,stderr=err,start_new_session=True)
 record['child_pid']=p.pid
 (e/'PROCESS.json').write_text(json.dumps({'pid':p.pid,'started_at':record['started_at'],'execution_id':record['execution_id']},sort_keys=True)+'\n')
 while p.poll() is None:
  time.sleep(5)
  if time.monotonic()-last>=15:
   used=allocation();peak=max(peak,used);current_free=shutil.disk_usage(base).free
   with (e/'CAPACITY.jsonl').open('a') as f:f.write(json.dumps({'at':stamp(),'allocated_bytes':used,'free_bytes':current_free})+'\n')
   if used>budget:halt='AUTHORIZED_3GIB_ALLOCATION_EXCEEDED'
   elif current_free<12*1024**3:halt='12GIB_FREE_CAPACITY_BOUNDARY'
   last=time.monotonic()
  if time.monotonic()-started>1500:halt='ORIGINAL_COMPONENT_EXECUTION_TIMEOUT'
  if halt:
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
   break
 rc=p.returncode
unchanged=all(sha(root/row['path'])==row['sha256'] for row in inputs['bridge_inputs']) and all(sha(up/row['path'])==row['sha256'] for row in uprows)
assert unchanged
record.update({'finished_at':stamp(),'returncode':rc,'status':'PASS' if rc==0 and not halt else 'FAIL','halt_reason':halt,'source_sha_after':subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),'all_compiled_source_inputs_unchanged':unchanged,'allocation_after':allocation(),'peak_allocation_observed':peak,'free_after':shutil.disk_usage(base).free,'stdout_sha256':sha(e/'stdout'),'stderr_sha256':sha(e/'stderr'),'stdout_bytes':(e/'stdout').stat().st_size,'stderr_bytes':(e/'stderr').stat().st_size})
(e/'RESULT.json').write_text(json.dumps(record,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':record['status'],'returncode':rc,'halt_reason':halt,'result':str(e/'RESULT.json'),'sha256':sha(e/'RESULT.json'),'allocated_bytes':record['allocation_after'],'free_after':record['free_after'],'stdout_tail':(e/'stdout').read_text()[-3000:],'stderr_tail':(e/'stderr').read_text()[-6000:]}),flush=True)
raise SystemExit(0 if record['status']=='PASS' else 1)
