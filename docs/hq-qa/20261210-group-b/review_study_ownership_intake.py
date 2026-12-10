#!/usr/bin/env python3
"""Rejoin retained original Study controls without native execution."""
from pathlib import Path
from functools import lru_cache
import ast,datetime,hashlib,io,json,re,subprocess,tarfile,textwrap
BASE=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
WORK=BASE/'qa'
OUT=WORK/'docs/hq-qa/20261210-group-b'
FROZEN='7cd72fdfddbb31c7364bd157dc1f40a53c9f96b5'
CONTROL='Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift'
PREFS='Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift'
MODELS='Source/LibraryBackend/LibraryBackendModels.swift'
CONFIG=[
('options40','20261209-study-options-owner','ac6b1e2488fd0ebb927207b9c069aa8c228a2018','0be60e3c06d32f7ac1f23ca53d5e880b1e43452a','StudyOptionsOwnerControls.swift','study_options_owner_controls.py',40,200,24,16,39,'d12180486c0249c7bed5bc39248260a2dc3ea52edddf4eee4c62ff1ed9b63a99'),
('mode28','20261209-study-mode-owner','e05b7c847898982da2f52603acc99d4512628000','342f193c1a0d58ddd456dad9f42d4d369164fd9f','StudyModeOwnerControls.swift','study_mode_owner_controls.py',28,140,18,10,46,'75b5701edc04862fca4153992185d1f8aea7eb0045649aae14892dfdef4cb68a'),
('defaults23','20261209-study-remaining-defaults-owner','ee25234e8c2b5617a4af98e13a19f00ceb6224df','48ec587821fd933f1bff55ce5b93991ad807a7ef','StudyRemainingDefaultsOwnerControls.swift','study_remaining_defaults_owner_controls.py',23,128,15,8,232,'d29f6ec3f2882aa74fdb4b26907ecb5ddbc63809c78c223944c9a42dc184c2f3')]
def sha(z):return hashlib.sha256(z).hexdigest()
def meta(z):return {'bytes':len(z),'sha256':sha(z)}
def git(*args):return subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false',*args],cwd=WORK)
@lru_cache(maxsize=None)
def show(ref,path):return git('show',ref+':'+path)
class FrozenFile:
    def __init__(self,p):self.path=p
    def read_bytes(self):return show(FROZEN,self.path)
    def read_text(self):return self.read_bytes().decode()
class FrozenRoot:
    def __truediv__(self,p):return FrozenFile(p)
