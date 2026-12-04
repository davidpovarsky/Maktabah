#!/usr/bin/env python3
"""Static source/receipt qualification only; never invokes a native test."""
import argparse, ast, hashlib, json, os, pathlib, pwd, subprocess, tarfile, time

def sha(b): return hashlib.sha256(b).hexdigest()
def blob(b): return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def read(p): return json.loads(p.read_text())

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--repo',type=pathlib.Path,required=True)
parser.add_argument('--evidence',type=pathlib.Path,required=True)
parser.add_argument('--base',default='d7f79404e0294968d2ffaff3143177ca6c9562b0')
args=parser.parse_args();wt=args.repo;ev=args.evidence;raw=ev/'darwin-receipts'
product='Source/Features/Annotations/iOS/AnnotationListView.swift'
runner_path='Tests/HQ/annotations/AnnotationListDeleteErrorControls.py'
runner=(wt/runner_path).read_bytes()
assert sha(runner)=='bcdb836338e31fe94319f49120a6c6223c46a25915a25c2060e73b936f8b65fa'
constants={}
for n in ast.parse(runner).body:
    if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name):
        if n.targets[0].id in ['LIST','VM','SHEET','STORE','EXTRACTOR','MODELS','EXPECTED','BOUNDARIES','ORIGINAL','DRIVER']:
            constants[n.targets[0].id]=ast.literal_eval(n.value)
assert constants['LIST']==product and len(constants['EXPECTED'])==49
index=read(raw/'RAW-INDEX.json');assert len(index['files'])==68
rawhash={}
for r in index['files']:
    b=(raw/r['path']).read_bytes()
    assert len(b)==r['bytes'] and sha(b)==r['sha256'],r['path']
    assert r['path'] not in rawhash;rawhash[r['path']]=sha(b)
with tarfile.open(ev/'NATIVE-RAW.tar.gz','r:gz') as archive:
    members=[m for m in archive.getmembers() if m.isfile()]
    assert len(members)==69
    archivehash={}
    for m in members:
        name=m.name.removeprefix('./');assert name not in archivehash
        archivehash[name]=sha(archive.extractfile(m).read())
    assert archivehash=={**rawhash,'RAW-INDEX.json':sha((raw/'RAW-INDEX.json').read_bytes())}

uid=wt.stat().st_uid;owner=pwd.getpwuid(uid).pw_name
git_prefix=(['runuser','-u',owner,'--'] if os.geteuid()!=uid else [])+['git','-C',str(wt)]
def git(*command):
    return subprocess.run(git_prefix+list(command),capture_output=True,check=True,
        env={**os.environ,'GIT_OPTIONAL_LOCKS':'0','GIT_NO_LAZY_FETCH':'1'}).stdout
baseline_manifest=read(raw/'baseline01/MANIFEST.json')
paths=[r['path'] for r in baseline_manifest['inputs'] if r['path']!=runner_path]
tree={}
for row in git('ls-tree','-r','-z',args.base,'--',*paths).split(b'\0'):
    if row:
        meta,name=row.split(b'\t',1);tree[name.decode()]=meta.split()[2].decode()
