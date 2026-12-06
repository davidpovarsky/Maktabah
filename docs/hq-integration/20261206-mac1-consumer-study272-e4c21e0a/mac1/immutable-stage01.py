from pathlib import Path
import datetime,fcntl,hashlib,json,os,re,shutil,signal,subprocess,sys,traceback,types
BASE=Path('/Users/m1/builds/otz-mac1-consumer-e4c21e0a')
OUT=BASE/'immutable-stage01'
SOURCE=Path('/Users/m1/builds/otz-resume-integration-e4c21e0a')
TARGET=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
PIN='7972b2499ced3dc80b8339a8dba8ab280a6776a2'
ARCHIVE=Path('/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a/inputs/framework.zip')
MANIFEST=ARCHIVE.parent/'FRAMEWORK-PAYLOAD.json'
BRANCH='otz/app-mac1-e4c21e0a'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+'\n')
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(BASE),project='Maktabah / Otzaria',profile='otz-mac1-immutable-consumer-stage-e4c21e0a-01',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
growth=2*1024**3;margin=4*1024**3;future=10*1024**3;peers=storage.leases()
free=shutil.disk_usage(BASE).free
required=growth+margin+future+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
record={**plan,'owner':'/root/build_release','pid':os.getpid(),'state':'preparing','started':now(),'estimate_incremental_bytes':growth,'source_sha':PIN,'checkout':str(TARGET),'margin_bytes':margin,'separate_future_compiler_reserve_bytes':future,'native_build_or_test':False,'toolchain_compatible':False,'sdk_native_host_credit_transferred':False}
lease=None;child=None;exit_code=1
def run(args,name,timeout=90):
 global child
 with (OUT/(name+'.log')).open('xb') as f:
  child=subprocess.Popen(args,stdout=f,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,start_new_session=True,env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
  record['child_pid']=child.pid;storage.atomic(lease,record)
  try:code=child.wait(timeout=timeout)
  except BaseException:
   if child.poll() is None:
    os.killpg(child.pid,signal.SIGTERM)
    try:child.wait(timeout=8)
    except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=8)
   raise
  finally:
   record['child_pid']=None;storage.atomic(lease,record)
  child=None
  if code:raise RuntimeError('step '+name+' failed with exit '+str(code))
try:
 assert TARGET==TARGET.resolve() and not TARGET.exists(),'Destination already exists or aliases another owner'
 assert SOURCE.is_dir() and ARCHIVE.is_file() and MANIFEST.is_file(),'Immutable original source or transport absent'
 vm=subprocess.run(['/usr/bin/vm_stat'],capture_output=True,text=True,timeout=5,check=True).stdout
 page=int(re.search(r'page size of (\d+) bytes',vm)[1]);counts={k:int(v) for k,v in re.findall(r'(Pages (?:free|inactive|speculative)):\s+(\d+)',vm)}
 ram=sum(counts.values())*page
 admission={'at':now(),'free_bytes':free,'required_bytes':required,'incremental_bytes':growth,'margin_bytes':margin,'future_compiler_reserve_bytes':future,'peers':peers,'reclaimable_ram_bytes':ram,'minimum_ram_bytes':1024**3,'load_averages':os.getloadavg(),'native_allowed':False,'scope':'IMMUTABLE_GIT_AND_PUBLIC_RECEIPTS_ONLY'}
 save('ADMISSION.json',admission)
 assert free>=required,'Source transport plus untouched native reserve does not fit'
 assert ram>=1024**3,'Source staging RAM margin unavailable'
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists()
 record.update(state='running',child_pid=None);storage.atomic(lease,record)
 assert sha(ARCHIVE)=='2aa4fc08a95fe10522dd743b285566f6f647fb06884728d486d9175106069be0'
 assert ARCHIVE.stat().st_size==641559125
 assert sha(MANIFEST)=='be437bef540a960f2a9e0081808126627fc557acf7b178afb89b9fa55de31667'
 TARGET.parent.mkdir(parents=True,exist_ok=True)
 run(['/usr/bin/git','clone','--shared','--no-checkout',str(SOURCE),str(TARGET)],'clone',45)
 run(['/usr/bin/git','-C',str(TARGET),'remote','set-url','origin','https://github.com/davidpovarsky/Maktabah.git'],'origin',15)
 run(['/usr/bin/git','-C',str(TARGET),'config','remote.origin.promisor','true'],'promisor',15)
 run(['/usr/bin/git','-C',str(TARGET),'config','remote.origin.partialclonefilter','blob:none'],'partial-filter',15)
 run(['/usr/bin/git','-C',str(TARGET),'sparse-checkout','set','--cone','Scripts','Source','Tests','Maktabah.xcodeproj','Maktabah.xcworkspace','Maktabah-iOSUITests','tools','Vendor','.github'],'sparse',90)
 run(['/usr/bin/git','-C',str(TARGET),'checkout','-b',BRANCH,PIN],'checkout',60)
 head=subprocess.check_output(['/usr/bin/git','-C',str(TARGET),'rev-parse','HEAD'],text=True,timeout=15).strip()
 assert head==PIN
 cfg=json.loads((TARGET/'Scripts/CI/original-editor-application50b-debug03.inputs.json').read_bytes())
 assert cfg['archive_sha256']==sha(ARCHIVE) and cfg['distribution_manifest_sha256']==sha(MANIFEST)
 dest=TARGET/cfg['archive_path'];dest.parent.mkdir(parents=True,exist_ok=True);assert not dest.exists()
 shutil.copy2(ARCHIVE,dest)
 manifest=TARGET/cfg['distribution_manifest_path'];assert not manifest.exists();shutil.copy2(MANIFEST,manifest)
 assert sha(dest)==cfg['archive_sha256'] and sha(manifest)==cfg['distribution_manifest_sha256']
 save('STAGED.json',{'status':'IMMUTABLE_SOURCE_AND_ORIGINAL_ARCHIVE_STAGED_ONLY','source_sha':head,'branch':BRANCH,'workspace':str(TARGET),'original_sdk_host':'b9c3396a-d75c-4700-870e-9cb7387c97ae','consumer_host':'109bcd84-6a7a-475f-9c53-0cf427912d04','toolchain_required':cfg['toolchain'],'toolchain_installed':'Xcode27.0 build27A266a','original_installer_executed':False,'original_pods_executed':False,'native_build_or_test':False,'sdk_native_host_credit_transferred':False,'files':[{'path':str(p),'bytes':p.stat().st_size,'allocated_bytes':p.stat().st_blocks*512,'sha256':sha(p)} for p in [dest,manifest]]})
 exit_code=0
except BaseException as e:
 record['error']=type(e).__name__+': '+str(e);traceback.print_exc()
finally:
 record.update(state='finished',finished=now(),exit_code=exit_code,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(BASE).free)
 if lease is not None:storage.atomic(lease,record)
 save('RESULT.json',record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(exit_code)
