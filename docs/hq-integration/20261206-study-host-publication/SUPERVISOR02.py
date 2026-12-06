from pathlib import Path
import sys,os,json,hashlib,subprocess,fcntl,importlib.util,types,re,time
sys.dont_write_bytecode=True
packet=json.loads(sys.argv[1]);base=Path('/Users/m1/builds/otz-study-host-publication-native02-e4c21e0a')
assert not base.exists();base.mkdir()
destination=base/'source';destination.mkdir()
for name,item in packet['files'].items():
 data=item['source'].encode();assert len(data)==item['bytes'] and hashlib.sha256(data).hexdigest()==item['sha256']
 target=destination/name;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data)
(base/'SOURCE-COMMIT.json').write_text(json.dumps({'commit':packet['commit'],'files':{k:{n:v[n] for n in ['bytes','sha256']} for k,v in packet['files'].items()}},indent=2)+'\n')
sup=base/'supervisor02';sup.mkdir();tmp=base/'tmp';tmp.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
spec=importlib.util.spec_from_file_location('mac_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-host-publication-native02',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=[x for x in m.leases() if x.get('workspace')!=str(base)];own=512*1024**2;free=m.free();future_copy=6*1024**3;future_app=10*1024**3;required=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)+own+4*1024**3+future_copy+future_app
vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'^Pages '+n+r':\s+(\d+)\.',vm,re.M).group(1)) for n in ['free','inactive','speculative'])*page
processes=subprocess.check_output(['ps','-axo','pid,ppid,comm'],text=True)
native=[x for x in processes.splitlines() if any(n in x.lower() for n in ['xcodebuild','swift-frontend','swiftc','/clang'])]
compilers=[x for x in native if any(n in x.lower() for n in ['swift-frontend','swiftc','/clang'])]
admission={'at':m.utc(),'host':subprocess.check_output(['hostname'],text=True).strip(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':own,'future_xcode_copy_bytes':future_copy,'future_app_compiler_bytes':future_app,'reclaimable_ram_bytes':ram,'required_reclaimable_ram_bytes':1024**3,'vm_stat':vm,'peers':peers,'native_before':native,'compiler_before':compilers,'authorization':'Root bounded Mac1 host publication component; core G5 pair and guard continuation closed; no foreign process or simulator changes; app/full native UI owner remains build_release','sourceCommit':packet['commit']}
(sup/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert free>=required and ram>=1024**3,'Original fresh disk/peer/RAM admission failed'
assert not compilers,'A live compiler requires actual coordination before this bounded component'
lease={**plan,'state':'running','pid':os.getpid(),'child_pid':None,'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-regression'}
lp=m.STATE/'leases'/(plan['job_key']+'.json');m.atomic(lp,lease);m.log(lease)
rc=2
try:
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer';env['TMPDIR']=str(tmp.resolve());env['PYTHONDONTWRITEBYTECODE']='1'
 env['SDKROOT']=subprocess.check_output(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],env=env,text=True).strip()
 cmd=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(destination/'Tests/HQ/study-layout/study_host_publication_continue.py'),'--prior','/Users/m1/builds/otz-study-host-publication-native01-e4c21e0a','--prior-result-sha256','d1954a862c74cf4c98f0fe363c3b37166abeeee95a6e4c71b3398fc9958e2793','--preparation-sha256','e58d4f06c1a78b1fdfcfc1c65848cd8e08d3041d50ac0be8a3dd3568a3b002eb','--output',str(base/'native02')]
 (sup/'COMMAND.json').write_text(json.dumps({'argv':cmd,'cwd':str(destination),'env':{k:env[k] for k in ['DEVELOPER_DIR','SDKROOT','TMPDIR','PYTHONDONTWRITEBYTECODE']}},indent=2)+'\n')
 started=time.monotonic()
 p=subprocess.Popen(cmd,cwd=destination,env=env,start_new_session=True,stdout=(sup/'stdout.log').open('wb'),stderr=(sup/'stderr.log').open('wb'));lease['child_pid']=p.pid;m.atomic(lp,lease)
 print(json.dumps({'phase':'started','pid':os.getpid(),'child':p.pid,'lease':plan['job_key'],'at':m.utc()}),flush=True)
 try:rc=p.wait(timeout=360)
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,15);p.wait(timeout=10);raise
 result={'exitCode':rc,'seconds':time.monotonic()-started,'finishedAt':m.utc(),'leaseJobKey':plan['job_key'],'stdout':(sup/'stdout.log').read_text(),'stderr':(sup/'stderr.log').read_text()}
 (sup/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None);m.atomic(lp,lease);m.log(lease);(sup/'LEASE-CLOSED.json').write_text(json.dumps(lease,indent=2)+'\n')
 fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