assert len(tree)==7
phases={};manifests={};sources={};cases_by_phase={};toolchains={};commands={}
for phase in ['baseline01','candidate01']:
    d=raw/phase;manifest=read(d/'MANIFEST.json');result=read(d/'RESULT.json');cases=read(d/'CASES.json')
    manifests[phase]=manifest;cases_by_phase[phase]=cases
    source={r['path']:(d/r['snapshot']).read_bytes() for r in manifest['inputs']}
    sources[phase]=source;assert len(source)==8 and source[runner_path]==runner
    bindings=[]
    for r in manifest['inputs']:
        b=source[r['path']]
        assert len(b)==r['bytes'] and sha(b)==r['sha256'] and blob(b)==r['git_blob']
        if r['path']!=runner_path and (phase=='baseline01' or r['path']!=product):
            assert tree[r['path']]==blob(b),(phase,r['path'])
        if phase=='candidate01':assert (wt/r['path']).read_bytes()==b
        bindings.append({'path':r['path'],'bytes':len(b),'sha256':sha(b),'git_blob':blob(b),'role':r['role']})
    # Compile only the original pure extraction function's AST. The old suite,
    # this runner's main, and all native/Store code are never executed here.
    helper_ast=ast.parse(source[constants['EXTRACTOR']])
    fn=[n for n in helper_ast.body if isinstance(n,ast.FunctionDef) and n.name=='function']
    assert len(fn)==1
    helper={};exec(compile(ast.Module(body=fn,type_ignores=[]),'<original-extractor-only>','exec'),helper)
    extracts={}
    for r in manifest['extractions']:
        text=source[r['source']].decode();assert text.count(r['marker'])==1
        v=helper['function'](text,r['marker']).encode()
        assert v==(d/r['snapshot']).read_bytes() and sha(v)==r['sha256'] and len(v)==r['bytes']
        extracts[r['name']]=v.decode()
    assert len(extracts)==4
    declaration=manifest['callback_declaration']
    assert declaration['text']=='    let onDelete: (Int64) throws -> Void'
    assert source[declaration['source']].decode().splitlines().count(declaration['text'])==1
    assert sha(declaration['text'].encode())==declaration['sha256']
    expected_generated={
      'Boundaries.swift':constants['BOUNDARIES'].replace('    // __ORIGINAL_ON_DELETE_DECLARATION__',declaration['text']),
      'OriginalMembers.swift':constants['ORIGINAL'].replace('// __ORIGINAL_VM_DELETE__',extracts['vm_delete'])
        .replace('__ORIGINAL_LIST_CLOSURE__',extracts['list_on_delete'][extracts['list_on_delete'].index('{'):])
        .replace('// __ORIGINAL_SHEET_DELETE__',extracts['sheet_delete'])
        .replace('// __ORIGINAL_ALERT_OK_BODY__',extracts['sheet_alert_ok'][extracts['sheet_alert_ok'].index('{')+1:-1]),
      'Driver.swift':constants['DRIVER'].replace('__EXPECTED_NAMES__',json.dumps(constants['EXPECTED']))}
    assert len(manifest['generated'])==3
    for r in manifest['generated']:
        b=(d/r['path']).read_bytes()
        assert b==expected_generated[r['path']].encode() and sha(b)==r['sha256'] and len(b)==r['bytes']
    assert [x['name'] for x in cases['checks']]==constants['EXPECTED']==manifest['expected_product_names']
    assert len(set(x['name'] for x in cases['checks']))==49
    assert [x['name'] for x in cases['qualification']]==['main_actor_on_main_thread','configured_memory_ports_only']
    assert all(type(x['passed']) is bool for x in cases['checks']+cases['qualification'])
    assert all(x['passed'] is (x['actual']==x['expected']) for x in cases['checks'])
    count=sum(x['passed'] for x in cases['checks']);failed=49-count
    assert (cases['passed'],cases['failed'])==(count,failed)==(result['product_passed'],result['product_failed'])
    assert sum(x['passed'] for x in cases['qualification'])==2 and not cases['setup_errors'] and not result['setup_errors']
    assert result['qualification_passed']==2 and result['qualification_failed']==0
    assert result['compile_exit']==0 and result['run_exit']==result['wrapper_exit']==(1 if failed else 0)
    assert result['behavior_qualified'] and result['source_unchanged_during_run'] and not result['prepare_only']
    assert result['case_sha256']==sha((d/'CASES.json').read_bytes())
    assert (d/'compile.stderr').read_bytes()==b'' and (d/'runtime.stderr').read_bytes()==b''
    command=result['compile_command'];commands[phase]=command
    actual_inputs=[s for s in command if s.endswith('.swift')]
    assert actual_inputs==manifest['compiler_inputs'] and len(actual_inputs)==5
    assert [pathlib.Path(s).name for s in actual_inputs]==[pathlib.Path(s).name for s in constants['MODELS']]+list(expected_generated)
    assert '-sdk' not in command and '-warnings-as-errors' in command and '-strict-concurrency=complete' in command
    wrapper=read(raw/(phase+'-WRAPPER.json'));after=read(raw/(phase+'-AFTER.json'))
    assert wrapper['status']=='TERMINAL' and wrapper['owned_group_remaining']==[]
    assert wrapper['exit_code']==result['wrapper_exit'] and wrapper['result_sha256']==sha((d/'RESULT.json').read_bytes())
    assert wrapper['runner_sha256']==sha(runner)
    toolchain=read(raw/(phase+'-TOOLCHAIN.json'));toolchains[phase]=toolchain
    assert command[0]==toolchain['swiftc_invocation']
    assert all(toolchain[k]['exit']==0 for k in ['swiftc_version','sdk_path','sdk_version','developer_path'])
    assert toolchain['swiftc_version']['stdout']==result['compiler_version']
    assert after['host']==result['uname'][1]
    phases[phase]={'passed':count,'failed':failed,'setup_passed':2,'setup_failed':0,'compile_exit':0,
        'runtime_exit':result['run_exit'],'wrapper_exit':wrapper['exit_code'],'host':after['host'],'owned_group_remaining':[],
        'result_sha256':sha((d/'RESULT.json').read_bytes()),'manifest_sha256':sha((d/'MANIFEST.json').read_bytes()),
        'cases_sha256':sha((d/'CASES.json').read_bytes()),'wrapper_sha256':sha((raw/(phase+'-WRAPPER.json')).read_bytes()),
        'toolchain_sha256':sha((raw/(phase+'-TOOLCHAIN.json')).read_bytes()),'compile_seconds':result['compile_seconds'],
        'runtime_seconds':result['run_seconds'],'inputs':bindings}

