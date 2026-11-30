import base64,datetime,fcntl,hashlib,json,os,pathlib,stat,subprocess
PACKET_BASE64="__EXACT_LEGACY_STAGING_PACKET_BASE64__"
PACKET_SHA256="763bc0aa91c53c9213773fec4378a7d19595ce14404b7e9c99d8597e0386445b"
BASE=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130")
STAGE=BASE/"legacy-additional-products-staging-20261130"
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
proposal_bytes=decoded[str(STAGE/'PROPOSAL.json')];assert hashlib.sha256(proposal_bytes).hexdigest()=='95a9a4a149f7787c519ab03d5b6dbcdbca63a25989b0d4dddec9d1afe4fea0b1'
proposal=json.loads(proposal_bytes);assert len(proposal['scopes'])==9
expected={str(STAGE/'PROPOSAL.json'):'95a9a4a149f7787c519ab03d5b6dbcdbca63a25989b0d4dddec9d1afe4fea0b1',str(STAGE/'FUNCTION_PARITY.json'):'f047ccb7d8792076c397cbee60953b0298fa09b8c721c720626d1c8fb5332d3c',str(STAGE/'MORE_PRODUCTS_READONLY.json'):'000095c6ac868f32c105afdffb1ad745a271868a9b99b525ae9790f3c768f401'}
roots=[STAGE];codes=[]
for i,s in enumerate(proposal['scopes'],7):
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
 receipt={'schema':'maktabah.nine-additional-native-products-staged/1','state':'EXACT_SMALL_CONTROLLERS_INVENTORIES_STAGED_ONLY','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'packetSHA256':PACKET_SHA256,'payloadBytes':packet['payloadBytes'],'bothLocksHeld':True,'files':observed,'freeBytesBefore':before,'freeBytesAfter':after,'prepareInvocations':0,'uploads':0,'deletions':0}
 path=STAGE/'STAGE.json'
 with path.open('x') as f:json.dump(receipt,f,sort_keys=True,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
 for p in codes+roots+[BASE]:syncdir(p)
 print(json.dumps({**receipt,'receipt':str(path),'receiptSHA256':hashlib.sha256(path.read_bytes()).hexdigest()},sort_keys=True))
finally:
 for f in reversed(held):f.close()