final=show(FROZEN,CONTROL)
assert sha(final)=='2438664fe87a6838162cef56e519ea5480461ac35151d4dde0850deb46c7b679'
assert final==show(CONFIG[-1][3],CONTROL)
components=[]
for ident,folder,oldref,product,fixture_name,runner_name,total,assertions,bp,bf,count,arcsha in CONFIG:
    prefix='docs/hq-integration/'+folder
    docs=git('ls-tree','-r','--name-only',oldref,'--',prefix).decode().splitlines()
    for p in docs:assert show(FROZEN,p)==show(oldref,p)
    arc=show(FROZEN,prefix+'/RAW-CONTROLS.tar.gz');assert sha(arc)==arcsha
    manifest=show(FROZEN,prefix+'/RAW-MANIFEST.json');mm=json.loads(manifest)['members']
    expected={x['path']:x for x in mm} if isinstance(mm,list) else mm
    raw={};modes={}
    with tarfile.open(fileobj=io.BytesIO(arc)) as tf:
        members=[m for m in tf.getmembers() if m.isfile()]
        assert len(members)==len(expected)==count
        assert {m.name for m in members}==set(expected)
        for m in members:
            z=tf.extractfile(m).read();v=expected[m.name]
            assert len(z)==v['bytes'] and sha(z)==v['sha256'],m.name
            raw[m.name]=z;modes[m.name]=oct(m.mode)
    fixture_path='Tests/HQ/study-layout/'+fixture_name
    runner_path='Tests/HQ/study-layout/'+runner_name
    fixture=show(FROZEN,fixture_path);runner=show(FROZEN,runner_path)
    assert fixture==show(product,fixture_path) and runner==show(product,runner_path)
    outcomes=[]
    for run,doc in [('baseline01','BASELINE-RESULT.json'),('candidate01','CANDIDATE-RESULT.json')]:
        rr=show(FROZEN,prefix+'/'+doc);assert rr==raw[run+'/RESULT.json']
        r=json.loads(rr);source=json.loads(raw[run+'/SOURCE.json'])
        for k,v in source.items():assert r['source'][k]==v
        assert r['total']==total and r['assertions']==assertions and len(r['cases'])==total
        assert r['compile_returncode']==0
        assert sum(c['status']=='PASS' for c in r['cases'])==r['passed']
        assert sum(c['status']=='FAIL' for c in r['cases'])==r['failed']
        assert sum(c['assertions'] for c in r['cases'])==assertions
        assert (r['passed'],r['failed'])==((bp,bf) if run=='baseline01' else (total,0))
        assert source['fixture_sha256']==sha(fixture) and source['runner_sha256']==sha(runner)
        for p,v in source['sources'].items():
            n=run+'/inputs/'+Path(p).name if ident=='defaults23' else run+'/original-source/'+p
            assert meta(raw[n])==v
            if run=='candidate01':assert raw[n]==show(product,p)
        inputprefix=run+'/inputs/' if ident=='defaults23' else 'test-inputs/'
        assert raw[inputprefix+fixture_name]==fixture and raw[inputprefix+runner_name]==runner
        if ident=='defaults23':
            assert r['cold_restart']==r['native_app']==r['swiftui_rendering']=='NOT_RUN'
            generated={n:raw[run+'/'+n] for n in source['generated_sha256']}
            for n,z in generated.items():assert sha(z)==source['generated_sha256'][n]
            for c in r['cases']:
                observed=json.loads(raw[run+'/'+c['case']+'.stdout.log'])
                for k,v in observed.items():assert c[k]==v
                assert c['returncode']==(0 if c['status']=='PASS' else 1)
            binary_name='StudyRemainingDefaultsOwnerChecks'
        else:
            assert r['native_framework']=='SwiftUI.Binding'
            assert r['rendered_options']=='NOT_RUN' and r['full_application_acceptance'] is False
            observed=json.loads(raw[run+'/runtime.stdout.log'])
            for k,v in observed.items():assert r[k]==v
            assert r['runtime_returncode']==(0 if run=='candidate01' else 1)
            generated={n:raw[run+'/'+n] for n in source['generated']}
            for n,z in generated.items():assert meta(z)==source['generated'][n]
            binary_name='StudyOptionsOwnerChecks' if ident=='options40' else 'StudyModeOwnerChecks'
            assert sha(raw[run+'/'+binary_name])==r['executable_sha256']
            assert raw[run+'/runtime.stderr.log']==b''
        assert raw[run+'/compile.stdout.log']==raw[run+'/compile.stderr.log']==b''
        outcomes.append({'run':run,'passed':r['passed'],'failed':r['failed'],'cases':total,'assertions':assertions,
          'receipt':meta(rr),'source_receipt':meta(raw[run+'/SOURCE.json']),
          'binary':meta(raw[run+'/'+binary_name]),'observed_binary_mode':modes[run+'/'+binary_name],
          'generated_inputs':{n:meta(z) for n,z in generated.items()},
          'case_names':[c['case'] for c in r['cases']],
          'compile_command':json.loads(raw[run+'/compile-command.json'])})
    # Only evaluate the exact already-read original pure string-projection block.
    # FrozenRoot returns immutable Git bytes. No main, compiler, output write or runtime runs.
    script=runner.decode()
    start=script.index('    sources = {p: read(p) for p in (CONTROL, PREFERENCES, MODELS)}')
    marker='    for name, text in generated.items():' if ident=='defaults23' else '    for name, raw in generated.items():'
    block=textwrap.dedent(script[start:script.index(marker,start)])
    ns={'CONTROL':CONTROL,'PREFERENCES':PREFS,'MODELS':MODELS,'FIXTURE':fixture_path,
        'read':lambda p:show(FROZEN,p),'root':FrozenRoot()}
    if ident=='defaults23':
        node=next(n for n in ast.parse(script).body if isinstance(n,ast.FunctionDef) and n.name=='callback')
        exec(compile(ast.Module(body=[node],type_ignores=[]),'original-callback-extractor','exec'),ns)
    exec(compile(block,'original-projection-only','exec'),ns)
    current={n:(z.encode() if isinstance(z,str) else z) for n,z in ns['generated'].items()}
    assert len(current)==3
    for n,z in current.items():assert z==raw['candidate01/'+n],(ident,n)
    if ident=='defaults23':
        assert ns['isolated'].replace(ns['isolated_shared'],ns['original_shared'])==show(FROZEN,PREFS).decode()
    components.append({'component':ident,'original_source':product,'original_evidence':oldref,
      'original_evidence_files_byte_equal':len(docs),'archive':meta(arc),'manifest':meta(manifest),
      'payload_files_verified':len(raw),'all_payload_hashes_and_sizes_match':True,
      'fixture':meta(fixture),'runner':meta(runner),'original_pair':outcomes,
      'current_generated_inputs':{n:{**meta(z),'exact_original_executed_candidate':True} for n,z in current.items()},
      'exact_original_projection_block':meta(block.encode()),'projection_only_no_native_execution':True,
      'original_setup_artifacts':[n for n in raw if 'setup' in n.lower() or 'orchestration' in n.lower()]})
