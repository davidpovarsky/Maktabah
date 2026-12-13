from pathlib import Path
import datetime,hashlib,json,os,signal,socket,stat,subprocess,sys,time
root=Path('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
candidate=root/'.runtime/release-candidates/web-final410485-20261213'
execution=root/'.runtime/release-executions/web-final410485-20261213'
base=root/'docs/evidence/packaging/final410485'
out=base/'runtime'
expected_driver='73ab939203c02a347ed8e15e1f48a138b405f6cbd6bbea35d0dcecd3d9ddf3ae'
expected_manifest='a5e3b4e73ee110c1cc64cbdd74b544bc79ed01febb568dd88a06fc76a7a941fb'
expected_packager='5a2a196ae72381ab116838a8236ec44bae779894c81ba9527ba9592cc1284810'
expected_head='a789ec61873b3dd610510779d64c23de2fc6526f'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(path,data):
 with path.open('x') as f:json.dump(data,f,ensure_ascii=False,indent=2);f.write('\n')
def info(pid):
 try:
  fields=Path('/proc/'+str(pid)+'/stat').read_text().rsplit(')',1)[1].split()
  return {'pid':pid,'start':fields[19],'state':fields[0],'parent':int(fields[1])}
 except (FileNotFoundError,ProcessLookupError,IndexError):return None
def identity(pid,start):
 d=info(pid);return d is not None and d['start']==start
def ports(port):
 rows=[]
 for table in ('tcp','tcp6'):
  p=Path('/proc/net')/table
  if p.exists():
   for line in p.read_text().splitlines()[1:]:
    f=line.split()
    if len(f)>9 and int(f[1].rsplit(':',1)[1],16)==port:rows.append({'table':table,'localAddress':f[1],'stateCode':f[3],'state':'LISTEN' if f[3]=='0A' else 'TIME_WAIT' if f[3]=='06' else f[3],'inode':f[9]})
 return rows
def bind(reuse=False):
 s=socket.socket(socket.AF_INET,socket.SOCK_STREAM)
 try:
  if reuse:s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
  s.bind(('127.0.0.1',4327));return {'succeeded':True,'reuseAddress':reuse}
 except OSError as e:return {'succeeded':False,'reuseAddress':reuse,'errno':e.errno}
 finally:s.close()
assert sha(root/'deploy/accept-candidate.py')==expected_driver
assert sha(root/'deploy/package-candidate.py')==expected_packager
assert sha(candidate/'candidate-manifest.json')==expected_manifest
head=subprocess.run(['git','rev-parse','HEAD'],cwd=root.parent,capture_output=True,text=True,timeout=5,check=True).stdout.strip()
assert head==expected_head, 'Source HEAD changed; no launch'
assert not execution.exists() and not out.exists()
assert execution.parent.is_dir() and not execution.parent.is_symlink() and stat.S_IMODE(execution.parent.stat().st_mode)&0o077==0
pre_rows=ports(4327);pre_bind=bind()
assert not any(r['stateCode']=='0A' for r in pre_rows) and pre_bind['succeeded'],'Port not free; no launch'
source_copy=base/'fresh-acceptance-runner.py'
assert not source_copy.exists()
source_copy.write_bytes(Path(__file__).read_bytes())
started=time.monotonic();outer_deadline=started+180;driver_deadline=started+150
command=[sys.executable,str(root/'deploy/accept-candidate.py'),'--candidate',str(candidate),'--manifest-sha256',expected_manifest,'--execution-copy',str(execution),'--port','4327','--receipt-directory',str(out),'--asset-mode','fresh','--node','/usr/local/bin/node']
record={'startedAtUTC':now(),'mode':'fresh','outerDeadlineSeconds':180,'driverBudgetSeconds':150,'cleanupReserveSeconds':30,'sourceHEAD':head,'driverSHA256':expected_driver,'manifestSHA256':expected_manifest,'packagerSHA256':expected_packager,'runnerSHA256':sha(source_copy),'command':command,'portBefore':{'tcpEntries':pre_rows,'normalBind':pre_bind},'automaticRetry':False,'publicDeploymentApproved':False,'ownedCleanupActions':[]}
log=(base/'fresh-runner-output.log').open('xb')
process=None;driver_start=None;known={}
def track():
 if process is None or driver_start is None:return
 queue=[(process.pid,driver_start)];seen=set()
 while queue:
  pid,start=queue.pop()
  if pid in seen or not identity(pid,start):continue
  seen.add(pid)
  try:children=Path('/proc/'+str(pid)+'/task/'+str(pid)+'/children').read_text().split()
  except (FileNotFoundError,ProcessLookupError):continue
  for child in children:
   data=info(int(child))
   if data is None or data['parent']!=pid:continue
   known[data['pid']]={'pid':data['pid'],'start':data['start'],'observedParent':pid}
   queue.append((data['pid'],data['start']))
def stop_exact(pid,start,sig):
 if identity(pid,start):
  try:
   os.kill(pid,sig);record['ownedCleanupActions'].append({'pid':pid,'start':start,'signal':sig})
  except ProcessLookupError:pass
try:
 process=subprocess.Popen(command,cwd=root,stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 data=info(process.pid);assert data is not None
 driver_start=data['start'];record['driver']={'pid':process.pid,'start':driver_start}
 write(base/'fresh-runner-start.json',record)
 while process.poll() is None and time.monotonic()<driver_deadline:
  track();time.sleep(0.15)
 record['timedOut']=process.poll() is None
 if record['timedOut']:
  # Freeze only our exact driver before collecting children, preventing a late spawn.
  stop_exact(process.pid,driver_start,signal.SIGSTOP);track()
  stop_exact(process.pid,driver_start,signal.SIGKILL)
  process.wait(timeout=3)
 record['returncode']=process.wait(timeout=2)
except BaseException as error:
 record['safeFailure']=type(error).__name__
finally:
 if process is not None and driver_start is not None:
  if process.poll() is None:
   stop_exact(process.pid,driver_start,signal.SIGSTOP);track()
   stop_exact(process.pid,driver_start,signal.SIGKILL)
   try:process.wait(timeout=3)
   except subprocess.TimeoutExpired:record['driverWaitFailure']=True
  for item in known.values():stop_exact(item['pid'],item['start'],signal.SIGTERM)
  until=min(time.monotonic()+5,outer_deadline-15)
  while time.monotonic()<until and any(identity(v['pid'],v['start']) for v in known.values()):time.sleep(0.1)
  for item in known.values():stop_exact(item['pid'],item['start'],signal.SIGKILL)
 log.close()
 record['trackedOwnedChildren']=list(known.values())
 record['remainingOwnedIdentities']=[v for v in known.values() if identity(v['pid'],v['start'])]
 record['driverIdentityAbsent']=process is None or driver_start is None or not identity(process.pid,driver_start)
 observed=ports(4327)
 record['portAfter']={'tcpEntries':observed,'listenerPresent':any(r['stateCode']=='0A' for r in observed),'normalBind':bind(),'reuseAddressBind':bind(True)}
 raw=out/'result.json'
 if raw.exists():
  payload=json.loads(raw.read_text())
  record['rawResult']={'path':str(raw),'sha256':sha(raw),'status':payload.get('status'),'assetAcceptance':payload.get('assetAcceptance'),'summary':payload.get('summary'),'ownedProcess':payload.get('ownedProcess'),'ownedCleanup':payload.get('ownedCleanup'),'executionIntegrityAfterRuntime':payload.get('executionIntegrityAfterRuntime'),'sealedIntegrityAfterRuntime':payload.get('sealedIntegrityAfterRuntime')}
 remaining=outer_deadline-time.monotonic()-3
 try:
  check=subprocess.run([sys.executable,str(root/'deploy/package-candidate.py'),'verify','--candidate',str(candidate)],cwd=root,capture_output=True,timeout=min(12,max(1,remaining)),check=False)
  (base/'post-runtime-verify.stdout').write_bytes(check.stdout);(base/'post-runtime-verify.stderr').write_bytes(check.stderr)
  record['independentPostVerify']={'returncode':check.returncode,'stdoutSHA256':hashlib.sha256(check.stdout).hexdigest(),'stderrSHA256':hashlib.sha256(check.stderr).hexdigest(),'result':json.loads(check.stdout) if check.stdout else None}
 except (subprocess.TimeoutExpired,json.JSONDecodeError) as error:
  record['independentPostVerify']={'status':'FAIL','safeFailure':type(error).__name__}
 record['driverSourceUnchanged']=sha(root/'deploy/accept-candidate.py')==expected_driver
 record['packagerSourceUnchanged']=sha(root/'deploy/package-candidate.py')==expected_packager
 record['manifestUnchanged']=sha(candidate/'candidate-manifest.json')==expected_manifest
 record['sourceHEADUnchanged']=subprocess.run(['git','rev-parse','HEAD'],cwd=root.parent,capture_output=True,text=True,timeout=3,check=True).stdout.strip()==expected_head
 record['finishedAtUTC']=now();record['durationSeconds']=round(time.monotonic()-started,3)
 record['withinOuter180Seconds']=time.monotonic()<=outer_deadline
 record['status']='PASS' if record.get('returncode')==0 and not record.get('timedOut') and record.get('rawResult',{}).get('status')=='PASS' and not record['remainingOwnedIdentities'] and record['driverIdentityAbsent'] and not record['portAfter']['listenerPresent'] and record['portAfter']['reuseAddressBind']['succeeded'] and record.get('independentPostVerify',{}).get('returncode')==0 and record['driverSourceUnchanged'] and record['packagerSourceUnchanged'] and record['manifestUnchanged'] and record['sourceHEADUnchanged'] and record['withinOuter180Seconds'] else 'FAIL'
 write(base/'fresh-runner-result.json',record)
 print(json.dumps({'status':record['status'],'receipt':str(base/'fresh-runner-result.json'),'receiptSHA256':sha(base/'fresh-runner-result.json'),'record':record},ensure_ascii=False))
