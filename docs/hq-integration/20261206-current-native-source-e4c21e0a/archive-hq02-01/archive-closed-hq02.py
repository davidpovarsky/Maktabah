from pathlib import Path
import datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,time
ROOT=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01')
OUT=ROOT/'archive-hq02-01'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,v): (OUT/name).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as storage
from types import SimpleNamespace
plan=storage.plan(SimpleNamespace(workspace=str(OUT),project='Maktabah / Otzaria',profile='otz-hq02-custody-archive-e4c21e0a-01',dependency_file=[]))
foreign=storage.leases();required=768*1024**2+4*1024**3+sum(max(0,int(v.get('estimate_incremental_bytes',0))) for v in foreign)
assert shutil.disk_usage(OUT).free>=required,'Archive capacity not admitted'
rec={**plan,'state':'running','pid':os.getpid(),'started':now(),'owner':'/root/build_release','conversation_id':'conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3','estimate_incremental_bytes':768*1024**2,'before_bytes':shutil.disk_usage(OUT).free,'required_bytes':required,'source_deleted':False}
lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists();storage.atomic(lp,rec);save('START.json',rec)
rc=1
try:
 source=OUT/'hq02-original-68023.tar.gz'
 command=['/usr/bin/tar','-czf',str(source),'failed-original-hq02','generated-inputs','CUSTODY-PLAN.json','CUSTODY-VERIFIED.json','RESULT.json']
 save('PACK-COMMAND.json',{'argv':command,'cwd':str(ROOT),'scope':'Only closed HQ02 files and exact13 generated outputs; active new-source preparation excluded.'})
 with (OUT/'pack.log').open('xb') as log:subprocess.run(command,cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=600)
 h=hashlib.sha256()
 with source.open('rb') as f:
  for chunk in iter(lambda:f.read(4*1024**2),b''):h.update(chunk)
 rec.update(source=str(source),source_bytes=source.stat().st_size,source_sha256=h.hexdigest())
 command=[sys.executable,'/Users/m1/.local/bin/archive-object.py','put','--category','evidence','--subpath','Otzaria/2026-12-06/e4c21e0a/hq02-original-68023.tar.gz','--source',str(source)]
 save('PUT-COMMAND.json',{'argv':command});storage.atomic(lp,rec)
 with (OUT/'archive-put.stdout').open('xb') as stdout,(OUT/'archive-put.stderr').open('xb') as stderr:
  child=subprocess.Popen(command,stdout=stdout,stderr=stderr);rec['child_pid']=child.pid;storage.atomic(lp,rec);rc=child.wait(timeout=1800)
 rec.update(status='ARCHIVE_HELPER_COMPLETED' if rc==0 else 'ARCHIVE_HELPER_FAILED',archive_helper_exit_code=rc)
except BaseException as e:rec.update(error=type(e).__name__+': '+str(e));rc=1
finally:
 rec.update(state='finished',finished=now(),exit_code=rc,after_bytes=shutil.disk_usage(OUT).free);storage.atomic(lp,rec);save('RESULT.json',rec);print(json.dumps(rec),flush=True)
raise SystemExit(rc)
