#!/opt/homebrew/opt/python@3.12/libexec/bin/python3
"""Own one exact original HQ Debug app build; preserve original compiler and admission gates."""
import argparse,ctypes,datetime,fcntl,hashlib,json,os,pathlib,platform,shutil,signal,stat,subprocess,sys,time,types
from contextlib import contextmanager
P=Path=pathlib.Path
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def atomic(path,value):
 tmp=path.with_name(path.name+'.tmp-'+str(os.getpid()))
 with tmp.open('x') as f:json.dump(value,f,sort_keys=True,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
 tmp.replace(path)
def digest(path):
 h=hashlib.sha256()
 with path.open('rb') as f:
  for b in iter(lambda:f.read(4*1024**2),b''):h.update(b)
 return h.hexdigest()
def owned(root,relative,exists=True):
 p=P(relative)
 assert not p.is_absolute() and p.parts and all(x not in ('.','..') for x in p.parts)
 path=root/p
 assert path.resolve().is_relative_to(root) and not any(v.is_symlink() for v in (path,*path.parents) if v.is_relative_to(root))
 assert not exists or path.exists()
 return path
def preserved_failure(root,s):
 assert s['preparedCompileManifest']=='build/hq11-preserved-9227dcfc04/capture.json'
 assert s['preparedCompileSHA256']=='dbfdb82a48238e48bca81911327122b175bcbbec80932c62aa728fa02cb99a82'
 path=owned(root,s['preparedCompileManifest'])
 assert digest(path)==s['preparedCompileSHA256']
 v=json.loads(path.read_bytes())
 assert v['schema']=='otzaria.original-prepared-compiler-retry/1' and v['status']=='ORIGINAL_PREPARATION_CAPTURED_AFTER_COMPILER_FAILURE'
 assert v['root']==str(root) and v['captured_checkout_sha']=='2bf288ebceb5a6e4e8c2e6818de964462d2ea18e'
 assert v['app_build_accepted'] is False and v['runtime_accepted'] is False
 assert v['helper_sha256']==digest(owned(root,'Scripts/CI/prepared_compile_retry.py'))=='b8da910fc60eefadaaa7be4f4ee34bba7dec114717334019afb77082905792e8'
 old=owned(root,v['prior_build']['path'])
 assert digest(old)==v['prior_build']['sha256']=='3aefdbf65ac6e45ea4812961a7b518055c335e5c43814d8c68dfc9c24849dfd0'
 assert digest(owned(root,'build/hq-stage2/result.json'))==digest(old)
 prior=json.loads(old.read_bytes())
 assert prior['status']=='FAILED' and prior['runtime']=='NOT_RUN' and prior['archive'] is False and prior['distribution'] is False
 assert v['compiler_command']==prior['commands'][-1]
 return v
def current_capacity_observation(path,root,expected,capacity):
 raw=owned(root,path.relative_to(root).as_posix()).read_bytes()
 if b'\n' not in raw:return None
 complete=raw.rsplit(b'\n',1)[0]
 if not complete.strip():return None
 row=json.loads(complete.splitlines()[-1])
 assert row['checkout_sha']==expected
 plan_path=P(row['plan'])
 assert plan_path.parent==capacity and plan_path.is_file() and not plan_path.is_symlink()
 assert row['plan_sha256']==digest(plan_path)
 return row
def rename_exclusive(source_parent, source_name, target_parent, target_name):
    """Actual Darwin SDK renameatx_np, RENAME_EXCL: never replace a leaf.

    sys/stdio.h SHA a8078ae1cba1a46a66d0de6fe7f13bbc969cdb7e78fc2d4b9a5c5cdaaf16126b:
    line 37 RENAME_EXCL=0x4; line 53 declares the five-argument API.
    Callers pass already verified physical directory descriptors and basenames.
    """
    for name in (source_name, target_name):
        require(isinstance(name, str) and name not in ("", ".", "..")
                and Path(name).name == name and "\x00" not in name, "Invalid custody leaf name")
    library = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True)
    rename = library.renameatx_np
    rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
    rename.restype = ctypes.c_int
    if rename(source_parent, os.fsencode(source_name), target_parent, os.fsencode(target_name), 0x4) != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), source_name + " -> " + target_name)

