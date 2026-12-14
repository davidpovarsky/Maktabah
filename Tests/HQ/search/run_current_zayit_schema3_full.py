#!/usr/bin/env python3
"""Frozen second full producer, justified by canonical normalization/schema3 change."""
from pathlib import Path
import datetime, hashlib, json, os, shutil, subprocess, time, traceback
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
W=B/'search-zayit-publication'
O=B/'native-build/zayit-schema3-v42'
A=B/'native-build/zayit-source-admission/build-01'
SCHEMA=B/'native-build/zayit-unicode/schema3-admission-01'
EVIDENCE=B/'native-build/zayit-source-admission'
LEDGER=EVIDENCE/'SOURCE-PUBLICATION-MESSAGE-ONLY.json'
DB=B/'datasets/v42-20261206004418/seforim-schema7.db'
BUILDER=A/'closed-binaries/zayit-index-builder'
SOURCE_HEAD='37de5a19ca0b036e7fcaf6daf1843f719d71875d'
COMPILED_SOURCE_HEAD='8b2437c413e204b1bc4251bac9e2299c84102ef8'
RESERVE=7*1024**3
ROOT_ALLOWANCE=512*1024**2
MEASURED_BASELINE_PEAK=4530855794
BOUND_SECONDS=3300
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for block in iter(lambda:f.read(8388608),b''): h.update(block)
 return h.hexdigest()
