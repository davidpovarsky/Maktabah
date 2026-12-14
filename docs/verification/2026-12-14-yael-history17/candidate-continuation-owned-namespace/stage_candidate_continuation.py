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
assert p['operator_agent_id']=='agent-cfb3fbf4cb3d4e55a600079c057abe9e'
assert p['operator_run_id']=='chat-2fd96381d31342e4b50663834ee8f435'
assert time.time()<p['entry_before_epoch'], 'Explicit new entry window expired'
assert p['own_new_bytes_budget']==128*2**20 and p['own_aggregate_rss_budget']==512*2**20 and p['whole_seconds_budget']==120
assert os.getuid()==501 and os.getgid()==20
assert probe(['/bin/hostname']).strip()=='109bcd84-6a7a-475f-9c53-0cf427912d04'
root=pathlib.Path('/Users/m1/builds/otz-yael-history-v4-d6a5d86b-20261214-mac1-candidate-cont02')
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
assert by_owner['agent-cfb3fbf4cb3d4e55a600079c057abe9e']['ram_bytes']>=512*2**20 and by_owner['agent-cfb3fbf4cb3d4e55a600079c057abe9e']['disk_bytes']>=128*2**20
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
assert len(p['inputs'])==10 and sum(len(v['content'].encode()) for v in p['inputs'].values())==129454
assert p['inputs']['history_product_baseline']['git_blob_sha']=='9a81ee066a5776861bc8e8adef6279c37d638516'
assert p['inputs']['history_product_candidate']['git_blob_sha']=='46ad77f29292f16ca540f75636ea7c86cbbc2e1a'
assert p['inputs']['sqlite']['git_blob_sha']=='ede7b0ba1553ddf7a68791a96dad27c43c91a5cd'
assert p['inputs']['pending']['git_blob_sha']=='52f4039c55aac40b8cccb9cf01441cecda1ef3a8'
assert p['inputs']['driver']['sha256']=='4c15815a79a1bdf0d724ba7d9c45dcf0d009324b148665060d5cef719abbc903'
assert p['inputs']['ports']['sha256']=='fb62469080519139bf4a1b8f1546366b377f8778f3d64a648705222c91546fd1'
suffixes=[]
for label in ['baseline','candidate']:
 original=p['inputs']['history_product_'+label]['content']
 assembled=p['inputs']['history_'+label]['content']
 assert assembled.startswith(original)
 suffixes.append(assembled[len(original):])
assert suffixes[0]==suffixes[1]
assert hashlib.sha256(suffixes[0].encode()).hexdigest()=='b5212ac0bb667cf006cdecac33ffda1ee285a9e9a3bbb2357b79a683711a2b4f'
preferences_root=pathlib.Path('/Users/m1/Library/Preferences')
preferences_prefix='org.otzaria.avner.history-migration.'
preferences_before=[]
for directory in [preferences_root,preferences_root/'ByHost']:
 if directory.is_dir():
  preferences_before.extend(str(v) for v in directory.glob(preferences_prefix+'*'))
# Explicit ownership-review branch for this closed predecessor only. Unknown,
# changed, replaced or nonempty preferences still refuse before allocation.
prior_scope = pathlib.Path('/Users/m1/builds/otz-yael-history-v4-d6a5d86b-20261214-mac1')
scope_closure_bytes = (prior_scope/'INDEPENDENT_CLOSURE.json').read_bytes()
scope_result_bytes = (prior_scope/'RESULT.json').read_bytes()
assert hashlib.sha256(scope_closure_bytes).hexdigest() == 'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1'
assert hashlib.sha256(scope_result_bytes).hexdigest() == 'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19'
closed_scope = json.loads(scope_closure_bytes)
assert closed_scope['physical_process_closure_proven'] is True
expected_preferences = {v['path']:v for v in closed_scope['allocation_before_receipt']['private_preferences']}
expected_identities = {v['path']:v for v in json.loads(scope_result_bytes)['private_preferences_retained']}
assert len(expected_preferences) == 15 and set(expected_preferences) == set(expected_identities)
assert len(preferences_before) == 15 and set(preferences_before) == set(expected_preferences), 'Unknown or missing prior preference identity'
reviewed_prior_preferences = []
for name in preferences_before:
    path = pathlib.Path(name)
    info = path.lstat()
    prior_preference = expected_preferences[name]
    identity = expected_identities[name]
    assert path.is_file() and not path.is_symlink() and info.st_uid == 501
    assert info.st_dev == identity['device'] and info.st_ino == identity['inode']
    data = path.read_bytes()
    assert len(data) == prior_preference['bytes'] == 42
    digest = hashlib.sha256(data).hexdigest()
    assert digest == prior_preference['sha256'] == '9261ecceda608ef174256e5fdc774c1e6e3dcf533409c1bc393d490d01c713f1'
    reviewed_prior_preferences.append({'path':name,'bytes':42,'sha256':digest,'uid':501,'device':info.st_dev,'inode':info.st_ino})
