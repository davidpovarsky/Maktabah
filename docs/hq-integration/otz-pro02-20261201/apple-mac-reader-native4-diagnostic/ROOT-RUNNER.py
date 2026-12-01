import pathlib,hashlib,json,tarfile,subprocess,datetime,time,os,signal,shutil,re,sys
base=pathlib.Path('/Users/m1/builds/Maktabah-otz-pro02-20261201')
attempt=base/'mac-reader-native4-diagnostic-attempt1'
attempt.mkdir(parents=True,exist_ok=False)
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
receipt={'scope':'Original AppKit Reader queue/TextKit component only; controlled provider/catalog/preferences. No app, Simulator, production corpus, UI/VoiceOver or release acceptance.','start_utc':utc(),'uid':os.getuid(),'attempt':str(attempt),'expected_packet_sha256':'e3e3beb4feacff39b9bcf8bcaeb303e3fc677492879659b00efeebb66c619df2','status':'PREFLIGHT'}
def save():(attempt/'ROOT-RESULT.json').write_text(json.dumps(receipt,indent=2)+'\n')
save()
packet=pathlib.Path('/Users/m1/sentinelx/uploads/otz-pro02-20261201/apple-native4-diagnostic-inputs-e3e3beb4.tar.gz')
assert packet.stat().st_size==123815 and sha(packet)==receipt['expected_packet_sha256']
receipt['packet']={'path':str(packet),'bytes':packet.stat().st_size,'sha256':sha(packet)}
mem=subprocess.run(['memory_pressure'],capture_output=True,text=True,timeout=15)
matches=re.findall(r'System-wide memory free percentage:\s*(\d+)%',mem.stdout)
free=shutil.disk_usage(base).free
receipt['admission']={'utc':utc(),'memory_exit':mem.returncode,'memory_free_percent':int(matches[-1]) if matches else None,'disk_free_bytes':free}
if mem.returncode or not matches or int(matches[-1])<25 or free<20*1024**3:
 receipt.update(status='BLOCKED_RESOURCE_ADMISSION',end_utc=utc());save();print(json.dumps(receipt));sys.exit(2)
with tarfile.open(packet) as t:
 for member in t.getmembers():
  p=pathlib.PurePosixPath(member.name)
  assert not p.is_absolute() and '..' not in p.parts and p.parts[0]=='apple-native4-diagnostic-inputs'
  assert member.isfile() or member.isdir()
 t.extractall(attempt)
inputs=attempt/'apple-native4-diagnostic-inputs'
assert sha(inputs/'INPUTS.json')=='ea46f25ab6d56ae2addc862b40e12ce981aad6609f14c190bd1b47eff6d6fae6'
assert sha(inputs/'native_run.py')=='9957089e63e1a99e56925f3acc27a9576696690f82802942afaabb38baef3b34'
swift=subprocess.run(['xcrun','--find','swiftc'],capture_output=True,text=True,timeout=15)
sdk=subprocess.run(['xcrun','--sdk','macosx','--show-sdk-path'],capture_output=True,text=True,timeout=15)
receipt['tool_paths']={'swiftc_exit':swift.returncode,'swiftc':swift.stdout.strip(),'swiftc_stderr':swift.stderr,'sdk_exit':sdk.returncode,'sdk':sdk.stdout.strip(),'sdk_stderr':sdk.stderr}
assert swift.returncode==sdk.returncode==0
argv=[sys.executable,str(inputs/'native_run.py'),'--inputs',str(inputs),'--output',str(attempt/'result'),'--swiftc',swift.stdout.strip(),'--sdk',sdk.stdout.strip()]
(attempt/'ROOT-COMMAND.json').write_text(json.dumps(argv,indent=2)+'\n')
start=time.monotonic()
with (attempt/'root-runner.stdout').open('wb') as out,(attempt/'root-runner.stderr').open('wb') as err:
 p=subprocess.Popen(argv,stdout=out,stderr=err,start_new_session=True)
 receipt.update(status='RUNNING',runner_pid=p.pid,runner_pgid=p.pid,runner_start_utc=utc());save()
 try:code=p.wait(timeout=390)
 except subprocess.TimeoutExpired:
  receipt['outer_timeout']=True
  os.killpg(p.pid,signal.SIGTERM)
  try:code=p.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);code=p.wait(timeout=5)
 ps=subprocess.run(['ps','-axo','pid,ppid,pgid,uid,comm'],capture_output=True,text=True,timeout=10)
 own=[]
 for line in ps.stdout.splitlines()[1:]:
  fields=line.split(None,4)
  if len(fields)>=5 and fields[2]==str(p.pid) and fields[3]==str(os.getuid()):own.append(line)
 receipt['remaining_owned_group_before_cleanup']=own
 if own:
  os.killpg(p.pid,signal.SIGTERM)
  receipt['owned_group_cleanup_sent']='SIGTERM'
receipt.update(end_utc=utc(),elapsed_seconds=time.monotonic()-start,runner_exit=code)
result=attempt/'result'/'RESULT.json'
if result.exists():receipt['component_result']={'path':str(result),'bytes':result.stat().st_size,'sha256':sha(result),'data':json.loads(result.read_text())}
receipt['status']='COMPLETED' if code==0 and not receipt.get('outer_timeout') and not own else 'NOT_ACCEPTED'
save()
summary={'path':str(attempt),'root_result_sha256':sha(attempt/'ROOT-RESULT.json'),'status':receipt['status'],'runner_exit':code,'elapsed_seconds':receipt['elapsed_seconds'],'admission':receipt['admission']}
if result.exists():summary['component']={k:receipt['component_result']['data'].get(k) for k in ['status','compile_exit','run_exit','passed','failed']};summary['component_result_sha256']=sha(result)
for name in ['compile.stderr','run.stderr']:
 f=attempt/'result'/name
 if f.exists():summary[name]={'bytes':f.stat().st_size,'sha256':sha(f),'preview':f.read_text(errors='replace')[:8500]}
print(json.dumps(summary))
sys.exit(0 if receipt['status']=='COMPLETED' else 1)
