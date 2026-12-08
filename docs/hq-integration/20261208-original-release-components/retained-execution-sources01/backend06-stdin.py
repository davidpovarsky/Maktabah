import os,subprocess,json,hashlib,datetime,time,uuid,signal
from pathlib import Path
assert os.getuid()==501
root=Path('/Users/m1/builds/otz-release-components-492f9042/source');e=root.parent/'component-backend06'
stamp=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
hashfile=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
inputs=json.loads((e/'INPUTS.json').read_text())
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==inputs['source_sha']
assert not subprocess.check_output(['git','status','--porcelain','--untracked-files=all'],cwd=root,text=True)
for row in inputs['inputs']+inputs['runtime_fixtures']:assert hashfile(root/row['path'])==row['sha256']
scope=Path('/Users/m1/builds/otz-current-source-metadata-evidence-492f9042/LEGACY-IDENTITY-TEST-SCOPE-AND-VENDOR-REVIEW.json');assert hashfile(scope)=='aefa0fc5d7d330b2489b3c2d6534523026884f73896e67aab21e76e39a058ed2'
zstd=inputs['zstd'];assert hashfile(Path(zstd['path']))==zstd['sha256']
script=e/'04-backend-sefaria.sh';assert hashfile(script)==inputs['script_sha256']
env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',TMPDIR=str(e/'tmp')+'/',RUNNER_TEMP=str(e/'runner-temp'),GIT_ATTR_NOSYSTEM='1',PYTHONDONTWRITEBYTECODE='1',PATH='/opt/homebrew/bin:/Users/m1/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin')
assert subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=env,text=True).strip()=='Xcode 27.2\nBuild version 27B52'
previous=json.loads((root.parent/'component-gates01/EXECUTION-START.json').read_text())
assert hashfile(Path(previous['toolchain']['swift_path']))==previous['toolchain']['swift_sha256']
record={'started_at':stamp(),'source_sha':inputs['source_sha'],'input_sha256':hashfile(e/'INPUTS.json'),'script_sha256':hashfile(script),'inputs_count':len(inputs['inputs']),'toolchain':previous['toolchain'],'execution_id':'local-'+str(uuid.uuid4()),'uid':os.getuid(),'pid':os.getpid(),'command':['/bin/bash','--noprofile','--norc','-e','-o','pipefail',str(script)]}
(e/'EXECUTION-START.json').write_text(json.dumps(record,sort_keys=True,indent=2)+'\n')
with (e/'stdout').open('xb') as out,(e/'stderr').open('xb') as err:
 p=subprocess.Popen(record['command'],cwd=root,env=env,stdout=out,stderr=err,start_new_session=True)
 try:rc=p.wait(timeout=300)
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,signal.SIGTERM)
  try:p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
  rc=124
for row in inputs['inputs']+inputs['runtime_fixtures']:assert hashfile(root/row['path'])==row['sha256']
record.update({'finished_at':stamp(),'returncode':rc,'status':'PASS' if rc==0 else 'FAIL','source_unchanged':True,'stdout_sha256':hashfile(e/'stdout'),'stderr_sha256':hashfile(e/'stderr'),'stdout_bytes':(e/'stdout').stat().st_size,'stderr_bytes':(e/'stderr').stat().st_size})
(e/'RESULT.json').write_text(json.dumps(record,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':record['status'],'returncode':rc,'result':str(e/'RESULT.json'),'sha256':hashfile(e/'RESULT.json'),'stdout_tail':(e/'stdout').read_text()[-6000:],'stderr_tail':(e/'stderr').read_text()[-6000:]}),flush=True)
raise SystemExit(rc)
