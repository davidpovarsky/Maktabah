import pathlib,json,subprocess,os,hashlib,datetime,importlib.util,fcntl,signal,types,sys,re
root=pathlib.Path('/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a')
repo=root/'source';ev=root/'evidence';out=ev/'native-attempt04'
assert not out.exists(),'Preserve previous native result'
source='96b886b07bf6ae6176c0037c7538b116f5f6f98b'
tool=pathlib.Path('/Users/m1/.local/share/mac-storage/mac_storage.py')
assert hashlib.sha256(tool.read_bytes()).hexdigest()=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
sys.dont_write_bytecode=True
sys.path.insert(0,str(tool.parent))
spec=importlib.util.spec_from_file_location('otz_existing_mac_storage',tool)
storage=importlib.util.module_from_spec(spec);sys.modules[spec.name]=storage;spec.loader.exec_module(storage)
storage.init()
args=types.SimpleNamespace(workspace=str(repo),project='Maktabah / Otzaria',
 profile='original-g5-revision-close-e4c21e0a-04',
 dependency_file=[str(repo/'Tests/HQ/annotation-revision-close-recovery/run_native.py')])
plan=storage.plan(args)
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
before=storage.free()
peers=[x for x in storage.leases() if x.get('workspace')!=str(repo)]
need=536870912;margin=4294967296
required=need+margin+sum(max(0,int(x.get('estimate_incremental_bytes') or 0)) for x in peers)
admission={'before_bytes':before,'incremental_bytes':need,'os_margin_bytes':margin,'required_with_live_peers':required,
 'peers':[{k:x.get(k) for k in ['workspace','project','pid','child_pid','profile','estimate_incremental_bytes']} for x in peers],
 'load':os.getloadavg(),'source':source,'actual_host':os.uname().nodename,
 'original_storage_module_sha256':hashlib.sha256(tool.read_bytes()).hexdigest(),
 'route':'Original plan/lock/lease/audit functions for non-Xcode Swift component; no tool modification'}
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=10)
pressure=subprocess.check_output(['/usr/bin/memory_pressure','-Q'],text=True,timeout=10)
admission['vm_stat']=vm;admission['memory_pressure']=pressure
page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
fields={k:int(v) for k,v in re.findall(r'^(Pages [^:]+):\s+(\d+)\.',vm,re.M)}
reclaimable=page*sum(fields.get(k,0) for k in ['Pages free','Pages inactive','Pages speculative'])
admission['observed_free_inactive_speculative_bytes']=reclaimable
admission['component_ram_forecast_bytes']=314572800
p=subprocess.run(['/usr/bin/pgrep','-x','swift-frontend|swiftc|clang|xcodebuild'],capture_output=True,text=True,timeout=10)
pids=[x for x in p.stdout.split() if x.isdigit()]
admission['native_peer_processes']=subprocess.check_output(['/bin/ps','-p',','.join(pids),'-o','pid,ppid,pcpu,rss,comm'],text=True,timeout=10) if pids else ''
(ev/'ADMISSION04.json').write_text(json.dumps(admission,indent=2)+'\n')
assert reclaimable>=314572800,'Small native component RAM forecast cannot fit'
assert before>=required,'Measured component forecast cannot fit'
head=subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD'],text=True,timeout=20).strip()
assert head==source
assert not subprocess.check_output(['git','-C',str(repo),'status','--porcelain','--untracked-files=all'],text=True,timeout=20)
rec={**plan,'state':'running','pid':os.getpid(),'started':storage.utc(),'estimate_incremental_bytes':need,
 'before_bytes':before,'ephemeral':False,'owner':'/root/core_search','source':source,
 'kind':'original-swift-foundation-component','component_scratch':str(out/'module-cache')}
lease=storage.STATE/'leases'/(plan['job_key']+'.json');storage.atomic(lease,rec)
command=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',
 str(repo/'Tests/HQ/annotation-revision-close-recovery/run_directory_guards.py'),'--output',str(out),
 '--reuse-pair-result',str(ev/'native-attempt03/RESULT.json'),
 '--reuse-pair-result-sha256','a91a3a76bbf38e7436e445d3ae3a9dccbc6fb57099bb49eba43c64bd23d66e9c']
(ev/'NATIVE-COMMAND04.json').write_text(json.dumps(command,indent=2)+'\n')
child=None;rc=125
try:
 with (ev/'native-controller04.stdout').open('w') as so,(ev/'native-controller04.stderr').open('w') as se:
  child=subprocess.Popen(command,cwd=repo,stdout=so,stderr=se,start_new_session=True)
  rec['child_pid']=child.pid;storage.atomic(lease,rec)
  def forward(sig,frame):
   if child.poll() is None:os.killpg(child.pid,sig)
  for sig in [signal.SIGTERM,signal.SIGINT,signal.SIGHUP]:signal.signal(sig,forward)
  try:rc=child.wait(timeout=500)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGTERM)
   try:child.wait(timeout=15)
   except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
   rc=124
finally:
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGTERM)
  try:child.wait(timeout=15)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
 rec.update(state='finished',finished=storage.utc(),exit_code=rc,after_bytes=storage.free(),
            estimate_incremental_bytes=0,child_pid=None)
 storage.atomic(lease,rec);storage.log({'action':'original-swift-component-finished',**rec})
 lock.close()
 result={'source':source,'returncode':rc,'lease':str(lease),'actual_host':os.uname().nodename,
 'owner_pid':os.getpid(),'result_path':str(out/'RESULT.json'),'finished':storage.utc()}
 if (out/'RESULT.json').exists():
  j=json.loads((out/'RESULT.json').read_text())
  result.update({k:j.get(k) for k in ['status','error','summary','source_unchanged']})
  result['result_sha256']=hashlib.sha256((out/'RESULT.json').read_bytes()).hexdigest()
 (ev/'NATIVE-CONTROLLER04.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result))
raise SystemExit(rc)
