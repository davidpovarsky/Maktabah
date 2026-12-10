#!/usr/bin/env python3
"""Independent metadata-only custody/reconstruction audit; never opens expanded index data."""
import argparse, collections, datetime, hashlib, json, pathlib, stat, subprocess
P=pathlib.Path
ap=argparse.ArgumentParser()
ap.add_argument('--base',required=True);ap.add_argument('--mac-readback',required=True);ap.add_argument('--jobs',required=True);ap.add_argument('--output',required=True)
a=ap.parse_args();base=P(a.base);z=base/'native-build/zayit-v42';p=z/'package-run-02'
def digest(data):return hashlib.sha256(data).hexdigest()
def small(path,expected=None):
 data=P(path).read_bytes();assert len(data)<400000
 h=digest(data)
 if expected:assert h==expected,(str(path),h)
 return data
def obj(path,expected=None):return json.loads(small(path,expected))
def obs(path):
 s=P(path).lstat()
 assert stat.S_ISREG(s.st_mode),str(path)
 return dict(bytes=s.st_size,device=s.st_dev,inode=s.st_ino,mtimeNs=s.st_mtime_ns,ctimeNs=s.st_ctime_ns,nlink=s.st_nlink,mode=oct(stat.S_IMODE(s.st_mode)),allocatedBytes=s.st_blocks*512,uid=s.st_uid,gid=s.st_gid)
