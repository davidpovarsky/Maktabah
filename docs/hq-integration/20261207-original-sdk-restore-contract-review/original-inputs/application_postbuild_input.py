"""Resume only the unqualified native02 post-build boundary.

The compiler owner and its closed FAIL remain immutable. A separate local
continuation records the controller that actually performs export/consumer gates.
No compiler command or native-ABI acceptance is invented or replayed here.
"""
from datetime import datetime, timezone
import hashlib,json,os,platform,subprocess,sys,uuid
from pathlib import Path
from application_framework_profile import source_observation,sha256
from application_debug_cache import observe_control
from application_local_execution import current_identity,machine_identity
from release_contract import controller_observation
from application_framework_products import inventory
from pbx_source import require
SOURCE='f34d0ffecf613c1219ac5bab00ae2bde2ca03507'
COMPILE_CONTROL='9e26543d5fc567e84508e2897d367bffc1e4ff05'
ANCHOR=Path(__file__).with_name('native02-postbuild-inputs.json')
SCHEMA='otzaria.original-editor.application-postbuild-execution/1'
def read(p):return json.loads(Path(p).read_bytes())
def stamp():return datetime.now(timezone.utc).isoformat()
def write_new(p,value):
    p=Path(p);p.parent.mkdir(parents=True,exist_ok=True)
    with p.open('x') as stream:json.dump(value,stream,indent=2,sort_keys=True);stream.write('\n')
def validate_failed_build(execution,before,after,build):
    require(before==after,'Original closed source changed')
    require(execution.get('source_sha')==before.get('head_sha')==SOURCE
            and execution.get('execution_identity')==before.get('execution_identity'),
            'Original compiler/source owner differs')
    require(execution.get('status')=='FAIL'
            and execution.get('phase')=='ORIGINAL_FRAMEWORK_BUILD'
            and execution.get('error')=='Actual command failed: actual-target-public-symbol-graph'
            and execution.get('original_framework_build')=='PASS'
            and execution.get('external_consumer_build')=='NOT_RUN'
            and execution.get('verified_runtime_observations')==[]
            and execution.get('strict_dependency_resolution')=='PASS_EXACT_COMMITTED_LOCK_UNCHANGED'
            and execution.get('control_sha')==COMPILE_CONTROL
            and execution.get('finished_at'),'Different or unfinished post-build boundary')
    require(type(build.get('returncode')) is int and build['returncode']==0
            and build.get('timed_out') is False and build.get('timeout_seconds')==6000
            and build.get('started_at')<build.get('finished_at'),
            'Original compiler did not succeed under its original deadline')
def verify_files(anchor, *, relocated_derived=None):
    original_derived = Path(anchor['original_work']) / 'producer-derived' if relocated_derived is not None else None
    if relocated_derived is not None:
        relocated_derived = Path(relocated_derived)
        require(relocated_derived == original_derived.parent / 'producer-derived-preserved'
                and not os.path.lexists(original_derived)
                and relocated_derived.is_dir() and not relocated_derived.is_symlink()
                and relocated_derived.resolve() == relocated_derived,
                'Compiler graph relocation must be the exact original absent-path quarantine')

    for name,row in anchor['original_files'].items():
        p=Path(name)
        require(p.is_file() and not p.is_symlink()
                and p.stat().st_size==row['bytes'] and sha256(p)==row['sha256'],
                'Consumed original native02 evidence changed: '+name)
    for name,row in anchor['compiler_graph_inputs'].items():
        p=Path(name)
        if relocated_derived is not None:
            require(p.is_relative_to(original_derived), 'Compiler graph is outside the original derived root')
            p=relocated_derived/p.relative_to(original_derived)
        require(p.resolve() == p, 'Aliased compiler graph ancestry')
        s=p.stat()
        require(p.is_file() and not p.is_symlink()
                and s.st_size==row['bytes'] and s.st_mtime_ns==row['mtime_ns']
                and sha256(p)==row['sha256'],'Actual compiler-emitted graph/module changed')
def prepare_evidence_root(root,evidence,work,origin):
    """Admit a new physical E3 before entering any writer or cleanup finally."""
    root,evidence,work,origin=map(Path,(root,evidence,work,origin))
    build=root/'build'
    require(root.is_absolute() and root.is_dir() and root.resolve()==root
            and build.is_dir() and not build.is_symlink() and build.resolve()==build,
            'Post-build root must be the real owned physical source')
    require(all(p.is_absolute() and p.resolve()==p and p.parent==build for p in (evidence,work,origin))
            and evidence not in (work,origin)
            and work!=origin
            and not os.path.lexists(evidence)
            and origin.is_dir() and not origin.is_symlink()
            and work.is_dir() and not work.is_symlink(),
            'Post-build evidence must be fresh, physical, direct and disjoint')
    evidence.mkdir()
    return evidence
