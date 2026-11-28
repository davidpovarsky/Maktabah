from pathlib import Path,PurePosixPath
import json,hashlib,shutil,subprocess,zipfile,difflib,time
root=Path('/home/ubuntu/.codex/worktrees/Maktabah-wave3-integration-rootfs-20261127')
intake=Path('/home/ubuntu/otzaria-wave3-inspector-only-product-intake-20261128')
repair=Path('/home/ubuntu/otzaria-wave3-inspector-completion-source-repair-20261128')
out=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-integration-20261128')
head='7b0ec73c13a8e3a9d59521042ee9d122bceee6e2';kit='414e0d3e95d53509381d233a23fcdd28ef24167a';start=time.monotonic();cap=64*1024**2
result={'schema':'otzaria.inspector-completion-integration-proposal/1','status':'FAIL','new_tests':0,'new_compilers':0,'new_native_runs':0,'full_app_accepted':False,'canonical_source_mutated':False}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def digest(b):return {'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
def alloc():return out.stat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in out.rglob('*')) if out.exists() else 0
def guard():
 assert time.monotonic()-start<180
 assert shutil.disk_usage('/').free>2*1024**3 and shutil.disk_usage('/mnt/development').free>2*1024**3
 assert alloc()<cap

def git(p,*a):return subprocess.check_output(['git','-C',str(p),*a],text=True,timeout=30).strip()
def write(p,b):
 guard();assert not p.exists();p.parent.mkdir(parents=True,exist_ok=True)
 with p.open('xb') as f:f.write(b)
 guard()
def save(p,v):write(p,(json.dumps(v,indent=2,sort_keys=True)+'\n').encode())
def pinned(p,h):assert sha(p)==h,str(p);return json.loads(p.read_bytes())
def transform(before,entry):
 b=before
 assert digest(b)==entry['before']
 for step in entry['edits']:
  expected_before=step.get('stepBeforeSHA256',step.get('beforeSHA256'));expected_after=step.get('stepAfterSHA256',step.get('afterSHA256'))
  assert hashlib.sha256(b).hexdigest()==expected_before
  old,new=step['old'].encode(),step['new'].encode();assert b.count(old)==1,step['label'];b=b.replace(old,new,1)
  assert hashlib.sha256(b).hexdigest()==expected_after
 assert digest(b)==entry['after']
 inverse=b
 for step in reversed(entry['edits']):
  old,new=step['old'].encode(),step['new'].encode();assert inverse.count(new)==1;inverse=inverse.replace(new,old,1)
 assert inverse==before
 return b
assert not out.exists();assert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')
ledger=pinned(intake/'EXACT_PRODUCT_EDITS.json','179d14fcf0c841d95458f02a99e69597bca2258d03e1673b065373c3165547c2')
repairs=pinned(repair/'EXACT_EDITS.json','34c29e29495010a76dc462dbdaa82ac774168b3d8176a032d6f08450f033f877')
inputs=pinned(intake/'PRODUCT_INPUTS.json','f2a83760c9752ab720228da30ac6a87bb28c5a5d0ed9c79589e43b21bb79fe0d')
assert len(ledger['files'])==len(inputs['paths'])==11 and len(repairs['files'])==3
kitroot=Path('/home/ubuntu/otzaria-wave3-inspector-kit-source-20261128/repo')
assert git(kitroot,'rev-parse','HEAD')==kit and not git(kitroot,'status','--porcelain','--untracked-files=no')
published=git(kitroot,'ls-remote','origin','refs/heads/codex/otzaria-wave3-inspector-selection-qualified-20261128')
assert published.split()[0]==kit
out.mkdir();candidate=out/'candidate';changes={};before_files={};stage_rows=[]
for item in ledger['files']:
 name=item['path'];p=root/name;baseline=p.read_bytes() if p.exists() else None
 assert (digest(baseline) if baseline is not None else None)==item['before']
 source=intake/item['candidatePath'];assert digest(source.read_bytes())==item['after']
 if baseline is None:
  assert item['operation']=='CREATE_NEW_FILE';body=source.read_bytes()
 else:body=transform(baseline,item);assert body==source.read_bytes()
 changes[name]=body;before_files[name]=baseline
 stage_rows.append({'path':name,'before':item['before'],'original_intake_after':item['after']})
for item in repairs['files']:
 name=item['path'];changes[name]=transform(changes[name],item)
 assert changes[name]==(repair/'candidate'/name).read_bytes()
for item in stage_rows:
 name=item['path'];write(candidate/name,changes[name]);item['final_after']=digest(changes[name]);item['repair_applied']=any(x['path']==name for x in repairs['files'])
