import os,sys,json,time,datetime,subprocess,pathlib,hashlib,shutil,re
p=json.loads(sys.argv[1])
assert p['admission_authorized'] is True, 'Explicit new root grant required'
assert p['operator_agent_id']=='agent-e05932c2d32d4525bb21bfab0958aed7'
assert time.time()<p['entry_before_epoch'], 'Explicit new entry window expired'
assert p['own_new_bytes_budget']==128*2**20 and p['own_aggregate_rss_budget']==512*2**20 and p['whole_seconds_budget']==120
assert os.getuid()==501 and os.getgid()==20
assert subprocess.check_output(['/bin/hostname'],text=True).strip()=='b9c3396a-d75c-4700-870e-9cb7387c97ae'
root=pathlib.Path('/Users/m1/builds/otz-avner-favorites-1a65c408-20261213')
if root.exists(): raise SystemExit('REFUSED_existing_owned_namespace')
pressure=int(subprocess.check_output(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],text=True))
m=subprocess.check_output(['/usr/bin/memory_pressure','-Q'],text=True,timeout=3)
pct=int(re.search(r'System-wide memory free percentage:\s*(\d+)%',m).group(1))
total=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True))
disk=shutil.disk_usage('/System/Volumes/Data').free
owners=p['forecasts']['owners']
assert len({f['owner'] for f in owners})==len(owners)
assert all(f['source_ref'] and isinstance(f['ram_bytes'],int) and f['ram_bytes']>=0 and isinstance(f['disk_bytes'],int) and f['disk_bytes']>=0 for f in owners)
by_owner={f['owner']:f for f in owners}
assert by_owner['OS']['ram_bytes']>=int(2.5*2**30) and by_owner['OS']['disk_bytes']>=7*2**30
assert by_owner['agent-51c41cf4128643779f6475bb5c7feb83']['ram_bytes']>=512*2**20 and by_owner['agent-51c41cf4128643779f6475bb5c7feb83']['disk_bytes']>=128*2**20
required_ram=sum(f['ram_bytes'] for f in owners)
required_disk=sum(f['disk_bytes'] for f in owners)
rows=[]
ps=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,rss=,lstart=,comm='],text=True)
for line in ps.splitlines():
 f=line.strip().split(None,9)
 if len(f)==10:rows.append({'pid':int(f[0]),'ppid':int(f[1]),'pgid':int(f[2]),'rss':int(f[3])*1024,'started':' '.join(f[4:9]),'comm':f[9]})
commands={}
for line in subprocess.check_output(['/bin/ps','-axo','pid=,command='],text=True).splitlines():
 f=line.strip().split(None,1)
 if len(f)==2:commands[int(f[0])]=f[1]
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
assert p['inputs']['store_baseline']['git_blob_sha']=='3ea34f2be8a2acc1ef1c1d9a6373a4f490fa6bfd'
assert p['inputs']['store_candidate']['git_blob_sha']=='1a65c408547f3ba024f72ae3e906faed6e8415d0'
assert p['inputs']['models']['git_blob_sha']=='3c121c137f133fbeae5ef9548e2ad369a84273ff'
swiftc='/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
version=subprocess.check_output([swiftc,'--version'],text=True,stderr=subprocess.STDOUT)
assert 'Apple Swift version 6.4' in version
sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
header=pathlib.Path(sdk)/'usr/include/sqlite3.h'
assert header.is_file()
os.umask(0o077)
root.mkdir(mode=0o700)
for n in ['cache','tmp']:(root/n).mkdir(mode=0o700)
files={'LibraryBackendModels.swift':'models','MaktabahUserDataFileLease.swift':'lease','BooksData.swift':'books','ReadingEntry.swift':'reading','String+Arabic.swift':'arabic','String+ArabicDigits.swift':'digits','StringInterner.swift':'interner','QualifiedLocatorStore_baseline.swift':'store_baseline','QualifiedLocatorStore_candidate.swift':'store_candidate','OriginalHistoryMembers_baseline.swift':'members_baseline','OriginalHistoryMembers_candidate.swift':'members_candidate','FixturePorts.swift':'ports','Driver.swift':'driver'}
for name,key in files.items():(root/name).write_bytes(p['inputs'][key]['content'].encode())
assert hashlib.sha256(p['runner'].encode()).hexdigest()==p['controller_sha256']
(root/'run_mac_component.py').write_text(p['runner'])
entry=time.time()
admission={'agent_id':'agent-51c41cf4128643779f6475bb5c7feb83','run_id':'chat-50720875343d4dee9ec7252a0adb80b5','conversation_id':'conv-1e6cdadff974452ebeaf152dab0f0728','entry_utc':datetime.datetime.fromtimestamp(entry,datetime.timezone.utc).isoformat(),'deadline_epoch':entry+120,'gate':gate,'source_head':p['source_head'],'integrated_head':p['integrated_head'],'swiftc':swiftc,'swift_version':version,'sdk':sdk,'sqlite_header':str(header),'sqlite_header_sha256':hashlib.sha256(header.read_bytes()).hexdigest(),'inputs':{k:{a:v[a] for a in ['sha256','git_blob_sha']} for k,v in p['inputs'].items()},'root':str(root),'new_bytes_budget':128*2**20,'aggregate_rss_budget':512*2**20,'whole_seconds_budget':120,'compiler_owner':'Ariel operator for Avner favorites component; no app/simulator/release','operator_agent_id':p['operator_agent_id'],'grant_ref':p['grant_ref'],'joined_forecasts':p['forecasts'],'joined_compilers':compilers,'joined_foreign_ancestors':joined_roots,'controller_sha256':p['controller_sha256']}
(root/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
print(json.dumps(admission,indent=2))

sys.stdout.flush()
os.execv(sys.executable,[sys.executable,str(root/'run_mac_component.py'),str(root)])