def admission(args):
    root,evidence,work=map(lambda p:Path(p).resolve(),(args.root,args.evidence,args.work))
    origin=Path(args.build_evidence).resolve()
    require(root.is_absolute() and evidence.is_relative_to(root/'build')
            and origin.is_relative_to(root/'build') and work.is_relative_to(root/'build')
            and evidence!=origin and not evidence.is_relative_to(work)
            and not work.is_relative_to(evidence) and not list(evidence.iterdir()),
            'Fresh post-build evidence and exact owned product work are required')
    anchor=read(ANCHOR);verify_files(anchor)
    require(anchor['source_sha']==SOURCE and anchor['original_evidence']==str(origin)
            and anchor['original_work']==str(work),'Post-build input paths differ')
    old,before,after,build=[read(origin/n) for n in
        ('execution.json','source-before.json','source-after.json','framework-build.command.json')]
    validate_failed_build(old,before,after,build)
    require(source_observation(root)==before,'Current exact source/lock/SDK differs from original compile')
    compiled=observe_control(args.compiled_control_root)
    require(compiled==old['execution_control']
            and compiled['controller']['sha']==COMPILE_CONTROL,
            'Original physical compiler controller differs')
    actual_control=controller_observation(args.control_root)
    require(actual_control['sha']!=COMPILE_CONTROL,'Post-build correction requires its own published controller')
    require(platform.system()=='Darwin' and platform.machine()=='arm64'
            and before['execution_identity']['local_execution']['host']==machine_identity(),
            'Post-build host differs from the genuine compiler owner')
    require(os.environ.get('DEVELOPER_DIR')=='/Applications/Xcode_27.2.app/Contents/Developer'
            and subprocess.check_output(['xcodebuild','-version'],text=True).strip()
                =='Xcode 27.2\nBuild version 27B52','Original actual toolchain changed')
    require(not any(os.environ.get(k) for k in ('GITHUB_SHA','GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT')),
            'Local continuation cannot borrow hosted identity')
    old_descriptor=origin/'local-execution.json'
    require(current_identity()==before['execution_identity']
            and sha256(old_descriptor)==before['execution_identity']['local_execution_sha256']
            and read(old_descriptor)==before['execution_identity']['local_execution'],
            'Original local compiler descriptor differs')
    derived=work/'producer-derived'
    require(derived.is_dir() and not derived.is_symlink()
            and not (work/'producer-derived-preserved').exists()
            and not (work/'external-consumer').exists()
            and not (work/'consumer-derived').exists(),
            'Original products unavailable or consumer continuation already started')
    original_distribution=work/'distribution'
    expected=read(origin/'framework-distribution.json')
    from application_postbuild_predecessor import verify_predecessor
    previous=verify_predecessor(root,work)
    retained_original=work/'distribution-native02-partial-preserved'
    require(retained_original.is_dir() and not retained_original.is_symlink()
            and retained_original.resolve(strict=True)==retained_original
            and inventory(retained_original)==expected['files'],
            'Original native02 pre-signing export changed before continuation')
    for name in ('local-execution.json','source-before.json','original-native-adoption.json'):
        raw=(origin/name).read_bytes()
        with (evidence/name).open('xb') as stream:stream.write(raw)
        require((evidence/name).read_bytes()==raw,'Original owner bytes changed in transport')
    value={'schema':SCHEMA,'execution_id':'local-'+str(uuid.uuid4()),
       'source_sha':SOURCE,'source_tree':before['execution_identity']['local_execution']['source_tree'],
       'compiled_owner':before['execution_identity'],
       'compiled_control':compiled,'controller':actual_control,
       'anchor_sha256':sha256(ANCHOR),'original_inputs':anchor,
       'root':str(root),'evidence_root':str(evidence),'work_root':str(work),
       'host':machine_identity(),'argv':list(sys.orig_argv),
       'started_at':stamp(),'acceptance':'PROVENANCE_ONLY_NOT_ACCEPTANCE',
       'new_framework_builds':0,'original_failed_execution_preserved':True,
       'predecessor':previous}
    write_new(evidence/'postbuild-execution.json',value)
    retained=work/'distribution-postbuild02-partial-preserved'
    require(not retained.exists(),'Prior unqualified export preservation already exists')
    original_distribution.rename(retained)
    require(inventory(retained)==previous['partial_export_files'] and not original_distribution.exists(),
            'Original failed signing export preservation changed bytes')
    write_new(evidence/'original-partial-export-preserved.json',{
       'original':str(original_distribution),'preserved_at':str(retained),
       'manifest_sha256':previous['partial_export_manifest_sha256'],
       'preserved_failure_execution_id':previous['execution_id'],
       'bytes_deleted':0,'qualification_transferred':False})
    return {'original':old,'before':before,'original_distribution':expected,'compiled_control':compiled,
            'postbuild_execution':value,'derived':derived}