proposal=obj(z/'expanded-retirement-review-01/RESULT.json','005bdb26f274e369f245f99996a101b2b1bdcaec92f802009aa966f19a886595')
producer=obj(z/'INDEX-BUILD.json',proposal['originalProducerReceiptSHA256'])
roundtrip=obj(p/'RESULT.json',proposal['originalFullRoundtripReceiptSHA256'])
manifest=obj(p/'bundle/zayit-search-manifest.json',proposal['closedManifestSHA256'])
inventory=obj(p/'ARCHIVE-INVENTORY.json',proposal['closedArchiveInventorySHA256'])
inputs=obj(p/'INPUTS.json');closed=obj(p/'CLOSED-CUSTODY.json');reuse=obj(p/'PART-REUSE.json')
assert proposal['retirementAuthorized'] is False and not proposal['openFiles'] and not proposal['mappedSources'] and not proposal['processPermissionGaps']
assert proposal['processesObserved']==223
assert producer['exit_code']==0 and roundtrip['status']=='PASS' and roundtrip['exit']==0 and roundtrip['source_content_observation_unchanged']
assert manifest['engine']['indexSchemaVersion']==2
canonical=dict(manifest);canonical['artifactIdentity']=''
assert digest(json.dumps(canonical,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode())==manifest['artifactIdentity']==roundtrip['artifact_identity']
assert manifest['requiredDatabase']==roundtrip['required_database']==closed['requiredDatabase']
original={r['path']:r for r in producer['files']}
sources={r['name']:r for r in proposal['sourceFiles']}
decoded={r['path']:r for r in roundtrip['full_stream_roundtrip_files']}
excluded={r['path']:r for r in inputs['excluded_preserved_runtime_files']}
assert len(original)==len(sources)==59 and set(original)==set(sources)
assert len(decoded)==56 and len(excluded)==3 and set(decoded).isdisjoint(excluded) and set(decoded)|set(excluded)==set(sources)
expected_roots=[str(z/'index'),str(z/'package-run-01/package-input')]
assert proposal['proposedAliasRoots']==expected_roots
parts=collections.defaultdict(list)
for r in manifest['parts']:
 assert r['compression']=='zstd' and r['assetName']==P(r['assetName']).name
 assert r['destinationPath'] in decoded
 parts[r['destinationPath']].append(r)
assert set(parts)==set(decoded) and len(manifest['parts'])==56
fresh=[];identities=set()
for name,r in sources.items():
 expected=original[name];assert r['passed'] and r['sha256']==r['originalSHA256']==expected['sha256']
 assert r['sourceObservation']['bytes']==expected['bytes']
 paths=[str(z/'index'/name)]+([str(z/'package-run-01/package-input'/name)] if name in decoded else [])
 assert r['aliases']==paths
 current=obs(paths[0]);assert current==r['sourceObservation'],(name,current,r['sourceObservation'])
 assert current['nlink']==len(paths)
 identity=(current['device'],current['inode']);assert identity not in identities;identities.add(identity)
 for alias in paths[1:]:assert obs(alias)==current
 if name in decoded:
  d=decoded[name];assert d==expected
  total=0;names=[]
  for part in sorted(parts[name],key=lambda v:v['destinationOffset']):
   assert part['destinationOffset']==total;total+=part['uncompressedBytes'];names.append(part['assetName'])
  assert total==expected['bytes']==r['reconstruction']['decodedBytes']
  assert r['reconstruction']['decodedSHA256']==expected['sha256'] and r['reconstruction']['parts']==names
 else:
  ep=p/'original-index-excluded-files'/name
  assert r['reconstruction']['path']==str(ep) and digest(small(ep))==expected['sha256'] and len(small(ep))==expected['bytes']
 fresh.append({'name':name,'aliases':paths,'currentObservation':current,'sha256FromOriginalFullHash':r['sha256'],'reconstruction':r['reconstruction']})
for root in map(P,expected_roots):
 actual={str(q) for q in root.rglob('*') if q.is_file() or q.is_symlink()}
 expected={path for r in sources.values() for path in r['aliases'] if P(path).is_relative_to(root)}
 assert actual==expected,(str(root),sorted(actual^expected))
assert sum(r['sourceObservation']['bytes'] for r in sources.values())==producer['index_bytes']==proposal['uniqueLogicalBytes']==4134470037
assert sum(r['sourceObservation']['allocatedBytes'] for r in sources.values())==proposal['uniqueAllocatedBytes']==4134813696
assert sum(r['bytes'] for r in decoded.values())==manifest['extractedBytes']==4134467827
assert sum(r['packagedBytes'] for r in manifest['parts'])==manifest['packagedBytes']==3181388102
inv={r['path']:r for r in inventory['files']};assert len(inv)==inventory['fileCount']==72
fl=small(p/'ARCHIVE-FILES.txt',inventory['fileListSha256']).decode().splitlines();assert fl==list(inv)
assert sum(r['bytes'] for r in inv.values())==inventory['totalBytes']==3181509620
assert all(not P(v).is_absolute() and '..' not in P(v).parts for v in inv)
retained=[]
for name,r in inv.items():
 now=obs(p/name);assert now['bytes']==r['bytes'] and now['mtimeNs']==r['mtimeNs'] and now['mode']==r['mode']
 if now['bytes']<400000:assert digest(small(p/name))==r['sha256']
 retained.append({'name':name,'bytes':r['bytes'],'sha256':r['sha256'],'currentObservation':now,'hashScope':'fresh small metadata' if now['bytes']<400000 else 'original full package/Mac member verification; current stat only'})
for part in manifest['parts']:
 ar=inv['bundle/'+part['assetName']];assert ar['bytes']==part['packagedBytes'] and ar['sha256']==part['sha256']
for name in excluded:assert inv['original-index-excluded-files/'+name]['sha256']==original[name]['sha256']
macraw=small(P(a.mac_readback));mac=json.loads(macraw);mf={r['relative']:r for r in mac['files']}
for r in mf.values():
 data=r['text'].encode();assert len(data)==r['bytes'] and digest(data)==r['sha256']
transfer=json.loads(mf['TRANSFER-RESULT.json']['text']);members=json.loads(mf['MEMBER-VERIFICATION.json']['text'])
retry=json.loads(mf['retry01/RESULT.json']['text']);failure=json.loads(mf['ARCHIVE-RESULT.json']['text'])
put=json.loads(mf['retry01/put.stdout']['text']);get=json.loads(mf['retry01/get.stdout']['text'])
assert members['allMatched'] is True and members['members']==74 and len(members['payloadChecks'])==72
checks={r['path']:r for r in members['payloadChecks']};assert set(checks)==set(inv)
for name,r in inv.items():assert checks[name]['bytes']==r['bytes'] and checks[name]['sha256']==r['sha256']
assert transfer['sourceRoot']==str(p) and transfer['payloadCount']==72 and transfer['members']==74
tarsha='1627b8e614fc980a4e517285f5b7042ee97f9c7930f7cfa9836660c3b28aafec'
assert retry['status']=='PASS' and retry['freshRestoreVerified'] and retry['deletedFiles']==0 and retry['retirementAuthorized'] is False
assert retry['sourceSHA256']==retry['restoredSHA256']==transfer['sha256']==put['sha256']==get['sha256']==tarsha
assert retry['bytes']==retry['restoredBytes']==transfer['bytes']==put['bytes']==get['bytes']==3181660160
assert put['status']=='VERIFIED_OFFLOAD_OK' and get['status']=='VERIFIED_RESTORE_OK' and put['local_deleted'] is False
assert retry['remote']==put['remote']==get['remote']
assert retry['source']==put['source']==transfer['source'] and retry['restored']==get['destination']
assert retry['sourceInode']!=retry['restoredInode']
assert failure['status']=='FAILED' and not failure['freshRestoreVerified'] and failure['stages'][-1]['returncode']==2
assert retry['priorFailureSHA256']==mf['ARCHIVE-RESULT.json']['sha256'] and '403' in mf['put.stderr']['text']
assert retry['environmentOverrides']=={'RCLONE_DRIVE_CHUNK_SIZE':'256Mi'}
assert [s['returncode'] for s in retry['stages'] if s['stage'] in ('archive-put','archive-get')]==[0,0]
for key in ['source','restored']:
 s=mac['observedStats'][key]
 assert s['regular'] and s['bytes']==3181660160 and s['nlink']==1 and s['path']==retry[key]
 assert s['inode']==retry[key+'Inode']
assert mac['observedStats']['source']['mtimeNs']==retry['sourceMtimeNs']==transfer['sourceStat']['mtimeNs']
jobdata=obj(P(a.jobs))
for jid in ['job_66619aba28b0','job_7a5e0f6d1def','job_c7eb9c82cb04']:
 j=jobdata[jid];assert j['status']=='succeeded' and j['exit_code']==0
assert jobdata['job_c7eb9c82cb04']['finished_at'].startswith('2026-12-10T18:34:03')
invalid=[r for r in reuse['parts'] if not r['complete_exact_range']]
assert len(invalid)==1 and invalid[0]['name']=='zayit-index-0044.zst' and invalid[0]['retained_only_in_failed_attempt']
unique_partial=z/'package-run-01/bundle'/invalid[0]['name'];ups=obs(unique_partial)
assert ups['bytes']==invalid[0]['packaged_bytes']==63201280
newpart=obs(p/'bundle'/invalid[0]['name']);assert (ups['device'],ups['inode'])!=(newpart['device'],newpart['inode'])
assert reuse['original_artifact_contents_preserved'] and reuse['wrong_source_range_rejected'] and reuse['truncated_existing_cli_rejected_without_overwrite']
scriptbytes=small(p/'ACTUAL_PACKAGE_SCRIPT.py',inputs['script_sha256'])
gitbytes=subprocess.check_output(['git','--git-dir='+str(base/'Maktabah-current.git'),'show',inputs['source_head']+':Scripts/package-zayit-search-artifact.py'])
assert scriptbytes==gitbytes
small(p/'ACTUAL_RUNNER.py',inputs['runner_sha256'])
out={
 'schema':'otz.qa.zayit-expanded-retirement/1','observedUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'EVIDENCE_CHAIN_VERIFIED_PENDING_FINAL_EXECUTOR_HOLDER_RECHECK',
 'scope':'Independent metadata/source/terminal-receipt review of obsolete derived schema2 expanded duplicates only. No data rehash, decompression, index query, restore, or deletion.',
 'proposalSHA256':digest(small(z/'expanded-retirement-review-01/RESULT.json')),
 'sourceFiles':fresh,'uniqueLogicalBytes':proposal['uniqueLogicalBytes'],'uniqueAllocatedBytes':proposal['uniqueAllocatedBytes'],
 'allowedCandidateRoots':expected_roots,'excludedFromRetirement':['package-run-02/bundle and every compressed part','package-run-01/bundle including unique interrupted 0044 part','all original native producer/query/source/result/failed-attempt receipts and binaries','original-index-excluded-files','all source databases and user data','all Mac tar containers and encrypted custody'],
 'reconstruction':{'sourceFiles':59,'originalFullDecodedFiles':56,'retainedExcludedFiles':3,'compressedParts':56,'decodedBytes':manifest['extractedBytes'],'packagedBytes':manifest['packagedBytes'],'artifactIdentity':manifest['artifactIdentity'],'manifestSHA256':proposal['closedManifestSHA256'],'requiredDatabase':manifest['requiredDatabase'],'originalRoundtripSHA256':proposal['originalFullRoundtripReceiptSHA256'],'originalProducerSHA256':proposal['originalProducerReceiptSHA256'],'packageScriptGit':inputs['source_head'],'packageScriptSHA256':inputs['script_sha256'],'runnerSHA256':inputs['runner_sha256'],'runnerReview':'Original terminal runner hashes every compressed part; streams zstd output; checks contiguous destination offsets, exact decoded lengths and SHA against original producer; then verifies source inode/device/size/mtime. Review only; no repeat.'},
 'retainedPayloads':retained,'archiveInventorySHA256':proposal['closedArchiveInventorySHA256'],
 'macCustody':{'readbackInput':str(P(a.mac_readback)),'readbackSHA256':digest(macraw),'rawFileHashes':[{k:r[k] for k in ['relative','bytes','sha256']} for r in mf.values()],'transfer':transfer,'memberPayloads':members,'retry':retry,'sourceAndRestoredCurrentStats':mac['observedStats'],'initialFailure':failure,'put':put,'get':get},
 'holderObservation':{'source':'original job_66619aba28b0','observedUtc':proposal['observedUtc'],'processCount':223,'openFiles':[],'mappings':[],'permissionGaps':[],'scope':'Point-in-time original census only; executing owner must immediately recheck complete privileged FD/maps/alias identity before any deletion.'},
 'uniqueFailedPartialRetained':{'path':str(unique_partial),'originalSHA256':invalid[0]['sha256'],'currentObservation':ups,'successorDistinctInode':True},
 'jobs':jobdata,
 'limits':['Reconstruction preserves exact bytes and recorded modes/mtimes; historical inode values cannot be recreated. Reopened restored indexes require fresh admission.','Original schema2 Unicode failures remain; encrypted custody does not confer corrected schema3 acceptance.','No full app, Apple framework, install, device, performance or user-data acceptance.','No retirement authorization is granted by this script; root/executing owner coordinates the final narrow action.']
}
P(a.output).write_text(json.dumps(out,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':out['status'],'file':a.output,'bytes':P(a.output).stat().st_size,'sha256':digest(P(a.output).read_bytes()),'sourceFiles':59,'decodedFiles':56,'excludedFiles':3,'retainedPayloads':72,'tarSHA256':tarsha,'deletedFiles':0}))
