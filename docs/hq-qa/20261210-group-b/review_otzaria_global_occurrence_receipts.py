#!/usr/bin/env python3
"""Audit retained original full-v42 occurrence receipts without running a scanner or engine."""
import pathlib,json,hashlib,gzip,subprocess,difflib,datetime,os
BASE=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
REPO=BASE/'Maktabah-current.git'
UPSTREAM=BASE/'search-actions/Vendor/OtzariaSearchEngine/Checkout/otzaria_search_engine'
QA=BASE/'qa/docs/hq-qa/20261210-group-b'
ROOT=BASE/'native-build/otzaria-v42'
P=ROOT/'occurrence-oracle-02'
PARTS=P/'full-sql-global-oracle/v42-01'
NATIVE=ROOT/'native-query-01'
TORAH=ROOT/'torah-sql-occurrences-01'
ORIGINAL='8c80145242320f54fa18dc02260d12cbe5715c9c'
RUNNER='0e58bfc4efe42c98171b88f73b61caccb8376b82'
UP='d5d59d1269bdf87fb0a6901cf31941726a0c699b'
def sha(b):return hashlib.sha256(b).hexdigest()
def fd(p):
 b=p.read_bytes();return {'bytes':len(b),'sha256':sha(b)}
def read(p):return json.loads(p.read_text())
def git(ref,path):return subprocess.check_output(['git','--git-dir',str(REPO),'show',ref+':'+path])
def up(path):return subprocess.check_output(['git','-C',str(UPSTREAM),'show',UP+':'+path])
def write(p,v):p.write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
result=read(PARTS/'RESULT.json');run=read(P/'RUN-RESULT.json')
assert fd(PARTS/'RESULT.json')['sha256']=='f0b491c17b575277c58453a9e41ee606dcbe43a99003e2c3aa0ce46586b0e5c1'
assert fd(P/'RUN-RESULT.json')['sha256']=='06afad66e244c3893d4fabb33ab000bb6b96d39ed005e01bd13fb66e26edf67e'
assert run['status']=='COMPLETE'and run['exit']==0 and run['original_result_sha256']==fd(PARTS/'RESULT.json')['sha256']
assert result['rowsScanned']==run['rowsScanned']==8002738 and result['originalBooks']==8300
assert result['partial'] is False and result['allOriginalRowIDsVerifiedExactlyOnce'] is True
assert result['engineLoaded'] is False and result['indexRead'] is False
adapt=read(P/'ADAPTATION.json');binding=read(P/'CURRENT-SOURCE-BINDING.json');invocation=read(P/'INVOCATION.json')
original_inputs={}
for name,digest in adapt['original_inputs'].items():
 raw=git(ORIGINAL,'tools/'+name);retained=(P/'original-source/tools'/name).read_bytes()
 assert raw==retained and sha(raw)==digest
 original_inputs['tools/'+name]=fd(P/'original-source/tools'/name)
vpath='docs/hq-integration/index-read-qualification-20261120/raw/full-sql-global-oracle/REGEX_FULL_MINI_AND_CR_PARITY.json.gz'
vgz=git(ORIGINAL,vpath);vraw=gzip.decompress(vgz)
assert vraw==(P/'REGEX_FULL_MINI_AND_CR_PARITY.json').read_bytes()
assert sha(vraw)==result['validationSHA256']==binding['original_validation_sha256']=='c74d173ab2dc64658ae595c6b1fbeea93e78aecaf24d1ee67d9b886da630da8a'
validation=json.loads(vraw)
original=(P/'original-source/tools/hq-otzaria-full-sql-occurrence-partitions.py').read_text()
adapted=original
assert len(adapt['changes'])==8
for change in adapt['changes']:
 assert adapted.count(change['original'])==change['count']
 adapted=adapted.replace(change['original'],change['replacement'])