def descriptor_identity(parent, name):
    """Identity read through an anchored parent, never through a leaf alias."""
    info = os.stat(name, dir_fd=parent, follow_symlinks=False)
    def fields(value):
        return (value.st_dev, value.st_ino, value.st_mode, value.st_uid, value.st_gid,
                value.st_size, value.st_mtime_ns)
    require(stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode) or stat.S_ISDIR(info.st_mode),
            "Unsupported custody node")
    link = os.readlink(name, dir_fd=parent) if stat.S_ISLNK(info.st_mode) else None
    checksum = None
    if stat.S_ISREG(info.st_mode):
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        with os.fdopen(fd, "rb") as stream:
            require(fields(os.fstat(stream.fileno())) == fields(info), "Custody file changed before read")
            checksum = hashlib.file_digest(stream, "sha256").hexdigest()
            require(fields(os.fstat(stream.fileno())) == fields(info), "Custody file changed during read")
    require(fields(os.stat(name, dir_fd=parent, follow_symlinks=False)) == fields(info),
            "Custody leaf was replaced during identity read")
    return {"device": info.st_dev, "inode": info.st_ino, "mode": stat.S_IMODE(info.st_mode),
            "uid": info.st_uid, "gid": info.st_gid, "bytes": info.st_size,
            "mtime_ns": info.st_mtime_ns, "symlink": link, "sha256": checksum}

def group_members(group):
    raw = subprocess.check_output(["/bin/ps", "-axo", "pid=,pgid=,stat="], text=True, timeout=10)
    return [int(parts[0]) for line in raw.splitlines() if len(parts := line.split()) == 3
            and int(parts[1]) == group and not parts[2].startswith("Z")]

def require(value,message):
 if not value:raise RuntimeError(message)
def parent_fields(info):
 return (info.st_dev,info.st_ino,stat.S_IMODE(info.st_mode),info.st_uid,info.st_gid)
def parent_snapshot(paths):
 result={}
 for path in paths:
  require(path.is_absolute() and path==P(os.path.normpath(path)),'Noncanonical custody path')
  for parent in reversed(path.parents):
   info=parent.lstat()
   require(stat.S_ISDIR(info.st_mode) and not stat.S_ISLNK(info.st_mode),'Aliased custody ancestor')
   fields=parent_fields(info)
   require(str(parent) not in result or result[str(parent)]==fields,'Custody ancestor changed during snapshot')
   result[str(parent)]=fields
 return result