swiftc='/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
version=probe([swiftc,'--version'],5)
assert 'Apple Swift version 6.4' in version
sdk=probe(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],5).strip()
header=pathlib.Path(sdk)/'usr/include/sqlite3.h'
assert header.is_file()
assert hashlib.sha256(p['runner'].encode()).hexdigest()==p['controller_sha256']
PINNED_PRIOR_FILES = {'ADMISSION.json': 'f4cf72ba5f94cd7933ecd425a2c7439ab1069bcef64ea47be2b141bd2be30cac', 'RESULT.json': 'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19', 'INDEPENDENT_CLOSURE.json': 'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1', 'candidate-migration': '87faf45fdd1f1fe18907b91d90f3816d851a8d5c1c7acfe4aa6637ecca49c184', 'candidate-compile.stdout.log': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', 'candidate-compile.stderr.log': '9b59c1b68cccb42925200b4aaa6723e558130c895dda7dbbd6c4be689fc01a97'}
prior = p['continuation_provenance']
prior_root = pathlib.Path('/Users/m1/builds/otz-yael-history-v4-d6a5d86b-20261214-mac1')
assert prior['root'] == str(prior_root)
prior_bytes = {}
for name, digest in PINNED_PRIOR_FILES.items():
    path = prior_root / name
    assert path.is_file() and not path.is_symlink() and path.stat().st_uid == 501
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == digest == prior['files'][name]['sha256']
    assert len(data) == prior['files'][name]['bytes']
    prior_bytes[name] = data
prior_admission = json.loads(prior_bytes['ADMISSION.json'])
prior_result = json.loads(prior_bytes['RESULT.json'])
prior_closure = json.loads(prior_bytes['INDEPENDENT_CLOSURE.json'])
assert prior_result['status'] == 'REFUSED_OR_ABORTED'
assert prior_result['error'].startswith('capacity_gate_failed:')
assert prior_result['terminal_errors'] == [] and prior_result['completed_within_whole_budget'] is True
assert prior_closure['physical_process_closure_proven'] is True and prior_closure['all_ten_inputs_exact'] is True
assert prior_closure['result_sha256'] == PINNED_PRIOR_FILES['RESULT.json']
assert prior_closure['admission_sha256'] == PINNED_PRIOR_FILES['ADMISSION.json']
assert prior_admission['root'] == str(prior_root)
assert prior_admission['agent_id'] == p['operator_agent_id']
assert prior_admission['swiftc'] == swiftc and prior_admission['sdk'] == sdk
assert prior_admission['swift_version'] == version
assert prior_result['variants']['baseline'] == prior['baseline']
assert prior['baseline']['cases'] == 17 and prior['baseline']['assertions'] == 112
assert prior['baseline']['passed'] == 6 and prior['baseline']['failed'] == 11
assert set(prior_result['variants']) == {'baseline'}
compile_rows = [v for v in prior_result['phases'] if v['name'] == 'candidate-compile']
assert len(compile_rows) == 1 and compile_rows[0]['returncode'] == 0
expected_compile = [swiftc, '-parse-as-library', '-swift-version', '6', '-strict-concurrency=complete', '-j', '1', '-sdk', sdk, '-module-cache-path', str(prior_root/'cache'), 'SQLiteDatabase.swift', 'SyncPendingStore.swift', 'ReadingEntry.swift', 'Array+Chunked.swift', 'HistoryDatabaseManager_candidate.swift', 'FixturePorts.swift', 'Driver.swift', '-lsqlite3', '-o', str(prior_root/'candidate-migration')]
assert compile_rows[0]['command'] == expected_compile
assert compile_rows[0]['stdout_sha256'] == PINNED_PRIOR_FILES['candidate-compile.stdout.log']
assert compile_rows[0]['stderr_sha256'] == PINNED_PRIOR_FILES['candidate-compile.stderr.log']
for name, key in prior_admission['source_files'].items():
    assert prior_admission['inputs'][key]['sha256'] == p['inputs'][key]['sha256']
    assert prior_result['source_input_sha256'][name] == p['inputs'][key]['sha256']
    assert hashlib.sha256((prior_root/name).read_bytes()).hexdigest() == p['inputs'][key]['sha256']
assert len(prior_admission['source_files']) == 10
prior_groups = set(prior_result['owned_phase_groups'])
prior_known = {int(k):v for k,v in prior_result['known_owned_pid_start'].items()}
assert all(r['pid'] != prior_result['runner_pid'] and r['pgid'] not in prior_groups and prior_known.get(r['pid']) != r['started'] for r in rows)
candidate_binary_bytes = prior_bytes['candidate-migration']
assert len(candidate_binary_bytes) == 615536
assert prior['files']['candidate-migration']['mode'] == '0o700'
assert (prior_root/'candidate-migration').stat().st_mode & 0o777 == 0o700
assert time.time()<p['entry_before_epoch'], 'Entry window expired before first allocation'
entry=time.time()
os.umask(0o077)
root.mkdir(mode=0o700)
for n in ['cache','tmp']:(root/n).mkdir(mode=0o700)
files={'SQLiteDatabase.swift':'sqlite','SyncPendingStore.swift':'pending','ReadingEntry.swift':'reading','Array+Chunked.swift':'chunked','HistoryProduct_baseline.txt':'history_product_baseline','HistoryProduct_candidate.txt':'history_product_candidate','HistoryDatabaseManager_baseline.swift':'history_baseline','HistoryDatabaseManager_candidate.swift':'history_candidate','FixturePorts.swift':'ports','Driver.swift':'driver'}
for name,key in files.items():(root/name).write_bytes(p['inputs'][key]['content'].encode())
(root/'run_mac_component.py').write_text(p['runner'])
(root/'candidate-migration').write_bytes(candidate_binary_bytes)
(root/'candidate-migration').chmod(0o700)
assert hashlib.sha256((root/'candidate-migration').read_bytes()).hexdigest() == PINNED_PRIOR_FILES['candidate-migration']
assert all((prior_root/n).read_bytes() == content for n,content in prior_bytes.items())
admission={'agent_id':'agent-cfb3fbf4cb3d4e55a600079c057abe9e','run_id':'chat-2fd96381d31342e4b50663834ee8f435','conversation_id':'conv-d6a5d86b81754bb3adec6ba9b7762ceb','entry_utc':datetime.datetime.fromtimestamp(entry,datetime.timezone.utc).isoformat(),'deadline_epoch':entry+120,'gate':gate,'source_head':p['source_head'],'integrated_head':p['integrated_head'],'swiftc':swiftc,'swift_version':version,'sdk':sdk,'sqlite_header':str(header),'sqlite_header_sha256':hashlib.sha256(header.read_bytes()).hexdigest(),'inputs':{k:{a:v[a] for a in ['sha256','git_blob_sha']} for k,v in p['inputs'].items()},'root':str(root),'new_bytes_budget':128*2**20,'aggregate_rss_budget':512*2**20,'whole_seconds_budget':120,'compiler_owner':'Yael V4 operator and owner for original History migration component; no app/simulator/release','operator_agent_id':p['operator_agent_id'],'operator_run_id':p['operator_run_id'],'grant_ref':p['grant_ref'],'joined_forecasts':p['forecasts'],'joined_compilers':compilers,'joined_foreign_ancestors':joined_roots,'controller_sha256':p['controller_sha256'],'source_files':files,'private_preferences_before':preferences_before,'preferences_root':str(preferences_root),'preferences_prefix':preferences_prefix,'preferences_safety_allowance_bytes':1024*1024,'producer_case_count':16,'producer_assertions':108,'restart_case_count':1,'restart_assertions':4,'combined_cases_per_variant':17,'combined_assertions_per_variant':112,'run_budget_contract':'Producer plus post-exit restart combined within5s per variant; two compiles each45s; terminal15s reserved inside whole120s from first component allocation'}
admission['terminal_result_payload_reserve_bytes']=1024*1024
admission['allocation_accounting']='Root/directory/file blocks with device/inode deduplication, private preferences actual files,1MiB preference temporary-file allowance and1MiB RESULT write reserve, all inside128MiB. Runtime subtracts only observed owned allocations from own future forecast; OS and foreign forecasts unchanged.'
admission['continuation_provenance'] = prior
admission['continuation_scope'] = 'Retained original candidate binary only; same17cases112assertions and combined5s producer/restart. Prior baseline and compiles are separate unchanged evidence.'
admission['reviewed_prior_preferences'] = reviewed_prior_preferences
admission['prior_preferences_ownership_review'] = {'closure_sha256':'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1','result_sha256':'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19','scope':'Only15 immutable predecessor empty42B plist files, exact UID/device/inode/hash; no removal or mutation. Original fresh UUID suites remain unchanged.'}
(root/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
print(json.dumps(admission,indent=2))

sys.stdout.flush()
os.execv(sys.executable,[sys.executable,str(root/'run_mac_component.py'),str(root)])
