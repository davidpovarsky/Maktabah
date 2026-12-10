#!/usr/bin/env python3
"""Verify the prepared Apple Zayit source bundle without launching any build."""
from pathlib import Path
import datetime,hashlib,json,subprocess,tarfile
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
D=B/'native-build/zayit-apple-source-37de5a19'
Q=B/'qa/docs/hq-qa/20261210-group-b'
G=['git','--git-dir',str(B/'Maktabah-current.git')]
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):return subprocess.check_output(G+list(args))
def obj(ref,p):return git('show',ref+':'+p)
def rec(p):return {'path':str(p),'bytes':p.stat().st_size,'sha256':sha(p.read_bytes())}
cp=D/'PRODUCER-CLOSURE.json';p=D/'zayit-apple-current-source-37de5a19.tar.gz'
assert sha(cp.read_bytes())=='2eda5426bb7dd6be27484faf446d0581831312a2ec2e3faba6f9ae452a7eaa17'
assert p.stat().st_size==49170 and sha(p.read_bytes())=='616268ce72263c96c652b75a78c98802c783bd62e71ab098c117403d735f2dd0'
c=json.loads(cp.read_bytes());ref=c['publicationSource'];compiled=c['compiledLinuxSource']
assert ref=='37de5a19ca0b036e7fcaf6daf1843f719d71875d'
assert compiled=='8b2437c413e204b1bc4251bac9e2299c84102ef8'
assert git('rev-parse',ref+'^{tree}').decode().strip()==git('rev-parse',compiled+'^{tree}').decode().strip()==c['entireGitTree']
assert git('rev-parse',ref+':Vendor/ZayitSearchPort/Rust').decode().strip()==c['sourceTree']=='a41ec40b529c29bda8354350a9cf33c32672b71e'
with tarfile.open(p) as t:
 members=t.getmembers()
 assert len(members)==25 and all(x.isfile() for x in members)
 assert len({x.name for x in members})==25
 assert all(not Path(x.name).is_absolute() and '..' not in Path(x.name).parts for x in members)
 content={x.name:t.extractfile(x).read() for x in members};modes={x.name:x.mode for x in members}
assert content['SOURCE-CLOSURE.json']==cp.read_bytes()
assert sha(content['SOURCE-PUBLICATION-MESSAGE-ONLY.json'])=='88b7c80ef9ede5428a1f6515bc967f7e4f9f4267d8a310939763d463aad7a588'
oldReview=Q/'ZAYIT-NATIVE-SOURCE-ADMISSION-INDEPENDENT-REVIEW.json'
assert sha(oldReview.read_bytes())=='8a9de0a2acdf370dac2745d7f3d64480f19a6eb9aab366b75d21e7b6af23ba73'
prior=json.loads(oldReview.read_bytes())
assert prior['source']['publication']['ledger']['sha256']==sha(content['SOURCE-PUBLICATION-MESSAGE-ONLY.json'])
assert len(c['inputs'])==23
assert set(content)=={r['path'] for r in c['inputs']}|{'SOURCE-CLOSURE.json','SOURCE-PUBLICATION-MESSAGE-ONLY.json'}
buildInputs=json.loads((B/'native-build/zayit-source-admission/build-01/INPUTS.json').read_bytes())
bound={x['path']:x for x in buildInputs['files']}
joins=[]
for row in c['inputs']:
 path=row['path'];raw=obj(ref,path)
 meta=git('ls-tree',ref,'--',path).decode().strip().split(None,3)
 assert len(raw)==row['bytes'] and sha(raw)==row['sha256']
 assert content[path]==raw
 assert meta[0]==row['gitMode'] and meta[2]==row['gitBlob']
 assert modes[path]==0o444
 assert (D/'source'/path).read_bytes()==raw
 assert (D/'source'/path).stat().st_mode&0o777==0o444
 assert obj(compiled,path)==raw
 if path.startswith('Vendor/ZayitSearchPort/Rust/'):assert bound[path]['sha256']==row['sha256']
 joins.append({**row,'gitPublicationAndOriginalCompiledTreeAndBundleEqual':True,'archiveTransportMode':oct(modes[path]),'frozenTransportCopyByteExact':True})