@contextmanager
def anchored_parent(path,parents):
 fd=os.open('/',os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
 try:
  current=P('/')
  require(parent_fields(os.fstat(fd))==parents[str(current)],'Physical root changed')
  for component in path.parent.parts[1:]:
   following=os.open(component,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=fd)
   os.close(fd);fd=following;current=current/component
   require(parent_fields(os.fstat(fd))==parents[str(current)],'Physical custody parent changed')
  yield fd
 finally:os.close(fd)
def receipt_exclusive(parent,name,value):
 require(P(name).name==name and name not in ('','.','..'),'Invalid receipt leaf')
 fd=os.open(name,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600,dir_fd=parent)
 with os.fdopen(fd,'w') as stream:
  json.dump(value,stream,sort_keys=True,indent=2);stream.write('\n');stream.flush();os.fsync(stream.fileno())
def identity(path):
 parents=parent_snapshot([path])
 with anchored_parent(path,parents) as fd:return descriptor_identity(fd,path.name)
def preserve_capacity_observation(root,out,capture):
 relative='build/hq-stage2/compiler-capacity-observations.jsonl'
 path=owned(root,relative)
 saved_name=capture['prior_evidence']+'/compiler-capacity-observations.jsonl'
 saved=owned(root,saved_name)
 custody=out/'prior-compiler-capacity-observation';target=custody/path.name
 parents=parent_snapshot([path,saved,out/'PRIOR-CAPACITY-OBSERVATION-BEFORE.json'])
 expected=capture['evidence_inventory'][saved_name]
 with anchored_parent(path,parents) as source_parent, anchored_parent(saved,parents) as saved_parent, anchored_parent(out/'receipt.json',parents) as out_parent:
  archived=descriptor_identity(saved_parent,saved.name)
  require(expected['kind']=='file' and archived['sha256']==expected['sha256'] and archived['bytes']==expected['bytes'] and archived['mode']==expected['mode'],'Captured original observation differs')
  before=descriptor_identity(source_parent,path.name)
  require(before['sha256']==expected['sha256'] and before['bytes']==expected['bytes'] and before['mode']==expected['mode'],'Live original observation differs')
  os.mkdir(custody.name,mode=0o700,dir_fd=out_parent)
  created=os.stat(custody.name,dir_fd=out_parent,follow_symlinks=False)
  require(stat.S_ISDIR(created.st_mode),'Custody directory replaced')
  parents[str(custody)]=parent_fields(created)
  receipt={'status':'ORIGINAL_OBSERVATION_VERIFIED_BEFORE_EXCLUSIVE_MOVE','original_path':str(path),'historical_path':str(target),'captured_path':str(saved),'identity':before,'original_compiler_gate_unchanged':True}
  receipt_exclusive(out_parent,'PRIOR-CAPACITY-OBSERVATION-BEFORE.json',receipt)
  with anchored_parent(target,parents) as target_parent:
   require(os.fstat(source_parent).st_dev==os.fstat(target_parent).st_dev,'Custody crosses filesystems')
   require(descriptor_identity(source_parent,path.name)==before,'Original observation changed before move')
   # Directory descriptors anchor both sides. RENAME_EXCL never replaces a destination.
   rename_exclusive(source_parent,path.name,target_parent,target.name)
   after=descriptor_identity(target_parent,target.name)
   receipt.update(status='ORIGINAL_OBSERVATION_RETAINED_EXACT_INODE' if after==before else 'FOREIGN_SOURCE_RETAINED_FAIL_CLOSED',retained_identity=after,retained_at=now())
   receipt_exclusive(out_parent,'PRIOR-CAPACITY-OBSERVATION-AFTER.json',receipt)
   require(after==before,'Another physical source was moved; preserve it in custody and stop')
   # Catch a parent-path replacement while keeping the moved original through anchored FDs.
   with anchored_parent(path,parents) as verify_source, anchored_parent(target,parents) as verify_target:
    try:os.stat(path.name,dir_fd=verify_source,follow_symlinks=False)
    except FileNotFoundError:pass
    else:raise RuntimeError('A foreign observation appeared after exclusive custody move')
    require(descriptor_identity(verify_target,target.name)==before,'Retained observation changed')
 return receipt
class OwnedChild:
 def __init__(self,record,publish):
  self.record=record;self.publish=publish;self.child=None;self.group=None
 def forward(self,signum=signal.SIGINT):
  if self.group is None:return
  try:os.killpg(self.group,signum)
  except ProcessLookupError:pass
  except OSError as error:self.record['owned_signal_error']=type(error).__name__+': '+str(error)
 def launch(self,argv,cwd,env,log):
  require(self.child is None and self.group is None,'Another child already owned')
  previous={n:signal.getsignal(n) for n in (signal.SIGINT,signal.SIGTERM)}
  pending=[]
  def defer(signum,frame):pending.append(signum)
  for n in previous:signal.signal(n,defer)
  try:
   # Parent-only handlers defer interruption through ownership registration.
   # Signal masks are unchanged, so the new exec child has normal cancellation.
   self.child=subprocess.Popen(argv,cwd=cwd,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   self.group=self.child.pid
   self.record.update(child_pid=self.child.pid,child_process_group=self.group)
   self.publish()
  finally:
   for n,handler in previous.items():signal.signal(n,handler)
   for n in pending:signal.raise_signal(n)
  return self.child
 def remaining(self):
  if self.group is None:return []
  require(self.group>1 and self.group!=os.getpgrp(),'Invalid owned process group')
  return group_members(self.group)
 def stop(self):
  if self.group is None:return []
  actions=[]
  for signum,seconds in ((signal.SIGINT,120),(signal.SIGTERM,60),(signal.SIGKILL,5)):
   try:remaining=self.remaining()
   except BaseException as error:
    remaining=None;self.record['owned_group_observation_error']=type(error).__name__+': '+str(error)
   if remaining==[]:break
   self.forward(signum);actions.append({'signal':int(signum),'at':now(),'process_group':self.group})
   deadline=time.monotonic()+seconds
   while time.monotonic()<deadline:
    if self.child is not None:self.child.poll()
    try:
     if self.remaining()==[]:break
    except BaseException:pass
    time.sleep(0.2)
  self.record.setdefault('owned_group_termination',[]).extend(actions)
  try:remaining=self.remaining()
  except BaseException as error:
   remaining=None;self.record['owned_group_observation_error']=type(error).__name__+': '+str(error)
  self.record['remaining_owned_child_pids']=remaining
  return remaining
 def hold_until_closed(self):
  # This is the original supervisor retaining its real workspace lock/lease.
  # It never releases ownership while a writer is live or its state is unknown.
  remaining=self.stop()
  while remaining is None or remaining:
   self.record.update(state='running',owned_group_hold=True,remaining_owned_child_pids=remaining)
   try:self.publish()
   except BaseException as error:print('OWNED_GROUP_HOLD_RECEIPT_ERROR '+str(error),flush=True)
   time.sleep(5)
   if self.child is not None:self.child.poll()
   try:remaining=self.remaining()
   except BaseException:remaining=None
  self.record.update(owned_group_hold=False,remaining_owned_child_pids=[])
  return []

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--spec',required=True);a=ap.parse_args()
 sp=P(a.spec).resolve(strict=True);s=json.loads(sp.read_bytes());out=sp.parent;root=P(s['workspace']).resolve(strict=True)
 assert platform.system()=='Darwin' and not (out/'SUPERVISOR-RESULT.json').exists()
 expected=s['expectedSHA'];assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
 assert digest(P(s['fullSourceResultPath']))==s['fullSourceResultSHA256']
 assert digest(P(s['sourceReviewPath']))==s['sourceReview']
 for n in ['GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT','RUNTIME27_RELEASE_STAGE','RUNTIME27_LOCAL_CONTEXT','RUNTIME27_LOCAL_CONTEXT_SHA256']:
  assert not os.environ.get(n),n
 assert digest(root/'Scripts/CI/hq-stage2-focused-apple.py')=='a094ecf2f3d07351ad752c3a680d59f5136d005324e0cc72e185e89d2c3e074a'
 assert digest(root/'Scripts/CI/original-editor-application50b-debug03.inputs.json')=='7faf1e90de35290158024edd351b035220e0d49ada4bc2e4635f0b2b41e2ee3a'
 assert (s['initialPreparationGrowthBytes'],s['compilerRemainingBytes'],s['marginBytes'],s['maximumElapsedSeconds'])==(5*1024**3,10*1024**3,4*1024**3,9000),'Original capacity and finite deadline must remain unchanged'
 capture=preserved_failure(root,s)
 sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
 plan=storage.plan(types.SimpleNamespace(workspace=str(root),project='Maktabah / Otzaria',profile='original-hq-debug-app-9227dcfc-12',dependency_file=[str(root/'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved')]))
 lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists()
 assert storage.pinned(root)
 foreign=[v for v in storage.leases() if v.get('workspace')!=str(root)]
 for index, observed in enumerate(foreign):
  if observed.get('job_key') and observed.get('profile'):
   continue
  matches=[]
  for lease_path in (storage.STATE/'leases').glob('*.json'):
   if lease_path.is_symlink() or not lease_path.is_file():continue
   try:
    actual=json.loads(lease_path.read_bytes())
   except (OSError,ValueError):continue
   if actual==observed:matches.append(lease_path)
  assert len(matches)==1,'Cannot bind live foreign capacity record to its actual lease file'
  foreign[index]={**observed,'job_key':observed.get('job_key') or matches[0].stem,'profile':observed.get('profile') or matches[0].stem,'observed_lease_path':str(matches[0])}
 remaining=sum(max(0,int(v.get('estimate_incremental_bytes',0))) for v in foreign)
 own=s['initialPreparationGrowthBytes'];margin=s['marginBytes'];available=shutil.disk_usage(root).free
 capacity=root/'build/hq-debug-app-9227dcfc-12-capacity';assert not capacity.exists();capacity.mkdir()
 cp={'schema':'otzaria.compiler-capacity-plan/1','checkout_sha':expected,'revision':1,'phase_authorized':False,'compiler_remaining_bytes':s['compilerRemainingBytes'],'margin_bytes':margin,'other_phases':[{'phase':v.get('profile',v['job_key']),'remaining_bytes':max(0,int(v.get('estimate_incremental_bytes',0))),'evidence':'Live original mac-storage lease '+v['job_key']} for v in foreign],'reason':'Initial preparation only. The original compiler gate remains held until root rechecks actual preparation, free bytes and peer leases. Compiler forecast retains original measured8.05GB SDK outputs plus additional app/UI/native module headroom.'}
 atomic(capacity/'0001.json',cp)
 cmd=[sys.executable,'-B','Scripts/CI/hq-stage2-focused-apple.py','--build-for-testing','--derived-data','build/DerivedData','--simulator-data-profile','miniTest10','--original-editor-admission','Scripts/CI/original-editor-application50b-debug03.inputs.json','--local-engine-artifacts',s['localEngineArtifacts'],'--compiler-capacity-plans',str(capacity),'--prepared-compile-manifest',s['preparedCompileManifest'],'--prepared-compile-sha256',s['preparedCompileSHA256']]
 rec={**plan,'state':'preparing','pid':os.getpid(),'owner':'/root/build_release','conversation_id':'conv-9227dcfc3ed74da0baa2c7a3511287d1','started':now(),'expected_sha':expected,'argv':cmd,'phase':'original-HQ-input-preparation','estimate_incremental_bytes':own,'before_bytes':available,'margin_bytes':margin,'foreign_growth':remaining,'initial_required_bytes':own+margin+remaining,'spec_sha256':digest(sp),'supervisor_sha256':digest(P(__file__)),'capacity_plan_directory':str(capacity),'maximum_elapsed_seconds':s['maximumElapsedSeconds'],'app_acceptance':False,'release_acceptance':False}
 atomic(out/'INITIAL-CAPACITY.json',{**rec,'foreign_leases':foreign})
 if available<own+margin+remaining:
  rec.update(state='held',finished=now(),reason='INITIAL_PHASE_CAPACITY');atomic(out/'SUPERVISOR-RESULT.json',rec);lock.close();return 75
 rec['state']='running';storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
 env=os.environ.copy();env.pop('SDKROOT',None);env.update(s['environment']);env['EXPECTED_CHECKOUT_SHA']=expected;env['PYTHONDONTWRITEBYTECODE']='1'
 child=None;rc=125;start=time.monotonic();signals=[]
 def publish_owned():
  storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
 owner=OwnedChild(rec,publish_owned)
 def forward(signum,frame):
  signals.append({'signal':signum,'at':now()})
  owner.forward(signal.SIGINT)
 signal.signal(signal.SIGINT,forward);signal.signal(signal.SIGTERM,forward)
 try:
  assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
  capture=preserved_failure(root,s)
  rec['prior_capacity_observation']=preserve_capacity_observation(root,out,capture)
  with (out/'hq.stdout.log').open('xb') as log:
   assert not signals,'Do not launch a new child after an interruption'
   child=owner.launch(cmd,root,env,log)
   if signals:raise RuntimeError('Owned launch cancelled after child ownership registration')
   original_capacity=root/'build/hq-stage2/compiler-capacity-observations.jsonl'
   while child.poll() is None:
    if signals:raise RuntimeError('Owned original HQ cancelled')
    if original_capacity.exists() and rec['phase']=='original-HQ-input-preparation':
     observed=current_capacity_observation(original_capacity,root,expected,capacity)
     if observed is not None:
      rec['first_current_capacity_observation']=observed
      rec.update(phase='original-compiler-capacity-gate-and-build',estimate_incremental_bytes=s['compilerRemainingBytes'])
      storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
    low_space=shutil.disk_usage(root).free<margin
    if low_space or time.monotonic()-start>s['maximumElapsedSeconds']:
     rec['supervisor_stop_reason']='OS_MARGIN_REACHED' if low_space else 'EXPLICIT_FINITE_DEADLINE'
     rec['supervisor_deadline_reached']=now()
     raise RuntimeError('Owned original HQ execution stopped: '+rec['supervisor_stop_reason'])
    time.sleep(5)
   rc=child.returncode
 except BaseException as e:
  rec['supervisor_error']=type(e).__name__+': '+str(e)
  if owner.child is not None and owner.child.returncode is not None:rc=owner.child.returncode or 1
 finally:
  # Child group closure, including descendants after leader exit, precedes
  # any terminal lease state or workspace unlock.
  try:remaining=owner.remaining()
  except BaseException:remaining=None
  if remaining is None or remaining:
   if rc==0:rc=1;rec['supervisor_error']='Owned process group remained after child result'
   owner.hold_until_closed()
  if owner.child is not None:owner.child.poll()
  alive=False
  rec.update(state='running' if alive else 'finished',finished=None if alive else now(),exit_code=rc,child_still_alive=alive,elapsed_seconds=round(time.monotonic()-start,3),signals=signals,free_bytes_after=shutil.disk_usage(root).free)
  result=root/'build/hq-stage2/result.json'
  if result.exists():
   try:
    raw=result.read_bytes();v=json.loads(raw)
    rec['original_hq_result']={'path':str(result),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),**{k:v.get(k) for k in ['status','scope','checkout_sha','error','runtime','archive','distribution']}}
    rec['original_hq_result_current_attempt']=v.get('checkout_sha')==expected
    if rc==0 and not rec['original_hq_result_current_attempt']:rc=1;rec.update(exit_code=1,supervisor_error='HQ result belongs to an earlier checkout')
   except (OSError,ValueError,TypeError,AttributeError) as error:
    rec['original_hq_result_read_error']=type(error).__name__+': '+str(error)
    if rc==0:rc=1;rec['exit_code']=1
  if not alive:rec.update(child_pid=None,estimate_incremental_bytes=0)
  storage.atomic(lp,rec);atomic(out/'SUPERVISOR-RESULT.json',rec);storage.log({'action':'original-hq-debug-app-finished',**rec});lock.close()
 return rc if rc>=0 else 128-rc
if __name__=='__main__':raise SystemExit(main())