def stamp(p):
 s=p.stat(); return {'bytes':s.st_size,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
def write(name,value):
 (O/name).write_text(json.dumps(value,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
def size(p):
 return sum(x.stat().st_size for x in p.rglob('*') if x.is_file()) if p.exists() else 0
assert not O.exists(), 'Never replace a prior run.'
free=shutil.disk_usage(B).free
assert free>=RESERVE+ROOT_ALLOWANCE+MEASURED_BASELINE_PEAK, (free,RESERVE+ROOT_ALLOWANCE+MEASURED_BASELINE_PEAK)
admission=json.loads((SCHEMA/'RESULT.json').read_text())
assert admission['passed']==33 and admission['failed']==0
assert sha(SCHEMA/'RESULT.json')=='a4b117bc21526395fc5d855904768e17c471a7262c1b7d3d4537076df5231e57'
assert sha(A/'RESULT.json')=='93ad2057d5ef3b4fc83a2715328bf1c7540d1920062459530da7b249a01e1d27'
assert sha(A/'INPUTS.json')=='fc24660436ee936ce11bd9bef793639df20ba901cd112c645ebf127edf38124a'
assert sha(BUILDER)=='e94b14a6aca9be6281bf9b74547266e1aa6ac37a2701cf097aa270b9d6bfde61'
inputs=json.loads((A/'INPUTS.json').read_text())
assert inputs['head']==COMPILED_SOURCE_HEAD
for row in inputs['files']:
 assert sha(W/row['path'])==row['sha256'],row['path']
# The native builder reads its commit metadata from the environment at runtime.
# The actual compiled source/binary remain named explicitly, and the publication
# revision has the identical whole Git tree; this is not a new compilation.
assert sha(LEDGER)=='88b7c80ef9ede5428a1f6515bc967f7e4f9f4267d8a310939763d463aad7a588'
ledger=json.loads(LEDGER.read_text())
assert ledger['compiledOriginalSource']==COMPILED_SOURCE_HEAD
assert ledger['compiledEquivalentPublicationSource']==SOURCE_HEAD
git=['git','-c','gc.auto=0','-c','maintenance.auto=false','-C',str(W)]
compiled_tree=subprocess.check_output(git+['rev-parse',COMPILED_SOURCE_HEAD+'^{tree}']).decode().strip()
publication_tree=subprocess.check_output(git+['rev-parse',SOURCE_HEAD+'^{tree}']).decode().strip()
assert compiled_tree==publication_tree
assert not subprocess.check_output(git+['status','--porcelain']).strip()
old_inputs=json.loads((SCHEMA/'INPUTS.json').read_text())['original_inputs']
schema3_deltas=[row['path'] for row in old_inputs if sha(W/row['path'])!=row['sha256']]
assert schema3_deltas==['Vendor/ZayitSearchPort/Rust/src/engine.rs','Vendor/ZayitSearchPort/Rust/src/lib.rs']
# Original producer, normalization, schema and snippet inputs are unchanged
# since the real schema3 control; only source-admission code was added.
source_controls=[]
for relative,expected,passed in [
 ('candidate-01/RESULT.json','524e259d997fe933494e9e452c333c8e2b1aca9f8b169ddc1801d1ab08ebabbc',2),
 ('live-source-02/RESULT.json','b80a3ae4f644cfa7359295046bf75fc722e36a9b974b7158ee9780cad2f3ea1d',3),
 ('cancellation-independent-01/RESULT.json','a0fd76efd825f7d60e979e68c6ef3d563b95677ffcfec83eaf216e51a19cae6d',10)]:
 path=EVIDENCE/relative;assert sha(path)==expected;value=json.loads(path.read_text())
 assert value['status']=='PASS' and value['passed']==passed and value['failed']==0
 source_controls.append({'path':str(path),'sha256':expected,'passed':passed})
assert stamp(DB)=={'bytes':4623663104,'inode':7181519,'device':2049,'mtimeNs':1796915788962327114,'ctimeNs':1796915818170355049}
O.mkdir(); (O/'ACTUAL_RUNNER.py').write_bytes(Path(__file__).read_bytes())
index=O/'index'; before=stamp(DB); start=time.monotonic(); stop=None; code=None; peak=0
environment=os.environ.copy()
config={'ZAYIT_DATABASE_RELEASE_TAG':'v42-20261206004418','ZAYIT_DATABASE_ASSET_SHA256':'b15251eb4bd7b3a23a92748a836393bca6385072030326ca73b483f923df1caa','ZAYIT_BUILDER_COMMIT':SOURCE_HEAD,'ZAYIT_UPSTREAM_COMMIT':'c53ea7b1a034c206f6c96c86188941c64b69ad2a','ZAYIT_INDEX_WRITER_THREADS':'2'}
environment.update(config)
command=['taskset','-c','1,2',str(BUILDER),str(DB),str(index)]
write('INPUTS.json',{'sourceHead':SOURCE_HEAD,'compiledOriginalSourceHead':COMPILED_SOURCE_HEAD,'wholeTree':compiled_tree,'sourceMessageOnlyLedger':{'path':str(LEDGER),'sha256':sha(LEDGER)},'compiledBuildReceipt':{'path':str(A/'RESULT.json'),'sha256':sha(A/'RESULT.json')},'sourceAdmissionControls':source_controls,'schema3ExistingSourceDelta':schema3_deltas,'originalInputs':inputs['files'],'builder':{'path':str(BUILDER),'sha256':sha(BUILDER)},'schema3Admission':{'path':str(SCHEMA/'RESULT.json'),'sha256':sha(SCHEMA/'RESULT.json')},'databaseBefore':before,'databaseAcquisition':str(DB.parent/'ACQUISITION.json'),'selectedRemoteManifestSHA256':config['ZAYIT_DATABASE_ASSET_SHA256'],'payloadArchiveSHA256':'bb7d91b337237a7d52dc67ee14d83ddcf4ac16259df9a5bd21aa4591d0733115','databaseSHA256':'a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9','command':command,'environmentOverrides':config,'freeBefore':free,'admissionRequiredBytes':RESERVE+ROOT_ALLOWANCE+MEASURED_BASELINE_PEAK,'runtimeReserve':RESERVE,'rootAllowance':ROOT_ALLOWANCE,'measuredPriorPeak':MEASURED_BASELINE_PEAK,'deadlineSeconds':BOUND_SECONDS,'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'runnerSHA256':sha(Path(__file__))})
try:
 with (O/'index-build.log').open('w') as log:
  proc=subprocess.Popen(command,env=environment,stdout=log,stderr=subprocess.STDOUT)
  while proc.poll() is None:
   available=shutil.disk_usage(B).free; current=size(index);peak=max(peak,current); elapsed=time.monotonic()-start
   write('PROGRESS.json',{'pid':proc.pid,'elapsedSeconds':elapsed,'indexBytes':current,'peakIndexBytes':peak,'freeBytes':available,'updatedUtc':datetime.datetime.now(datetime.timezone.utc).isoformat()})
   if available<RESERVE+ROOT_ALLOWANCE: stop='original bounded reserve';proc.terminate();break
   if elapsed>BOUND_SECONDS: stop='separate schema3 producer deadline3300s';proc.terminate();break
   time.sleep(10)
  try: code=proc.wait(timeout=25)
  except subprocess.TimeoutExpired: proc.kill();code=proc.wait()
 receipt={'status':'PASS' if code==0 else 'FAILED','exit':code,'stopReason':stop,'durationSeconds':time.monotonic()-start,'peakIndexBytes':peak,'freeBefore':free,'freeAfter':shutil.disk_usage(B).free,'sourceObservationUnchanged':stamp(DB)==before,'completedUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'inputSHA256':sha(O/'INPUTS.json'),'scope':'Original corrected Zayit producer on full real v42. No Apple binary, app installation, or release gate claim.'}
 if code==0:
  metadata=json.loads((index/'zayit-index-metadata.json').read_text())
  assert metadata['schema_version']==3
  assert metadata['database_sha256']=='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9'
  assert metadata['source_db_size']==4623663104
  assert metadata['builder_commit']==SOURCE_HEAD
  assert receipt['sourceObservationUnchanged']
  receipt['indexMetadata']=metadata;receipt['files']=[]
  for p in sorted(index.rglob('*')):
   if p.is_file(): receipt['files'].append({'path':str(p.relative_to(index)),'bytes':p.stat().st_size,'sha256':sha(p)})
  receipt['indexBytes']=sum(x['bytes'] for x in receipt['files'])
 write('RESULT.json',receipt)
 print(json.dumps({k:v for k,v in receipt.items() if k!='files'},ensure_ascii=False),flush=True)
 raise SystemExit(0 if code==0 else 1)
except Exception as e:
 if 'proc' in globals() and proc.poll() is None:
  proc.terminate()
  try: proc.wait(timeout=20)
  except subprocess.TimeoutExpired: proc.kill();proc.wait()
 write('RESULT.json',{'status':'ERROR','error':repr(e),'traceback':traceback.format_exc(),'exit':code,'durationSeconds':time.monotonic()-start,'sourceObservationUnchanged':stamp(DB)==before})
 raise
