import os,sys,json,time,datetime,subprocess,pathlib,hashlib,shutil,re
def probe(command,timeout=3):
 observer=subprocess.Popen(command,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
 try:output,error=observer.communicate(timeout=timeout)
 except BaseException:
  try:observer.kill()
  except ProcessLookupError:pass
  try:observer.communicate(timeout=1)
  except subprocess.TimeoutExpired as exc:raise RuntimeError('owned_probe_could_not_be_reaped:'+str(observer.pid)) from exc
  raise
 if observer.returncode!=0:raise RuntimeError('owned_probe_failed:'+json.dumps({'pid':observer.pid,'returncode':observer.returncode,'stderr':error[:500]}))
 return output
p=json.loads(sys.argv[1])
assert p['admission_authorized'] is True, 'Explicit new root grant required'
assert p['operator_agent_id']=='agent-6027374d897d47c5aa75e0999c9d0177'
assert p['operator_run_id']=='chat-de7e89c35f414928b66b2dee8887caaf'
assert time.time()<p['entry_before_epoch'], 'Explicit new entry window expired'
assert p['own_new_bytes_budget']==128*2**20 and p['own_aggregate_rss_budget']==512*2**20 and p['whole_seconds_budget']==120
assert os.getuid()==501 and os.getgid()==20
assert probe(['/bin/hostname']).strip()=='1f624907-58ac-4503-b147-02480113b67a'
root=pathlib.Path('/Users/m1/builds/otz-ariel-history-composite-v5-7f1757a3-attempt01-mac1')
if root.exists(): raise SystemExit('REFUSED_existing_owned_namespace')
pressure=int(probe(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
m=probe(['/usr/bin/memory_pressure','-Q'])
pct=int(re.search(r'System-wide memory free percentage:\s*(\d+)%',m).group(1))
total=int(probe(['/usr/sbin/sysctl','-n','hw.memsize']))
disk=shutil.disk_usage('/System/Volumes/Data').free
owners=p['forecasts']['owners']
assert len({f['owner'] for f in owners})==len(owners)
assert all(f['source_ref'] and isinstance(f['ram_bytes'],int) and f['ram_bytes']>=0 and isinstance(f['disk_bytes'],int) and f['disk_bytes']>=0 for f in owners)
by_owner={f['owner']:f for f in owners}
assert by_owner['OS']['ram_bytes']>=int(2.5*2**30) and by_owner['OS']['disk_bytes']>=7*2**30
assert by_owner['agent-6027374d897d47c5aa75e0999c9d0177']['ram_bytes']>=512*2**20 and by_owner['agent-6027374d897d47c5aa75e0999c9d0177']['disk_bytes']>=128*2**20
required_ram=sum(f['ram_bytes'] for f in owners)
required_disk=sum(f['disk_bytes'] for f in owners)
rows=[];seen=set()
ps=probe(['/bin/ps','-axo','pid=,ppid=,pgid=,rss=,lstart=,comm='],2)
for line in ps.splitlines():
 if not line.strip():continue
 f=line.strip().split(None,9)
 if len(f)!=10:raise RuntimeError('ps_snapshot_malformed_field_count')
 pid,ppid,pgid,rss=map(int,f[:4])
 if min(pid,ppid,pgid,rss)<0 or pid in seen:raise RuntimeError('ps_snapshot_invalid_or_duplicate_identity')
 seen.add(pid)
 rows.append({'pid':pid,'ppid':ppid,'pgid':pgid,'rss':rss*1024,'started':' '.join(f[4:9]),'comm':f[9]})
if os.getpid() not in seen:raise RuntimeError('ps_snapshot_missing_stage_controller')
commands={}
for line in probe(['/bin/ps','-axo','pid=,command='],2).splitlines():
 if not line.strip():continue
 f=line.strip().split(None,1)
 if len(f)!=2:raise RuntimeError('ps_command_snapshot_malformed_field_count')
 pid=int(f[0])
 if pid<0 or pid in commands:raise RuntimeError('ps_command_snapshot_invalid_identity')
 commands[pid]=f[1]
by_pid={r['pid']:r for r in rows}
scopes=p['authorized_foreign_scopes']
def known_foreign(row):
 chain=[];seen=set();current=row
 while current and current['pid'] not in seen:
  seen.add(current['pid']);chain.append(current);current=by_pid.get(current['ppid'])
 for scope in scopes:
  owned=any(r['pid']==scope['pid'] or r['pgid']==scope['pgid'] for r in chain)
  path=any(scope['workspace'] in commands.get(r['pid'],'') for r in chain)
  if owned and path:return True
 return False
compilers=[r for r in rows if pathlib.Path(r['comm']).name in {'swiftc','swift-frontend','swift-driver','xcodebuild','clang','clang++'}]
unknown=[r for r in compilers if not known_foreign(r)]
scope_ids={v for s in scopes for v in [s['pid'],s['pgid']]}
joined_roots=[r for r in rows if r['pid'] in scope_ids and known_foreign(r)]
gate={'pressure':pressure,'free_percent':pct,'estimated_available_ram':total*pct//100,'required_ram':required_ram,'disk_free':disk,'required_disk':required_disk,'compilers':compilers,'unknown_compilers':unknown}
if pressure!=1 or total*pct//100<required_ram or disk<required_disk or unknown:raise SystemExit('REFUSED_GATE '+json.dumps(gate))
for k,v in p['inputs'].items():
 b=v['content'].encode()
 assert hashlib.sha256(b).hexdigest()==v['sha256'],k
 assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==v['git_blob_sha'],k
assert len(p['inputs'])==12 and sum(len(v['content'].encode()) for v in p['inputs'].values())==148962
assert p['inputs']['history_product_baseline']['git_blob_sha']=='2fe70866deb7eb4b7b0334186bcc6849ac990c0d'
assert p['inputs']['history_product_candidate']['git_blob_sha']=='b7dbe27ae9e1e72586e4dfb8998454ad2c1298a5'
assert p['inputs']['sqlite']['git_blob_sha']=='ede7b0ba1553ddf7a68791a96dad27c43c91a5cd'
assert p['inputs']['pending']['git_blob_sha']=='52f4039c55aac40b8cccb9cf01441cecda1ef3a8'
assert p['inputs']['driver']['sha256']=='a6b68b7ae9b5d0c24e511e9e3d886f7b629a60438e2763938ec544e71c543510'
assert p['inputs']['ports']['sha256']=='fb62469080519139bf4a1b8f1546366b377f8778f3d64a648705222c91546fd1'
suffixes=[]
for label in ['baseline','candidate']:
 original=p['inputs']['history_product_'+label]['content']
 assembled=p['inputs']['history_'+label]['content']
 assert assembled.startswith(original)
 suffixes.append(assembled[len(original):])
assert [hashlib.sha256(s.encode()).hexdigest() for s in suffixes]==['32d7d9be88cf4e000aa52b7f7515f90faebeaf74bcad22c850a375ca88d32d36', 'c069f3302bbf8cc2eb264e0309c149a72a50a1b3156bad0cfb4b70b6b39431a9']
assert p['inputs']['core_baseline']['git_blob_sha']=='49c264d9ba6948e00d589cdaf585378884ba2c15'
assert p['inputs']['core_candidate']['git_blob_sha']=='b1150e9c9092b8a1851e52e86e14b3667f183de4'
preferences_root=pathlib.Path('/Users/m1/Library/Preferences')
preferences_prefix='org.otzaria.yael.history-crud.'
preferences_before=[]
for directory in [preferences_root,preferences_root/'ByHost']:
 if directory.is_dir():
  preferences_before.extend(str(v) for v in directory.glob(preferences_prefix+'*'))
assert not preferences_before, 'Existing private preferences namespace requires ownership review; never delete to gain admission'
swiftc='/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
version=probe([swiftc,'--version'],5)
assert 'Apple Swift version 6.4' in version
sdk=probe(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],5).strip()
header=pathlib.Path(sdk)/'usr/include/sqlite3.h'
assert header.is_file()
assert hashlib.sha256(p['runner'].encode()).hexdigest()==p['controller_sha256']
assert time.time()<p['entry_before_epoch'], 'Entry window expired before first allocation'
entry=time.time()
os.umask(0o077)
root.mkdir(mode=0o700)
for n in ['cache','tmp']:(root/n).mkdir(mode=0o700)
files={'SQLiteDatabase.swift':'sqlite','SyncPendingStore.swift':'pending','ReadingEntry.swift':'reading','Array+Chunked.swift':'chunked','HistoryProduct_baseline.txt':'history_product_baseline','HistoryProduct_candidate.txt':'history_product_candidate','HistoryDatabaseManager_baseline.swift':'history_baseline','HistoryDatabaseManager_candidate.swift':'history_candidate','FixturePorts.swift':'ports','Driver.swift':'driver','HistoryCore_baseline.txt':'core_baseline','HistoryCore_candidate.txt':'core_candidate'}
for name,key in files.items():(root/name).write_bytes(p['inputs'][key]['content'].encode())
(root/'run_mac_component.py').write_text(p['runner'])
admission={'agent_id':'agent-6027374d897d47c5aa75e0999c9d0177','run_id':'chat-de7e89c35f414928b66b2dee8887caaf','conversation_id':'conv-7f1757a35c5a4a8eb58c62eff20d30ae','entry_utc':datetime.datetime.fromtimestamp(entry,datetime.timezone.utc).isoformat(),'deadline_epoch':entry+120,'gate':gate,'source_head':p['source_head'],'integrated_head':p['integrated_head'],'swiftc':swiftc,'swift_version':version,'sdk':sdk,'sqlite_header':str(header),'sqlite_header_sha256':hashlib.sha256(header.read_bytes()).hexdigest(),'inputs':{k:{a:v[a] for a in ['sha256','git_blob_sha']} for k,v in p['inputs'].items()},'root':str(root),'new_bytes_budget':128*2**20,'aggregate_rss_budget':512*2**20,'whole_seconds_budget':120,'compiler_owner':'Ariel V5 operator and owner for original History order/composite component; no app/simulator/release','operator_agent_id':p['operator_agent_id'],'operator_run_id':p['operator_run_id'],'grant_ref':p['grant_ref'],'joined_forecasts':p['forecasts'],'joined_compilers':compilers,'joined_foreign_ancestors':joined_roots,'controller_sha256':p['controller_sha256'],'source_files':files,'private_preferences_before':preferences_before,'preferences_root':str(preferences_root),'preferences_prefix':preferences_prefix,'preferences_safety_allowance_bytes':1024*1024,'producer_case_count':17,'producer_assertions':82,'restart_case_count':0,'restart_assertions':0,'combined_cases_per_variant':17,'combined_assertions_per_variant':82,'run_budget_contract':'Original composite17/82 including unchanged CRUD9 controls within5s per variant; two compiles each45s; terminal15s reserved inside whole120s from first component allocation'}
admission['terminal_result_payload_reserve_bytes']=1024*1024
admission['allocation_accounting']='Root/directory/file blocks with device/inode deduplication, private preferences actual files,1MiB preference temporary-file allowance and1MiB RESULT write reserve, all inside128MiB. Runtime subtracts only observed owned allocations from own future forecast; OS and foreign forecasts unchanged.'
(root/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
print(json.dumps(admission,indent=2))

sys.stdout.flush()
os.execv(sys.executable,[sys.executable,str(root/'run_mac_component.py'),str(root)])
