#!/usr/bin/env python3
"""Read-only independent joins for closed Zayit identity and cancellation receipts."""
from pathlib import Path
import datetime,hashlib,json,subprocess,shutil,re
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
E=B/'native-build/zayit-source-admission'
Q=B/'qa/docs/hq-qa/20261210-group-b'
G=['git','--git-dir',str(B/'Maktabah-current.git')]
def sha_bytes(b):return hashlib.sha256(b).hexdigest()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for x in iter(lambda:f.read(1024*1024),b''):h.update(x)
 return h.hexdigest()
def git(*args):return subprocess.check_output(G+list(args))
def obj(ref,path):return git('show',ref+':'+path)
def rec(p):return {'path':str(p),'bytes':p.stat().st_size,'sha256':sha(p)}
def read(p):return json.loads(p.read_bytes())
def frozen(p,expected=None):
 r=rec(p)
 if expected:assert r['sha256']==expected,(str(p),r)
 return r
def checks(v):
 assert sum(x['passed'] for x in v['checks'])==v['passed']
 assert sum(not x['passed'] for x in v['checks'])==v['failed']
 return {'passed':v['passed'],'failed':v['failed'],'checks':v['checks']}
def command_joins(d):
 out=[]
 for row in read(d/'COMMANDS.json'):
  for stream in ['stdout','stderr']:
   assert sha(d/(row['label']+'.'+stream))==row[stream+'SHA256'],(d,row['label'],stream)
  out.append(row)
 return out
report={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'method':'Independent read-only Git/source/hash/retained-output review. No product execution, SQL writes, index rebuild, source corpus hashing, or producer invocation.','source':{}}
build=read(E/'build-01/RESULT.json');inp=read(E/'build-01/INPUTS.json')
assert build['sourceInputSHA256']==sha(E/'build-01/INPUTS.json')
assert inp['head']=='8b2437c413e204b1bc4251bac9e2299c84102ef8'
assert build['status']=='PASS' and build['sourceUnchangedDuringExecution'] is True
assert len(inp['files'])==25
joins=[]
for row in inp['files']:
 p=row['path'];raw=obj(inp['head'],p)
 assert len(raw)==row['bytes'] and sha_bytes(raw)==row['sha256']
 assert sha(E/'build-01/source'/p)==row['sha256']
 assert sha(B/'search-zayit-publication'/p)==row['sha256']
 joins.append({**row,'gitAndClosedCopyAndPublicationEqual':True})
assert len([p for p in (E/'build-01/source').rglob('*') if p.is_file()])==25
binaries=[]
for row in build['binaries']:
 assert sha(Path(row['path']))==row['sha256']
 assert Path(row['path']).stat().st_size==row['bytes']
 binaries.append(row)
report['source']['build']={'result':rec(E/'build-01/RESULT.json'),'inputs':rec(E/'build-01/INPUTS.json'),'sourceHead':inp['head'],'joins':joins,'binaries':binaries,'commands':command_joins(E/'build-01'),'compilerVersions':{k:inp[k] for k in ['rustc','compiler']},'compilerBinaryHashOriginallyRecorded':False}
rustout=(E/'build-01/identity-controls.stdout').read_text()
names=re.findall(r'^test ([^ ]+) \.\.\. ok$',rustout,re.M)
assert len(names)==9 and '9 passed; 0 failed; 0 ignored; 0 measured; 9 filtered out' in rustout
report['focusedRustControls']={'names':names,'stdout':rec(E/'build-01/identity-controls.stdout'),'onlyIdentityTestsExecuted':True}
ledger=read(E/'SOURCE-PUBLICATION-MESSAGE-ONLY.json')
assert sha(E/'SOURCE-PUBLICATION-MESSAGE-ONLY.json')=='88b7c80ef9ede5428a1f6515bc967f7e4f9f4267d8a310939763d463aad7a588'
assert len(ledger['entries'])==18
mapping={ledger['base']:ledger['base']}
mjoins=[]
for row in ledger['entries']:
 a=git('cat-file','commit',row['original']);b=git('cat-file','commit',row['publication'])
 ah,am=a.split(b'\n\n',1);bh,bm=b.split(b'\n\n',1)
 def headers(raw):
  return {k: [x.split(b' ',1)[1] for x in raw.splitlines() if x.startswith(k.encode()+b' ')] for k in ['tree','parent','author','committer']}
 x,y=headers(ah),headers(bh)
 assert x['tree']==y['tree']==[row['tree'].encode()]
 assert x['author']==y['author'] and x['committer']==y['committer']
 assert [mapping[v.decode()] for v in x['parent']]==[v.decode() for v in y['parent']]
 assert sha_bytes(am)==row['originalMessageSHA256'] and sha_bytes(bm)==row['publicationMessageSHA256']
 assert (am!=bm)==row['messageChanged']
 assert b'[skip ci]' not in bm.lower() and b'[ci skip]' not in bm.lower()
 mapping[row['original']]=row['publication']
 mjoins.append({**row,'parentsAuthorCommitterAndMessagesIndependentlyVerified':True})
