import os,sys,json,time,datetime,subprocess,pathlib,hashlib,shutil,re,gzip,base64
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
transport=gzip.decompress(base64.b64decode(p.pop('inputs_gzip_base64'),validate=True))
assert len(transport)==p['inputs_json_bytes'] and hashlib.sha256(transport).hexdigest()==p['inputs_json_sha256'], 'Exact source transport differs'
p['inputs']=json.loads(transport)
assert p['admission_authorized'] is True, 'Explicit new root grant required'
assert p['operator_agent_id']=='agent-f9f5e97be4914298805813b89af55a4b'
assert p['operator_run_id']=='chat-f2fe07f03b0942bc81f3fcc060643833'
assert p['source_head']=='6f82546ad71828c91cb900f7fb3ef7fd416a7e3d'
assert time.time()<p['entry_before_epoch'], 'Explicit new entry window expired'
assert p['own_new_bytes_budget']==24*2**30 and p['own_aggregate_rss_budget']==26*2**30 and p['whole_seconds_budget']==3600
assert os.getuid()==501 and os.getgid()==20
assert probe(['/bin/hostname']).strip()=='1f624907-58ac-4503-b147-02480113b67a'
root=pathlib.Path('/Users/m1/builds/zayit-noam-v5-macos-6f82546a-7f1757a3-build01')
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
assert by_owner['OS']['ram_bytes']>=3*2**30 and by_owner['OS']['disk_bytes']>=7*2**30
assert by_owner['agent-f9f5e97be4914298805813b89af55a4b']['ram_bytes']>=26*2**30 and by_owner['agent-f9f5e97be4914298805813b89af55a4b']['disk_bytes']>=24*2**30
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
compilers=[r for r in rows if pathlib.Path(r['comm']).name in {'swiftc','swift-frontend','swift-driver','xcodebuild','clang','clang++','java','javaw','native-image','gradle','kotlinc'}]
unknown=[r for r in compilers if not known_foreign(r)]
scope_ids={v for s in scopes for v in [s['pid'],s['pgid']]}
joined_roots=[r for r in rows if r['pid'] in scope_ids and known_foreign(r)]
gate={'pressure':pressure,'free_percent':pct,'estimated_available_ram':total*pct//100,'required_ram':required_ram,'disk_free':disk,'required_disk':required_disk,'compilers':compilers,'unknown_compilers':unknown}
if pressure!=1 or total*pct//100<required_ram or disk<required_disk or unknown:raise SystemExit('REFUSED_GATE '+json.dumps(gate))
for k,v in p['inputs'].items():
 b=v['content'].encode()
 assert hashlib.sha256(b).hexdigest()==v['sha256'],k
 assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==v['git_blob_sha'],k
assert set(p['inputs'])=={'BuildFiles.py','BuildLifecycle.py','NpmProvenance.py','private-build.init.gradle','ORIGINAL-SOURCE-OBJECTS.json','INPUTS.json'}
for pin in p['foreign_source_pins']:
 assert hashlib.sha256(pathlib.Path(pin['path']).read_bytes()).hexdigest()==pin['sha256'], 'Foreign source forecast pin changed'
preferences_root=pathlib.Path('/Users/m1/Library/Preferences')
preferences_prefix='org.zayit.noam.macos-build.'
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
for n in ['cache','tmp','gradle-home','user-home','maven-local','kotlin-daemon','npm-cache','npm-prefix','electron-builder-cache','xdg-cache','xdg-config','empty-hooks']:(root/n).mkdir(mode=0o700)
for n in ['gitconfig','npm-userconfig','npm-globalconfig']:(root/n).touch(mode=0o600,exist_ok=False)
files={name:name for name in p['inputs']}
for name,key in files.items():(root/name).write_bytes(p['inputs'][key]['content'].encode())
(root/'run_mac_component.py').write_text(p['runner'])
admission={'agent_id':'agent-f9f5e97be4914298805813b89af55a4b','run_id':'chat-f2fe07f03b0942bc81f3fcc060643833','conversation_id':'conv-7f1757a35c5a4a8eb58c62eff20d30ae','entry_utc':datetime.datetime.fromtimestamp(entry,datetime.timezone.utc).isoformat(),'deadline_epoch':entry+3600,'gate':gate,'source_head':p['source_head'],'swiftc':swiftc,'swift_version':version,'sdk':sdk,'sqlite_header':str(header),'sqlite_header_sha256':hashlib.sha256(header.read_bytes()).hexdigest(),'inputs':{k:{a:v[a] for a in ['sha256','git_blob_sha']} for k,v in p['inputs'].items()},'root':str(root),'new_bytes_budget':24*2**30,'aggregate_rss_budget':26*2**30,'whole_seconds_budget':3600,'compiler_owner':'Noam V5 original local GraalVM DMG build; local intrinsic ad-hoc only; no Developer ID/notary/publish','operator_agent_id':p['operator_agent_id'],'operator_run_id':p['operator_run_id'],'grant_ref':p['grant_ref'],'joined_forecasts':p['forecasts'],'joined_compilers':compilers,'joined_foreign_ancestors':joined_roots,'controller_sha256':p['controller_sha256'],'source_files':files,'private_preferences_before':preferences_before,'preferences_root':str(preferences_root),'preferences_prefix':preferences_prefix,'preferences_safety_allowance_bytes':1024*1024,'original_product_target':':SeforimApp:packageGraalvmDmg','run_budget_contract':'Original macOS GraalVM DMG build from exact6f82546a+gitlinks; source, toolchains and resolved plugin pins verified.26GiB aggregate RSS/24GiB allocated NEW/3600s from first allocation including15s terminal reserve. Original Gradle4G/Kotlin4G preserved; native builder scoped10G. No Developer ID/notary/publish or app launch; all receipts/artifacts retained.'}
admission['terminal_result_payload_reserve_bytes']=1024*1024
admission['allocation_accounting']='Inherited History controller resource guards: root/directory/file inode blocks, private preferences actual,1MiB preference allowance and1MiB result reserve inside24GiB; OS/peer forecasts frozen'
(root/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
print(json.dumps({'entry_utc':admission['entry_utc'],'root':str(root),'gate':gate,'inputs':admission['inputs'],'controller_sha256':admission['controller_sha256']},indent=2))
sys.stdout.flush()
os.execv(sys.executable,[sys.executable,str(root/'run_mac_component.py'),str(root)])

