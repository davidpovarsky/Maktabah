import pathlib,json,subprocess,sys,hashlib,datetime
base=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
qa=base/'qa/docs/hq-qa/20261210-group-b'
def sha(b):return hashlib.sha256(b).hexdigest()
def desc(b):return {'bytes':len(b),'sha256':sha(b)}
def git(repo,*args):return subprocess.check_output(['git','-C',str(repo),*args])
def blob(repo,ref,p):return git(repo,'show',ref+':'+p)
def save(name,value):
 p=qa/name;p.write_text(json.dumps(value,indent=2,sort_keys=True,ensure_ascii=False)+'\n')
 return {'path':name,**desc(p.read_bytes())}
observations=json.loads(sys.argv[1])
mac=observations['mac'];job=observations['backend_job'];unicode_job=observations['unicode_job']
mac_ref=save('BACKEND-SESSION-MAC-CUSTODY-READBACK.json',mac)
repo=base/'backend-session-selection';ref='fcb8eee2a4805a5ad4a9c82cffdbb42846396e7a'
prefix='docs/hq-integration/20261210-backend-session-selection/'
manifest_data=blob(repo,ref,prefix+'custody-mac1-20261210/MIRROR-MANIFEST.json')
manifest=json.loads(manifest_data)
assert manifest['files']==mac['records'] and len(manifest['files'])==27
for row in manifest['files']:
 data=blob(repo,ref,prefix+'custody-mac1-20261210/'+row['path'])
 assert desc(data)=={'bytes':row['bytes'],'sha256':row['sha256']}
custody_data=blob(repo,ref,prefix+'CUSTODY.json');custody=json.loads(custody_data)
attempt_data=blob(repo,ref,prefix+'custody-mac1-20261210/attempt02/RESULT.json');attempt=json.loads(attempt_data)
assert attempt==json.loads(job['output']) and job['exit_code']==0 and job['status']=='succeeded'
assert [x['returncode']for x in attempt['commands']]==[0,0]
assert attempt['put']['status']=='VERIFIED_OFFLOAD_OK' and not attempt['put']['local_deleted']
assert attempt['get']['status']=='VERIFIED_RESTORE_OK'
for item in mac['archives']:
 assert item['bytes']==attempt['bytes']==1746273 and item['sha256']==attempt['sha256']==custody['archive']['sha256']
assert mac['archives'][0]['inode']==attempt['source_inode']!=attempt['restore_inode']==mac['archives'][1]['inode']
assert git(repo,'diff','--name-only','5300f3b4339c710cc5711de52ecfd7dffad48d2f',ref,'--','Source','Tests')==b''
initial=json.loads(blob(repo,ref,prefix+'custody-mac1-20261210/RESULT.json'))
assert initial['status']=='INCOMPLETE' and initial['commands'][-1]['returncode']==2
backend_report={
 'schema':'otz.independent.backend-session-encrypted-custody/1','status':'VERIFIED_ORIGINAL_ENCRYPTED_ROUNDTRIP_AND_DISTINCT_LOCAL_RESTORE',
 'reviewer':'/root/performance_native_qa','reviewed_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'frozen_custody_commit':ref,'product_commit':'e90a2b97053eb0c92e825f3341450148c28b5950',
 'original_custody_receipt':desc(custody_data),'original_attempt02_receipt':desc(attempt_data),'mirror_manifest':desc(manifest_data),
 'all_original_mac_files_joined_to_git':27,'original_mac_payload_bytes':sum(r['bytes']for r in manifest['files']),
 'local_mac_readback':mac_ref,'archives':mac['archives'],'remote':attempt['remote'],
 'original_job':{k:job[k]for k in ['id','status','exit_code','started_at','finished_at']},
 'original_put_returncode':0,'original_get_returncode':0,'initial_shared_client_403_retained':True,
 'source_and_test_files_unchanged_since_component_packet':True,
 'scope':'Custody of the already executed 14-scenario/383-assertion Linux component. No new archive upload/download, native build, control replay or full-corpus/application acceptance.',
 'incidental_apfs_probe':'Its copied files are hash-joined only. This custody review does not qualify corpus publication or infer storage admission from the filesystem-only probe.',
 'qa_product_or_test_executions':0,
}
backend_written=save('BACKEND-SESSION-ENCRYPTED-CUSTODY-REVIEW.json',backend_report)
# Preserve the original source/binary observation; add a separate later closed-copy join.
closed=[
 ('original_normalized_library',base/'native-build/zayit-unicode/build-01/closed-binaries/libmaktabah_zayit_search.a','7c40248a2c959042cf57902d259372c5820338c56ebb4db3f1931e1db14b026f'),
 ('original_normalized_query',base/'native-build/zayit-unicode/build-01/closed-binaries/zayit-query','770dedd457c96e878085cec4df9e8ee87dd698c10e43d81644dbc280d8bf8316'),
 ('original_two_worker_builder',base/'native-build/zayit-unicode/real-source-control-01/closed-binaries/zayit-index-builder','ec7ca8a10f7795ec8ea9b0c9f02b845bd673f0964e9bf05c0895ac5d61d1e7b9'),
 ('original_real_source_consumer',base/'native-build/zayit-unicode/real-source-control-01/current-zayit-ffi-consumer','f9c9c3c38d25ae154c4759f693966fb62739ca5ce07ba9aa90466b89d7b3b687'),
]
binary_records=[]
for role,p,expected in closed:
 data=p.read_bytes();assert sha(data)==expected
 st=p.stat();binary_records.append({'role':role,'path':str(p),**desc(data),'inode':st.st_ino,'mtime_ns':st.st_mtime_ns,'ctime_ns':st.st_ctime_ns})
