from pathlib import Path
import datetime,gzip,hashlib,json,os,subprocess
BASE=Path('/Users/m1/builds/otz-integration-release-82e3b3e5')
C=BASE/'resume-e4c21e0a-native-source-01';R=BASE/'runtime-execution'
TREE=Path('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source')
DEST=TREE/'docs/hq-integration/20261206-canonical-native-resume-e4c21e0a'
assert subprocess.check_output(['git','status','--porcelain=v1','--untracked-files=all'],cwd=TREE)==b''
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=TREE,text=True).strip()=='802527adc8e3c9c54a66230d7c80138457cc1f69'
assert subprocess.check_output(['git','branch','--show-current'],cwd=TREE,text=True).strip()=='otz/resume-native-evidence-e4c21e0a'
DEST.mkdir(exist_ok=False);index=[]
def add(src,name=None,compress=False):
 assert src.is_file() and not src.is_symlink(),str(src)
 raw=src.read_bytes();q=DEST/(name or str(src.relative_to(BASE)))
 if compress:q=q.with_name(q.name+'.gz')
 q.parent.mkdir(parents=True,exist_ok=True);q.write_bytes(gzip.compress(raw,mtime=0) if compress else raw)
 index.append({'source':str(src),'path':str(q.relative_to(DEST)),'original_bytes':len(raw),'original_sha256':hashlib.sha256(raw).hexdigest(),'bytes':q.stat().st_size,'sha256':hashlib.sha256(q.read_bytes()).hexdigest(),'gzip':compress})
for sub in ['canonical-native-route-01','original-package-recovery-01']:
 for p in sorted((C/sub).glob('*.json')):add(p)
 add(C/(sub+'.py'))
 if (C/(sub+'.stdout.log')).exists():add(C/(sub+'.stdout.log'))
for attempt in ['02','03','04']:
 d=R/('hq-debug-app-e4c21e0a-'+attempt)
 for p in sorted(d.iterdir()):
  if p.is_file() and (p.suffix in ['.json','.py'] or p.name.endswith('.log')):add(p,compress=p.stat().st_size>1000000)
for sub in ['canonical-native-route-01/failed-original-hq-e4-02','original-package-recovery-01/failed-original-hq-e4-04']:
 d=C/sub
 for name in ['result.json','compiler-capacity-observations.jsonl','build-for-testing.log','xcodebuild.log','original-editor-app-target.log','original-editor-debug-distribution-admission.json','resolve.log','pod-install.log','npm-ci.log']:
  p=d/name
  if p.is_file():add(p,compress=p.stat().st_size>1000000)
for name in ['SPEC.json','SOURCE-REVIEW.json','LAUNCH.json','INITIAL-CAPACITY.json']:add(R/'hq-debug-app-e4c21e0a-05'/name)
for p in sorted((Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')/'build').glob('hq-debug-app-e4c21e0a-0[234]-capacity/*.json')):
 add(p,'closed-capacity/'+p.parent.name+'/'+p.name)
summary={'status':'CANONICAL_NATIVE_ATTEMPT_05_RUNNING_INPUT_PREPARATION_ONLY','captured_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'application_checkout':'04ec272b5d80e7edd294b232560a0532311feaaf','application_product_source':'2c6baa7f7fb20444ff4ebc9b6383f6f30e6b6445','head_unchanged':True,'canonical_derived_data':'build/DerivedData','simulator_data_profile':'miniTest10','original_seven_generated_file_gate':'PASSED_ON_REAL_PODS_OUTPUT_IN_INTERRUPTED_ATTEMPT_02','attempt02':'Original compiler started after strict capacity admission; interrupted intentionally because default DerivedData/profile did not satisfy downstream canonical native route. No successful build or runtime acceptance. Partial cache moved by same inode to canonical location, never imported as accepted products.','attempt03':'Failed before lease or original HQ because foreign archive-stream lease omitted optional labels. Supervisor binds missing labels to exactly matching observed physical lease filename; all budgets retained.','attempt04':'Failed before compiler on old archived TorahInspector157676 versus genuine clean pinnedfc4 read-only checkout. Entire534-node resolved checkout and original failure preserved; no source/pin/guard changes.','attempt05':'Original unchanged HQ running with canonical arguments after preserved input reset.','full_app_acceptance':False,'native_runtime_acceptance':False,'release_acceptance':False,'testflight_uploaded':False,'compiler_forecast_bytes':10737418240,'os_margin_bytes':4294967296,'peer_growth_policy':'Every actual live peer lease included; original compiler gate requires fresh actual capacity.'}
(DEST/'SUMMARY.json').write_text(json.dumps(summary,sort_keys=True,indent=2)+'\n')
(DEST/'ARTIFACTS.json').write_text(json.dumps(index,sort_keys=True,indent=2)+'\n')
(DEST/'README.md').write_text('# Canonical original native build continuation\n\nApplication checkout remains 04ec272b5d80e7edd294b232560a0532311feaaf. This evidence branch does not change that source.\n\nThe original seven generated host files passed against real CocoaPods output in attempt 02. That attempt reached the original compiler after strict capacity admission, then was deliberately interrupted to use the exact canonical DerivedData path and miniTest10 profile required by downstream original runtime gates. Its FAILED status is preserved. No product import or native success is claimed.\n\nAttempt 03 failed before a lease or original app process because a foreign archive-stream lease omitted optional display labels. The operational supervisor repair identifies the exactly matching physical lease filename and retains the complete actual record and growth reservation.\n\nAttempt 04 correctly stopped at the read-only archive gate: its original archive contains TorahInspectorKit157676f5, while the previous original resolver had advanced the clean checkout to required fc4b0aca. The complete resolved checkout, six authenticated React outputs and failed original report were moved to custody without changing source, pins or guards. The unchanged original extractor and resolver run again in attempt05.\n\nAttempt05 is only RUNNING INPUT PREPARATION at this checkpoint. Full app build, native product acceptance, signing, distribution and TestFlight remain unclaimed. Every original gate is retained.\n\nARTIFACTS.json binds each retained receipt to its original absolute path and byte digest. Larger reports use deterministic gzip; their original hashes are retained.\n')
subprocess.run(['git','add','--sparse','--',str(DEST.relative_to(TREE))],cwd=TREE,check=True)
subprocess.run(['git','diff','--cached','--check'],cwd=TREE,check=True)
subprocess.run(['git','commit','-m','Preserve canonical native build continuation and package recovery evidence'],cwd=TREE,check=True)
sha=subprocess.check_output(['git','rev-parse','HEAD'],cwd=TREE,text=True).strip()
subprocess.run(['git','push','origin','HEAD:otz/resume-native-evidence-e4c21e0a'],cwd=TREE,check=True,timeout=120)
remote=subprocess.check_output(['git','ls-remote','origin','refs/heads/otz/resume-native-evidence-e4c21e0a'],cwd=TREE,text=True,timeout=30).strip();assert remote.split()[0]==sha
result={'status':'PUBLISHED_REMOTE_VERIFIED','sha':sha,'branch':'otz/resume-native-evidence-e4c21e0a','files':len(index)+3,'app_head_unchanged':'04ec272b5d80e7edd294b232560a0532311feaaf'}
(C/'CANONICAL-EVIDENCE-PUBLISHED.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n');print(json.dumps(result))
