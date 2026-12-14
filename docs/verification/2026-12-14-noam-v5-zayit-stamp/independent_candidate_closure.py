import os,pathlib,subprocess,json,datetime,time,hashlib
root=pathlib.Path('/Users/m1/builds/otz-noam-zayit-stamp-v5-7f1757a3-candidate01-mac2')
assert os.getuid()==501 and os.getgid()==20
rpath=root/'RESULT.json';data=rpath.read_bytes();result=json.loads(data)
assert result['runner_pid']==16947 and result['status']=='CANDIDATE_ALL_CASES_PASS'
assert result['variants']['candidate']['passed']==12 and result['variants']['candidate']['failed']==0 and result['variants']['candidate']['assertions']==24
assert result['completed_within_whole_budget'] and not result['terminal_errors']
known={int(k):v for k,v in result['known_owned_pid_start'].items()}
known[16947]=None  # Provider recorded runner PID; no unobserved birth is invented.
groups=set(result['owned_phase_groups'])
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def observe():
 p=subprocess.Popen(['/bin/ps','-axo','pid=,ppid=,pgid=,lstart=,comm='],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
 try:out,err=p.communicate(timeout=2)
 except BaseException:
  p.kill();p.communicate(timeout=1);raise
 assert p.returncode==0,err
 rows=[];seen=set()
 for line in out.splitlines():
  if not line.strip():continue
  f=line.split(None,8);assert len(f)==9
  pid,ppid,pgid=map(int,f[:3]);assert pid not in seen and min(pid,ppid,pgid)>=0;seen.add(pid)
  if pid in known or pgid in groups:
   rows.append({'pid':pid,'ppid':ppid,'pgid':pgid,'birth':' '.join(f[3:8]),'comm':f[8],'sameObservedIdentity':known.get(pid)==' '.join(f[3:8])})
 assert os.getpid() in seen
 return {'utc':now(),'remaining':rows,'processSnapshotComplete':True}
first=observe();time.sleep(.1);second=observe()
assert not first['remaining'] and not second['remaining']
pins={name:hashlib.sha256((root/name).read_bytes()).hexdigest() for name in result['source_input_sha256']}
assert pins==result['source_input_sha256']
assert hashlib.sha256((root/'run_mac_component.py').read_bytes()).hexdigest()=='7e42b435e385515735ea2711b3e3d21e4d051e13c599900ffc248ea360ef064b'
assert rpath.read_bytes()==data
receipt={'schema':'original-component-independent-closure-v1','owner':'agent-f9f5e97be4914298805813b89af55a4b','run':'chat-f2fe07f03b0942bc81f3fcc060643833','root':str(root),'controller':{'pid':16947,'pgid':None,'birth':None,'identityQualification':'Runner PID from original RESULT; birth/PG were not sampled. Both independent snapshots require this PID absent regardless of birth.'},'knownPIDBirth':known,'groups':sorted(groups),'resultSHA256':hashlib.sha256(data).hexdigest(),'first':first,'second':second,'sourcePins':pins,'controllerSHA256':'7e42b435e385515735ea2711b3e3d21e4d051e13c599900ffc248ea360ef064b','physicallyClosed':True,'futureRAMBytes':0,'futureNEWBytes':0,'retainedArtifactsDeleted':False,'scope':'Only recorded exact own controller/descendants/groups; no foreign process, source, simulator, lease or cache modified'}
p=root/'INDEPENDENT-CLOSURE.json';assert not p.exists();b=(json.dumps(receipt,indent=2)+'\n').encode();p.write_bytes(b);assert p.read_bytes()==b
print(json.dumps({'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'receipt':receipt}))
