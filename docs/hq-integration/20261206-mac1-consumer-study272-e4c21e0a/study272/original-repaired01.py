from pathlib import Path
import datetime,fcntl,hashlib,json,os,re,shutil,signal,subprocess,sys,tarfile,time,traceback,types
BASE=Path('/Users/m1/builds/otz-study-xcode272-e4c21e0a')
OUT=BASE/'original-repaired01'
PROVIDER=Path('/Users/m1/builds/otz-reader-study-taskgroup-e4c21e0a/source')
REL='docs/hq-integration/20261206-study-taskgroup-compiler'
SOURCE=PROVIDER/REL
COMMIT='b56ba26f5c84f505f14f577667ebf3de3e129bca'
DEVELOPER='/Applications/Xcode_27.2.app/Contents/Developer'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+'\n')
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(BASE),project='Maktabah / Otzaria',profile='otz-study-original-wholefile-xcode272-e4c21e0a-01',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=storage.leases();growth=512*1024**2;margin=4*1024**3;free=shutil.disk_usage(BASE).free
required=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':growth,'source_commit':COMMIT,'margin_bytes':margin,'scope':'EXACT_ORIGINAL_IOS_WHOLE_FILE_COMPILER_COMPARISON_ONLY','native_ui_acceptance':False,'app_acceptance':False,'sdk_acceptance':False,'runtime_executed':False}
lease=None;process=None;code=1;result=None
env=dict(os.environ,DEVELOPER_DIR=DEVELOPER,PYTHONDONTWRITEBYTECODE='1')
try:
 vm=subprocess.run(['/usr/bin/vm_stat'],capture_output=True,text=True,timeout=5,check=True).stdout
 page=int(re.search(r'page size of (\d+) bytes',vm)[1]);ram=sum(int(v) for v in re.findall(r'Pages (?:free|inactive|speculative):\s+(\d+)',vm))*page
 ps=subprocess.run(['/bin/ps','-axo','pid,ppid,comm'],capture_output=True,text=True,timeout=5,check=True).stdout
 compilers=[l for l in ps.splitlines()[1:] if Path(l.split(None,2)[2]).name in ('xcodebuild','swift-frontend','clang','swiftc')]
 admission={'at':now(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':growth,'margin_bytes':margin,'peers':peers,'reclaimable_ram_bytes':ram,'required_reclaimable_ram_bytes':1024**3,'vm_stat':vm,'actual_native_processes':compilers,'load_averages':os.getloadavg(),'scope':rec['scope']}
 save('ADMISSION.json',admission)
 assert free>=required and ram>=1024**3,'Original disk/peer/RAM admission unavailable'
 assert not compilers,'Preserve actual active foreign or app compiler'
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists();rec['state']='running';storage.atomic(lease,rec)
 pinned={}
 for name in ['SOURCE-PACKET.tgz','COMPILER-REPAIRED-ORIGINAL.swift','full-view-compile03/UICompileBoundary.swift','full-view-compile03/baseline/COMMAND.json','FILES.json']:
  p=SOURCE/name
  body=subprocess.check_output(['/usr/bin/git','-C',str(PROVIDER),'show',COMMIT+':'+REL+'/'+name],timeout=20)
  assert body==p.read_bytes(),'Published provider bytes differ: '+name
  pinned[name]={'sha256':hashlib.sha256(body).hexdigest(),'bytes':len(body)}
 assert pinned['SOURCE-PACKET.tgz']['sha256']=='2f2c78bd4a3fe32f105a867eb64f27ecfc2be2737d28387c7d34a8d206ebe650'
 assert pinned['COMPILER-REPAIRED-ORIGINAL.swift']['sha256']=='e4a3cef59973aef2962b5521d06de4204f3b941540534b317d06d5356da78834'
 assert pinned['full-view-compile03/UICompileBoundary.swift']['sha256']=='5bd34c9413efbb37538a4651940fb94899607f3ac3baa359729a645762a83acf'
 save('PROVIDER.json',{'commit':COMMIT,'files':pinned})
 packet=OUT/'packet';packet.mkdir()
 with tarfile.open(SOURCE/'SOURCE-PACKET.tgz','r:gz') as archive:
  assert all(not Path(x.name).is_absolute() and '..' not in Path(x.name).parts and (x.isfile() or x.isdir()) for x in archive.getmembers())
  archive.extractall(packet,filter='data')
 prep=json.loads((packet/'PREPARATION.json').read_bytes())
 assert sha(packet/'PREPARATION.json')=='a727d55d70e38f6c7720af3e465c52004964c072081e663177db965f550e0ea9'
 inputs=packet/'inputs';product='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
 production=[x for x in prep['productionInputs'] if not x.endswith('LibraryStudyLayoutController.swift')]
 for relative in production:assert sha(inputs/relative)==prep['productionInputs'][relative]['sha256']
 baseline=inputs/'baseline'/product
 assert sha(baseline)=='4a7332a5c5a1a2c465667fd4d8a3abb0a6fa9705811885666cc53f1f0c7118f5'
 boundary=OUT/'UICompileBoundary.swift';shutil.copyfile(SOURCE/'full-view-compile03/UICompileBoundary.swift',boundary)
 trial=OUT/'explicit-inout-trial'/product;trial.parent.mkdir(parents=True);shutil.copyfile(SOURCE/'COMPILER-REPAIRED-ORIGINAL.swift',trial)
 actual_xcode=subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=env,text=True,timeout=15).strip()
 actual_swift=subprocess.check_output(['/usr/bin/xcrun','swiftc','--version'],env=env,text=True,timeout=15).strip()
 actual_sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-version'],env=env,text=True,timeout=15).strip()
 sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],env=env,text=True,timeout=15).strip()
 assert actual_xcode=='Xcode 27.2\nBuild version 27B52'
 assert actual_swift=='Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1)\nTarget: arm64-apple-macosx27.0.0'
 assert actual_sdk=='27.2' and sdk.startswith(DEVELOPER+'/')
 original_command=json.loads((SOURCE/'full-view-compile03/baseline/COMMAND.json').read_bytes())
 old='/Users/m1/builds/otz-study-display-state-context02-e4c21e0a'
 result={'status':'COMPILER_DIAGNOSTIC_ONLY','started':now(),'provider_commit':COMMIT,'developer_dir':DEVELOPER,'xcode':actual_xcode,'swift':actual_swift,'sdk_version':actual_sdk,'sdk_path':sdk,'target':'arm64-apple-ios27.0-simulator','productionInputs':prep['productionInputs'],'boundary_sha256':sha(boundary),'variants':{},'runtime_executed':False,'native_ui_acceptance':False,'app_acceptance':False,'sdk_acceptance':False}
 for variant,path in [('original',baseline),('explicit_inout_trial',trial)]:
  current=shutil.disk_usage(BASE).free
  assert current>=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in storage.leases() if x.get('job_key')!=plan['job_key']),'Fresh remaining phase capacity unavailable'
  folder=OUT/variant;folder.mkdir(exist_ok=True)
  command=[]
  for arg in original_command:
   if arg==old+'/packet/inputs/baseline/'+product:arg=str(path)
   elif arg.startswith(old+'/packet/inputs/'):arg=str(inputs/arg[len(old+'/packet/inputs/'):])
   elif arg==old+'/full-view-compile03/UICompileBoundary.swift':arg=str(boundary)
   command.append(arg)
  command[command.index('-sdk')+1]=sdk
  command[command.index('-o')+1]=str(folder/'libOriginalStudyView.dylib')
  assert command[command.index('-target')+1]=='arm64-apple-ios27.0-simulator'
  save(variant+'/COMMAND.json',command)
  before=sha(path);started=time.monotonic()
  with (folder/'compile.stdout').open('xb') as stdout,(folder/'compile.stderr').open('xb') as stderr:
   process=subprocess.Popen(command,stdout=stdout,stderr=stderr,env=env,stdin=subprocess.DEVNULL,start_new_session=True)
   rec.update(child_pid=process.pid,phase=variant);storage.atomic(lease,rec)
   print(json.dumps({'phase':variant,'pid':process.pid,'at':now()}),flush=True)
   try:rc=process.wait(timeout=120)
   except BaseException:
    if process.poll() is None:
     os.killpg(process.pid,signal.SIGTERM)
     try:process.wait(timeout=8)
     except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);process.wait(timeout=8)
    raise
  rec['child_pid']=None;storage.atomic(lease,rec);process=None
  assert sha(path)==before
  result['variants'][variant]={'exit_code':rc,'seconds':time.monotonic()-started,'source_sha256':before,'whole_file_unchanged':True,'stdout_sha256':sha(folder/'compile.stdout'),'stderr_sha256':sha(folder/'compile.stderr'),'stderr':(folder/'compile.stderr').read_text(),'free_after':shutil.disk_usage(BASE).free}
  save('RESULT.json',result)
  print(json.dumps({'variant':variant,'exit_code':rc,'seconds':result['variants'][variant]['seconds'],'at':now()}),flush=True)
 result['finished']=now();save('RESULT.json',result);code=0
except BaseException as e:
 rec['error']=type(e).__name__+': '+str(e);traceback.print_exc()
 if result is not None:result['error']=rec['error'];save('RESULT.json',result)
finally:
 rec.update(state='finished',finished=now(),exit_code=code,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(BASE).free)
 if lease is not None:storage.atomic(lease,rec)
 save('LEASE-CLOSED.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(code)