actual=(P/'CURRENT_ORIGINAL_PARTITION_DRIVER.py').read_text()
assert adapted==actual and sha(actual.encode())==adapt['generated_driver_sha256']==result['sourceSHA256']
expected_diff=''.join(difflib.unified_diff(original.splitlines(True),actual.splitlines(True),fromfile='retained-original-3416b43.py',tofile='CURRENT_ORIGINAL_PARTITION_DRIVER.py'))
assert expected_diff==(P/'ADAPTATION.diff').read_text()
runnerpath='Tests/HQ/search/run_current_otzaria_full_occurrence_oracle.py'
assert git(RUNNER,runnerpath)==(P/'ACTUAL_RUNNER.py').read_bytes()
assert fd(P/'ACTUAL_RUNNER.py')['sha256']==invocation['runner_sha256']
assert invocation['source_head']==RUNNER and '--resume'not in invocation['argv'] and '--validate-only'not in invocation['argv']
assert invocation['original_partition_deadline_seconds']==3300 and invocation['outer_deadline_seconds']==3480
assert binding['upstream_head']==UP and binding['dirty']is False and binding['old_controls_reused_not_reexecuted']is True
assert fd(P/'CURRENT-SOURCE-BINDING.json')['sha256']==result['currentSourceBindingSHA256']
engine_inputs={}
for row in binding['files']:
 copy=P/'current-engine-inputs'/row['path'];actual=copy.read_bytes();original_git=up(row['path'])
 assert actual==original_git and len(actual)==row['bytes']and sha(actual)==row['sha256']
 engine_inputs[row['path']]={'bytes':row['bytes'],'sha256':row['sha256']}
assert len(engine_inputs)==61
normalizer=up('rust/src/hebrew_query.rs')
normalizer_old_hash=next(h for p,h in validation['originalProducerSourceSHA256'].items()if p.endswith('hebrew_query.rs'))
assert sha(normalizer)==normalizer_old_hash==binding['normalizer_sha256']=='b35c99632818e9d6ff3e9ceec066d624380e399d9a8b845a27f7240ba58e068b'
assert b"let lines: Vec<&str> = text.split('\\n').collect();"in up('rust/src/api/search_engine.rs')
assert result['retainedOriginalControlsNotExecuted']is True
start=read(PARTS/'START.json')
assert start['databaseSHA256']==result['databaseSHA256BeforeAndAfter']=='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9'
assert start['partitionRows']==100000 and start['queries']==['בראשית','אברהם']
paths=sorted(PARTS.glob('partition-*.json'))
assert len(paths)==result['partitionCount']==81
assert set(p.name for p in paths)==set(result['partitionSHA256'])
rows=last=candidates=crrows=crchars=normalchecks=scalarchecks=0
collected={q:[]for q in start['queries']};part_summaries=[]
for i,p in enumerate(paths):
 raw=p.read_bytes();assert sha(raw)==result['partitionSHA256'][p.name]
 part=json.loads(raw)
 assert p.name==f'partition-{i:04}.json'
 assert part['complete'] is True and part['partialNotPublishable']is True
 assert part['sourceIdentity']==start and part['firstRowOrdinal']==rows and part['previousLineID']==last
 assert part['firstLineID']>last and part['lastLineID']>=part['firstLineID']
 assert part['rows']==(100000 if i<80 else 2738)
 assert len(part['rowIDCoverageSHA256'])==64
 for query,values in part['multiplicities'].items():
  assert query in collected and all(type(a)is int and type(n)is int and n>0 and part['firstLineID']<=a<=part['lastLineID']for a,n in values)
  assert all(a[0]<z[0]for a,z in zip(values,values[1:]))
  assert len(values)<=part['candidateRows']<=part['rows']
  collected[query].extend(values)
 rows+=part['rows'];last=part['lastLineID'];candidates+=part['candidateRows']
 crrows+=part['carriageReturnRows'];crchars+=part['carriageReturns'];normalchecks+=part['normalizationControls'];scalarchecks+=part['scalarControls']
 part_summaries.append({k:part[k]for k in ['firstRowOrdinal','firstLineID','lastLineID','rows','candidateRows','carriageReturnRows','carriageReturns','normalizationControls','scalarControls','rowIDCoverageSHA256']}|{'file':p.name,'bytes':len(raw),'sha256':sha(raw)})