def prepare_runtime(root,evidence,owner):
    """Fresh actual devices for this continuation, keeping the original build owner."""
    sys.path.insert(0,str(Path(root)/'Tools/PinkhaSimulatorGate'))
    from preflight import select_pairs
    directory=Path(evidence)/'preflight';directory.mkdir()
    observed=json.loads(subprocess.check_output(['xcrun','simctl','list','--json']))
    write_new(directory/'simulator-inventory.json',observed)
    runtime,devices=select_pairs({**observed,'runtimes':[
      v for v in observed['runtimes'] if v.get('identifier')=='com.apple.CoreSimulator.SimRuntime.iOS-27-2'
      and v.get('version')=='27.2']})
    record={'status':'FAIL','phase':'PREFLIGHT','ui_tests_executed':0,
      'source_sha':owner['source_sha'],'run_id':owner['run_id'],'run_attempt':owner['run_attempt'],
      'producer_kind':'local-mac','local_execution_sha256':owner['local_execution_sha256'],
      'selected':{},'xcode':subprocess.check_output(['xcodebuild','-version'],text=True).strip(),
      'host_architecture':platform.machine(),'python':sys.version,'started_at':stamp(),
      'postbuild_execution_sha256':sha256(Path(evidence)/'postbuild-execution.json')}
    try:
      for kind,device in devices.items():
        name='Pinkha-UI27-'+owner['run_id']+'-'+kind
        require(not any(d.get('name')==name for a in observed['devices'].values() for d in a),
                'Original named simulator is still live')
        udid=subprocess.check_output(['xcrun','simctl','create',name,device['identifier'],runtime['identifier']],text=True).strip()
        require(str(uuid.UUID(udid)).upper()==udid.upper(),'Invalid new owned simulator UUID')
        record['selected'][kind]={'udid':udid,'device':device,'runtime':runtime,'name':name}
      record.update(status='PREFLIGHT_PASS_UI_NOT_RUN',
        swift=subprocess.check_output(['xcrun','swiftc','--version'],text=True).strip(),
        sdks=subprocess.check_output(['xcodebuild','-showsdks'],text=True).strip(),
        developer_dir=os.environ['DEVELOPER_DIR'])
    finally:
      record['finished_at']=stamp();write_new(directory/'preflight.json',record)
    return record
def verify_end(args,proof):
    verify_files(proof['original_inputs'], relocated_derived=Path(proof['work_root'])/'producer-derived-preserved')
    require(controller_observation(args.control_root)==proof['controller'],
            'Actual post-build controller changed during execution')
    require(observe_control(args.compiled_control_root)==proof['compiled_control'],
            'Original compiler controller changed during continuation')
    from application_postbuild_predecessor import verify_predecessor
    require(verify_predecessor(Path(proof['root']),Path(proof['work_root']),preserved_export=True)
            ==proof['predecessor'],'Original failed post-build predecessor changed')

def qualified_postbuild_proof(qualification):
    """Retain both genuine execution owners when Release carries the Debug proof."""
    proof=qualification.get('postbuild_execution')
    if proof is None:return None
    require(isinstance(proof,dict) and proof.get('schema')==SCHEMA
            and qualification.get('status')=='ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS'
            and qualification.get('phase')=='COMPLETE'
            and proof.get('source_sha')==qualification.get('source_sha')==SOURCE
            and proof.get('compiled_owner')==qualification.get('execution_identity')
            and proof.get('compiled_control')==qualification.get('execution_control')
            and proof.get('new_framework_builds')==0
            and proof.get('acceptance')=='PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and proof.get('original_failed_execution_preserved') is True,
            'Qualified continuation or original compiler ownership differs')
    require(proof.get('anchor_sha256')==sha256(ANCHOR)
            and proof.get('original_inputs')==read(ANCHOR),
            'Qualified continuation consumed different original compiler inputs')
    require(proof['execution_id'].startswith('local-')
            and str(uuid.UUID(proof['execution_id'][6:]))==proof['execution_id'][6:]
            and proof['execution_id']!=proof['compiled_owner']['run_id'],
            'Post-build execution must retain its own actual identity')
    verify_files(proof['original_inputs'],relocated_derived=Path(proof['work_root'])/'producer-derived-preserved')
    require(controller_observation(Path(proof['controller']['root']))==proof['controller']
            and observe_control(Path(proof['compiled_control']['controller']['root']))==proof['compiled_control'],
            'Current physical continuation or compiler controller differs')
    from application_postbuild_predecessor import verify_predecessor
    require(verify_predecessor(Path(proof['root']),Path(proof['work_root']),preserved_export=True)
            ==proof['predecessor'],'Qualified continuation lost its failed predecessor')
    return proof
