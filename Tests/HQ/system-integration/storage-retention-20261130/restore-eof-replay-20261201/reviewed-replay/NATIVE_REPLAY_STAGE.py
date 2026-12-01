import datetime,fcntl,hashlib,json,os,pathlib,subprocess,sys,zlib
STATE=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130")
ORIGINAL=STATE/"code-gc-durable-895164a2"
CODE=STATE/"code-restore-replay-e62b3ea0"
expected={'restore_stream.py':'4b64937994bfc66960961d0fa1cb3a57288de509cd68f6f8be444d5a81e9f6e2','replay_existing_products.py':'e62b3ea0513231a4d15a7f315ebcf524304ca560f84cfa505eaab38ebc3284f3','REPLAY_PLAN.json':'faff834a7f60df569993e0560ba52f6094ac2fbdf7211aede5b587751c6bb081'}
prior={'controller.py':'895164a2f577af636d36a290a717e912f5da9bb965139ecd8c7a42b90bb5fcd0','gc_archive_transport.py':'4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586','gc_cipher_durability.py':'cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b','native_metadata.py':'4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4','stream_control.py':'3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5','SOURCE_BINDING.json':'64489dd8d74ea7b3d611e4214e9b48fffb7da48e36d4d7b0daa03f78da19a5c4','adopt_existing_capsule.py':'ca215f1493ecb62beb0838ed7f10ade82378878d9e41d98757b134febbd9a6a6','adopt_existing_capsule_v3.py':'c5d42e0c8d6dadd64444d6a04cefac871bdfd8c2fcdd13b73d4866e2e58bf8d2'}
sha=lambda raw:hashlib.sha256(raw).hexdigest()
def physical(p):
 assert p.resolve(strict=True)==p and all(not x.is_symlink() for x in [p,*p.parents])
def free():
 p=subprocess.run(["/bin/df","-k","/System/Volumes/Data"],capture_output=True,text=True,check=True,timeout=10)
 return int(p.stdout.splitlines()[-1].split()[3])*1024
held=[];result={"schema":"otzaria.native-transport-source-stage/1","status":"STARTED","at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"payloadTransfers":0,"originalSourceChanged":False,"allocationWindowHandbackAllowed":False}
failure=None
try:
 assert os.getuid()==501
 physical(STATE);physical(ORIGINAL)
 raw=sys.stdin.buffer.read(65537);assert len(raw)<=65536
 decoder=zlib.decompressobj();payload=decoder.decompress(raw,196609)
 assert len(payload)<=196608 and decoder.eof and not decoder.unconsumed_tail and not decoder.unused_data
 packet=json.loads(payload);assert set(packet)==set(expected) and all(isinstance(x,str) for x in packet.values())
 values={name:value.encode("utf-8") for name,value in packet.items()}
 assert sum(map(len,values.values()))<=128*1024
 assert {name:sha(value) for name,value in values.items()}==expected
 assert ORIGINAL.stat().st_uid==501 and {p.name for p in ORIGINAL.iterdir()}==set(prior)
 for name,digest in prior.items():
  p=ORIGINAL/name;physical(p);assert p.is_file() and p.stat().st_uid==501 and sha(p.read_bytes())==digest
 plan=json.loads(values["REPLAY_PLAN.json"])
 preserved={}
 for key in ("originalPlan","failedAttempt"):
  p=pathlib.Path(plan[key]["path"]);physical(p);assert p.stat().st_size<=400000
  assert sha(p.read_bytes())==plan[key]["sha256"];preserved[key]=plan[key]
 binding=json.loads((ORIGINAL/"SOURCE_BINDING.json").read_bytes())
 for key in ("originalPreparedPlan","existingCompatibilityProof","existingDurabilityProof"):
  p=pathlib.Path(binding[key]["path"]);physical(p)
  assert sha(p.read_bytes())==binding[key]["sha256"];preserved[key]=binding[key]
 for path in [pathlib.Path("/Users/m1/.local/state/mac-storage/maintenance.lock"),pathlib.Path("/Users/m1/caches/.scaleway-cache-maintenance.lock")]:
  physical(path);f=path.open("r+");held.append(f);fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
 result["freeBeforeBytes"]=free()
 assert result["freeBeforeBytes"]>=2*1024**3+32*1024**2+256*1024
 assert not os.path.lexists(CODE)
 source=pathlib.Path(binding["source"]);physical(source);assert source.is_dir()
 CODE.mkdir(mode=0o700)
 for name,value in values.items():
  with (CODE/name).open("xb") as f:
   f.write(value);f.flush();os.fsync(f.fileno())
  assert sha((CODE/name).read_bytes())==expected[name]
 for p in (CODE,STATE):
  fd=os.open(p,os.O_RDONLY)
  try:os.fsync(fd)
  finally:os.close(fd)
 assert all(sha((ORIGINAL/name).read_bytes())==digest for name,digest in prior.items())
 result.update(status="EXACT_NATIVE_TRANSPORT_SOURCE_STAGED",codeDirectory=str(CODE),files=expected,preservedInputs=preserved,stagedBytes=sum(map(len,values.values())),freeAfterBytes=free())
except BaseException as error:
 failure=error;result.update(status="SOURCE_STAGE_REFUSED_OR_PARTIAL_RETAINED",error={"type":type(error).__name__,"message":str(error)})
finally:
 for f in reversed(held):f.close()
 result.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),allocationWindowHandbackAllowed=True)
 print(json.dumps(result,sort_keys=True),flush=True)
if failure is not None:raise failure