routes=[]
for row in c['routeInputs']:
 raw=obj(ref,row['path'])
 assert len(raw)==row['bytes'] and sha(raw)==row['sha256']
 assert git('rev-parse',ref+':'+row['path']).decode().strip()==row['gitBlob']
 routes.append({**row,'gitExact':True})
script=content[c['actualProducer']['script']].decode()
assert sha(script.encode())=='fd36b637c38582a1aa322553bc252cfa6f72f5c3f486410ac12e15d7cbacc1d0'
assert 'TARGET_DIR="$CRATE/target"' in script and 'rm -rf "$OUT"' in script
assert script.count('cargo build ')==3 and script.count('--lib --release --target')==3 and '--locked' not in script
for target in c['actualProducer']['targets']:assert '--target '+target in script
assert 'lipo -create' in script and 'xcodebuild -create-xcframework' in script
verify=content['Scripts/CI/verify-xcframework.sh'].decode()
assert 'plutil -lint' in verify and 'lipo -info' in verify
wf=obj(ref,'.github/workflows/ios-build.yml').decode()
start=wf.index('  zayit-framework:')
job=wf[start:wf.index('\n  swiftpm:',start)] if '\n  swiftpm:' in wf[start:] else wf[start:wf.index('\n  build:',start)]
cache=job.split('- name: Cache Zayit framework',1)[1].split('- name: Live Activity',1)[0]
assert 'restore-keys:' not in cache
for token in ['runner.os','runner.arch','steps.xcode.outputs.id','steps.rustc.outputs.id','Cargo.toml','Cargo.lock','Rust/src/**','Rust/include/**','build-ios-xcframework.sh']:assert token in cache
assert 'actions/checkout@v4' in job and 'dtolnay/rust-toolchain@stable' in job
assert 'run: bash Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh' in job
historical=c['historicalMeasuredOnly'];receipts=[]
for row in historical['receipts']:
 raw=obj(ref,row['originalGitPath'])
 assert len(raw)==row['bytes'] and sha(raw)==row['sha256']
 receipts.append({**row,'readFromGitSource':ref,'gitExact':True})
