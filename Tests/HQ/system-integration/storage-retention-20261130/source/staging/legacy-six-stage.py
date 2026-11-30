import base64,datetime,fcntl,hashlib,json,os,pathlib,stat,subprocess
PACKET_BASE64="__EXACT_LEGACY_STAGING_PACKET_BASE64__"
PACKET_SHA256="e532d086ba8eaa0e48e0174a54733c113d8cb26172b423aa4598a3be9c9477ea"
BASE=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130")
STAGE=BASE/"legacy-products-staging-20261130"
def syncdir(p):
 fd=os.open(p,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
 try:os.fsync(fd)
 finally:os.close(fd)
def available():
 p=subprocess.run(['/bin/df','-k','/System/Volumes/Data'],capture_output=True,text=True,check=True,timeout=10)
 return int(p.stdout.splitlines()[-1].split()[3])*1024
raw=base64.b64decode(PACKET_BASE64,validate=True);assert hashlib.sha256(raw).hexdigest()==PACKET_SHA256
packet=json.loads(raw);assert packet['owner']=='/root/apple_surface_research' and packet['base']==str(BASE) and packet['stage']==str(STAGE)
assert os.getuid()==501 and BASE.resolve(strict=True)==BASE and all(not p.is_symlink() for p in [BASE,*BASE.parents])
rows={x['destination']:x for x in packet['files']};assert len(rows)==len(packet['files'])
decoded={}
for name,row in rows.items():
 data=base64.b64decode(row['base64'],validate=True);assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'];decoded[name]=data
proposal_bytes=decoded[str(STAGE/'PROPOSAL.json')];assert hashlib.sha256(proposal_bytes).hexdigest()=='9b5ecc85f696870f130d39a8ac55024aa48477a1f17301cbf04fdc18d212a4b8'
proposal=json.loads(proposal_bytes);assert len(proposal['scopes'])==6
expected={str(STAGE/'PROPOSAL.json'):'9b5ecc85f696870f130d39a8ac55024aa48477a1f17301cbf04fdc18d212a4b8',str(STAGE/'FUNCTION_PARITY.json'):'a066d9e66f094a648647e2e207857fd8562aa8a4f6df0550884e6240a2ea2492',str(STAGE/'LAYOUT_AND_PROVENANCE_READONLY.json'):'35044162abb9595454b084a5a2ff114aee43da96ef0db840749d488521d36264',str(STAGE/'NATIVE_UNITS_READONLY.json'):'6b578daec1936aa5e9a854af749690893ec2c43f5ef31b3c9b9d90ea7392a5e6'}
roots=[STAGE];codes=[]
for i,s in enumerate(proposal['scopes'],1):
 state=BASE/('legacy-products-%02d-controller-20261130'%i);assert str(state)==s['state'] and s['id']==i
 code=state/('code-'+s['controllerSHA256'][:16]);roots.append(state);codes.append(code)
 expected[str(code/'controller.py')]=s['controllerSHA256']
 for name,h in proposal['helpers'].items():expected[str(code/name)]=h
 expected[str(state/'QUALIFIED_INVENTORY.json')]=s['inventorySHA256']
assert set(decoded)==set(expected)
for name,h in expected.items():assert rows[name]['sha256']==h
assert sum(len(b) for b in decoded.values())==packet['payloadBytes'] and packet['payloadBytes']<1048576
assert all(not os.path.lexists(p) for p in roots)
held=[]
try:
 for name in ['/Users/m1/.local/state/mac-storage/maintenance.lock','/Users/m1/caches/.scaleway-cache-maintenance.lock']:
  f=open(name,'r+');held.append(f);fcntl.flock(f.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
 before=available();assert before>=2147483648+16777216
 assert all(not os.path.lexists(p) for p in roots)
 os.umask(0o077)
 for p in roots+codes:p.mkdir(mode=0o700)
 observed=[]
 for name,data in decoded.items():
  path=pathlib.Path(name)
  with path.open('xb') as f:f.write(data);f.flush();os.fsync(f.fileno())
  info=path.lstat();assert stat.S_ISREG(info.st_mode) and info.st_nlink==1 and hashlib.sha256(path.read_bytes()).hexdigest()==expected[name]
  observed.append({'path':name,'bytes':len(data),'sha256':expected[name]})
 after=available();assert after>=2147483648
 receipt={'schema':'maktabah.six-native-products-staged/1','state':'EXACT_SMALL_CONTROLLERS_INVENTORIES_STAGED_ONLY','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'packetSHA256':PACKET_SHA256,'payloadBytes':packet['payloadBytes'],'bothLocksHeld':True,'files':observed,'freeBytesBefore':before,'freeBytesAfter':after,'prepareInvocations':0,'uploads':0,'deletions':0}
 path=STAGE/'STAGE.json'
 with path.open('x') as f:json.dump(receipt,f,sort_keys=True,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
 for p in codes+roots+[BASE]:syncdir(p)
 print(json.dumps({**receipt,'receipt':str(path),'receiptSHA256':hashlib.sha256(path.read_bytes()).hexdigest()},sort_keys=True))
finally:
 for f in reversed(held):f.close()