before=show('32a3e325bcaff495c402454627fc2193b51509c6',CONTROL).decode()
after=final.decode();callback=ns['callback']
anchors=re.findall(r'Button\(text\("[^"]*", "[^"]*"\)\) \{',before)
preserved=[]
for anchor in anchors:
    old=callback(before,anchor);new=callback(after,anchor)
    if 'saveWork(' in old or 'saveCategory(' in old:
        assert old==new and 'guard' in old
        preserved.append({'anchor':anchor,'callback':meta(old.encode()),'verbatim_preserved':True})
assert len(preserved)==2
model=show(FROZEN,MODELS);prefs=show(FROZEN,PREFS)
assert sha(model)=='d2e5aef2cc193706a70512b0bd5dcb046ea5b33bee62f3ff54b3e702773ee0e5'
assert sha(prefs)=='fda7814f5743128c0cbe8efe803f7398272b0e489f96378ae2a13987982ff894'
report={'schema':1,'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
'reviewer':'independent QA /root/performance_native_qa','status':'PASS_EXACT_ORIGINAL_INTAKE_AND_SEPARATE_COMPONENT_INPUT_EQUIVALENCE',
'frozen_intake':FROZEN,'final_controls':meta(final),'models':meta(model),'preferences':meta(prefs),
'components':components,'total_raw_payload_files_verified':sum(x['payload_files_verified'] for x in components),
'preserved_prior_book_category_callbacks':preserved,'final_file_equals_original48ec':True,
'combined_91_case_suite_executed':False,'new_native_runs':0,'new_mac_jobs':0,'new_original_5500_runs':0,
'limits':['Options40 and Mode28 executed actual original Apple SwiftUI.Binding with explicit Reader publication/availability/setter receivers. The whole options view was not rendered.',
'Defaults23 executed original Foundation store and exact callbacks with one reversible shared-UserDefaults constructor seam into fresh case-owned suites. Reader publication, category and status presentation are explicit boundaries. Cold restart was not run.',
'Current compiler input reconstruction evaluates only the exact original projection block with an immutable byte reader. No original main, compiler, fixture binary or native test was executed.',
'40,28 and23 remain separate retained observations. Exact current compiler-input equivalence does not create a combined91-case application run.',
'The earlier book/category save callback guards remain exact. This review does not claim a new or requalified15-case runtime.',
'Actual iPad/iPhone rendering, multiwindow, persistence lifecycle, cold restart, Dynamic Type, VoiceOver and original full Study acceptance remain pending.',
'Original raw packets, binaries and failures are preserved. No new encrypted archival roundtrip is claimed.'],
'review_script':meta(Path(__file__).read_bytes())}
dest=OUT/'STUDY-OWNERSHIP-INTAKE-INDEPENDENT-REVIEW.json';assert not dest.exists()
dest.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':report['status'],'report':str(dest),**meta(dest.read_bytes()),
'payload_files':report['total_raw_payload_files_verified'],'current_generated_inputs_exact':9,
'preserved_prior_callbacks':len(preserved),'new_native_runs':0}))
