from pathlib import Path
import sys,os,json,base64,hashlib,subprocess,fcntl,importlib.util,types,re,time,tarfile,io
sys.dont_write_bytecode=True
packet=json.loads(sys.argv[1]);base=Path('/Users/m1/builds/otz-study-display-state-verified05-e4c21e0a')
assert not base.exists();base.mkdir()
archive=base64.b64decode(packet['base64']);assert len(archive)==packet['packetBytes'] and hashlib.sha256(archive).hexdigest()==packet['packetSHA256']
(base/'SOURCE-PACKET.tgz').write_bytes(archive)
destination=base/'packet';destination.mkdir()
with tarfile.open(fileobj=io.BytesIO(archive),mode='r:gz') as tar:
 for member in tar.getmembers():
  path=Path(member.name);assert not path.is_absolute() and '..' not in path.parts and member.isfile()
  data=tar.extractfile(member).read();assert len(data)==member.size
  target=destination/path;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data)
prep=destination/'PREPARATION.json'
assert hashlib.sha256(prep.read_bytes()).hexdigest()=='729d8bcb315513a34b310cfe377a1659d5241d22f65e8b734fd89c941fc6c5e8'
assert json.loads((destination/'SOURCE-COMMIT.json').read_text())['commit']=='dc8d72b013f2205c5438eaa526620f00f16eb26e'
sup=base/'supervisor05';sup.mkdir();tmp=base/'tmp';tmp.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
spec=importlib.util.spec_from_file_location('mac_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-display-snapshot-native05',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=[x for x in m.leases() if x.get('workspace')!=str(base)];own=512*1024**2;free=m.free();required=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)+own+4*1024**3
vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'^Pages '+n+r':\s+(\d+)\.',vm,re.M).group(1)) for n in ['free','inactive','speculative'])*page
processes=subprocess.check_output(['ps','-axo','pid,ppid,comm'],text=True)
admission={'at':m.utc(),'host':subprocess.check_output(['hostname'],text=True).strip(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':own,'reclaimable_ram_bytes':ram,'required_reclaimable_ram_bytes':1024**3,'vm_stat':vm,'peers':peers,'native_before':[x for x in processes.splitlines() if any(n in x.lower() for n in ['xcodebuild','swift-frontend','swiftc','/clang'])],'authorization':'root bounded Mac1 component authorization; core G4 finished with no new compiler; Lorvex physical-device test-without-building runs remain untouched; no simulator/UI activity; exact27.2 whole-file gate is builder-owned','sourceCommit':packet['commit']}
(sup/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert free>=required and ram>=1024**3,'Original fresh disk/peer/RAM admission failed'
lease={**plan,'state':'running','pid':os.getpid(),'child_pid':None,'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-regression'}
lp=m.STATE/'leases'/(plan['job_key']+'.json');m.atomic(lp,lease);m.log(lease)
rc=2
try:
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer';env['TMPDIR']=str(tmp.resolve());env['PYTHONDONTWRITEBYTECODE']='1'
 # This is the original exact-source host component pair only. The complete
 # iOS27.2 whole-file qualification belongs to build_release and is separate.
 prepared=json.loads(prep.read_text())
 assert prepared['baselineCommit']=='8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6'
 assert prepared['fixture']['sha256']=='22aeba996c26ea6e7ae0be59ab9efd57142ec465e5b30cc2c70a335f64372adf'
 product='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
 for variant,expected in [('baseline','4a7332a5c5a1a2c465667fd4d8a3abb0a6fa9705811885666cc53f1f0c7118f5'),('candidate','aa9e4ee13d41356633b052d41dcc7a9412fe29bf262654a5d1e0cb4856e625af')]:
  data=(destination/'inputs'/variant/product).read_bytes()
  assert data.count(b'group.addTask { @Sendable @MainActor in')==1
  assert hashlib.sha256(data.replace(b'group.addTask { @Sendable @MainActor in',b'group.addTask { @MainActor in')).hexdigest()==expected
 cmd=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(destination/'inputs/Tests/HQ/study-layout/study_linked_text_snapshot_checks.py'),'run','--packet',str(destination),'--output',str(base/'native05'),'--preparation-sha256','729d8bcb315513a34b310cfe377a1659d5241d22f65e8b734fd89c941fc6c5e8']
 (sup/'COMMAND.json').write_text(json.dumps({'argv':cmd,'cwd':str(destination),'env':{k:env[k] for k in ['DEVELOPER_DIR','TMPDIR','PYTHONDONTWRITEBYTECODE']}},indent=2)+'\n')
 started=time.monotonic()
 p=subprocess.Popen(cmd,cwd=destination,env=env,start_new_session=True,stdout=(sup/'stdout.log').open('wb'),stderr=(sup/'stderr.log').open('wb'));lease['child_pid']=p.pid;m.atomic(lp,lease)
 print(json.dumps({'phase':'started','pid':os.getpid(),'child':p.pid,'lease':plan['job_key'],'at':m.utc()}),flush=True)
 try:rc=p.wait(timeout=300)
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,15);p.wait(timeout=10);raise
 result={'exitCode':rc,'seconds':time.monotonic()-started,'finishedAt':m.utc(),'leaseJobKey':plan['job_key'],'stdout':(sup/'stdout.log').read_text(),'stderr':(sup/'stderr.log').read_text()}
 (sup/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None);m.atomic(lp,lease);m.log(lease);(sup/'LEASE-CLOSED.json').write_text(json.dumps(lease,indent=2)+'\n')
 fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