unicode_job_ref=save('ZAYIT-REAL-SOURCE-UNICODE-JOB-READBACK.json',{k:unicode_job[k]for k in ['id','status','exit_code','started_at','finished_at','output']})
unicode_review=qa/'ZAYIT-REAL-SOURCE-UNICODE-INDEPENDENT-REVIEW.json'
assert sha(unicode_review.read_bytes())=='90028a486652e4ac5bac6e894e6183b12a68bb26544bd42d3afe20edcf7af353'
unicode_custody=save('ZAYIT-REAL-SOURCE-UNICODE-CLOSED-CUSTODY.json',{
 'schema':'otz.independent.unicode-closed-copy-join/1',
 'reviewed_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'reviewer':'/root/performance_native_qa',
 'status':'PASS_DISTINCT_CLOSED_BINARY_LOCATORS_FOR_RETAINED_ORIGINAL_RUN',
 'original_review':{'path':unicode_review.name,**desc(unicode_review.read_bytes())},
 'original_job_readback':unicode_job_ref,'closed_files':binary_records,
 'scope':'A later read-only join to closed copies before the owner reuses the mutable Cargo target for schema3. Original result and original independent review are retained unchanged.',
 'original_review_script_note':'The exact retained executed script records then-valid mutable target paths. Future read-only reviewers must use the closed-copy locators in this supplement when a target has been rebuilt.',
 'new_product_queries_builds_or_sql_decodes':0,
})
# One-key catalog edit: source inspection only.
repo=base/'search-outdated-localization';ref='58e23b0bcc3ae0d9031fd7ad6b6f48325097c5d9';parent='f2d19c93442d5f5eceae1a8c015d5d9524265ed3';path='Source/Localizable.xcstrings'
old=blob(repo,parent,path);new=blob(repo,ref,path);catalog=json.loads(new);before=json.loads(old)
prefix='docs/hq-integration/20261210-search-index-localization/'
insertion=blob(repo,ref,prefix+'INSERTION.txt');validation=json.loads(blob(repo,ref,prefix+'VALIDATION.json'))
key=validation['new_key']
assert len(insertion)==729 and new.count(insertion)==1 and new.replace(insertion,b'',1)==old
assert len(before['strings'])==822 and len(catalog['strings'])==823
assert set(catalog['strings'])==set(before['strings'])|{key}
assert all(catalog['strings'][k]==v for k,v in before['strings'].items())
assert {k:v for k,v in catalog.items() if k!='strings'}=={k:v for k,v in before.items() if k!='strings'}
assert catalog['sourceLanguage']=='en'
assert catalog['strings'][key]['localizations']['en']['stringUnit']['value']==key
assert catalog['strings'][key]['localizations']['he']['stringUnit']['value']=='אינדקס החיפוש אינו מעודכן. הורידו אינדקס עדכני או ייבאו חבילה מעודכנת.'
assert git(repo,'diff','--name-only',parent,ref,'--','Source').decode().splitlines()==[path]
caller_repo=base/'search-unicode-compat';caller_ref=validation['caller_commit'];caller_path=validation['caller_path']
caller=blob(caller_repo,caller_ref,caller_path)
assert sha(caller)==validation['caller_sha256'] and ('NSLocalizedString("'+key+'",').encode() in caller
localization=save('SEARCH-INDEX-LOCALIZATION-INDEPENDENT-REVIEW.json',{
 'schema':'otz.independent.search-index-localization/1','status':'PASS_SOURCE_AND_CATALOG_JOIN_ONLY',
 'reviewed_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'reviewer':'/root/performance_native_qa',
 'source':ref,'parent':parent,'product_path':path,'original':desc(old),'updated':desc(new),'insertion':desc(insertion),
 'existing_entries_unchanged':822,'new_entries':1,'total_entries':823,'byte_exact_inverse_preserves_all_prior_data':True,
 'source_language':'en','key':key,'hebrew':catalog['strings'][key]['localizations']['he']['stringUnit']['value'],
 'caller':{'source':caller_ref,'path':caller_path,**desc(caller),'actual_lookup':'NSLocalizedString'},
 'initial_verification_only_failure_retained':desc(blob(repo,ref,prefix+'VALIDATION-ATTEMPT-01.json')),
 'scope':'Catalog bytes and exact existing error caller only; schema3 guard runtime, Apple localization resources, native error rendering and live locale changes remain separate gates.',
 'new_test_or_native_build_executions':0,
})
print(json.dumps({'backend_custody':backend_written,'unicode_closed_custody':unicode_custody,'localization':localization},ensure_ascii=False))