assert sum(x['messageChanged'] for x in mjoins)==1
report['source']['publication']={'ledger':rec(E/'SOURCE-PUBLICATION-MESSAGE-ONLY.json'),'rows':mjoins,'compiledTree':git('rev-parse',inp['head']+'^{tree}').decode().strip(),'compiledEquivalent':ledger['compiledEquivalentPublicationSource'],'originalRefsRetained':True}
schema=B/'native-build/zayit-unicode/schema3-admission-01'
old=read(schema/'INPUTS.json')['original_inputs']
deltas=[]
for row in old:
 if sha_bytes(obj(inp['head'],row['path']))!=row['sha256']:deltas.append(row['path'])
assert deltas==['Vendor/ZayitSearchPort/Rust/src/engine.rs','Vendor/ZayitSearchPort/Rust/src/lib.rs']
report['source']['priorSchema3Join']={'result':frozen(schema/'RESULT.json','a4b117bc21526395fc5d855904768e17c471a7262c1b7d3d4537076df5231e57'),'existingInputDifferences':deltas,'unchangedExistingInputs':len(old)-len(deltas),'addedIdentityFiles':['Vendor/ZayitSearchPort/Rust/src/database_identity.rs','Vendor/ZayitSearchPort/Rust/src/database_identity/tests.rs'],'schema3ControlsNotReplayed':True}
baseline=read(E/'baseline-01/RESULT.json');candidate=read(E/'candidate-01/RESULT.json')
assert (baseline['passed'],baseline['failed'])==(1,1) and (candidate['passed'],candidate['failed'])==(2,0)
admission=[]
for name,v in [('baseline-01',baseline),('candidate-01',candidate)]:
 d=E/name;i=read(d/'INPUTS.json')
 assert sha(d/'ACTUAL_RUNNER.py')==i['runnerSHA256']
 assert i['originalDatabase']['bytes']==i['changedDatabase']['bytes']==2580480
 assert i['originalDatabase']['sha256']!=i['changedDatabase']['sha256']
 assert i['originalSchema3ResultSHA256']==sha(schema/'RESULT.json')
 for row in v['checks']:
  raw=[json.loads(x) for x in (d/(row['label']+'.stdout')).read_text().splitlines() if x.strip().startswith('{')]
  assert raw==row['frames'] and (d/(row['label']+'.stderr')).stat().st_size==0
 assert len(v['checks'])==2
 assert v['productionDatabaseOpened'] is False and v['originalFixtureUnchanged'] is True
 admission.append({'result':rec(d/'RESULT.json'),'inputs':rec(d/'INPUTS.json'),'passed':v['passed'],'failed':v['failed'],'checks':v['checks'],'runner':rec(d/'ACTUAL_RUNNER.py')})