assert rows==8002738 and candidates==result['candidateRowsTokenized']==238187
assert normalchecks==result['actualNormalizationCrossChecks']==1007
assert scalarchecks==result['actualSQLScalarParityControls']==1251
assert crrows==result['actualCarriageReturnRows']==7 and crchars==result['actualCarriageReturns']==37
assert result['retainedDictionaryByteParityControls']==32
reduced={}
for query,values in collected.items():
 assert all(a[0]<z[0]for a,z in zip(values,values[1:]))
 d=hashlib.sha256()
 for line,n in values:d.update(f'{line}:{n}\n'.encode())
 count={'occurrences':sum(n for _,n in values),'matchingLiveDocuments':len(values),'firstMatchingLineIDs':[v[0]for v in values[:25]],'matchingLineMultiplicitySHA256':d.hexdigest()}
 assert count==result['counts'][query]==run['counts'][query]
 reduced[query]=count
frames=read(NATIVE/'FRAMES.json');native_result=read(NATIVE/'RESULT.json')
assert fd(NATIVE/'FRAMES.json')['sha256']=='61eee5aea4da63593bac223191adcebe33f5948cb516cf316c7a67189d18eefd'
joins=[]
for label,q in [('occurrence-0','בראשית'),('occurrence-1','אברהם')]:
 frame=frames[label];assert frame['ok'] is True and frame['error']is None
 native=frame['value'];sql=reduced[q]
 assert native['occurrences']==sql['occurrences']and native['matchingLiveDocuments']==sql['matchingLiveDocuments']
 proof=native['proof']
 assert proof['engineCommit']==UP and proof['indexSchemaVersion']==4 and proof['liveIndexDocuments']==8002738 and proof['exact']is True and proof['countKind']=='distinctTokenPositions'and proof['requestedFacets']==['/']
 joins.append({'query':q,'scope':'All8300 current source books','occurrences':sql['occurrences'],'matchingLiveDocuments':sql['matchingLiveDocuments'],'partitionMultiplicitySHA256':sql['matchingLineMultiplicitySHA256'],'nativeFrame':label})
