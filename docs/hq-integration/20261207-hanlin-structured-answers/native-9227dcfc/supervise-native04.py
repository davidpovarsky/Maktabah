import pathlib,subprocess,hashlib,json,datetime,os,re,shutil,sys,types,fcntl,time,signal
base=pathlib.Path('/Users/m1/builds/otz-hanlin-structured-mac1-e4c21e0a')
repo=base/'source'; proof=base/'native04-supervisor-9227dcfc'; result=base/'native04-9227dcfc'
assert not proof.exists() and not result.exists()
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
assert hashlib.sha256((base/'controls-prepared03-9227dcfc/SOURCE.json').read_bytes()).hexdigest()=='2dee48b2fec6ecbb0ba30675d628d0c289a2e156a779589ee529f9b93589b8d5'
driver=repo/'Tests/HQ/hanlin-consumer/run-structured-answer-controls.py'
assert hashlib.sha256(driver.read_bytes()).hexdigest()=='2c37f88960ba48d09eb4c2e534f084c9d97c26781d47006941e2af241e115658'
sha=subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD'],text=True).strip()
assert sha=='9f9b6ade8a91a4239383dc85dd69d92ff10a42d6'
plan=storage.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='otz-a2ui-controls-native04-9227dcfc',dependency_file=[str(base/'controls-prepared03-9227dcfc/package/Package.swift')]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists()
foreign=[j for j in storage.leases() if j.get('workspace')!=str(base)]
growth=sum(max(0,int(j.get('estimate_incremental_bytes',0))) for j in foreign)
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
metrics={k:int(v) for k,v in re.findall(r'^([^:]+):\s+(\d+)\.',vm,re.M)}
ram=page*sum(metrics.get(k,0) for k in ['Pages free','Pages inactive','Pages purgeable'])
margin=4*1024**3;own=512*1024**2
assert ram>=2*1024**3,('original RAM gate',ram)
assert shutil.disk_usage(base).free>=own+margin+growth,('original disk gate',shutil.disk_usage(base).free,own+margin+growth)
proof.mkdir()
for k in ['derived','sources','packages']:pathlib.Path(plan[k]).mkdir(parents=True,exist_ok=True)
command=['/opt/homebrew/opt/python@3.12/bin/python3.12','-B',str(driver),'execute','--prepared',str(base/'controls-prepared03-9227dcfc'),'--result',str(result),'--swift','/Applications/Xcode_27.2.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift']
rec={**plan,'state':'running','pid':os.getpid(),'child_pid':None,'owner':'/root','conversation_id':'conv-9227dcfc3ed74da0baa2c7a3511287d1','source':sha,'prepared_product':'507b3f6bc93f3451962265d05140f7c96823049d','started':storage.utc(),'argv':command,'estimate_incremental_bytes':own,'margin_bytes':margin,'foreign_growth':growth,'before_bytes':storage.free(),'reclaimable_ram_bytes':ram,'driver_sha256':hashlib.sha256(driver.read_bytes()).hexdigest()}
storage.atomic(lp,rec);storage.atomic(proof/'START.json',rec)
child=None;code=125;began=time.monotonic()
try:
 with (proof/'driver.log').open('xb') as out:
  child=subprocess.Popen(command,cwd=repo,stdout=out,stderr=subprocess.STDOUT,start_new_session=True)
  rec['child_pid']=child.pid;storage.atomic(lp,rec);storage.atomic(proof/'RUNNING.json',rec)
  while child.poll() is None:
   if storage.free()<margin or time.monotonic()-began>660:
    rec['stop_reason']='OS_MARGIN_OR_FINITE_DEADLINE';os.killpg(child.pid,signal.SIGINT)
    try:child.wait(timeout=15)
    except subprocess.TimeoutExpired:
     os.killpg(child.pid,signal.SIGTERM)
     try:child.wait(timeout=10)
     except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
    break
   time.sleep(3)
  code=child.returncode
except BaseException as e:
 rec['error']=type(e).__name__+': '+str(e)
 if child is not None and child.poll() is None:os.killpg(child.pid,signal.SIGTERM);child.wait()
finally:
 rec.update(state='finished',finished=storage.utc(),exit_code=code,child_pid=None,estimate_incremental_bytes=0,after_bytes=storage.free())
 if (result/'RESULT.json').exists():rec['component_result']=json.loads((result/'RESULT.json').read_text())
 storage.atomic(lp,rec);storage.atomic(proof/'RESULT.json',rec);storage.log({'action':'otz-original-structured-controls-finished',**rec});lock.close()
print(json.dumps(rec));sys.exit(code)