assert (E/'baseline-01/ACTUAL_RUNNER.py').read_bytes()==(E/'candidate-01/ACTUAL_RUNNER.py').read_bytes()
assert candidate['checks'][1]['exit']==3 and candidate['checks'][1]['properStructuredRejection']
report['wrongSourceRegression']=admission
live=read(E/'live-source-02/RESULT.json');li=read(E/'live-source-02/INPUTS.json')
assert li['head']=='466f576baddf181fc562e0ac980337e560c55898'
assert sha(E/'live-source-02/ACTUAL_RUNNER.py')==li['runnerSHA256']==sha_bytes(obj(li['head'],'Tests/HQ/search/run_zayit_live_source_changes.py'))
assert li['consumer']['sha256']==binaries[3]['sha256']
assert (live['passed'],live['failed'])==(3,0)
livejoins=[]
for row in live['cases']:
 frames=read(E/'live-source-02'/row['name']/'FRAMES.json')
 assert len(frames)==4 and frames[0]['ok'] is True
 assert frames[1]==frames[2] and len(frames[1]['hits'])==2
 assert {x['line_id'] for x in frames[1]['hits']}=={6219669,7705839}
 assert frames[3]==row['rejection'] and frames[3]['ok'] is False
 assert 'hits' not in frames[3] and 'total_hits' not in frames[3]
 assert row['sameSize'] and row['sourceFixtureUnchanged'] and row['exit']==0
 before,after=row['before'],row['after']
 if row['name']=='same_inode_same_size_restored_mtime':
  assert all(before[k]==after[k] for k in ['inode','bytes','mtimeNs']) and before['ctimeNs']!=after['ctimeNs']
 else:assert before['inode']!=after['inode']
 livejoins.append({'case':row,'frames':rec(E/'live-source-02'/row['name']/'FRAMES.json'),'independentFrameChecks':True})
report['persistentSourceControls']={'result':rec(E/'live-source-02/RESULT.json'),'inputs':rec(E/'live-source-02/INPUTS.json'),'cases':livejoins,'failedFirstAttempt':rec(E/'live-source-01/RESULT.json'),'firstAttemptInitialFramesRetained':False,'firstAttemptScope':'Original host filters:{} source mismatch; assertion occurred before FRAMES write and mutations. No raw response invented. Corrected runner supplies full original DTO and persists each frame immediately.'}
cancels=[]
for name,totals in [('cancellation-01',(8,5)),('cancellation-02',(14,0)),('cancellation-independent-01',(10,0))]:
 d=E/name;i=read(d/'INPUTS.json');runtime=read(d/'RUNTIME.json');result=read(d/'RESULT.json')
 assert (runtime['passed'],runtime['failed'])==totals
 checks(runtime);assert len(i['sources'])==5
 assert i['actualNativeLibrary']['sha256']==binaries[0]['sha256']
 sourcejoins=[]
 for row in i['sources']:
  assert sha(Path(row['copy']))==row['sha256']==sha_bytes(obj(i['head'],row['source']))
  assert Path(row['copy']).stat().st_size==row['bytes']
  if row['source'].startswith('Vendor/'):
   assert sha_bytes(obj(inp['head'],row['source']))==row['sha256']
  sourcejoins.append({**row,'originalGitInputAndClosedCopyEqual':True})
 assert sha(d/'ACTUAL_RUNNER.py')==i['runnerSHA256']
 commands=command_joins(d)
 if name!='cancellation-01':
  assert result['status']=='PASS' and result['runtimeSHA256']==sha(d/'RUNTIME.json')
  assert result['sourceInputsSHA256']==sha(d/'INPUTS.json')
  assert sha(d/'original-native-cancellation')==result['binarySHA256']
  assert runtime['nativeStartNS']<=runtime['cancelBeforeNS']<=runtime['cancelAfterNS']<=runtime['nativeEndNS']
 else:
  assert result['status']=='ERROR' and commands[-1]['exit']==-4 and runtime['cancelBeforeNS']>runtime['nativeEndNS']
 assert runtime['nativeEndNS']-runtime['nativeStartNS']==runtime['firstNativeDurationNS']
 assert runtime['nativeCreates']==runtime['nativeDestroys']==2
 fixture=read(d/'ISOLATED-FIXTURE.json')
 assert fixture['logicalBytes']==536870912 and fixture['allocatedBytes']==2580480
 assert {k for k in fixture['metadataBefore'] if fixture['metadataBefore'][k]!=fixture['metadataAfter'][k]}=={'database_sha256','source_db_size'}
 assert fixture['metadataAfter']['lines_indexed']==2 and fixture['metadataAfter']['index_documents']==4
 if name=='cancellation-independent-01':
  assert runtime['nativeStartNS']<runtime['mainActorTimeNS']<runtime['nativeEndNS']
  assert runtime['nativeThread']!=runtime['mainActorThread'] and runtime['nativeThread']!=runtime['controllerThread']
  assert commands[-1]['argv'][2]=='2'
  derived={'cancelOffsetNS':runtime['cancelBeforeNS']-runtime['nativeStartNS'],'mainActorQueueOffsetNS':runtime['mainActorTimeNS']-runtime['nativeStartNS'],'wholeNativeFactoryIntervalNS':runtime['firstNativeDurationNS'],'cachedFactoryIntervalNS':runtime['warmNativeDurationNS']}
 else:derived={}
 cancels.append({'name':name,'result':rec(d/'RESULT.json'),'runtime':rec(d/'RUNTIME.json'),'runtimeValue':runtime,'inputs':rec(d/'INPUTS.json'),'sourceJoins':sourcejoins,'commands':commands,'isolatedFixture':rec(d/'ISOLATED-FIXTURE.json'),'isolatedFixtureDescription':fixture,'derived':derived})
