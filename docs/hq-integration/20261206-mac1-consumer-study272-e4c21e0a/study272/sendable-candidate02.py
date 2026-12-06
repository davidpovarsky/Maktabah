from pathlib import Path
import datetime,fcntl,hashlib,json,os,re,shutil,signal,subprocess,sys,time,traceback,types
BASE=Path('/Users/m1/builds/otz-study-xcode272-e4c21e0a');OLD=BASE/'original-repaired01';OUT=BASE/'sendable-candidate02'
PROVIDER=Path('/Users/m1/builds/otz-reader-study-sendable-e4c21e0a/source');PIN='8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6'
PRODUCT='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
EXPECTED='59d43b9076f764793f52b31223bc116a9e455bfb1f887cf9b9975a8f60549938'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,indent=2,sort_keys=True)+'\n')
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(BASE),project='Maktabah / Otzaria',profile='otz-study-sendable-wholefile-xcode272-e4c21e0a-02',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
growth=512*1024**2;margin=4*1024**3;peers=storage.leases();free=shutil.disk_usage(BASE).free
required=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':growth,'source_commit':PIN,'scope':'CANDIDATE_ORIGINAL_IOS_WHOLE_FILE_COMPILER_ONLY','runtime_executed':False,'app_acceptance':False,'native_ui_acceptance':False}
lease=None;child=None;code=1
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
 published=subprocess.check_output(['/usr/bin/git','-C',str(PROVIDER),'show',PIN+':'+PRODUCT],timeout=20)
 assert published==(PROVIDER/PRODUCT).read_bytes() and hashlib.sha256(published).hexdigest()==EXPECTED
 original=(OLD/'packet/inputs/baseline'/PRODUCT).read_bytes()
 assert published.replace(b'@Sendable @MainActor',b'@MainActor',1)==original
 candidate=OUT/PRODUCT;candidate.parent.mkdir(parents=True);candidate.write_bytes(published)
 for relative,row in old['productionInputs'].items():
  if not relative.endswith('LibraryStudyLayoutController.swift'):assert sha(OLD/'packet/inputs'/relative)==row['sha256']
 assert sha(OLD/'UICompileBoundary.swift')==old['boundary_sha256']
 env=dict(os.environ,DEVELOPER_DIR=old['developer_dir'],PYTHONDONTWRITEBYTECODE='1')
 xcode=subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=env,text=True,timeout=15).strip()
 swift=subprocess.check_output(['/usr/bin/xcrun','swiftc','--version'],env=env,text=True,timeout=15).strip()
 sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],env=env,text=True,timeout=15).strip()
 assert xcode==old['xcode'] and swift==old['swift'] and sdk==old['sdk_path']
 command=json.loads((OLD/'original/COMMAND.json').read_bytes());command[command.index(str(OLD/'packet/inputs/baseline'/PRODUCT))]=str(candidate)
 command[command.index('-o')+1]=str(OUT/'libOriginalStudyView.dylib')
 save('COMMAND.json',command)
 save('SOURCE.json',{'commit':PIN,'file':PRODUCT,'bytes':len(published),'sha256':EXPECTED,'unchanged_original_reconstructed_sha256':hashlib.sha256(published.replace(b'@Sendable @MainActor',b'@MainActor',1)).hexdigest(),'original_receipt':str(OLD/'RESULT.json'),'original_receipt_sha256':old_sha,'baseline_replayed':False,'boundary_sha256':old['boundary_sha256']})
 started=time.monotonic()
 with (OUT/'compile.stdout').open('xb') as stdout,(OUT/'compile.stderr').open('xb') as stderr:
  child=subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=stdout,stderr=stderr,env=env,start_new_session=True)
  rec['child_pid']=child.pid;storage.atomic(lease,rec)
  print(json.dumps({'phase':'candidate-compiler','pid':child.pid,'at':now()}),flush=True)
  try:rc=child.wait(timeout=120)
  except BaseException:
   if child.poll() is None:
    os.killpg(child.pid,signal.SIGTERM)
    try:child.wait(timeout=8)
    except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=8)
   raise
 elapsed=time.monotonic()-started
 assert sha(candidate)==EXPECTED and sha(OLD/'RESULT.json')==old_sha
 result={'status':'CANDIDATE_WHOLE_FILE_COMPILES' if rc==0 else 'CANDIDATE_COMPILER_FAILED','exit_code':rc,'seconds':elapsed,'source_commit':PIN,'source_sha256':EXPECTED,'baseline_receipt_sha256':old_sha,'baseline_replayed':False,'xcode':xcode,'swift':swift,'sdk':sdk,'target':old['target'],'boundary_sha256':old['boundary_sha256'],'stdout_sha256':sha(OUT/'compile.stdout'),'stderr_sha256':sha(OUT/'compile.stderr'),'stderr':(OUT/'compile.stderr').read_text(),'finished':now(),'runtime_executed':False,'app_acceptance':False,'native_ui_acceptance':False}
 save('RESULT.json',result)
 if rc==0:code=0
except BaseException as e:rec['error']=type(e).__name__+': '+str(e);traceback.print_exc()
finally:
 rec.update(state='finished',finished=now(),exit_code=code,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(BASE).free)
 if lease is not None:storage.atomic(lease,rec)
 save('LEASE-CLOSED.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(code)