assert frames['document_count_before']['value']==frames['document_count_after']['value']==8002738
hits=read(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json')
assert fd(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json')['sha256']=='d29d099bc092492f1418256547a4472b35d6f2d056a1e6278046e5568af6675b'
global_map=dict(collected['בראשית'])
pagehits=[h for h in hits['hitJoins']if h['label']in ['page-0','page-50','page-100']]
assert len(pagehits)==150 and all(global_map.get(h['lineId'],0)>0 for h in pagehits)
tresult=read(TORAH/'RESULT.json');tsql=read(TORAH/'ORIGINAL-SQL-RESULT.json');books=read(TORAH/'BOOKS.json')
assert tresult['status']=='PASS'and all(tresult['checks'].values())
assert fd(TORAH/'ORIGINAL-SQL-RESULT.json')['sha256']==tresult['originalSqlResultSHA256']
assert (TORAH/'ORIGINAL_SCANNER.py').read_bytes()==git(ORIGINAL,'tools/otzaria_original_sql_oracle.py')
tdriver=git('1c516344e35808bd035ce77ee1cc5137b8d27612','Tests/HQ/search/run_current_torah_occurrence_join.py')
assert sha(tdriver)==tresult['runnerSHA256']=='19480e4b6ebae06aa6b9dd1d5262a498b00c17778811445fc35a51a2290e0492'
assert books==tresult['actualSourceBooks']and [r[0]for r in books]==tsql['bookIds']==[1,2,3,4,5]
assert [r[1]for r in books]==['בראשית','שמות','ויקרא','במדבר','דברים']and all(r[2]==2 and r[3]==1 for r in books)
assert sum(r[4]for r in books)==tresult['decodedRows']==tsql['rowsScanned']==6038
tcounts=tsql['queries']['משה'];native=frames['moses-in-torah']['value']
assert tcounts==tresult['counts']
assert sum(v['occurrences']for v in tcounts['books'].values())==tcounts['occurrences']==native['occurrences']==616
assert sum(v['matchingLiveDocuments']for v in tcounts['books'].values())==tcounts['matchingLiveDocuments']==native['matchingLiveDocuments']==569
assert native['proof']['requestedFacets']==['/book/'+str(i)for i in range(1,6)]
assert tresult['sourceBefore']==tresult['sourceAfter']
assert tresult['nativeFramesSHA256']==fd(NATIVE/'FRAMES.json')['sha256']
joins.append({'query':'משה','scope':'Actual canonical Torah book IDs1..5;6038 source rows','occurrences':616,'matchingLiveDocuments':569,'perBook':tcounts['books'],'nativeFrame':'moses-in-torah'})
formal=ROOT/'CURRENT-NATIVE-SQL-OCCURRENCE-JOIN.json'
assert fd(formal)['sha256']=='c6fe006aa8c5812231ffd12e81dea3b4e246b60aea1800e76e6e562ca7c8c45e'
for row in read(formal)['inputs']:
 assert fd(pathlib.Path(row['path']))=={'bytes':row['bytes'],'sha256':row['sha256']}
before=binding['database_before'];after=run['source_stat_after'];db=pathlib.Path(result['database']);s=db.stat()
observed={'bytes':s.st_size,'device':s.st_dev,'inode':s.st_ino,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}
assert before==after==observed
assert binding['native_library_sha256']=='ef980028056fb9f8afef6f52b9909a1027d191f5cbf61a45537ee6c4cadf6979'
assert binding['producer_receipt_sha256']==fd(ROOT/'producer-run-01/RESULT.json')['sha256']=='cd131a3303e396e190999cac4b655965731f8f6f33d232148ab4a5b54903b269'
assert fd(pathlib.Path('/usr/lib/x86_64-linux-gnu/libzstd.so.1'))['sha256']==result['zstdDLLSHA256']
initial=ROOT/'occurrence-oracle';failure=read(initial/'RUN-RESULT.json')
assert failure['status']=='ERROR'and failure['exit']==1
assert 'FileNotFoundError'in(initial/'stderr.log').read_text()and not list(initial.rglob('partition-*.json'))
assert not (initial/'full-sql-global-oracle/v42-01/START.json').exists()
originalstdout=[json.loads(line)for line in(P/'stdout.log').read_text().splitlines()if line.startswith('{')]
assert originalstdout[-1]==result and len([r for r in originalstdout if r.get('partialNotPublishable')])==80
assert (P/'stderr.log').stat().st_size==0
inventories={}
for name,directory in [('global',P),('torah',TORAH),('initialSetupFailure',initial)]:
 files={}
 for f in sorted(directory.rglob('*')):
  if f.is_file():
   assert not f.is_symlink()
   files[str(f.relative_to(directory))]={**fd(f),'mode':f.stat().st_mode&0o777}
 inventories[name]={'path':str(directory),'fileCount':len(files),'totalBytes':sum(x['bytes']for x in files.values()),'files':files}
report={
 'schema':'otzaria.qa.current-full-v42-original-occurrence-join/1','reviewedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'PASS_ORIGINAL_FULL_SOURCE_NATIVE_OCCURRENCE_JOIN',
 'originalJobs':{'global':'job_b17f012ff0df','native':'job_991a32e66bf1','torah':'job_ca1dc0dde257','initialSetupFailure':'job_8a80de0f2de8'},
 'sources':{'originalOracleCommit':ORIGINAL,'originalModules':original_inputs,
            'retainedControlReceipt':{'gitPath':vpath,'compressed':{'bytes':len(vgz),'sha256':sha(vgz)},'decoded':{'bytes':len(vraw),'sha256':sha(vraw)}},
            'currentRunnerCommit':RUNNER,'runner':fd(P/'ACTUAL_RUNNER.py'),'originalDriverReconstructedExactlyFromEightDeclaredAdaptations':True,
            'adaptation':fd(P/'ADAPTATION.json'),'adaptationDiff':fd(P/'ADAPTATION.diff'),'actualDriver':fd(P/'CURRENT_ORIGINAL_PARTITION_DRIVER.py'),
            'currentUpstream':UP,'currentEngineInputCount':61,'currentEngineInputs':engine_inputs,
            'currentNormalizerMatchesOriginalRetainedReceipt':True,
            'custodyLimit':'The61-file snapshot was recorded before this SQL oracle. It does not retroactively become a pre-build inventory for the earlier native library; prior independent producer report preserves that original build custody limit.'},
 'database':{'path':str(db),'originalFullHashBeforeAndAfter':result['databaseSHA256BeforeAndAfter'],'originalBytes':s.st_size,
             'originalScanRows':rows,'originalBooks':8300,'originalUniquePrimaryKeyCoverageAssertionsExecuted':True,
             'reviewerDidNotRepeatSQLKeyCoverageScan':True,'currentStatMatchesOriginalPrePost':observed,'fullHashRepeatedByReviewer':False},
 'partitions':{'count':81,'rows':rows,'candidateRows':candidates,'orderedNoOverlaps':True,'allFilesMatchOriginalHashes':True,
               'allPositiveMultiplicityRowsIndependentlyReduced':True,'summaries':part_summaries,
               'coverageBoundary':'The original executed driver re-read every SQL primary key, matched each partition coverage hash and exhausted the key cursor before COMPLETE. Reviewer verified that source path, terminal receipt, ordered partition headers and retained hashes; no8M key scan repeated.'},
 'sourceNativeCounts':joins,
 'paginationSourceMembership':{'retainedFirst150PageHitLineIDsAllHavePositiveOriginalGlobalMultiplicity':True,'reviewReference':'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json'},
 'actualCurrentGlobalChecks':{'normalizationAgainstIndependentScalarDisplayRules':normalchecks,'regexAgainstIndependentScalarTokenPositionRules':scalarchecks,'rawVsPreparedZstdDictionaryByteComparisons':32,'carriageReturnRows':crrows,'carriageReturns':crchars,'lfGuard':'Reject any LF within a SQL row; original current source uses split LF only.'},
 'retainedNotRerunGlobalControls':{'scanner':18,'grammar':5000,'CR':11,'LFRejection':2,'oldMiniRows':18879,'sourceReceiptSHA256':sha(vraw)},
 'torah':{'originalDriverCommit':'1c516344e35808bd035ce77ee1cc5137b8d27612','originalDriver':{'bytes':len(tdriver),'sha256':sha(tdriver)},
          'originalScanner':fd(TORAH/'ORIGINAL_SCANNER.py'),'books':books,'rows':6038,'actualSelfChecks':tsql['selfChecks'],'actualRawVsPreparedZstdComparisons':32,
          'decodedBookSHA256':tsql['decodedBookSHA256'],'unicodeDataVersion':tsql['unicodeDataVersion'],
          'runnerCustody':'Original RESULT binds runner SHA, now joined to immutable Git. Unlike global runner, no separate preexecution runner/argv file is retained in this small Torah packet.'},
 'originalTiming':{'globalTotalSeconds':run['seconds'],'globalScannerSeconds':result['seconds'],'nativeConsumerSeconds':native_result['commands'][1]['seconds'],'torahSeconds':tresult['seconds'],'performanceSLAAcceptance':False},
 'originalSetupFailure':{'path':str(initial),'result':fd(initial/'RUN-RESULT.json'),'stderr':fd(initial/'stderr.log'),'durationSeconds':failure['seconds'],'noPartitionsOrSQLStart':True,'reason':'Missing output parent directory; no scan performed; preserved original output and source.'},
 'formalOwnerJoin':fd(formal),
 'rawInventoriesObservedAtReview':inventories,
 'scope':{'originalNamedQueriesQualified':3,'newScannerRunsByQA':0,'newEngineRunsByQA':0,'newSQLReadsByQA':0,'newIndexBuildsByQA':0,
          'allQuerySemantics':False,'semanticVectorEngine':False,'AppleFrameworkOrUI':False,'managedInstallerOrRelease':False,'physical':False,
          'encryptedArchiveCustody':'PENDING_OWNER_CLOSED_PACKET'},
}
path=QA/'OTZARIA-V42-GLOBAL-OCCURRENCE-INDEPENDENT-REVIEW.json'
write(path,report)
(QA/'review_otzaria_global_occurrence_receipts.py').write_text(pathlib.Path(__file__).read_text())
print(json.dumps({'status':report['status'],'report':str(path),**fd(path),'rows':rows,'books':8300,'partitions':81,'counts':joins,'rawInventoryCounts':{n:v['fileCount']for n,v in inventories.items()},'newSQLScans':0,'newEngineRuns':0},ensure_ascii=False))