report['cancellation']=cancels
host_ref='09104eb57a717503d54896ee044c4b7a9dc412e5';host='Tests/HQ/search/run_current_zayit_schema3_full.py'
raw=obj(host_ref,host);assert sha_bytes(raw)=='047999356f7e2aa85d5fc5a0f70789b899630eaf0de2875861459e558edda9e9'
assert (B/'search-zayit-publication'/host).read_bytes()==raw
assert subprocess.check_output(['git','-C',str(B/'search-zayit-publication'),'status','--porcelain']).strip()==b''
assert not (B/'native-build/zayit-schema3-v42').exists()
builder=obj(inp['head'],'Vendor/ZayitSearchPort/Rust/src/bin/zayit_index_builder.rs').decode()
assert 'ZAYIT_BUILDER_COMMIT' in builder and 'env_value' in builder
report['preparedFullProducer']={'status':'SOURCE_AND_RETAINED_EVIDENCE_CLEAR_FOR_SINGLE_COORDINATED_EXECUTION_AFTER_FRESH_ADMISSION','hostSource':host_ref,'runnerPath':host,'runnerSHA256':sha_bytes(raw),'compiledSource':inp['head'],'equalPublicationSource':ledger['compiledEquivalentPublicationSource'],'builder':binaries[1],'sourceFiles':25,'boundSeconds':3300,'cpuAffinity':[1,2],'reserveBytes':7*1024**3,'rootAllowanceBytes':512*1024**2,'priorMeasuredPeakBytes':4530855794,'minimumFreeBytes':7*1024**3+512*1024**2+4530855794,'observedFreeBytes':shutil.disk_usage(B).free,'outputDidNotExistAtReview':True,'qaDidNotExecuteHost':True,'freshAdmissionStillOwnerResponsibility':True,'schema3OutputQueryAndPackageAcceptance':'PENDING_ACTUAL_CURRENT_FULL_OUTPUT'}
report['scope']={'platform':'Linux x86_64; original Swift actor and native Rust via unchanged bridge','sourceSafety':'Actual bytes SHA256, size, requested-path resolution, Unix inode/ctime/mtime observation, WAL/journal refusal, bounded eight-entry successful verification cache, pre/post hydration checks.','cancellation':'Synchronous native SHA is non-interruptible. Receipt proves delivered cancellation is handled after factory returns, handle destruction/no publication; independent MainActor dispatch queue witness progresses on one CPU.','notClaimed':['Apple rebuilt framework','Apple UI MainActor responsiveness','Full-v42 admission latency or SHA benchmark','Full native coroutine/cooperative-pool responsiveness','2/8/24-hour soak','Current corrected full-index results before execution','End-to-end install, app, or release acceptance'],'failurePreservation':['baseline wrong-source admission 1/2','cancellation-01 8/13, runtime -4 after failed fixture checks','live-source-01 setup assertion with missing original raw initial frames'],'compilerCustody':'Original commands, versions, sources, logs and binary hashes retained. Compiler binary hashes were not captured by these runners; no earlier hash invented.'}
out=Q/'ZAYIT-NATIVE-SOURCE-ADMISSION-INDEPENDENT-REVIEW.json'
out.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':'PASS_INDEPENDENT_REVIEW','report':rec(out),'buildInputs':len(joins),'publicationTrees':len(mjoins),'identityControls':len(names),'admission':{'baseline':[1,1],'candidate':[2,0]},'persistentSource':[3,0],'cancellation':[[8,5],[14,0],[10,0]],'producerSourceClear':True,'freeBytes':report['preparedFullProducer']['observedFreeBytes']},ensure_ascii=False))
