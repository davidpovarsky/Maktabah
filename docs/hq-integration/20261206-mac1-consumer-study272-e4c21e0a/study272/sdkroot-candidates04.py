from pathlib import Path
import datetime,fcntl,hashlib,json,os,re,shutil,signal,subprocess,sys,time,traceback,types
BASE=Path('/Users/m1/builds/otz-study-xcode272-e4c21e0a');OLD=BASE/'original-repaired01';OUT=BASE/'sdkroot-candidates04'
PRODUCT='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
VARIANTS=[
('sendable',Path('/Users/m1/builds/otz-reader-study-sendable-e4c21e0a/source'),'8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6','59d43b9076f764793f52b31223bc116a9e455bfb1f887cf9b9975a8f60549938'),
('snapshot',Path('/Users/m1/builds/otz-reader-study-publication-e4c21e0a/source'),'dc8d72b0','d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325')]
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,indent=2,sort_keys=True)+'\n')
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(BASE),project='Maktabah / Otzaria',profile='otz-study-exact-ios-sdkroot-candidates-e4c21e0a-04',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
growth=512*1024**2;margin=4*1024**3;peers=storage.leases();free=shutil.disk_usage(BASE).free
required=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':growth,'scope':'EXACT_SOURCE_IOS_COMPILER_AND_LINK_PLATFORM_ONLY','runtime_executed':False,'app_acceptance':False,'native_ui_acceptance':False}
lease=None;process=None;code=1;result=None
try:
 vm=subprocess.run(['/usr/bin/vm_stat'],capture_output=True,text=True,timeout=5,check=True).stdout
 page=int(re.search(r'page size of (\d+) bytes',vm)[1]);ram=sum(int(v) for v in re.findall(r'Pages (?:free|inactive|speculative):\s+(\d+)',vm))*page
 ps=subprocess.run(['/bin/ps','-axo','pid,ppid,comm'],capture_output=True,text=True,timeout=5,check=True).stdout
 native=[l for l in ps.splitlines()[1:] if Path(l.split(None,2)[2]).name in ('xcodebuild','swift-frontend','clang','swiftc')]
 save('ADMISSION.json',{'at':now(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':growth,'margin_bytes':margin,'peers':peers,'reclaimable_ram_bytes':ram,'minimum_ram_bytes':1024**3,'actual_native_processes':native})
 assert free>=required and ram>=1024**3 and not native,'Original fresh resource or ownership admission unavailable'
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists();rec['state']='running';storage.atomic(lease,rec)
 old_raw=(OLD/'RESULT.json').read_bytes();old=json.loads(old_raw);old_sha=hashlib.sha256(old_raw).hexdigest()
 assert old['variants']['original']['exit_code']==1 and old['variants']['original']['whole_file_unchanged']
 assert json.loads((OLD/'LEASE-CLOSED.json').read_bytes())['state']=='finished'
 for relative,row in old['productionInputs'].items():
  if not relative.endswith('LibraryStudyLayoutController.swift'):assert sha(OLD/'packet/inputs'/relative)==row['sha256']
 assert sha(OLD/'UICompileBoundary.swift')==old['boundary_sha256']
 env=dict(os.environ,DEVELOPER_DIR=old['developer_dir'],SDKROOT=old['sdk_path'],PYTHONDONTWRITEBYTECODE='1')
 xcode=subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=env,text=True,timeout=15).strip()
 swift=subprocess.check_output(['/usr/bin/xcrun','swiftc','--version'],env=env,text=True,timeout=15).strip()
 sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],env=env,text=True,timeout=15).strip()
 assert xcode==old['xcode'] and swift==old['swift'] and sdk==old['sdk_path']
 result={'status':'CANDIDATE_PLATFORM_QUALIFICATION','started':now(),'xcode':xcode,'swift':swift,'sdk':sdk,'SDKROOT':env['SDKROOT'],'inherited_SDKROOT':os.environ.get('SDKROOT'),'target':old['target'],'baseline_receipt_sha256':old_sha,'baseline_replayed':False,'reason_for_sendable_followup':'Resolve observed macOS SDKROOT contamination of linker; source and Swift frontend flags unchanged','boundary_sha256':old['boundary_sha256'],'variants':{},'runtime_executed':False,'app_acceptance':False,'native_ui_acceptance':False}
 for label,provider,pin,expected in VARIANTS:
  current=shutil.disk_usage(BASE).free
  assert current>=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in storage.leases() if x.get('job_key')!=plan['job_key']),'Fresh remaining phase capacity unavailable'
  full=subprocess.check_output(['/usr/bin/git','-C',str(provider),'rev-parse',pin+'^{commit}'],text=True,timeout=15).strip()
  assert full.startswith(pin)
  raw=subprocess.check_output(['/usr/bin/git','-C',str(provider),'show',full+':'+PRODUCT],timeout=20)
  assert raw==(provider/PRODUCT).read_bytes() and hashlib.sha256(raw).hexdigest()==expected
  folder=OUT/label;candidate=folder/PRODUCT;candidate.parent.mkdir(parents=True);candidate.write_bytes(raw)
  if label=='sendable':assert raw.replace(b'@Sendable @MainActor',b'@MainActor',1)==(OLD/'packet/inputs/baseline'/PRODUCT).read_bytes()
  command=json.loads((OLD/'original/COMMAND.json').read_bytes());command[command.index(str(OLD/'packet/inputs/baseline'/PRODUCT))]=str(candidate)
  command[command.index('-o')+1]=str(folder/'libOriginalStudyView.dylib')
  save(label+'/COMMAND.json',command)
  save(label+'/SOURCE.json',{'commit':full,'file':PRODUCT,'bytes':len(raw),'sha256':expected,'provider':str(provider)})
  started=time.monotonic()
  with (folder/'compile.stdout').open('xb') as stdout,(folder/'compile.stderr').open('xb') as stderr:
   process=subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=stdout,stderr=stderr,env=env,start_new_session=True)
   rec.update(child_pid=process.pid,phase=label);storage.atomic(lease,rec)
   print(json.dumps({'phase':label,'pid':process.pid,'at':now()}),flush=True)
   try:rc=process.wait(timeout=120)
   except BaseException:
    if process.poll() is None:
     os.killpg(process.pid,signal.SIGTERM)
     try:process.wait(timeout=8)
     except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);process.wait(timeout=8)
    raise
  elapsed=time.monotonic()-started;rec['child_pid']=None;storage.atomic(lease,rec);process=None
  assert sha(candidate)==expected and sha(OLD/'RESULT.json')==old_sha
  observed={'exit_code':rc,'seconds':elapsed,'source_commit':full,'source_sha256':expected,'stdout_sha256':sha(folder/'compile.stdout'),'stderr_sha256':sha(folder/'compile.stderr'),'stderr':(folder/'compile.stderr').read_text(),'finished':now()}
  if rc==0:
   binary=folder/'libOriginalStudyView.dylib'
   q=subprocess.run(['/usr/bin/xcrun','vtool','-show-build',str(binary)],capture_output=True,text=True,env=env,timeout=15)
   (folder/'macho-build.txt').write_text(q.stdout+q.stderr)
   observed['macho_build_exit']=q.returncode;observed['macho_build']=q.stdout
   observed['binary']={'bytes':binary.stat().st_size,'sha256':sha(binary)}
   observed['exact_ios_sdk_link_platform']=q.returncode==0 and bool(re.search(r'platform\s+IOSSIMULATOR',q.stdout)) and bool(re.search(r'^\s*sdk\s+27\.2\s*$',q.stdout,re.M))
  result['variants'][label]=observed;save('RESULT.json',result)
  print(json.dumps({'phase':label,'exit_code':rc,'exact_ios_sdk_link_platform':observed.get('exact_ios_sdk_link_platform'),'at':now()}),flush=True)
 assert all(x['exit_code']==0 and x.get('exact_ios_sdk_link_platform') for x in result['variants'].values()),'Candidate compiler or exact link-platform qualification failed'
 result.update(status='BOTH_WHOLE_FILES_COMPILE_AND_LINK_IOSSIMULATOR_SDK27_2',finished=now());save('RESULT.json',result);code=0
except BaseException as e:
 rec['error']=type(e).__name__+': '+str(e);traceback.print_exc()
 if result is not None:result['error']=rec['error'];save('RESULT.json',result)
finally:
 rec.update(state='finished',finished=now(),exit_code=code,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(BASE).free)
 if lease is not None:storage.atomic(lease,rec)
 save('LEASE-CLOSED.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(code)
