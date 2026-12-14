import os,pathlib,subprocess,json,datetime,time,hashlib
root=pathlib.Path('/Users/m1/builds/otz-noam-snippet-boundary-v5-7f1757a3-attempt01-mac2')
assert os.getuid()==501 and os.getgid()==20
rpath=root/'RESULT.json';data=rpath.read_bytes();result=json.loads(data)
assert result['runner_pid']==97872 and result['status']=='RED_GREEN_AND_LITERAL_PASS'
assert result['variants']['baseline']['passed']==6 and result['variants']['candidate']['passed']==24 and result['variants']['literal']['passed']==15
assert result['completed_within_whole_budget'] and not result['terminal_errors']
known={int(k):v for k,v in result['known_owned_pid_start'].items()}
known[97872]='Mon Dec 14 19:57:19 2026'
groups=set(result['owned_phase_groups'])|{97872}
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
assert hashlib.sha256((root/'run_mac_component.py').read_bytes()).hexdigest()=='3c977c06a0dd4e21b56068486ba3744af8b5660e5c89cb183303270954dfc517'
assert rpath.read_bytes()==data
receipt={'schema':'original-component-independent-closure-v1','owner':'agent-f9f5e97be4914298805813b89af55a4b','run':'chat-f2fe07f03b0942bc81f3fcc060643833','root':str(root),'controller':{'pid':97872,'pgid':97872,'birth':known[97872]},'knownPIDBirth':known,'groups':sorted(groups),'resultSHA256':hashlib.sha256(data).hexdigest(),'first':first,'second':second,'sourcePins':pins,'controllerSHA256':'3c977c06a0dd4e21b56068486ba3744af8b5660e5c89cb183303270954dfc517','physicallyClosed':True,'futureRAMBytes':0,'futureNEWBytes':0,'retainedArtifactsDeleted':False,'scope':'Only recorded exact own controller/descendants/groups; no foreign process, source, simulator, lease or cache modified'}
p=root/'INDEPENDENT-CLOSURE.json';assert not p.exists();b=(json.dumps(receipt,indent=2)+'\n').encode();p.write_bytes(b);assert p.read_bytes()==b
print(json.dumps({'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'receipt':receipt}))