before=sources['baseline01'];after=sources['candidate01']
assert [p for p in before if before[p]!=after[p]]==[product]
old=b'onDelete: { id in\n'+b' '*20+b'viewModel.deleteAnnotation(id: id)\n'+b' '*20+b'UINotificationFeedbackGenerator().notificationOccurred(.warning)'
new=old.replace(b'viewModel.deleteAnnotation(id: id)',b'try AnnotationStore.shared.deleteAnnotation(id: id)')
assert before[product].count(old)==after[product].count(new)==1 and after[product].replace(new,old)==before[product]
assert phases['baseline01']['passed']==28 and phases['baseline01']['failed']==21
assert phases['candidate01']['passed']==49 and phases['candidate01']['failed']==0
rows0=cases_by_phase['baseline01']['checks'];rows1=cases_by_phase['candidate01']['checks']
assert [(x['name'],x['expected']) for x in rows0]==[(x['name'],x['expected']) for x in rows1]
failed_names=[x['name'] for x in rows0 if not x['passed']]
changed_names=[x['name'] for x,y in zip(rows0,rows1) if x['actual']!=y['actual']]
assert changed_names==failed_names and len(changed_names)==21
tool0={k:v for k,v in toolchains['baseline01'].items() if k!='at'}
tool1={k:v for k,v in toolchains['candidate01'].items() if k!='at'}
assert tool0==tool1 and phases['baseline01']['host']==phases['candidate01']['host']
normalized=lambda p:[s.replace('/'+p+'/', '/<PHASE>/') for s in commands[p]]
assert normalized('baseline01')==normalized('candidate01')
assert [x['path'] for x,y in zip(manifests['baseline01']['generated'],manifests['candidate01']['generated']) if x['sha256']!=y['sha256']]==['OriginalMembers.swift']
report={'created_at':time.time(),'base':args.base,'product_path':product,'product_before_sha256':sha(before[product]),
 'product_after_sha256':sha(after[product]),'runner_sha256':sha(runner),'exact_whole_file_one_call_inverse':True,
 'qualified_pair':phases,'identical_product_checks':49,'separate_setup_checks':2,'all_changed_actuals_are_baseline_failures':failed_names,
 'same_toolchain_and_compile_environment':tool0,'normalized_compile_command':normalized('baseline01'),
 'raw_files_rehashed':68,'archive_members_rehashed':69,'raw_archive_sha256':sha((ev/'NATIVE-RAW.tar.gz').read_bytes()),
 'raw_index_sha256':sha((raw/'RAW-INDEX.json').read_bytes()),'source_snapshots_bound':16,'original_git_sources_per_phase':7,
 'unchanged_input_files':7,'exact_original_members_reconstructed':8,'callback_declarations_bound':2,'generated_shells_reconstructed':6,
 'whole_original_models_compiled_each':2,'actual_compile_inputs_each':5,'old_pr60_suite_rerun':False,
 'claim':'Original saved-editor callback propagates Store refusal to the unchanged Sheet catch; feedback and dismissal happen only after success, with draft and retry behavior preserved.',
 'boundaries':['Store is an explicit configured in-memory throwing endpoint; original Store is source-contract reference only.',
 'Exact List closure, original VM swallowing method, original Sheet delete action and alert-OK body are executed in declared actor/class shells.',
 'Native invalidation, mutable draft state, feedback and dismiss are recording ports; no mounted SwiftUI/UIKit, live editor/observer, real haptic or dismissal claim.',
 'No repository/SQLite/CloudKit/cache/event/store execution, App/SDK build, full device/native acceptance or import execution.',
 'Actual same-host compiler/SHA/resolved path, SDKROOT, Xcode/SDK version and relevant environment captured; frozen runner has no explicit -sdk.',
 'OS frameworks themselves are not independently byte-hashed; same observed host/toolchain/environment qualifies only this component.',
 'The original optimistic list swipe/context actions, VM, Store and Sheet source remain unchanged.'],
 'retained_preparation_notes':['Pre-edit16-space context guard refused before any source write; exact20-space source was read and reverified before the allocated one-call edit.']}
out=ev/'PAIR-QUALIFICATION.json'
with out.open('x') as f:json.dump(report,f,ensure_ascii=False,indent=2);f.write('\n')
print(json.dumps({'path':str(out),'sha256':sha(out.read_bytes()),'product':'28/21 ->49/0','setup_each':'2/0','raw':68,'snapshots':16,'generated':6}))