patch=''
for name in sorted(changes):
 old=before_files[name]
 patch+=''.join(difflib.unified_diff([] if old is None else old.decode().splitlines(True),changes[name].decode().splitlines(True),fromfile='/dev/null' if old is None else 'a/'+name,tofile='b/'+name))
write(out/'INTEGRATION.patch',patch.encode())
for parent,names,prefix in ((intake,['EXACT_PRODUCT_EDITS.json','EXACT_SHARED_EDITS.json','PRODUCT_INPUTS.json','PACKAGE_MEMBERSHIP.json','EVIDENCE_REUSE.json','ANNOTATION_CONTEXT_ADAPTATIONS.json','CURRENT_ANNOTATION_COMPATIBILITY.json','PROTECTED_METHOD_JOINS.json','SOURCE_MANIFEST.json'],'original-intake'),(repair,['EXACT_EDITS.json','SOURCE_MANIFEST.json','SOURCE_RAW.zip','FINAL_SOURCE_JOIN.json','CONTROL_PLAN.json','README.md'],'completion-repair')):
 for name in names:write(out/'provenance'/prefix/name,(parent/name).read_bytes())
# Exact previously qualified Host45 Debug and Release raw package, no new compiler.
host=Path('/home/ubuntu/otzaria-host45-apple-evidence-20261128')
hm=pinned(host/'PRESERVATION_MANIFEST.json','aa24b9251ce5352bfd25f188190716a06d7b4fa6086cd776006c7776c1491cda')
assert sha(host/'HOST45_RAW.zip')=='d3a7a5b3138295ff842fbd8c32ea4b48b1375c32dae5297dca48b3a49eeaf4db'
with zipfile.ZipFile(host/'HOST45_RAW.zip') as z:
 members=z.namelist();assert len(members)==len(set(members))==285
 assert set(members)=={x['path'] for x in hm['files']}
 for item in hm['files']:assert digest(z.read(item['path']))=={k:item[k] for k in ('bytes','sha256')}
 for name in ('Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeInspectorSelectionIntentService.swift','Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeInspectorSelectionIntents.swift'):
  assert z.read('source/'+name)==changes[name]
 for cfg in ('apple-sdk-attempt-1','apple-sdk-release-attempt-1'):
  value=json.loads(z.read(cfg+'/RESULT.json'));assert value['status']=='PASS_COMPONENT_APPLE_SDK_ONLY'
