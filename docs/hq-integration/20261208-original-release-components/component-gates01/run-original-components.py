#!/opt/homebrew/bin/python3.12
import datetime,hashlib,json,os,platform,shutil,signal,subprocess,time,uuid
from pathlib import Path
ROOT=Path('/Users/m1/builds/otz-release-components-492f9042/source')
E=ROOT.parent/'component-gates01'
SHA='3030af3251356474e313a864dd08ed61f9ba68ba'
INPUTS='89d52b793950bc01fce236f8b2b0d11ecd2c155af3494d703d907979db495812'
def digest(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 return h.hexdigest()
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,obj):
 p=E/name
 with p.open('x') as f:json.dump(obj,f,sort_keys=True,indent=2);f.write('\n')
assert os.getuid()==501 and os.geteuid()==501
assert digest(E/'SOURCE-INPUTS.json')==INPUTS
source=json.loads((E/'SOURCE-INPUTS.json').read_text())
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()==SHA
assert not subprocess.check_output(['git','status','--porcelain','--untracked-files=all'],cwd=ROOT,text=True)
for r in source['inputs']:assert digest(ROOT/r['path'])==r['sha256'],r['path']
env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',TMPDIR=str(E/'tmp')+'/',RUNNER_TEMP=str(E/'runner-temp'),GIT_ATTR_NOSYSTEM='1',PYTHONDONTWRITEBYTECODE='1',PATH='/opt/homebrew/bin:/Users/m1/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin')
assert 'OTZARIA_COMPONENT_SHARED_ROOT' not in env
def observe(args):
 p=subprocess.run(args,cwd=ROOT,env=env,capture_output=True,text=True,timeout=30)
 assert p.returncode==0,(args,p.stderr[-1000:])
 return p.stdout.strip()
xcode=observe(['/usr/bin/xcodebuild','-version']);assert xcode.startswith('Xcode 27.2\n')
swift_path=Path(observe(['/usr/bin/xcrun','--find','swiftc'])).resolve()
python_path=Path(shutil.which('python3',path=env['PATH'])).resolve()
toolchain={'xcode':xcode,'developer_dir':env['DEVELOPER_DIR'],'swift':observe(['/usr/bin/xcrun','swiftc','-version']),'swift_path':str(swift_path),'swift_sha256':digest(swift_path),'python':observe([str(python_path),'--version']),'python_path':str(python_path),'python_sha256':digest(python_path),'macos':observe(['/usr/bin/sw_vers']),'sdk_path':observe(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path']),'sdk_version':observe(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-version']),'host':platform.node(),'architecture':platform.machine(),'uid':os.getuid()}
identity={'conversation_id':'conv-492f9042dcb94bc081e99d97a1aba144','agent_id':'agent-63e24a7b100e402e8c0ac7fc7254ed3e','execution_id':'local-'+str(uuid.uuid4()),'pid':os.getpid(),'source':str(ROOT),'source_sha':SHA,'source_tree':source['source_tree'],'branch':source['branch'],'inputs_sha256':INPUTS,'started_at':stamp(),'free_bytes':shutil.disk_usage(ROOT).free,'toolchain':toolchain,'TMPDIR':env['TMPDIR'],'RUNNER_TEMP':env['RUNNER_TEMP']}
save('EXECUTION-START.json',identity)
steps=[]
for name in ['01-project-verifier.sh','03-stabilization-bootstrap.sh','04-backend-sefaria.sh']:
 script=E/'original-steps'/name
 d=E/name.removesuffix('.sh');d.mkdir()
 rec={'name':name,'source_sha':SHA,'script_sha256':digest(script),'started_at':stamp(),'command':['/bin/bash','--noprofile','--norc','-e','-o','pipefail',str(script)],'cwd':str(ROOT)}
 with (d/'stdout').open('xb') as stdout,(d/'stderr').open('xb') as stderr:
  p=subprocess.Popen(rec['command'],cwd=ROOT,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
  rec['pid']=p.pid
  try:rec['returncode']=p.wait(timeout=600)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
   rec['returncode']=124;rec['timed_out']=True
 rec.update({'finished_at':stamp(),'status':'PASS' if rec['returncode']==0 else 'FAIL','stdout_sha256':digest(d/'stdout'),'stderr_sha256':digest(d/'stderr'),'stdout_bytes':(d/'stdout').stat().st_size,'stderr_bytes':(d/'stderr').stat().st_size})
 (d/'RESULT.json').write_text(json.dumps(rec,sort_keys=True,indent=2)+'\n')
 steps.append(rec)
 print(json.dumps({'step':name,'status':rec['status'],'returncode':rec['returncode'],'finished_at':rec['finished_at']}),flush=True)
source_equal=True
for r in source['inputs']:source_equal=source_equal and digest(ROOT/r['path'])==r['sha256']
head=observe(['git','rev-parse','HEAD'])
status=observe(['git','status','--porcelain','--untracked-files=all'])
assert source_equal and head==SHA and status==''
outputs=[]
for dirname in ['tmp','runner-temp']:
 for p in sorted((E/dirname).rglob('*')):
  if p.is_file():outputs.append({'path':p.relative_to(E).as_posix(),'bytes':p.stat().st_size,'sha256':digest(p)})
result={'status':'PASS' if all(x['returncode']==0 for x in steps) else 'FAIL','execution':identity,'finished_at':stamp(),'steps':steps,'source_unchanged':source_equal,'git_status':status,'outputs':outputs,'free_bytes':shutil.disk_usage(ROOT).free,'app_builds':0,'sdk_builds':0,'ui_runs':0,'gate02':'NOT_EXECUTED'}
save('RESULT.json',result)
print(json.dumps({'status':result['status'],'result':str(E/'RESULT.json'),'sha256':digest(E/'RESULT.json'),'free_bytes':result['free_bytes']}),flush=True)
raise SystemExit(0 if result['status']=='PASS' else 1)
