import os,sys,json,argparse,fcntl,subprocess,tarfile
from pathlib import Path,PurePosixPath
sys.dont_write_bytecode=True
from metadata_observer_v2 import sha,snapshot,equivalence
B=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5');O=B/'failed-export-sharing-20261206'
A=O/'E3-archive02';T=O/'E3-restore01'
base=json.loads((A/'RESULT.json').read_bytes());put=json.loads((A/'put.json').read_bytes())
assert base['status']=='ENCRYPTED_ARCHIVE_PUT_VERIFIED_RESTORE_REQUIRED' and put['status']=='VERIFIED_OFFLOAD_OK'
assert put['sha256']==base['archive_sha256']=='78f7c644d270d01b6e34234df2d402a1814549816269e42ab67d7827b11577ae'
assert sha(A/'physical-before.json')==base['physical_manifest_sha256']=='b9fe55dda4bb8ce15ecd9d5329507d5670282e4e4ea4d9e293d17f8d876bfc8d'
source=Path(base['source']);folder=source.name
assert not T.exists() and T.resolve()==T and source.resolve()==source
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(O),project='otzaria',profile='failed-export-e3-fresh-encrypted-restore01',dependency_file=[]))
lock=(s.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=s.leases();peer=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers);growth=int(3.25*1024**3);free=s.free()
assert free>=peer+growth+4*1024**3,('CAPACITY_HOLD',free,peer,growth)
assert s.pinned(source) and (B/'.fleet-preserve').is_file()
T.mkdir()
def write(name,value):(T/name).write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
lease=s.STATE/'leases'/(plan['job_key']+'.json')
record={**plan,'state':'running','pid':os.getpid(),'started':s.utc(),'estimate_incremental_bytes':growth,'before_bytes':free,'ephemeral':False,'operation':'closed-e3-fresh-encrypted-restore-only'};s.atomic(lease,record)
result={'schema':'otzaria.failed-export-restore/1','status':'RUNNING','phase':'ORIGINAL_GET','started':s.utc(),'source':str(source),'source_changed':False,'replacement_permitted':False,'free_before':free,'peer_bytes':peer,'growth_bytes':growth,'lease':str(lease)}
write('RESULT.json',result)
def run(label,argv):
 start=s.utc()
 with (T/(label+'.stdout.log')).open('wb') as out,(T/(label+'.stderr.log')).open('wb') as err:
  child=subprocess.Popen(argv,stdout=out,stderr=err,start_new_session=True);record['child_pid']=child.pid;s.atomic(lease,record);result['child_pid']=child.pid;write('RESULT.json',result);rc=child.wait()
 write(label+'.command.json',{'argv':argv,'started':start,'finished':s.utc(),'returncode':rc});record.pop('child_pid',None);s.atomic(lease,record)
 assert rc==0,('COMMAND_FAILED',label,rc)
 return (T/(label+'.stdout.log')).read_text()
try:
 archive=T/'fresh-get-e3.tar.gz'
 raw=run('original-archive-get',['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B','/Users/m1/.local/bin/archive-object.py','get','--remote',put['remote'],'--sha256',put['sha256'],'--dest',str(archive)])
 got=json.loads(raw);assert got['status']=='VERIFIED_RESTORE_OK';assert sha(archive)==put['sha256'] and archive.stat().st_size==put['bytes']
 write('get.json',got);result.update(phase='RESTORE_METADATA_CONTAINER',archive_sha256=put['sha256'],archive_bytes=put['bytes']);write('RESULT.json',result)
 members=[]
 with tarfile.open(archive,'r:gz') as tf:
  for m in tf:
   p=PurePosixPath(m.name)
   assert not p.is_absolute() and '..' not in p.parts and (p.parts[0]==folder or m.name=='physical-before.json')
   assert m.isdir() or m.isfile(),('UNEXPECTED_ARCHIVE_KIND',m.name,m.type)
   members.append(m.name)
 assert len(members)==len(set(members))
 restored=T/'restored';restored.mkdir()
 run('restore-container',['/usr/bin/tar','-x','-p','--acls','--xattrs','--fflags','-f',str(archive),'-C',str(restored)])
 assert sha(restored/'physical-before.json')==base['physical_manifest_sha256']
 physical=json.loads((A/'physical-before.json').read_bytes())['files']
 result['phase']='VERIFY_FULL_METADATA_AND_BYTES';write('RESULT.json',result)
 recovered=snapshot(restored/folder);write('restored-physical.json',{'schema':'otzaria.failed-export-physical-metadata/1','files':recovered})
 left,right=equivalence(physical),equivalence(recovered)
 differences={k:{'expected':left.get(k),'actual':right.get(k)} for k in sorted(set(left)|set(right)) if left.get(k)!=right.get(k)}
 if differences:
  write('metadata-differences.json',differences);raise AssertionError(('RESTORED_METADATA_DIFFERS',len(differences),list(differences)[:10]))
 current=snapshot(source);assert current==physical,'ORIGINAL_CHANGED_SINCE_ARCHIVE'
 write('source-unchanged.json',{'sha256':sha(A/'physical-before.json'),'full_metadata_and_inode_unchanged':True})
 result.update(status='ENCRYPTED_FRESH_GET_FULL_METADATA_RESTORE_PASS',phase='TERMINAL',restored=str(restored/folder),files=sum(v['kind']=='file' for v in recovered.values()),entries=len(recovered),bytes=sum(v.get('bytes',0) for v in recovered.values()),birthtime_acl_xattrs_mode_mtime_uid_gid_flags_nlink=True,restore_complete=True,replacement_permitted=False,requires_second_archive_and_restore=True)
except BaseException as error:result.update(status='FAIL',phase_at_failure=result.get('phase'),phase='TERMINAL',error_type=type(error).__name__,error=str(error))
finally:
 result.update(finished=s.utc(),free_after=s.free());write('RESULT.json',result);record.update(state='finished',finished=s.utc(),exit_code=0 if result['status']=='ENCRYPTED_FRESH_GET_FULL_METADATA_RESTORE_PASS' else 1);record.pop('child_pid',None);s.atomic(lease,record)
print(json.dumps(result),flush=True)
raise SystemExit(0 if result['status']=='ENCRYPTED_FRESH_GET_FULL_METADATA_RESTORE_PASS' else 1)
