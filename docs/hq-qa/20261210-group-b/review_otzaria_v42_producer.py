#!/usr/bin/env python3
"""Audit original retained Otzaria v42 producer inputs and receipts without executing it."""
from pathlib import Path
from functools import lru_cache
import datetime,hashlib,json,re,subprocess,sys
BASE=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
WORK=BASE/'qa'
NATIVE=BASE/'native-build/otzaria-v42'
OUT=WORK/'docs/hq-qa/20261210-group-b'
REF='a83a224639821c9b831c0026b2e55d179f746376'
ROOT_REF='32a3e325bcaff495c402454627fc2193b51509c6'
def sha(b):return hashlib.sha256(b).hexdigest()
def file_sha(p):
    h=hashlib.sha256()
    with Path(p).open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
    return h.hexdigest()
def meta(p):
    p=Path(p);return {'path':str(p),'bytes':p.stat().st_size,'sha256':file_sha(p)}
def read(p):return json.loads(Path(p).read_bytes())
@lru_cache(maxsize=None)
def show(ref,path):
    return subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false','show',ref+':'+path],cwd=WORK)
def matched_file(w):
    actual=meta(w['path']);assert actual==w,(actual,w);return actual
def identity(p):
    s=Path(p).stat();return {'bytes':s.st_size,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
result_path=NATIVE/'producer-run-01/RESULT.json'
r=read(result_path);assert file_sha(result_path)=='cd131a3303e396e190999cac4b655965731f8f6f33d232148ab4a5b54903b269'
assert r['exit']==0 and r['stopReason'] is None and r['status']=='PASS_ORIGINAL_FULL_V42_LEXICAL_PRODUCER'
job=json.loads(sys.argv[1])
assert job['id']=='job_a1f438c3bfb8' and job['status']=='succeeded' and job['exit_code']==0
matched_file(r['compileReceipt']);matched_file(r['binary'])
compile_dir=NATIVE/'producer-compile-02';c=read(compile_dir/'COMPILE.json')
old=read(NATIVE/'producer-compile-01/COMPILE.json')
assert c['head']==REF and c['exit']==0 and not c['appleRuntime'] and not c['semanticRuntime']
assert old['exit']==1 and "no such module 'Crypto'" in (NATIVE/'producer-compile-01/compile.stderr').read_text()
assert old['sources']==c['sources'] and old['lockProjection']==c['lockProjection'] and old['hostFixture']==c['hostFixture']
assert len(c['sources'])==22 and sum(x.startswith('Source/') for x in c['sources'])==21
source_joins=[]
for path,expected in c['sources'].items():
    original=show(REF,path)
    assert {'bytes':len(original),'sha256':sha(original)}==expected,path
    assert (compile_dir/'inputs'/Path(path).name).read_bytes()==original,path
    source_joins.append({'path':path,**expected,'equals_frozen_root_source':original==show(ROOT_REF,path)})
for role,path in [('driver','Tests/HQ/search/compile_current_otzaria_producer.py'),('hostFixture','Tests/HQ/search/CurrentOtzariaProducerHost.swift')]:
    original=show(REF,path)
    assert len(original)==c[role]['bytes'] and sha(original)==c[role]['sha256']
    if role=='hostFixture':assert (compile_dir/'inputs'/Path(path).name).read_bytes()==original
lp=c['lockProjection'];whole=show(REF,lp['path'])
assert sha(whole)==lp['wholeSHA256'] and lp['endByte']==len(whole)
projection=lp['prefix'].encode()+whole[lp['startByte']:lp['endByte']]
assert sha(projection)==lp['compiledSHA256']
assert (compile_dir/'inputs/OriginalITorahStorageLock.swift').read_bytes()==projection
assert whole==show(ROOT_REF,lp['path'])
compiled_inputs=[x for x in c['argv'] if x.endswith('.swift')]
assert len(compiled_inputs)==24
assert set(Path(x).name for x in compiled_inputs)==set([Path(x).name for x in c['sources']]+['OriginalITorahStorageLock.swift','CurrentOtzariaProducerHost.swift'])
assert '-D' in c['argv'] and 'DEBUG' in c['argv'] and '-strict-concurrency=complete' in c['argv']
libraries=[]
for role in ['nativeLibrary','cryptoLibrary','compiler','binary']:
    libraries.append({'role':role,**matched_file(c[role])})
for role in ['nativeReceipt','cryptoReceipt']:matched_file(c[role])
for item in c['cryptoModuleMaps']+c['cryptoModules']:matched_file(item)
crypto=read(c['cryptoReceipt']['path'])
assert crypto['exit']==0
assert {x['identity']:x['state']['revision'] for x in crypto['pins']}=={
'swift-crypto':'1b6b2e274e85105bfa155183145a1dcfd63331f1',
'swift-asn1':'917b472dbe53ba699cbb0495f9a95a084bc6364d'}
nb=read(NATIVE/'BUILD-02.json');oldnb=read(NATIVE/'BUILD.json');si=read(NATIVE/'SOURCE_INPUTS.json')
assert nb['exit']==0 and nb['stopReason'] is None
assert oldnb['exit_code']==-15 and oldnb['stop_reason']=='bounded compiler deadline'
assert nb['previousReceiptSHA256']==file_sha(NATIVE/'BUILD.json')
assert nb['sourceInputSHA256']==oldnb['source_input_sha256']==file_sha(NATIVE/'SOURCE_INPUTS.json')
assert '--locked' in nb['argv'] and '--no-default-features' in nb['argv']
assert si['upstream_sha']=='d5d59d1269bdf87fb0a6901cf31941726a0c699b' and len(si['inputs'])==11
rust_joins=[]
for item in si['inputs']:
    z=show(si['maktabah_ref'],item['path'])
    assert len(z)==item['bytes'] and sha(z)==item['sha256']
    assert z==show(REF,item['path'])==show(ROOT_REF,item['path'])
    rust_joins.append(item)
lock=show(REF,'Vendor/OtzariaSearchEngine/ios_bridge/Cargo.lock').decode()
toml=show(REF,'Vendor/OtzariaSearchEngine/ios_bridge/Cargo.toml').decode()
assert 'search_engine = { path = "../Checkout/otzaria_search_engine/rust"' in toml
assert 'name = "search_engine"' in lock
checkout=BASE/'search-actions/Vendor/OtzariaSearchEngine/Checkout/otzaria_search_engine'
cg=['git','-c','gc.auto=0','-c','maintenance.auto=false']
assert not checkout.is_symlink()
checkout_head=subprocess.check_output(cg+['rev-parse','HEAD'],cwd=checkout,text=True).strip()
checkout_status=subprocess.check_output(cg+['status','--porcelain=v1','--untracked-files=all'],cwd=checkout,text=True)
assert checkout_head==si['upstream_sha'] and checkout_status==''
tree=subprocess.check_output(cg+['ls-tree','-rz','HEAD','--','rust'],cwd=checkout)
checkout_inputs=[]
for row in tree.split(b'\0'):
    if not row:continue
    sm,path=row.split(b'\t',1);mode,kind,blob=sm.decode().split();path=path.decode()
    assert kind=='blob' and mode in ['100644','100755']
    f=checkout/path;b=f.read_bytes()
    actual_blob=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
    assert actual_blob==blob and not f.is_symlink()
    s=f.stat()
    checkout_inputs.append({'path':path,'bytes':len(b),'sha256':sha(b),'git_blob':blob,'ctime_ns':s.st_ctime_ns})
assert len(checkout_inputs)==61
successful_native_started=int(datetime.datetime.fromisoformat(nb['started']).timestamp()*1e9)
assert max(x['ctime_ns'] for x in checkout_inputs)<successful_native_started
index=Path(r['indexPath']);inventory=[]
for item in r['files']:
    p=Path(item['path'])
    assert p.relative_to(index).as_posix()==item['relativePath'] and p.is_file()
    assert p.stat().st_size==item['bytes']
    verified=item['bytes']<1024*1024
    if verified:assert file_sha(p)==item['sha256']
    inventory.append({**item,'independent_hash_verified':verified,
                      'digest_scope':'independent small-file readback' if verified else 'original producer supervisor hash; QA verified presence and size only'})
assert len(inventory)==14 and len({x['relativePath'] for x in inventory})==14
metadata=read(index/'meta.json');checkpoint=read(index/'otzaria_search_checkpoint.json')
saved_identity=read(index/'otzaria_search_identity.json')
native_meta=read(index/'otzaria_index_meta.json')
metrics=read(index/'otzaria_lexical_build_metrics.json')
assert len(metadata['segments'])==1
assert metadata['segments'][0]['max_doc']==8002738 and metadata['segments'][0]['deletes'] is None
assert native_meta['schema_version']==4 and native_meta['tantivy_version']=='0.26.1'
assert checkpoint['identity']==saved_identity
assert checkpoint['committedBooks']==checkpoint['totalBooks']==8300
assert checkpoint['lastCatalogueOrdinal']==8299 and checkpoint['committedDocuments']==8002738
assert checkpoint['quarantinedBooks']==[] and checkpoint['batchSequence']==734
assert saved_identity['upstreamCommit']==si['upstream_sha'] and saved_identity['indexSchemaVersion']==4
for path,h in saved_identity['resourceHashes'].items():assert sha(show(REF,path))==h
db=Path(r['source']['database_path'])
assert r['databaseBefore']==r['databaseAfter']==identity(db)
assert r['source']['database_bytes']==db.stat().st_size==4623663104
assert r['source']['database_sha256']=='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9'
assert saved_identity['database']['databasePath']==str(db)
assert saved_identity['database']['fileSize']==db.stat().st_size
assert abs(saved_identity['database']['modificationTime']-db.stat().st_mtime_ns/1e9)<0.000001
accept=read(r['acceptanceReceipt']['path']);matched_file(r['acceptanceReceipt']);assert accept==r['acceptance']
assert accept['passed'] and accept['expectedBooks']==accept['plannedBooks']==accept['indexedSourcePaths']==8300
assert accept['indexedDocuments']==accept['reopenedDocuments']==8002738 and accept['quarantinedBooks']==0 and accept['searchChecks']==4
runtime_stderr=NATIVE/'producer-run-01/stderr.log';log=runtime_stderr.read_text()
added=[int(v) for v in re.findall(r"add_text_book '.*': (\d+) docs,",log)]
assert len(added)==8300 and sum(added)==8002738,(len(added),sum(added))
stdout=(NATIVE/'producer-run-01/stdout.log').read_text()
assert 'PASS_ORIGINAL_FULL_V42_LEXICAL_PRODUCER index='+str(index) in stdout
compile_diags=(compile_dir/'compile.stderr').read_text()
assert len(re.findall(r'^.+:\d+:\d+: warning:',compile_diags,re.M))==2
build_info=read(NATIVE/'producer-output/native-build-info.json')
supervisor=(NATIVE/'run-full-producer.py').read_bytes()
assert b"env.pop('OTZARIA_CORPUS_ACCEPTANCE_EXPECTED_BOOKS',None)" in supervisor
assert b"env.pop('OTZARIA_PREBUILT_ACCEPTANCE_MANIFEST',None)" in supervisor
assert b"env['OTZARIA_DATA_PROFILE']='production'" in supervisor
report={'schema':1,'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
'reviewer':'independent QA /root/performance_native_qa',
'status':'PASS_RETAINED_FULL_V42_LEXICAL_PRODUCER_WITH_DECLARED_CHECKOUT_CUSTODY_LIMIT',
'executed_source':REF,'additional_frozen_root_source_join':ROOT_REF,'producer_receipt':meta(result_path),
'original_terminal_job':job,'source_joins':source_joins,
'whole_product_files':21,'explicit_unused_boundary_files':1,'complete_original_lock_projection':lp,
'host_and_driver':{k:c[k] for k in ['hostFixture','driver']},
'native_bridge_inputs':rust_joins,'actual_libraries_compiler_binary':libraries,
'local_engine_checkout':{'head':checkout_head,'status':checkout_status,'inputs':checkout_inputs,'current_files_equal_git_blobs':True,'all_ctimes_before_successful_native_build_continuation':True,'scope':'Independent current readback and ctime continuity observation. Original SOURCE_INPUTS declares d5, but a separate pre-build HEAD/dirty/hash command receipt was not retained; no earlier hash observation is invented.'},
'crypto':{'original_receipt':meta(c['cryptoReceipt']['path']),'pins':crypto['pins'],
          'module_maps_verified':len(c['cryptoModuleMaps']),'swift_modules_verified':len(c['cryptoModules'])},
'original_setup_failures':[
 {'receipt':meta(NATIVE/'BUILD.json'),'status':oldnb['stop_reason'],'exit':oldnb['exit_code'],'scope':'Initial bounded original Rust compilation; source-bound continuation retained; not a failed product execution.'},
 {'receipt':meta(NATIVE/'producer-compile-01/COMPILE.json'),'stderr':meta(NATIVE/'producer-compile-01/compile.stderr'),'status':"Missing actual Crypto module exposure; unchanged original product inputs; no producer run."}],
'completed_native_build':meta(NATIVE/'BUILD-02.json'),
'completed_swift_compile':meta(compile_dir/'COMPILE.json'),
'compiler_diagnostics':{'stderr':meta(compile_dir/'compile.stderr'),'warnings':2,'scope':'Original Linux debug tracing unreachable branch and unused manager local; retained, not reported as zero diagnostics.'},
'original_acceptance':accept,'original_acceptance_receipt':meta(r['acceptanceReceipt']['path']),
'original_runtime_logs':{'stdout':meta(NATIVE/'producer-run-01/stdout.log'),'stderr':meta(runtime_stderr),
                         'add_text_book_records':len(added),'sum_recorded_documents':sum(added)},
'closed_index':{'path':str(index),'files':inventory,'bytes':sum(x['bytes'] for x in inventory),
                'segments':metadata['segments'],'native_metadata':native_meta,'checkpoint':checkpoint,
                'build_metrics':metrics,'actual_native_build_info':build_info,
                'scope':'Small metadata and control hashes independently verified. Six large segment hashes remain original producer observations; no duplicate full index rehash.'},
'database':{'acquisition_sha256':r['source']['database_sha256'],'original_and_current_identity':identity(db),
            'original_supervisor_rehashed_database':r['fullDatabaseHashRepeatedBySupervisor'],'qa_full_database_rehash':False},
'supervisor':{'bytes':len(supervisor),'sha256':sha(supervisor),'source_observation':'Retained actual supervisor text, no rerun.'},
'new_compiles':0,'new_producers':0,'new_engine_queries':0,'new_suite_runs':0,
'limits':[
 'The exact original DEBUG corpus gate executed 4 bounded filtered queries after reopen, not broad search pagination, stable occurrence IDs, Unicode, semantic or UI acceptance.',
 'Original lexical native engine was built with no default features; semantic runtime was disabled. No Apple or semantic-runtime gate credit.',
 'Host supplies isolated storage roots, fixed external database selection, cache invalidation, logging and unavailable Darwin APIs. Original ITorahStorageLock uses its Linux thread-only branch; no cross-process Apple lock or live app lifecycle claim.',
 '21 complete production Swift files plus one explicit unused HQ boundary, one complete original lock declaration and the explicit host were compiled. Files are not summarized as 22 whole production inputs.',
 'The exact actual source tuple is preserved; any later product change requires its own source join and affected qualification.',
 'No fresh runtime performance SLA, long soak, physical device, actual installation/package admission or complete app acceptance is inferred.',
 'Original raw packet and index remain at their owner locators; this review does not claim a new encrypted archival roundtrip.'],
'review_script':meta(Path(__file__))}
dest=OUT/'OTZARIA-V42-PRODUCER-INDEPENDENT-REVIEW.json';assert not dest.exists()
dest.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':report['status'],'report':meta(dest),'all_product_inputs_equal_root':all(x['equals_frozen_root_source'] for x in source_joins),
'index_bytes':report['closed_index']['bytes'],'actual_book_log_records':len(added),'actual_document_sum':sum(added),
'new_runtime_executions':0}))