for name in ('HOST45_RAW.zip','PRESERVATION_MANIFEST.json','ORACLE_READBACK.json'):write(out/'evidence'/'host45'/name,(host/name).read_bytes())
# Portable exact small raw bundles for actual19+4 and26+2 controls.
bundles=[]
for label,raw,mh,rh in [
 ('inspector19',Path('/home/ubuntu/otzaria-wave3-inspector-completion-controls-attempt-2-20261128'),'532ab0cdb5689262dcde144e540fb8d1618e221918911a5f12f0330024f7291e','ba2badf63126d85d975537e67d9c7861ff95a264f098c9f56b46c3443b1af0fb'),
 ('book26',Path('/home/ubuntu/otzaria-wave3-bookinfo-library-controls-20261128/attempt-2'),'fa30289618e2daecd6ea08c47e56615295f814e523b428c6722064821338a104','4385b24b264bb85bbf8d9dd8410098fb6b9ccc7ded6d3a08c25051b2bc95c434')]:
 manifest=pinned(raw/'RAW_MANIFEST.json',mh);assert sha(raw/'RESULT.json')==rh
 listed={x['path']:x for x in manifest['files']};assert len(listed)==len(manifest['files'])
 for name,item in listed.items():
  rel=PurePosixPath(name);assert not rel.is_absolute() and '..' not in rel.parts and str(rel)==name
  p=raw/name;assert p.is_file() and not p.is_symlink() and digest(p.read_bytes())=={k:item[k] for k in ('bytes','sha256')}
 for name in ('RAW_MANIFEST.json','RESULT.json'):listed[name]={'path':name,**digest((raw/name).read_bytes())}
 target=out/'evidence'/label/'RAW.zip';target.parent.mkdir(parents=True)
 with zipfile.ZipFile(target,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
  for name in sorted(listed):z.write(raw/name,name)
 with zipfile.ZipFile(target) as z:
  assert len(z.namelist())==len(listed)
  for name,item in listed.items():assert digest(z.read(name))=={k:item[k] for k in ('bytes','sha256')}
 bundles.append({'kind':label,'source':str(raw),'result_sha256':rh,'raw_manifest_sha256':mh,'archive':{'path':target.relative_to(out).as_posix(),**digest(target.read_bytes())},'members':len(listed)})
 for name in ('RESULT.json','RAW_MANIFEST.json'):write(out/'evidence'/label/name,(raw/name).read_bytes())
 guard()
# Retain original Kit414 Apple executions and exact transfer/source receipts.
kit_receipts=[]
for cfg in ('debug','release'):
 d=Path('/home/ubuntu/otzaria-wave3-inspector-kit-apple-'+cfg+'-root-20261128')
 actual=json.loads((d/'compile.stdout').read_bytes());dispatch=json.loads((d/'DISPATCH_RESULT.json').read_bytes())
 assert actual['status']=='PASS_COMPONENT_APPLE_SDK_ONLY' and actual['sourceBase']==kit and actual['sourceTree']=='294f57e29cdb414df4647358221755c3e2ebcf99'
 assert len(actual['commands'])==17 and all(x['exit']==0 for x in actual['commands']) and actual['nativeExecutions']==0
 assert sha(d/'compile.stdout')==dispatch['stdout']['sha256'] and dispatch['sshExit']==0
 for name in ('ADMISSION.json','DISPATCH_RESULT.json','compile.stdout','compile.stderr','SOURCE_TRANSFER_RESULT.json','MAC_SOURCE_READBACK.json'):
  write(out/'evidence'/'kit414'/cfg/name,(d/name).read_bytes())
 kit_receipts.append({'configuration':cfg,'source':str(d),'result_sha256':sha(d/'compile.stdout'),'scope':'Whole Kit414 Apple component; native/app acceptance remains open.'})
assert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')
for name,before in before_files.items():assert ((root/name).read_bytes() if (root/name).exists() else None)==before
save(out/'SOURCE_JOIN.json',{'schema':'otzaria.inspector-completion-source-join/1','base':head,'product_paths':stage_rows,'all11_current_preimages_match':True,'all_forward_inverse_edits_exact':True,'repair_layers':3,'published_kit_revision':kit,'published_kit_ref':published,'original_source_untouched':True})
save(out/'EVIDENCE_JOIN.json',{'schema':'otzaria.inspector-completion-evidence-join/1','current_source':head,'host45':hm,'controls':bundles,'kit414':kit_receipts,'new_compiler_invocations':0,'new_native_tests':0,'new_tests':0,'reused_inspector_owner52_kit28':json.loads((intake/'EVIDENCE_REUSE.json').read_bytes()),'full_app_integration_not_accepted':True})
readme='''# Inspector source completion and exact evidence integration\n\nThe11 original Inspector product paths are rebased by exact current preimage equality on7b0ec73, then the3 reviewed completion repairs are applied with full forward/inverse byte checks. This proposal is source-only and has not changed the live worktree.\n\nThe repair makes the original completed Inspector owner travel with its acknowledgement. Completion is consumed once; a reentrant callback poisons it. The service validates that same original completion after the final catalog callback. Scene and session closures capture their original owner, manager, lease and end identity before awaiting; they cannot replace a retired owner with a later one.\n\nThe app gains one source membership for the complete original Inspector owner and adopts published Kit414 in both existing dependency pins. The two portable service/intent files remain solely in their SwiftPM Host target. Original Annotation opening/context compatibility and protected method proofs are retained.\n\nEvidence includes actual19 Inspector controls plus4 causal single omissions,26 Book controls plus2 causal omissions, complete Host45 Apple Debug/Release raw receipts, and original whole Kit414 Apple Debug/Release17-command results. The previously qualified52 original app-owner controls and28 Kit controls plus27/1 counterfactual remain pinned in original history. No healthy control is rerun here. Book evidence is documented component evidence and introduces no additional product change.\n\nFull application compile/link, production Release, original native UI geometry and delivery/ACK, accessibility/RTL/window behavior, physical-device acceptance and TestFlight remain separate open gates. Existing failed attempts remain in their original evidence roots.\n'''
write(out/'README.md',readme.encode())
manifest=[{'path':p.relative_to(out).as_posix(),**digest(p.read_bytes())} for p in sorted(out.rglob('*')) if p.is_file()]
save(out/'MANIFEST.json',{'schema':'otzaria.inspector-integration-proposal-manifest/1','files':manifest,'excludes':['MANIFEST.json','RESULT.json']})
result.update(status='READY_FOR_SOURCE_REVIEW',base=head,product_paths=11,completion_repairs=3,kit_revision=kit,source_join_sha256=sha(out/'SOURCE_JOIN.json'),patch_sha256=sha(out/'INTEGRATION.patch'),manifest_sha256=sha(out/'MANIFEST.json'),allocated_bytes=alloc(),cap_bytes=cap,elapsed_seconds=time.monotonic()-start)
save(out/'RESULT.json',result);guard();print(json.dumps({'result':result,'path':str(out),'result_sha256':sha(out/'RESULT.json')}))
