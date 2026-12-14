import pathlib,subprocess,datetime,json,hashlib,re,os,sys,base64,gzip,time,resource
started=time.monotonic()
root=pathlib.Path('/Users/m1/builds/otz-noam-study-descriptor-d6a5d86b-attempt02-mac1')
assert not root.exists(),'preserve existing scope'
assert os.getuid()==501
def q(a): return subprocess.check_output(a,text=True,timeout=10).strip()
assert q(['/bin/hostname'])=='109bcd84-6a7a-475f-9c53-0cf427912d04'
raw=base64.b64decode(sys.argv[1]+sys.argv[2],validate=True)
assert hashlib.sha256(raw).hexdigest()=='fa9aa71950d54aeede320e2635f87ed8ccc97e10061cbcba43d002806191f843'
files={n:base64.b64decode(v,validate=True) for n,v in json.loads(gzip.decompress(raw)).items()}
assert len(files)==14
assert hashlib.sha256(files['controller.py']).hexdigest()=='7f126df491c716cdbb2a64de0054023a267a1a1fa894cee84b7760c7bb8835b5'
for n,s in json.loads(files['SOURCE-PINS.json']).items(): assert hashlib.sha256(files[n]).hexdigest()==s,n
vm=q(['/usr/bin/vm_stat']);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'Pages '+k+r':\s+(\d+)',vm).group(1)) for k in ['free','inactive','speculative'])*page
free=int(q(['/bin/df','-k','/System/Volumes/Data']).splitlines()[-1].split()[3])*1024
pressure=int(q(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
rows=[]
for line in q(['/bin/ps','-axo','pid=,ppid=,pgid=,rss=,lstart=,comm=']).splitlines():
 a=line.split(None,9)
 if len(a)==10: rows.append({'pid':int(a[0]),'ppid':int(a[1]),'pgid':int(a[2]),'rss':int(a[3])*1024,'birth':' '.join(a[4:9]),'comm':a[9]})
comp=[p for p in rows if pathlib.Path(p['comm']).name in ['swiftc','swift-frontend','clang','clang++','xcodebuild']]
obs={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controller_pid':os.getpid(),'controller_birth':next(p['birth'] for p in rows if p['pid']==os.getpid()),'reclaimable_RAM':ram,'free_disk':free,'pressure':pressure,'required_RAM':4966055936,'required_disk':17326669824,'foreign_compilers':comp,'offload_sha256':hashlib.sha256(pathlib.Path('/tmp/mac1_offload_200m.py').read_bytes()).hexdigest(),'peer_source_receipt':json.loads(sys.argv[3]),'payload_sha256':hashlib.sha256(raw).hexdigest(),'provider_RAM_cap':128*1024**2,'provider_NEW_cap':4*1024**2}
assert obs['offload_sha256']=='163242c99a9697279a0a054b8261ebd091190aaaac8d3295832445f2a62527d7'
if ram<4966055936 or free<17326669824 or pressure!=1 or comp:
 print(json.dumps({'status':'PRE_DISPATCH_REFUSAL','observation':obs}));sys.exit(1)
assert resource.getrusage(resource.RUSAGE_SELF).ru_maxrss<128*1024**2
assert sum(map(len,files.values()))+len(sys.argv[3])<4*1024**2
root.mkdir()
(root/'.storage-pin').write_text('Noam agent-fdf37b4d838c4488840bf300ee76892b; parent conv-d6a5d86b81754bb3adec6ba9b7762ceb. Preserve source, raw evidence and controller. Component only.\n')
for name,b in files.items():
 rel=pathlib.PurePosixPath(name)
 assert not rel.is_absolute() and '..' not in rel.parts
 dest=root/name;dest.parent.mkdir(parents=True,exist_ok=True)
 with dest.open('xb') as f:f.write(b)
obs['stage_seconds']=time.monotonic()-started
obs['bootstrap_peak_RSS']=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
(root/'BOOTSTRAP-ADMISSION.json').write_text(json.dumps(obs,indent=2)+'\n')
print(json.dumps({'status':'ENTERED','utc':obs['at'],'pid':os.getpid(),'root':str(root),'bootstrap_seconds':obs['stage_seconds']}),flush=True)
os.execv(sys.executable,[sys.executable,str(root/'controller.py'),str(root)])
