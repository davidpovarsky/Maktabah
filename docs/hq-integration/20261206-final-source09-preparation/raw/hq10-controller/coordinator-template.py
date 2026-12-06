from pathlib import Path
import datetime,hashlib,json,os,re,shutil,subprocess,sys,time,traceback
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
OUT=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/runtime-execution/hq-debug-app-e4c21e0a-10')
HEAD='2bf288ebceb5a6e4e8c2e6818de964462d2ea18e'
CAP=ROOT/'build/hq-debug-app-e4c21e0a-10-capacity';OBS=ROOT/'build/hq-stage2/compiler-capacity-observations.jsonl'
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def atomic(p,v):
 q=p.with_name(p.name+'.tmp-'+str(os.getpid()));q.write_text(json.dumps(v,sort_keys=True,indent=2)+'\n');q.replace(p)
def live(pid):
 try:os.kill(pid,0);return True
 except ProcessLookupError:return False
def normalize(v):
 if v.get('job_key') and v.get('profile'):return v
 matches=[]
 for p in (storage.STATE/'leases').glob('*.json'):
  if p.is_symlink() or not p.is_file():continue
  try:q=json.loads(p.read_bytes())
  except (OSError,ValueError):continue
  if q==v:matches.append(p)
 assert len(matches)==1,'Live foreign record cannot be bound to its actual lease file'
 return {**v,'job_key':v.get('job_key') or matches[0].stem,'profile':v.get('profile') or matches[0].stem,'observed_lease_path':str(matches[0])}
def unaccounted_native_processes(foreign):
 raw=subprocess.check_output(['/bin/ps','-axo','pid,ppid,command'],text=True,timeout=15)
 rows={}
 for line in raw.splitlines()[1:]:
  fields=line.strip().split(None,2)
  if len(fields)==3 and fields[0].isdigit() and fields[1].isdigit():rows[int(fields[0])]={'ppid':int(fields[1]),'command':fields[2]}
 def descends(pid,owners):
  seen=set()
  while pid and pid not in seen:
   if pid in owners:return True
   seen.add(pid);pid=rows.get(pid,{}).get('ppid',0)
  return False
 result=[]
 for pid,row in rows.items():
  command=row['command']
  if not re.search(r'/(?:xcodebuild|swiftc|swift-frontend|clang|clang\+\+)\s',command):continue
  if descends(pid,{__SUPERVISOR_PID__,__HQ_PID__}):continue
  accounted=False
  for peer in foreign:
   owners={int(peer[k]) for k in ['pid','child_pid'] if peer.get(k)}
   roots=[peer.get(k) for k in ['workspace','derived','sources'] if peer.get(k)]
   if descends(pid,owners) or any(str(root) in command for root in roots):
    accounted=True;break
  if not accounted:result.append({'pid':pid,'ppid':row['ppid'],'command_sha256':hashlib.sha256(command.encode()).hexdigest(),'command_prefix':command[:512]})
 return result
record={'owner':'/root/build_release','supervisor_pid':__SUPERVISOR_PID__,'hq_pid':__HQ_PID__,'observer_pid':os.getpid(),'source':HEAD,'started':now(),'compiler_remaining_bytes':10737418240,'margin_bytes':4294967296,'acceptance_gates_changed':False}
atomic(OUT/'COMPILER-COORDINATOR-START.json',record)
try:
 deadline=time.monotonic()+2700
 while time.monotonic()<deadline:
  assert live(__SUPERVISOR_PID__) and live(__HQ_PID__),'Original HQ owner exited; no admission'
  assert not (OUT/'SUPERVISOR-RESULT.json').exists(),'Original HQ already closed'
  running=json.loads((OUT/'RUNNING.json').read_bytes())
  assert running['pid']==__SUPERVISOR_PID__ and running['child_pid']==__HQ_PID__ and running['expected_sha']==HEAD
  if not OBS.exists() or running['phase']!='original-compiler-capacity-gate-and-build':
   atomic(OUT/'COMPILER-COORDINATOR-OBSERVATION.json',{**record,'observed_at':now(),'state':'WAITING_FOR_ORIGINAL_INPUT_PREPARATION'})
   time.sleep(15);continue
  current=json.loads(OBS.read_text().splitlines()[-1])
  assert current['status']=='PHASE_ADMISSION_WAIT' and current['phase_authorized'] is False
  assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()==HEAD
  observed=storage.leases();own=[x for x in observed if x.get('workspace')==str(ROOT)]
  assert len(own)==1 and own[0]['pid']==__SUPERVISOR_PID__ and own[0]['child_pid']==__HQ_PID__
  assert own[0]['estimate_incremental_bytes']==10737418240
  foreign=[normalize(x) for x in observed if x.get('workspace')!=str(ROOT)]
  required=10737418240+4294967296+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in foreign)
  free=shutil.disk_usage(ROOT).free
  unknown=unaccounted_native_processes(foreign)
  observation={**record,'observed_at':now(),'state':'WAITING_FOR_ACTUAL_FOREIGN_RESERVATION' if unknown else 'ACTUAL_CAPACITY_READY' if free>=required else 'WAITING_FOR_ACTUAL_CAPACITY','unaccounted_native_processes':unknown,'actual_free_bytes':free,'required_bytes':required,'foreign_leases':foreign,'original_capacity_observation':current}
  atomic(OUT/'COMPILER-COORDINATOR-OBSERVATION.json',observation)
  if free<required or unknown:time.sleep(15);continue
  initial=json.loads((CAP/'0001.json').read_bytes());assert initial['revision']==1 and initial['checkout_sha']==HEAD and initial['phase_authorized'] is False and initial['compiler_remaining_bytes']==10737418240 and initial['margin_bytes']==4294967296
  assert sorted(p.name for p in CAP.iterdir())==['0001.json']
  final={**initial,'revision':2,'phase_authorized':True,'other_phases':[{'phase':x['profile']+' '+x['job_key'],'remaining_bytes':max(0,int(x.get('estimate_incremental_bytes',0))),'evidence':'Actual live original mac-storage lease '+x.get('observed_lease_path',str(storage.STATE/'leases'/(x['job_key']+'.json')))} for x in foreign],'reason':'Original input preparation reached its unchanged compiler wait. Same-source owner__SUPERVISOR_PID__/HQ__HQ_PID__ is live; fresh actual capacity includes unchanged10GiB compiler forecast,4GiB OS margin,and every observed live peer forecast. Original compiler performs its own fresh actual-byte recheck.'}
  target=CAP/'0002.json'
  with target.open('x') as f:json.dump(final,f,sort_keys=True,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
  atomic(OUT/'COMPILER-COORDINATOR-RESULT.json',{**observation,'status':'ORIGINAL_COMPILER_PHASE_AUTHORIZED','plan':str(target),'plan_sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'finished':now()})
  print(json.dumps({'status':'ORIGINAL_COMPILER_PHASE_AUTHORIZED','actual_free_bytes':free,'required_bytes':required,'plan':str(target)}),flush=True)
  break
 else:raise TimeoutError('Original input/capacity wait exceeded45minutes; no plan written')
except BaseException as error:
 atomic(OUT/'COMPILER-COORDINATOR-RESULT.json',{**record,'status':'NO_ADMISSION','error':type(error).__name__+': '+str(error),'finished':now()})
 traceback.print_exc();raise
