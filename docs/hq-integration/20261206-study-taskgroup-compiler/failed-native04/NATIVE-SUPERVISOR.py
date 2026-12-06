from pathlib import Path
import sys,os,json,base64,hashlib,subprocess,fcntl,importlib.util,types,re,time,tarfile,io
sys.dont_write_bytecode=True
packet=json.loads(sys.argv[1]);base=Path('/Users/m1/builds/otz-study-display-state-verified04-e4c21e0a')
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
assert hashlib.sha256(prep.read_bytes()).hexdigest()=='ce5cce8c1b5d740cebf214fcecfc1df1ffaf92ee9027ded0bdb166831cf1ad49'
assert json.loads((destination/'SOURCE-COMMIT.json').read_text())['commit']=='3580b6842a4a3caa6fa7e6e6e2b7b208507246ee'
sup=base/'supervisor04';sup.mkdir();tmp=base/'tmp';tmp.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
spec=importlib.util.spec_from_file_location('mac_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-display-snapshot-native04',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=[x for x in m.leases() if x.get('workspace')!=str(base)];own=512*1024**2;free=m.free();required=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)+own+4*1024**3
vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'^Pages '+n+r':\s+(\d+)\.',vm,re.M).group(1)) for n in ['free','inactive','speculative'])*page
processes=subprocess.check_output(['ps','-axo','pid,ppid,comm'],text=True)
admission={'at':m.utc(),'host':subprocess.check_output(['hostname'],text=True).strip(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':own,'reclaimable_ram_bytes':ram,'required_reclaimable_ram_bytes':1024**3,'vm_stat':vm,'peers':peers,'native_before':[x for x in processes.splitlines() if any(n in x.lower() for n in ['xcodebuild','swift-frontend','swiftc','/clang'])],'authorization':'root Mac1 bounded Foundation pair approved; core G4 native05 closed17:52:38; builder original dependency staging only; exact27.2 app acceptance remains separate; foreign workers preserved','sourceCommit':packet['commit']}
(sup/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert free>=required and ram>=1024**3,'Original fresh disk/peer/RAM admission failed'
lease={**plan,'state':'running','pid':os.getpid(),'child_pid':None,'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-regression'}
lp=m.STATE/'leases'/(plan['job_key']+'.json');m.atomic(lp,lease);m.log(lease)
rc=2
try:
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer';env['TMPDIR']=str(tmp.resolve());env['PYTHONDONTWRITEBYTECODE']='1'
 # Same original full-file iOS27.0 context as the retained failed qualification.
 # This confirms27.0 compatibility only; required app27.2 is builder-owned.
 prior=Path('/Users/m1/builds/otz-study-display-state-context02-e4c21e0a/full-view-compile03')
 assert hashlib.sha256((prior/'RESULT.json').read_bytes()).hexdigest()=='104ed737c772b68361845e17b4ff31fa6b1f8db24f5ae2b6b734aff4cda78477'
 prepared=json.loads(prep.read_text());production=[x for x in prepared['productionInputs'] if not x.endswith('LibraryStudyLayoutController.swift')]
 assert prepared['productionInputs']==json.loads((prior/'RESULT.json').read_text())['productionInputs']
 ios=base/'ios-original-view04';ios.mkdir()
 boundary=(prior/'UICompileBoundary.swift').read_bytes();assert hashlib.sha256(boundary).hexdigest()=='5bd34c9413efbb37538a4651940fb94899607f3ac3baa359729a645762a83acf'
 (ios/'UICompileBoundary.swift').write_bytes(boundary)
 sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],env=env,text=True).strip()
 qualification={'scope':'complete original iOS27.0 View compile only; not required app27.2 qualification','startedAt':m.utc(),'baselineCompilerCommit':'1a6cbe79664c785b3000d321af12a35fdc98d8e3','sourceCommit':packet['commit'],'sdk':sdk,'swiftVersion':subprocess.check_output(['/usr/bin/xcrun','swiftc','--version'],env=env,text=True),'reusedOriginalFailureSHA256':'104ed737c772b68361845e17b4ff31fa6b1f8db24f5ae2b6b734aff4cda78477','boundarySHA256':hashlib.sha256(boundary).hexdigest(),'productionInputs':prepared['productionInputs'],'variants':{},'runtimeExecuted':False,'nativeUIAcceptance':False,'required27_2AppQualification':False}
 inputs=destination/'inputs';product='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
 for variant in ['baseline','candidate']:
  value=(inputs/variant/product).read_bytes();assert hashlib.sha256(value).hexdigest()==prepared[variant]['sha256']
  inverse=value.decode()
  for new,old in [
   ('func submit(_ link: LibraryStudyLink, into group: inout TaskGroup<Hydration>)','func submit(_ link: LibraryStudyLink)'),
   ('submit(link, into: &group)','submit(link)'),('submit(next, into: &group)','submit(next)')]:
   assert inverse.count(new)==1;inverse=inverse.replace(new,old)
  expected='4a7332a5c5a1a2c465667fd4d8a3abb0a6fa9705811885666cc53f1f0c7118f5' if variant=='baseline' else 'aa9e4ee13d41356633b052d41dcc7a9412fe29bf262654a5d1e0cb4856e625af'
  assert hashlib.sha256(inverse.encode()).hexdigest()==expected
  folder=ios/variant;folder.mkdir()
  command=['/usr/bin/xcrun','swiftc','-swift-version','6','-parse-as-library','-Xfrontend','-strict-concurrency=complete','-enable-experimental-feature','DebugDescriptionMacro','-target','arm64-apple-ios27.0-simulator','-sdk',sdk,'-emit-library',*[str(inputs/x) for x in production],str(inputs/variant/'OriginalControllerIdentity.swift'),str(ios/'UICompileBoundary.swift'),str(inputs/variant/product),'-o',str(folder/'libOriginalStudyView.dylib')]
  (folder/'COMMAND.json').write_text(json.dumps(command,indent=2)+'\n')
  started=time.monotonic()
  p=subprocess.Popen(command,env=env,start_new_session=True,stdout=(folder/'compile.stdout').open('wb'),stderr=(folder/'compile.stderr').open('wb'));lease['child_pid']=p.pid;m.atomic(lp,lease)
  try:code=p.wait(timeout=120)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,15);p.wait(timeout=10);raise
  qualification['variants'][variant]={'exitCode':code,'seconds':time.monotonic()-started,'source':prepared[variant],'inverseExactOriginalSHA256':expected,'stderrSHA256':hashlib.sha256((folder/'compile.stderr').read_bytes()).hexdigest(),'stderrBytes':(folder/'compile.stderr').stat().st_size}
  if code==0:qualification['variants'][variant]['dylibSHA256']=hashlib.sha256((folder/'libOriginalStudyView.dylib').read_bytes()).hexdigest()
  qualification['finishedAt']=m.utc();(ios/'RESULT.json').write_text(json.dumps(qualification,indent=2)+'\n')
  assert code==0,variant+' original whole-file iOS27.0 compiler repair failed'
 print(json.dumps({'phase':'ios27.0-whole-file-pair-passed','at':m.utc(),'variants':qualification['variants']}),flush=True)
 cmd=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(destination/'inputs/Tests/HQ/study-layout/study_linked_text_snapshot_checks.py'),'run','--packet',str(destination),'--output',str(base/'native04'),'--preparation-sha256','ce5cce8c1b5d740cebf214fcecfc1df1ffaf92ee9027ded0bdb166831cf1ad49']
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
