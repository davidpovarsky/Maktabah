import datetime,hashlib,json,os,pathlib,re,resource,signal,subprocess,sys,time
MAX=1024**3; ROOT=pathlib.Path('/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01')
CONTROLLER='d52b2dca9343a4c1d73e2dc652870320341c91d9d5b1249913540b075566566e'
HELPER='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
def utc(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def expire(signum,frame): raise TimeoutError('original whole window expired during bootstrap')
assert len(sys.argv)==2 and len(sys.argv[1].encode())<256*1024
p=json.loads(sys.argv[1]); grant=p['grant']; start=grant['entry_epoch']; deadline=grant['deadline_epoch']
assert 0<=time.time()-start<=45 and deadline-start==600
signal.signal(signal.SIGALRM,expire);signal.setitimer(signal.ITIMER_REAL,max(.01,deadline-time.time()))
assert sys.platform=='darwin' and os.getuid()==501 and not ROOT.exists()
assert hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest()==p['bootstrap_sha256']
def command(args,seconds=5):
 r=subprocess.run(args,capture_output=True,text=True,timeout=min(seconds,max(.01,deadline-time.time())))
 if r.returncode: raise RuntimeError('preflight command failed: '+str(args[0])+': '+r.stderr[:300])
 return r.stdout
assert command(['/bin/hostname']).strip()=='b9c3396a-d75c-4700-870e-9cb7387c97ae'
ps=command(['/bin/ps','-axo','pid=,ppid=,pgid=,rss=,lstart=,comm='],8)
rows=[]
for line in ps.splitlines():
 f=line.split(None,9);assert len(f)==10,'unparseable ps row'
 rows.append({'pid':int(f[0]),'ppid':int(f[1]),'pgid':int(f[2]),'rss':int(f[3])*1024,'birth':' '.join(f[4:9]),'comm':f[9]})
foreign=[r for r in rows if pathlib.Path(r['comm']).name in {'xcodebuild','swiftc','swift-frontend','clang','clang++'}]
pressure=int(command(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
memory=command(['/usr/bin/memory_pressure','-Q']);percent=int(re.search(r'System-wide memory free percentage:\s*(\d+)%',memory).group(1))
total=int(command(['/usr/sbin/sysctl','-n','hw.memsize']))
vm=command(['/usr/bin/vm_stat']);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));pages={k:int(v) for k,v in re.findall(r'^(.+?):\s+(\d+)\.',vm,re.M)}
reclaimable=page*sum(pages.get(k,0) for k in ['Pages free','Pages inactive','Pages speculative'])
v=os.statvfs('/System/Volumes/Data');free=v.f_bavail*v.f_frsize
storage=pathlib.Path('/Users/m1/.local/share/mac-storage/mac_storage.py');assert hashlib.sha256(storage.read_bytes()).hexdigest()==HELPER
sys.dont_write_bytecode=True;sys.path.insert(0,str(storage.parent));import mac_storage
leases=mac_storage.leases();peer_growth=sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in leases)
foreign_ram=sum(int(x['ram_bytes']) for x in grant['foreign_forecasts']);foreign_disk=sum(int(x['disk_bytes']) for x in grant['foreign_forecasts'])
needed_ram=grant['outer_os_ram_bytes']+foreign_ram+grant['budget_rss_bytes'];needed_disk=grant['outer_os_disk_bytes']+foreign_disk+grant['budget_new_bytes']
record={'utc':utc(),'provider_entry_epoch':start,'deadline_epoch':deadline,'provider_pid':os.getpid(),'provider_peak_rss_bytes':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,'bootstrap_sha256':p['bootstrap_sha256'],'pressure':pressure,'available_ram_estimate_bytes':total*percent//100,'reclaimable_ram_bytes':reclaimable,'disk_free_bytes':free,'needed_ram_bytes':needed_ram,'needed_disk_bytes':needed_disk,'original_inner_disk_required_bytes':512*1024**2+4*MAX+peer_growth,'foreign_compilers':foreign,'leases':leases,'process_rows':rows,'memory_pressure_original':memory,'vm_stat_original':vm,'provider_reserve_in_join':True,'controller_not_entered_yet':True}
admitted=not foreign and pressure==1 and total*percent//100>=needed_ram and reclaimable>=MAX and free>=needed_disk and free>=512*1024**2+4*MAX+peer_growth and record['provider_peak_rss_bytes']<=128*1024**2
if not admitted:
 print(json.dumps({'status':'REFUSED_BEFORE_STAGING','preflight':record}),flush=True);sys.exit(75)
expected={'CURRENT-18-INPUTS.json':'df72c0777d33170a9634b3049e7cb9d82a51ac076b21007ddc2b61ab612cc9fb','ZIP-OBJECT-MANIFEST.json':'f6d868872ff61b55aee01122c392333d4e84b38c64b943c34d05153d5d82ea81','run_controls_rebound.py':'15ac6fe9de9f44ee9a6b2976cce438102859fb72dffb756418fff793b5216805','run_original_observer_bounded.py':CONTROLLER,'independent_observer_closure.py':'18141370a878a78d4cfbf015d3ced5243a0b116304de4ba639201b9f29e88557'}
assert set(p['files'])==set(expected)
for n,s in p['files'].items(): assert hashlib.sha256(s.encode()).hexdigest()==expected[n],n
ROOT.mkdir()
(ROOT/'.storage-pin').write_text('Noam Actions5 source and original evidence; retain through handoff.\n')
for n,s in p['files'].items(): (ROOT/n).write_bytes(s.encode())
(ROOT/'OWNER-ADMISSION.json').write_text(json.dumps(grant,indent=2)+'\n')
(ROOT/'BOOTSTRAP-PREFLIGHT.json').write_text(json.dumps(record,indent=2)+'\n')
assert resource.getrusage(resource.RUSAGE_SELF).ru_maxrss<=128*1024**2
print(json.dumps({'status':'ENTERING_ORIGINAL_CONTROLLER','utc':utc(),'root':str(ROOT),'controller_sha256':CONTROLLER,'deadline_epoch':deadline}),flush=True)
os.execv(sys.executable,[sys.executable,str(ROOT/'run_original_observer_bounded.py'),str(ROOT)])