manifest=json.loads(obj(ref,historical['receipts'][0]['originalGitPath']))
assert manifest['head']==historical['source']
assert manifest['rustTree']==historical['rustTree']=='5a031677b37d05f6777942f9f5b4bcd8322ac047'
assert manifest['rustTree']!=c['sourceTree']
assert git('rev-parse',manifest['head']+':Vendor/ZayitSearchPort/Rust').decode().strip()==manifest['rustTree']
assert manifest['buildStages']==historical['originalBuildStages']
assert manifest['archive']['bytes']==historical['artifactBytes']==123811840
assert manifest['archive']['sha256']==historical['artifactSHA256']
assert manifest['buildStages'][0]['durationSeconds']==94.808
assert manifest['sourceSHA256'][c['actualProducer']['script']]==c['actualProducer']['scriptSHA256']
assert obj(manifest['head'],c['actualProducer']['script'])==script.encode()
guard=c['retainedReuseGuard']
changed=git('diff','--name-only',guard['qualifiedSource'],ref,'--','Vendor/ZayitSearchPort/Rust').decode().splitlines()
producer_changed=git('diff','--name-only',guard['baselineProducer'],ref,'--','Vendor/ZayitSearchPort/Rust').decode().splitlines()
assert git('rev-parse',guard['qualifiedSource']+':Vendor/ZayitSearchPort/Rust').decode().strip()==guard['expectedRustTree']
assert set(producer_changed)-set(changed)=={'Vendor/ZayitSearchPort/Rust/include/module.modulemap'}
assert changed==guard['changedPaths']
assert 'Vendor/ZayitSearchPort/Rust/src/database_identity.rs' in changed
assert c['status']=='PREPARED_NOT_EXECUTED' and not any(c['execution'].values())
result={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'CLEAR_PREPARED_SOURCE_BUNDLE_AND_OLD_RECEIPT_SCOPE_ONLY','closure':rec(cp),'sourceBundle':rec(p),'sourceInputs':joins,'routeInputs':routes,'sourcePublicationLedger':{'bundleMember':'SOURCE-PUBLICATION-MESSAGE-ONLY.json','sha256':sha(content['SOURCE-PUBLICATION-MESSAGE-ONLY.json']),'originalIndependent18TreeReview':rec(oldReview),'sameWholeCompiledAndPublicationTree':c['entireGitTree']},'historicalReceiptJoins':receipts,'historicalScope':{'source':manifest['head'],'rustTree':manifest['rustTree'],'currentRustTree':c['sourceTree'],'actualOldBuildSeconds':94.808,'oldArchiveBytes':123811840,'oldArchiveSHA256':historical['artifactSHA256'],'currentSourceAcceptance':False,'oldPeakRAMOrTargetWorkspaceRecorded':False,'oldOriginalSwiftFixtureNotCurrentConsumerAcceptance':True},'originalProducerContract':{'scriptSHA256':c['actualProducer']['scriptSHA256'],'verifierSHA256':sha(verify.encode()),'targets':c['actualProducer']['targets'],'libraryOnlyBuilds':3,'sourceInputInventoryIncludesIntegrationTestFiles':True,'integrationTestRuntimeFromTheseAppleCommands':False,'transportModes':'All23 source payloads deliberately0444 in source/ and tar; original Git modes are separate provenance. Both original scripts are invoked by bash. No original-mode preservation or test execution claimed.','freshIsolatedOutputRequired':True,'doNotRedirectCargoTargetDirectory':True,'originalBuildOmitsLocked':True,'requireExactPrePostCargoLock':True,'workflowCacheIsExactSourceToolchainKeyWithoutPrefixRestore':True,'actualToolchainMustBeRecorded':'Original standard workflow selects stable at execution; historical pinned1.100.1 is not a claim about a future actual build.'},'guardScope':{'changedPaths':changed,'changedPathsBase':guard['qualifiedSource'],'earlierProducerRef':guard['baselineProducer'],'earlierProducerAdditionalPath':'Vendor/ZayitSearchPort/Rust/include/module.modulemap','oldFocusedOverlayCannotQualifyCurrentTree':True,'existingGuardNotChanged':True,'newSourceArtifactBindingRequired':True},'execution':{'qaBuildOrConsumerRun':False,'macAllocationGrantedByThisReview':False,'oldArtifactReuseAccepted':False,'vendorPush':False},'requiredActualFollowup':['PRO01 coordinates one fresh Apple resource slot and isolated source/output ownership.','Retain actual source/blob/lock/compiler/SDK/command bindings and every new framework file hash.','Run the original corrected native Apple consumer with current schema3 normalization/source-identity controls; shape verification alone is insufficient.','Current full corpus/app/device/release and original timed soak gates remain independent.'],'qaInspectionBasisCorrection':{'firstAttempt':str(B/'qa-apple-source-review-20261210/attempt02'),'reason':'Declared changedPaths is relative to qualified95c tree5a031, not earlier99f producer tree13cb3a06; all10 declared changed paths independently match qualified source. Earlier producer additionally lacks module.modulemap. No source or guard changed.'},'qaInspectionModeCorrection':{'firstAttempt':str(B/'qa-apple-source-review-20261210/attempt01'),'initialSHA256':hashlib.sha256((B/'qa-apple-source-review-20261210/attempt01/review-original.py').read_bytes()).hexdigest(),'reason':'Incorrect original-Git-mode equality assertion replaced by explicit verified immutable transport0444, preserving original mode records and failure. No source bundle changed.'},'qaFormattingCorrection':'Saved original attempt03 NameError after all assertions; corrected only QA report path constants, no product execution.', 'qaInspectionLimit':'An initial read-only workflow substring locator guessed build-zayit and raised StopIteration after printing the two original scripts; corrected lookup found actual zayit-framework. No product execution or source change occurred.'}
out=Q/'ZAYIT-APPLE-SOURCE-BUNDLE-INDEPENDENT-REVIEW.json'
out.write_text(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':result['status'],'inputCount':len(joins),'routeCount':len(routes),'historicalReceipts':len(receipts),'report':str(out),'sha256':sha(out.read_bytes()),'bytes':out.stat().st_size},ensure_ascii=False))
