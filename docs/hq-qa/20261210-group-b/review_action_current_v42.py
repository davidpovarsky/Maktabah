#!/usr/bin/env python3
"""Read-only audit of retained Action v42 executions; never builds or runs product code."""
from pathlib import Path
import datetime,difflib,hashlib,json,re,sqlite3,subprocess,tarfile
from functools import lru_cache
BASE=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
WORK=BASE/'search-actions-core'
OUT=BASE/'qa/docs/hq-qa/20261210-group-b'
FROZEN='08cbc8a8e31c04308b8497c384ca08d587b96a14'
CANDIDATE='7fa79ea96073556eece40e2cd9a588856cbeea23'
PRE='c47a4611b652967ad4bf706e7076e770daea32cb'
ORIGIN='28af486f73f3473daf5a5dfb399e495ab43993ad'
INTAKE='c76517fd317a11b5cba71c26300f7345b94e2201'
DOC=WORK/'docs/hq-actions/20261210-current-v42'
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):
    return subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false',*args],cwd=WORK)
@lru_cache(maxsize=None)
def show(ref,path):return git('show',ref+':'+path)
def sha1blob(b):return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def meta(b):return {'bytes':len(b),'sha256':sha(b)}
def write(p,j):p.write_text(json.dumps(j,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
def stamp(p):
    s=p.stat();return dict(device=s.st_dev,inode=s.st_ino,size=s.st_size,mtime_ns=s.st_mtime_ns,ctime_ns=s.st_ctime_ns)
def edits(a,b):
    aa=a.decode().splitlines(True);bb=b.decode().splitlines(True)
    return [{'removed':''.join(aa[i:j]),'added':''.join(bb[k:l])} for t,i,j,k,l in difflib.SequenceMatcher(None,aa,bb,autojunk=False).get_opcodes() if t!='equal']
assert git('rev-parse',FROZEN).decode().strip()==FROZEN
evraw=show(FROZEN,'docs/hq-actions/20261210-current-v42/EVIDENCE.json')
assert sha(evraw)=='4881aab8d7281d1b6c06bc7f16d9230d20722343d83b2da6c85854ddc5e2b2ed'
evidence=json.loads(evraw)
arc=DOC/'raw-evidence.tar.gz';manifest_raw=(DOC/'RAW-MANIFEST.json').read_bytes();manifest=json.loads(manifest_raw)
assert meta(arc.read_bytes())=={'bytes':11181137,'sha256':'23cba9b098aa9f598dd6caa82e3dd55c1ffe313c2374f617174c99e004395022'}
assert sha(manifest_raw)=='d759ff54b9fe7f010d6b6bb04aca39eec93864aff29bae8bd94bad223431ec78'
raw={}
with tarfile.open(arc) as tf:
    members=[m for m in tf.getmembers() if m.isfile()]
    assert len(members)==len(manifest['files'])==436
    expected={x['path']:x for x in manifest['files']}
    assert len(expected)==len(members) and {m.name for m in members}==set(expected)
    for m in members:
        b=tf.extractfile(m).read();x=expected[m.name]
        assert len(b)==x['bytes'] and sha(b)==x['sha256'] and oct(m.mode)==x['mode'],m.name
        raw[m.name]=b
assert sum(len(x) for x in raw.values())==45243346
def j(name):return json.loads(raw[name])
input_joins=[]
for run,ref in [('resolver-baseline-01',PRE),('resolver-baseline-02',PRE),('resolver-candidate-01',CANDIDATE)]:
    inp=j(run+'/INPUTS.json');res=j(run+'/RESULT.json')
    assert inp['source_head']==ref
    if run!='resolver-baseline-01':assert inp['head_only'] is True
    joined=[]
    for item in inp['source_inventory']:
        path=item['path'];original=show(ref,path)
        assert meta(original)=={'bytes':item['bytes'],'sha256':item['sha256']},(run,path)
        if path.startswith('Source/Otzaria/Actions/'):
            rel=run+'/OriginalActions/'+path.removeprefix('Source/Otzaria/Actions/')
        elif path.endswith('OtzariaGenericBackendAdapter.swift'):
            rel=run+'/OriginalOtzariaGenericBackendAdapter.swift'
        else:rel=run+'/Sources/CurrentCorpusSourceProof/'+Path(path).name
        assert raw[rel]==original,(run,rel)
        if 'projection' in item:
            projection=(item['prefix']+original.decode()[item['start_character']:item['end_character']]+item['suffix']).encode()
            assert raw[run+'/Sources/CurrentCorpusSourceProof/'+item['projection']]==projection
            assert sha(projection)==item['projection_sha256']
        if 'head_blob' in item:
            assert item['head_blob']==item['actual_blob']==sha1blob(original)
        joined.append({'path':path,**meta(original)})
    runner=raw[run+'/ACTUAL_RUNNER.py']
    fixture=raw[run+'/Sources/CurrentCorpusSourceProof/CurrentCorpusSourceProof.swift']
    assert sha(runner)==inp['runner_sha256'] and sha(fixture)==inp['fixture_sha256']
    assert res['database_unchanged'] is True and inp['database_identity_before']==res['database_identity_after']
    if run!='resolver-baseline-01':
        assert fixture==show(FROZEN,'Tests/HQ/action-current-v42/CurrentCorpusSourceProof.swift')
        assert res['build_exit']==0
        binary=raw[run+'/binaries/CurrentCorpusSourceProof']
        assert len(binary)==res['binary_bytes'] and sha(binary)==res['binary_sha256']
        assert sha(raw[run+'/CASES.json'])==res['cases_sha256']
        assert raw[run+'/stderr.log']==b''
    input_joins.append({'run':run,'source_ref':ref,'complete_inputs':len(joined),
                        'all_complete_source_bytes_equal_ref':True,'fixture':meta(fixture),
                        'runner':meta(runner),'inputs':meta(raw[run+'/INPUTS.json']),
                        'result':meta(raw[run+'/RESULT.json']),
                        'scope':'Complete Core package executes; app integration files are inventoried but not part of this Linux product target. Original numeric parser is a complete verbatim declaration; source/readiness are explicit fixture ports.'})

core=[]
base_inventory_bytes={}
candidate_inventory_bytes={}
for run,root,ref in [('core-baseline-01','OriginalActions',PRE),('core-candidate-01','Source/Otzaria/Actions',CANDIDATE)]:
    inp=j(run+'/INPUTS.json');res=j(run+'/RESULT.json')
    assert inp['source_head']==ref
    different=[]
    for item in inp['inventory']:
        b=raw[run+'/'+root+'/'+item['path']]
        assert meta(b)=={'bytes':item['bytes'],'sha256':item['sha256']}
        full='Source/Otzaria/Actions/'+item['path']
        if run=='core-candidate-01':
            assert b==show(ref,full)
            candidate_inventory_bytes[item['path']]=b
        else:
            base_inventory_bytes[item['path']]=b
            p=subprocess.run(['git','-c','gc.auto=0','-c','maintenance.auto=false','show',ref+':'+full],cwd=WORK,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
            if p.returncode or p.stdout!=b:
                assert b==show(FROZEN,full)
                different.append({'path':full,**meta(b),'equals_final_candidate':True})
    assert sha(raw[run+'/ACTUAL_RUNNER.py'])==inp['runner_sha256']
    log=raw[run+'/tests.log']
    cases=re.findall(r"Test Case '([^']+)' (passed|failed) \(",log.decode())
    assert len(cases)==52 and len({x[0] for x in cases})==52
    failed=[name for name,status in cases if status=='failed']
    assert len(failed)==(5 if run=='core-baseline-01' else 0)
    if run=='core-baseline-01':assert len(different)==8 and res['exit']==1
    else:
        assert res['exit']==0
        ext=inp['external_fixture']
        assert raw[run+'/'+ext['path']]==show(ref,ext['path'])
        assert sha(raw[run+'/'+ext['path']])==ext['sha256']
    core.append({'run':run,'recorded_head':ref,'complete_inventory_files':len(inp['inventory']),
                 'recorded_head_is_entire_actual_snapshot':not different,
                 'different_from_recorded_git_head':different,
                 'xctest_cases':len(cases),'passed':len(cases)-len(failed),'failed_cases':failed,
                 'observed_xctest_log':meta(log),'runner':meta(raw[run+'/ACTUAL_RUNNER.py']),
                 'receipt':meta(raw[run+'/RESULT.json']),
                 'fixture_setup_failure':'missing original external fixture due snapshot hierarchy' if failed else None,
                 'scope':'52 selected original Core XCTest cases; source ports. No current native manager/facade compile or installer execution.'})
assert set(base_inventory_bytes)==set(candidate_inventory_bytes)
core_changed=[p for p in base_inventory_bytes if base_inventory_bytes[p]!=candidate_inventory_bytes[p]]
assert core_changed==['Sources/OtzariaActionCore/Resolver/CatalogActionResolver.swift'],core_changed
assert raw['resolver-baseline-02/ACTUAL_RUNNER.py']==raw['resolver-candidate-01/ACTUAL_RUNNER.py']
assert raw['resolver-baseline-02/Sources/CurrentCorpusSourceProof/CurrentCorpusSourceProof.swift']==raw['resolver-candidate-01/Sources/CurrentCorpusSourceProof/CurrentCorpusSourceProof.swift']
setup_fixture_diff=edits(raw['resolver-baseline-01/Sources/CurrentCorpusSourceProof/CurrentCorpusSourceProof.swift'],raw['resolver-baseline-02/Sources/CurrentCorpusSourceProof/CurrentCorpusSourceProof.swift'])
assert len(setup_fixture_diff)==1
assert "argument 'locator' must precede argument 'title'" in raw['resolver-baseline-01/build.log'].decode()
assert j('resolver-baseline-01/RESULT.json')['status']=='COMPILE_FAILED'
assert 'resolver-baseline-01/CASES.json' not in raw
runtime=[]
for run,p,f in [('resolver-baseline-02',8,2),('resolver-candidate-01',10,0)]:
    res=j(run+'/RESULT.json');cases=j(run+'/CASES.json')
    assert (res['passed'],res['failed'])==(p,f)==(cases['passed'],cases['failed'])
    assert len(cases['cases'])==10
    assert sum(x['passed'] for x in cases['cases'])==p
    runtime.append({'run':run,'passed':p,'failed':f,'cases':cases['cases'],
                    'cases_receipt':meta(raw[run+'/CASES.json']),'result':meta(raw[run+'/RESULT.json']),
                    'build_exit':res['build_exit'],'run_exit':res['run_exit'],
                    'binary':{'bytes':res['binary_bytes'],'sha256':res['binary_sha256']}})
source_changes=[]
prod=git('diff','--name-only',PRE,FROZEN,'--','Source').decode().splitlines()
prod=[p for p in prod if '/Tests/' not in p]
assert len(prod)==7
for path in prod:
    b=show(FROZEN,path);before=show(PRE,path)
    row={'path':path,'base':meta(before),'candidate':meta(b)}
    if not path.endswith('CatalogActionResolver.swift'):
        origin_edits=edits(show(ORIGIN+'^',path),show(ORIGIN,path))
        current_edits=edits(before,show(INTAKE,path))
        assert origin_edits==current_edits,path
        assert b==show(INTAKE,path),path
        row.update(original_cancel_change_blocks=len(origin_edits),original_cancel_change_blocks_exact=True,
                   whole_file_equals_original_cancel=b==show(ORIGIN,path))
    else:
        actual=edits(before,b)
        assert len(actual)==2
        assert 'let entireName = normalized == name' in b.decode()
        assert 'entireName ? entry.title : String(normalized.dropFirst(name.count + 1))' in b.decode()
        row.update(resolver_only_changed_blocks=len(actual),
                   behavior='Whole title/known alias forwards canonical source title to original TOC matching; exact existence validation, edition ambiguity and eight-edition budget remain original.')
    source_changes.append(row)
manager='Source/Sefaria/Downloads/SefariaPackageManager.swift'
m0=show(PRE,manager).decode();m1=show(FROZEN,manager).decode()
assert m0.count('withTaskCancellationHandler')==m1.count('withTaskCancellationHandler')==3
handlers=re.findall(r'withTaskCancellationHandler\s*\{.*?\}\s*onCancel:\s*\{.*?\}',m0,re.S)
assert len(handlers)==3 and all(h in m1 for h in handlers)
observer='Tests/HQ/sefaria-install-cancellation/ManagerObservation.swift'
observer_diff=edits(show(PRE,observer),show(FROZEN,observer))
assert len(observer_diff)==1
assert 'func hqActiveInstall() -> Task<Void, Error>? { activeInstall?.task }' in show(FROZEN,observer).decode()
# Independently validate retained catalog/TOC/existence observations against immutable data.
# This is a bounded SQL evidence observation, not a product or resolver execution.
dbpath=BASE/'datasets/v42-20261206004418/seforim-schema7.db'
before=stamp(dbpath)
sidecars_before=[str(dbpath)+s for s in ['-wal','-shm','-journal'] if Path(str(dbpath)+s).exists()]
db=sqlite3.connect(dbpath.as_uri()+'?mode=ro&immutable=1',uri=True)
db.execute('PRAGMA query_only=ON')
columns=[x[1] for x in db.execute('PRAGMA table_info(book)')]
assert 'filePath' not in columns
catalog=db.execute('SELECT id,title FROM book ORDER BY id').fetchall()
assert len(catalog)==8300
catalog_display=[['count',str(len(catalog))]]+[[str(i),t] for i,t in catalog if 'כלי יקר' in t]
tocsql='SELECT t.id,txt.text,l.id,l.lineIndex FROM tocEntry t JOIN tocText txt ON txt.id=t.textId JOIN line l ON l.id=t.lineId AND l.bookId=t.bookId WHERE t.bookId=? ORDER BY l.lineIndex,t.id'
toc=[[str(x) for x in row] for row in db.execute(tocsql,(3478,)).fetchall()]
assert toc[:2]==[['403309','כלי יקר על דברים','2302673','0'],['403310','פרק א','2302675','2']]
validsql='SELECT l.id,l.bookId,l.lineIndex,b.title FROM line l JOIN book b ON b.id=l.bookId WHERE l.bookId=? AND l.lineIndex=?'
valid={idx:[[str(x) for x in row] for row in db.execute(validsql,(3478,idx)).fetchall()] for idx in [0,2]}
validated=[]
for run in ['resolver-baseline-02','resolver-candidate-01']:
    obs=j(run+'/CASES.json')['sourceObservations']
    counts={'catalog':0,'toc':0,'existence':0}
    for o in obs:
        if o['name']=='complete_original_catalog_rows':
            assert o['rows']==catalog_display;counts['catalog']+=1
        elif o['name'].startswith('source_TOC_for_book:3478_'):
            assert o['rows']==toc;counts['toc']+=1
        elif o['name']=='exact_SQL_source_validation':
            assert o['rows'] in list(valid.values());counts['existence']+=1
        else:raise AssertionError(o['name'])
    validated.append({'run':run,'observation_count':len(obs),'exact_raw_observations_verified':counts})
db.close()
after=stamp(dbpath)
sidecars_after=[str(dbpath)+s for s in ['-wal','-shm','-journal'] if Path(str(dbpath)+s).exists()]
assert before==after and sidecars_before==sidecars_after==[]
tool_hashes={j(run+'/INPUTS.json')['compiler_sha256'] for run in ['resolver-baseline-02','resolver-candidate-01','core-baseline-01','core-candidate-01']}
assert tool_hashes=={'af1677fded5375ea13562c192426a847958228870ba4a26648d7f79086da835e'}
compiler=Path(j('resolver-candidate-01/INPUTS.json')['compiler'])
assert sha(compiler.read_bytes())==next(iter(tool_hashes))
result={
    'schema_version':1,'reviewed_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'reviewer':'independent QA /root/performance_native_qa',
    'frozen_source':FROZEN,'status':'PASS_WITH_EXPLICIT_COMPONENT_AND_SOURCE_SCOPE',
    'original_evidence':meta(evraw),
    'custody':{'raw_archive':meta(arc.read_bytes()),'manifest':meta(manifest_raw),'payload_files':len(raw),
               'all_payload_hash_size_mode_checks':True,'uncompressed_bytes':sum(map(len,raw.values())),
               'encrypted_remote_roundtrip':'NOT_OBSERVED_IN_THIS_ACTION_REVIEW'},
    'source_changes':source_changes,'resolver_execution_inputs':input_joins,
    'focused_core':core,'core_baseline_to_candidate_changed_source_files':core_changed,
    'core_baseline_binding_note':'core-baseline-01 is a retained working-tree snapshot: cancellation intake and four added resolver controls already present on Git base c47. Its eight changes all equal final candidate. It is not an unchanged c47 source claim. True unchanged source comparison is head-only resolver-baseline-02 vs head-only candidate.',
    'original_resolver_executions':runtime,
    'initial_fixture_compile_failure':{'result':meta(raw['resolver-baseline-01/RESULT.json']),
                                      'build_log':meta(raw['resolver-baseline-01/build.log']),
                                      'exact_fixture_correction':setup_fixture_diff,'no_product_execution':True},
    'manager_compatible_intake':{'all_six_original_change_blocks_exact':True,
                                  'all_three_current_child_cancellation_handlers_retained_verbatim':True,
                                  'current_native_installer_execution':'NOT_RUN',
                                  'scope':'Source-only compatible original intake plus Core port execution. Facade cancels captured original UUID-bound Task after original authorization; current full Darwin/app/scene wiring not executed.'},
    'prepared_readonly_manager_observer':{'path':observer,'source':meta(show(FROZEN,observer)),
                                          'change_blocks':observer_diff,'execution':'NOT_RUN'},
    'independent_sql_postvalidation':{'database':str(dbpath),'identity_before':before,'identity_after':after,
         'mutation_observed':False,'sidecars_before':sidecars_before,'sidecars_after':sidecars_after,
         'source_digest':'a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9',
         'digest_scope':'Original acquisition digest reused; no full database rehash.',
         'catalog_rows':len(catalog),'toc_rows':len(toc),'root_and_first_chapter':toc[:2],
         'retained_observation_joins':validated,'sqlite_query_count':5,
         'scope':'One read of original catalog, one original work TOC, two exact source locators, plus schema observation; no ActionCore/resolver replay.'},
    'toolchain':{'original_driver_path':str(compiler),'original_input_hash_and_current_readback':next(iter(tool_hashes)),
                 'version':j('resolver-candidate-01/INPUTS.json')['compiler_version'],
                 'no_new_compilation':True},
    'limits':['52 means the explicitly selected original Core XCTest cases, not the entire ActionCore test inventory.',
              'Fixture ports provide app readiness, fixed generation42, and read-only real SQLite catalog/TOC source transport. No complete live app backend lifecycle execution.',
              'Integration/facade files in source inventories are preserved inputs, not a claim that Linux Core package compiled the Apple app integration.',
              'No actual foreground Apple scene, package downloader/installer cancellation, physical device, native UI, full product acceptance, or PRO03 Hanlin/MCP exposure credit.',
              'No tests, engine queries, new builds, installer copies, or Quality Lab replays were performed by this review.'],
    'review_script':meta(Path(__file__).read_bytes())
}
dest=OUT/'ACTION-V42-INDEPENDENT-REVIEW.json'
assert not dest.exists(),'Preserve existing review; use an explicit successor'
write(dest,result)
print(json.dumps({'status':result['status'],'report':str(dest),**meta(dest.read_bytes()),
                  'archive_payloads_verified':len(raw),'true_resolver_pair':[[x['passed'],x['failed']] for x in runtime],
                  'selected_core_cases':[x['xctest_cases'] for x in core],
                  'current_manager_native_gate':'NOT_RUN'},ensure_ascii=False))
