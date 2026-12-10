from pathlib import Path
import datetime,hashlib,json,os,stat,sys
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
Q=B/'qa/docs/hq-qa/20261210-group-b'
P=B/'native-build/zayit-v42/compressed-retirement-review-01'
C=B/'native-build/zayit-v42/package-run-02'
O=B/'native-build/zayit-v42/package-run-01'
def checked(path,digest):
 b=path.read_bytes();actual=hashlib.sha256(b).hexdigest();assert actual==digest,(str(path),actual,digest);return json.loads(b)
def observe(path):
 s=path.lstat();assert stat.S_ISREG(s.st_mode) and not path.is_symlink()
 return dict(bytes=s.st_size,allocatedBytes=s.st_blocks*512,device=s.st_dev,inode=s.st_ino,nlink=s.st_nlink,mode=oct(s.st_mode&0o777),uid=s.st_uid,gid=s.st_gid,mtimeNs=s.st_mtime_ns,ctimeNs=s.st_ctime_ns)
p=checked(P/'RESULT.json','d11eb4df7d0557a2ae247a08d936b4e0c1206f0532d08a3ecab7bdea9d7468ef')
c=checked(C/'CLOSED-CUSTODY.json','027ba49f7c8491efd298f22dff6a7fbdabecf935000b92e2c83093767d2f9009')
a=checked(C/'ARCHIVE-INVENTORY.json','96e6599da24bd8ab4c00e4ecdc4256e2cb2b3875b00618f1e9285c952a0a1ae8')
old=checked(Q/'ZAYIT-EXPANDED-RETIREMENT-INDEPENDENT-REVIEW.json','d63a4d79a4dfe8402d9e1077a049f6eee7a93a81e9f1f0d905f7e92ae122d1dc')
original=checked(C/'RESULT.json','fa8274808730fbfa1f5984f563033e1522122aed206e8c8738be06bca431ac8b')
runner=(P/'ACTUAL_REVIEW.py').read_bytes();assert hashlib.sha256(runner).hexdigest()==p['runner']['sha256']=='3b058f2ea78ec49d4f58c92fb1e4336d1e472dfe8ce1a2d7dec46addfe727915'
assert p['retirementAuthorized'] is False and p['deletionsPerformed']==0 and p['status']=='READY_FOR_ROOT_AND_QA_REVIEW'
assert p['holderObservation']['privileged'] is True
assert not any(p['holderObservation'][k] for k in ['openFiles','mappedFiles','permissionGaps'])
assert p['holderObservation']['processesObserved']==216
archived={r['path']:r for r in a['files']}
mac=old['macCustody']
members={r['path']:r for r in mac['memberPayloads']['payloadChecks']}
closed={r['name']:r for r in c['files'] if r['name'].endswith('.zst')}
assert len(closed)==len(p['files'])==56
closed_time=datetime.datetime.fromisoformat(c['observedUtc'])
delta=closed_time-datetime.datetime(1970,1,1,tzinfo=datetime.timezone.utc)
closed_ns=(delta.days*86400+delta.seconds)*1000000000+delta.microseconds*1000
paths=[];identities=set();joined=[]
for row in p['files']:
 n=row['name'];before=closed[n];current=row['currentObservation']
 assert n.startswith('zayit-index-') and n.endswith('.zst')
 member='bundle/'+n;assert row['archiveMember']==member
 for observed in [archived[member],members[member]]:
  assert observed['bytes']==before['bytes'] and observed['sha256']==before['sha256']==row['originalSHA256']==row['archiveMemberSHA256']
 for key in ['bytes','inode','device','mtimeNs','mode']:
  assert current[key]==before[key],(n,key)
 assert current['ctimeNs']<=closed_ns
 key=(current['device'],current['inode']);assert key not in identities;identities.add(key)
 aliases=row['aliases'];assert len(aliases)==current['nlink']
 assert aliases[0]==str(C/'bundle'/n)
 assert len(aliases) in [1,2]
 if len(aliases)==2:assert aliases[1]==str(O/'bundle'/n)
 for alias in aliases:
  path=Path(alias);assert path.resolve()==path
  assert observe(path)==current,(alias,'changed metadata')
 paths.extend(aliases)
 joined.append({'name':n,'aliases':aliases,'observation':current,'archiveMember':member,'sha256':before['sha256']})
