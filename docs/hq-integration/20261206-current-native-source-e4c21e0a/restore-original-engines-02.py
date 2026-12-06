from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys,tarfile
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
BASE=Path('/Users/m1/builds/otz-integration-release-82e3b3e5')
OUT=BASE/'resume-e4c21e0a-native-source-01/restore-original-engines-02'
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
from types import SimpleNamespace
plan=storage.plan(SimpleNamespace(workspace=str(ROOT),project='Maktabah / Otzaria',profile='otz-original-engine-restore-e4c21e0a-02',dependency_file=[]));lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()=='04ec272b5d80e7edd294b232560a0532311feaaf'
assert subprocess.check_output(['git','status','--porcelain=v1','--untracked-files=all'],cwd=ROOT)==b' M Vendor/HanlinSDK\n'
OUT.mkdir(exist_ok=False)
foreign=storage.leases();own=384*1024**2;required=own+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in foreign);assert shutil.disk_usage(ROOT).free>=required
rec={**plan,'state':'running','pid':os.getpid(),'owner':'/root/build_release','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'estimate_incremental_bytes':own,'before_bytes':shutil.disk_usage(ROOT).free,'required_bytes':required,'source_changed':False,'scope':'Restore only four missing exact archive members; original complete archive and installed framework guards remain required.'}
lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists();storage.atomic(lp,rec)
def save(name,v):(OUT/name).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
save('START.json',rec);rc=1
try:
 module=runpy.run_path(str(ROOT/'Scripts/CI/local_engine_artifacts.py'))
 review=module['load_review'](ROOT)
 restored=[]
 for name,row in review['engines'].items():
  archive=BASE/'local-engine-artifacts'/row['archive']['name']
  admitted=module['inspect_archive'](archive,row)
  framework=ROOT/row['destination']/row['framework']
  expected=row['framework_files']
  actual={p.relative_to(framework).as_posix():module['file_record'](p) for p in framework.rglob('*') if p.is_file()}
  assert set(actual)<=set(expected)
  assert all(expected[k]==v for k,v in actual.items())
  missing=sorted(set(expected)-set(actual))
  assert len(missing)==2 and all(p.endswith('.a') for p in missing)
  with tarfile.open(archive,'r:') as tar:
   for relative in missing:
    target=framework/relative;assert not target.exists()
    member=tar.getmember(row['framework']+'/'+relative);assert member.isfile()
    stream=tar.extractfile(member);h=hashlib.sha256();size=0
    with target.open('xb') as output:
     while True:
      chunk=stream.read(4*1024**2)
      if not chunk:break
      output.write(chunk);h.update(chunk);size+=len(chunk)
     output.flush();os.fsync(output.fileno())
    os.chmod(target,member.mode&0o777)
    assert {'bytes':size,'sha256':h.hexdigest()}==expected[relative]
    restored.append({'engine':name,'path':str(target),'relative':relative,**expected[relative],'archive':str(archive),'archive_sha256':admitted['sha256']})
  inspected=module['inspect_framework'](ROOT,row)
  save(name+'.json',{'archive':admitted,'installed':inspected,'app_acceptance':False})
 save('RESTORED.json',{'files':restored,'count':len(restored),'native_producer_rerun':False,'source_changed':False})
 assert len(restored)==4
 assert subprocess.check_output(['git','status','--porcelain=v1','--untracked-files=all'],cwd=ROOT)==b' M Vendor/HanlinSDK\n'
 rec.update(restored=restored,status='EXACT_ORIGINAL_ENGINE_ARCHIVES_RESTORED_AND_VERIFIED',native_build=False,runtime=False,upload=False)
 rc=0
finally:
 rec.update(state='finished',finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),exit_code=rc,after_bytes=shutil.disk_usage(ROOT).free);storage.atomic(lp,rec);save('RESULT.json',rec);lock.close();print(json.dumps(rec))
raise SystemExit(rc)