assert len(paths)==len(set(paths))==100 and paths==p['exactFilesOnly']
assert sum(x['observation']['bytes'] for x in joined)==p['uniqueLogicalBytes']==3181388102
assert sum(x['observation']['allocatedBytes'] for x in joined)==p['uniqueAllocatedBytes']==3181826048
targets=set(paths)
retained=[]
for row in p['retainedFiles']:
 path=Path(row['path']);assert str(path) not in targets
 assert observe(path)==row['observation'],(str(path),'retained metadata changed')
 if row['observation']['bytes']<1024*1024:
  assert hashlib.sha256(path.read_bytes()).hexdigest()==row['currentSHA256']
 retained.append(row)
remaining={str(x) for r in [O,C] for x in r.rglob('*') if x.is_file() and str(x) not in targets}
assert remaining=={r['path'] for r in retained} and len(remaining)==24
partial=next(r for r in retained if r['path']==str(O/'bundle/zayit-index-0044.zst'))
assert partial['observation']['bytes']==63201280 and partial['observation']['nlink']==1
assert partial['currentSHA256']=='dbcf297d163725de290057e351b9db186587d339a086ed3d0bd56a24a5ece40b'
invalid=next(r for r in retained if r['path']==str(C/'invalid-existing-control/zayit-index-0000.zst'))
assert invalid['observation']['bytes']==128
inputs_path=B/'native-build/zayit-schema3-v42/INPUTS.json'
inputs=checked(inputs_path,'b2adf4c2367e604704d0b7af21e650628a014e4d2436f980ca164000de301c14')
assert inputs['command']==p['consumerUsage']['currentCorrectedProducer']['command']
assert inputs['command'][-2:]==[str(B/'datasets/v42-20261206004418/seforim-schema7.db'),str(B/'native-build/zayit-schema3-v42/index')]
assert all(str(root) not in json.dumps(inputs['command']) for root in [O,C])
m=json.loads(Path(sys.argv[1]).read_bytes())
assert m['receiptSHA256']==p['restore']['originalRetryReceiptSHA256']=='b126ff6152007e8eabacaaa3cf14c361f44f66d43bb3aeb0c34b29f382c506ce'
fresh={r['label']:r for r in m['observations']}
r=fresh['restored'];previous=mac['sourceAndRestoredCurrentStats']['restored']
for key in ['bytes','inode','device','mtimeNs','ctimeNs','path']:assert r[key]==previous[key],key
assert r['bytes']==3181660160 and r['inode']==144088581 and not r['isSymlink']
assert int(r['mode'],8)&0o777==int(previous['mode'],8)
assert mac['put']['status']=='VERIFIED_OFFLOAD_OK' and mac['get']['status']=='VERIFIED_RESTORE_OK'
assert mac['retry']['freshRestoreVerified'] is True and mac['memberPayloads']['allMatched'] is True
assert mac['get']['sha256']==p['restore']['containerSHA256']=='1627b8e614fc980a4e517285f5b7042ee97f9c7930f7cfa9836660c3b28aafec'
assert mac['get']['remote']==p['restore']['encryptedRemote']
source_changed=fresh['source']['inode']!=mac['sourceAndRestoredCurrentStats']['source']['inode']
assert source_changed
report={
 'schema':'otz.qa.zayit-compressed-retirement/1',
 'observedUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'CLEAR_FOR_EXACT_COMPRESSED_ALIASES_AFTER_ROOT_AUTHORIZATION_AND_FRESH_OWNER_RECHECK',
 'scope':'Independent source/metadata/archive-member review only. No compressed payload rehash, engine query, producer replay, download, extraction, process signal or deletion.',
 'proposal':{'path':str(P/'RESULT.json'),'sha256':p['sourceReceipts'] and 'd11eb4df7d0557a2ae247a08d936b4e0c1206f0532d08a3ecab7bdea9d7468ef','observedUtc':p['observedUtc'],'runner':p['runner']},
 'sourceReceipts':p['sourceReceipts'],
 'exactFilesOnly':paths,'files':joined,'aliasPathCount':100,'uniqueInodes':56,'uniqueLogicalBytes':3181388102,'uniqueAllocatedBytes':3181826048,
 'metadataMethod':'All current aliases independently stat-joined to the exact proposal and original closed custody; nanosecond integers parsed directly in Python. Original complete SHA values and verified Mac member hashes reused. No large file rehash.',
 'archive':{'remote':p['restore']['encryptedRemote'],'bytes':3181660160,'sha256':p['restore']['containerSHA256'],'originalRetryReceiptSHA256':m['receiptSHA256'],'originalRetryJob':'job_c7eb9c82cb04','originalCompleteRoundtripJob':'job_6540155e67f7','all56MemberHashSizeJoins':True,'freshRestoredContainerMetadata':r,'restoredMetadataUnchangedSincePriorIndependentReview':True,'restoreRecipe':p['restore']['recipe']},
 'sourceAliasChanged':{'observation':fresh['source'],'priorObservation':mac['sourceAndRestoredCurrentStats']['source'],'cause':'Not established. Root reports no corresponding write/rename/clone/unlink operation and is checking scoped ownership separately.','effect':'Changed source alias is not used as a current byte-equivalence or backup proof. Qualification relies on unchanged independently restored container plus original encrypted put/get and full member verification. Preserve changed source alias and its metadata for investigation.'},
 'holderObservation':p['holderObservation'],'holderScope':'Original privileged foreground census, 216 processes with zero descriptor/mapping holders and zero permission gaps. This report does not relabel it as an execution-time census. Owner must repeat it immediately before any removal.',
 'consumerUsage':p['consumerUsage'],
 'preservedFiles':retained,'retainedNoncandidateCount':24,'explicitlyPreserved':p['explicitlyPreserved'],
 'requiredExecutionConditions':p['requiredExecutionConditions'],
 'authorization':'Independent QA clearance is limited to evidence/reconstructability. Root must separately authorize this exact 100-path list; executing owner must stop on any changed preimage, unknown holder, permission gap or unexpected hardlink count.',
 'limits':['No directory removal or broad glob deletion.','The failed original 63,201,280-byte part0044 and invalid128-byte control are excluded.','Original inode numbers are historical identity evidence and cannot be recreated by restoration.','Schema2 remains obsolete baseline evidence with known Unicode limitations; none of this is current schema3 product acceptance.','Apple/full-app/physical/native timed soak gates remain unchanged.'],
 'qaCurrentMacObservation':m,
 'qaInspectionFailure':{'description':'First fresh Mac stat inspection expected both historical inodes unchanged and failed when source alias differed. The next read retained actual metadata and confirmed only the restored container remains unchanged; no content failure or successful clone is inferred.','privateOriginalToolRecord':'qa_compressed_mac_current_metadata','followup':'qa_compressed_mac_metadata_mismatch'},
 'mutations':'Only this QA script, input capture and report were written. Zero candidate or retained artifact mutations.',
}
out=Q/'ZAYIT-COMPRESSED-RETIREMENT-INDEPENDENT-REVIEW.json'
assert not out.exists();out.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'path':str(out),'bytes':out.stat().st_size,'sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'status':report['status'],'candidatePaths':100,'preservedFiles':24,'changedSourceAliasExcludedFromProof':True},ensure_ascii=False))
