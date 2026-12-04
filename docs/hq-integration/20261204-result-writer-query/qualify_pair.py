#!/usr/bin/env python3
"""Read-only qualification of retained outputs; never runs a producer/compiler."""
import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import pwd
import subprocess
import tarfile

BASE = '29b4205e105bec6a63832b4b59ed607902ff89b9'
PRODUCT = 'Source/Features/Bookmarks/macOS/ResultWriter.swift'
RUNNER = 'Tests/HQ/bookmarks/ResultWriterQuerySnapshotControls.py'
MAC = '/Users/m1/builds/Maktabah-29b4205e-result-writer-query-29cba681'
PHASES = ['baseline02', 'candidate01']
sha = lambda b: hashlib.sha256(b).hexdigest()
blob = lambda b: hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest()
canon = lambda v: json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
read = lambda p: json.loads(p.read_bytes())

# Literal fixture inputs and expected endpoint values, independent of product code.
A = {'2_31': {'archive': 2, 'book': 31, 'ids': ['101', '102']},
     '3_7': {'archive': 3, 'book': 7, 'ids': ['201']}}
B = {'9_44': {'archive': 9, 'book': 44, 'ids': ['901']}}
IDS = [101, 102, 101, 201, 999, 998]
def payload(query, name, folder=None, mode=0, distance=10, groups=A):
    return dict(query=query, name=name, folder=folder, mode=mode, distance=distance, groups=groups)
def draft(query, name, mode=0, distance=10, selection=-1):
    return dict(query=query, display=query, name=name, ids=IDS, mode=mode, distance=distance, selection=selection)

EXPECTED = {
 'captured.producer_query':'alpha captured', 'captured.producer_results':IDS,
 'captured.producer_model':True, 'captured.global_before':'beta elsewhere',
 'captured.payload':payload('alpha captured','Alpha saved'), 'captured.dismiss':1,
 'captured.order':['insert','stored','dismiss'], 'captured.global_after':'beta elsewhere',
 'captured.draft':draft('alpha captured','Alpha saved'),
 'cleared_global.producer_query':'שאלה נשמרת',
 'cleared_global.payload':payload('שאלה נשמרת','Hebrew saved'),
 'cleared_global.dismiss':1, 'cleared_global.global_after':'', 'cleared_global.alerts':0,
 'empty_capture.requests':0, 'empty_capture.dismiss':0, 'empty_capture.alerts':0,
 'empty_capture.draft':draft('','Empty captured'),
 'equal.payload':payload('same','Same saved',mode=1), 'equal.dismiss':1, 'equal.global_after':'same',
 'two_writers.distinct':True, 'two_writers.queries':['first query','second query'],
 'two_writers.first_payload':payload('first query','First'),
 'two_writers.second_payload':payload('second query','Second',mode=2,distance=27,groups=B),
 'two_writers.dismissals':[1,1], 'two_writers.global_after':'third global',
 'invalid_name.requests':0, 'invalid_name.dismiss':0, 'invalid_name.alerts':0,
 'invalid_name.draft':draft('valid',' \t  '),
 'folder.selection':42, 'folder.payload':payload('near words','Named folder result',42,3,37),
 'folder.draft':draft('near words','  Named folder result \t',3,37,0),
 'folder.global_after':'wrong folder query', 'folder.dismiss':1,
 'deselected.selection':-1, 'deselected.payload':payload('root again','Root',groups=B),
 'deselected.dismiss':1,
 'error_retry.failed_payload':payload('draft query','Retry name',71,3,51),
 'error_retry.exact_error':['fixture insert refused'],
 'error_retry.alerts':[{'title':'errorSaveResultTitle','message':'errorSaveResultDesc','style':2}],
 'error_retry.failed_dismiss':0, 'error_retry.failed_state':draft('draft query','  Retry name  ',3,51,0),
 'error_retry.failed_order':['insert','throw','alert'],
 'error_retry.retry_payload':payload('draft query','Retry name',71,3,51),
 'error_retry.request_count':2, 'error_retry.alert_count':1, 'error_retry.retry_dismiss':1,
 'error_retry.final_order':['insert','throw','alert','insert','stored','dismiss'],
 'error_retry.final_state':draft('draft query','  Retry name  ',3,51,0),
 'empty_results.payload':payload('no rows','Empty results',groups={}), 'empty_results.dismiss':1,
 'reentry.payload_query':'entry query', 'reentry.writer_query':'later instance query',
 'reentry.global_after':'later global query',
 'reentry.stored_snapshot':payload('entry query','Entry',groups=B),
 'reentry.dismiss':1, 'reentry.draft':['Entry','entry query'],
}
assert len(EXPECTED) == 59

def constants(text):
    result = {}
    for n in ast.parse(text).body:
        if isinstance(n, ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0], ast.Name):
            try: result[n.targets[0].id] = ast.literal_eval(n.value)
            except (ValueError, TypeError): pass
    return result

def setup(rows):
    q = {x['name']:x['actual'] for x in rows}
    assert q['main_thread'] is True and q['original_nib_available'] is True
    s = q['real_writer_factory']; assert len(s)==12 and all(all(v is True for v in x.values()) for x in s)
    assert q['original_nib_outlets']==s and q['all_views_unmounted']==s
    assert q['native_action_delivery']==[True]*13 and q['native_outline_identity']==[True]*3
    assert q['appearance_tasks_not_started']==[0,0] and q['no_window_or_activation']=={'active':False,'windows':0}
    assert len(q['explicit_popover_boundary'])==12
    assert all(all(v is True for v in x.values()) for x in q['explicit_popover_boundary'])
    assert all(x['passed'] is True for x in rows)

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--evidence',type=Path,required=True);ap.add_argument('--worktree',type=Path)
    args=ap.parse_args();ev=args.evidence;r=ev/'darwin-receipts'
    raw={}
    for index_name in ['BASELINE02-RAW-INDEX.json','CANDIDATE01-RAW-INDEX.json']:
        index=read(r/index_name)
        archive_name=index_name.replace('-RAW-INDEX.json','-RAW.tar.gz')
        with tarfile.open(r/archive_name,'r:gz') as t:
            members={m.name:m for m in t.getmembers()}
            assert set(members)=={x['path'] for x in index['files']}|{index_name}
            assert t.extractfile(members[index_name]).read()==(r/index_name).read_bytes()
            for row in index['files']:
                b=(r/row['path']).read_bytes()
                assert len(b)==row['bytes'] and sha(b)==row['sha256']
                assert t.extractfile(members[row['path']]).read()==b
                if row['path'] in raw:assert raw[row['path']]==row
                raw[row['path']]=row
    assert len(raw)==96
    reports={};cases={};manifests={};launches={};commands={};binding=[]
    for phase in PHASES:
        p=r/phase;m=read(p/'INPUTS.json');manifests[phase]=m
        assert len(m['inputs'])==20 and len(m['whole_originals'])==12 and len(m['compiler_inputs'])==14
        for row in m['inputs']:
            b=(p/'inputs'/row['path']).read_bytes()
            assert len(b)==row['bytes'] and sha(b)==row['sha256'] and blob(b)==row['blob']
            if args.worktree and row['path']!=RUNNER:
                if phase=='candidate01' and row['path']==PRODUCT:
                    assert (args.worktree/PRODUCT).read_bytes()==b
                    binding.append({'phase':phase,'path':row['path'],'kind':'actual allocated worktree','blob':blob(b)})
                else:
                    uid=args.worktree.stat().st_uid
                    prefix=[] if uid==os.geteuid() else ['sudo','-u',pwd.getpwuid(uid).pw_name]
                    g=subprocess.run(prefix+['env','GIT_NO_LAZY_FETCH=1','GIT_OPTIONAL_LOCKS=0','git','-C',str(args.worktree),'ls-tree',BASE,'--',row['path']],capture_output=True,text=True,check=True)
                    assert g.stdout.split()[2]==row['blob'],row['path']
                    binding.append({'phase':phase,'path':row['path'],'kind':'immutable base Git tree','blob':row['blob']})
        const=constants((p/'inputs'/RUNNER).read_text())
        inv=read(p/'EXPECTED-INVENTORY.json')
        assert inv=={'product':const['PRODUCT_NAMES'],'qualification':const['QUALIFICATION_NAMES']}
        assert inv['product']==list(EXPECTED) and len(inv['qualification'])==10
        members=read(p/'ORIGINAL-MEMBERS.json');assert len(members)==9
        extractor_path=p/'inputs/Tests/HQ/miniapps/run_saved_note_presentation_checks.py'
        fn=next(n for n in ast.parse(extractor_path.read_text()).body if isinstance(n,ast.FunctionDef) and n.name=='function')
        scope={};exec(compile(ast.Module(body=[fn],type_ignores=[]),str(extractor_path),'exec'),scope)
        for member in members:
            text=(p/'inputs'/member['path']).read_text()
            expected=member['marker'] if member['kind']=='declaration' else scope['function'](text,member['marker'])
            assert member['content']==expected and text.count(expected)==1
            assert sha(expected.encode())==member['sha256'] and len(expected.encode())==member['bytes']
        inverse=read(p/'PRODUCER-INVERSE.json');action=members[8]['content'];altered=action
        for before,after in inverse['substitutions']:
            assert altered.count(before)==1 and after not in altered;altered=altered.replace(before,after)
        original=altered
        for before,after in reversed(inverse['substitutions']):original=original.replace(after,before)
        assert original==action and sha(action.encode())==inverse['original_sha256'] and sha(altered.encode())==inverse['instrumented_sha256']
        port=const['PORTS']
        for token,value in {
            '// __ORIGINAL_OPTIONS__':members[0]['content'],
            '// __ORIGINAL_SERIALIZER__':members[1]['content'],
            '// __ORIGINAL_ERROR_CONSTANTS__':'\n'.join(x['content'] for x in members[2:4]),
            '// __ORIGINAL_PRODUCER_PROPERTIES__':'\n\n'.join(x['content'] for x in members[4:8]),
            '// __ORIGINAL_PRODUCER_ACTION__':altered,
        }.items():assert port.count(token)==1;port=port.replace(token,value)
        assert port.encode()==(p/'OriginalComponent.swift').read_bytes()
        assert const['DRIVER'].encode()==(p/'Controls.swift').read_bytes()
        for row in m['generated']:
            b=(p/row['path']).read_bytes();assert len(b)==row['bytes'] and sha(b)==row['sha256'] and blob(b)==row['blob']
        c=read(p/'CASES.json');cases[phase]=c;assert c==read(p/'runtime.stdout')
        for group in ['product','qualification']:assert [x['name'] for x in c[group]]==inv[group]
        for row in c['product']:
            assert canon(row['expected'])==canon(EXPECTED[row['name']])
            assert row['passed']==(canon(row['actual'])==canon(row['expected']))
        setup(c['qualification'])
        result=read(p/'RESULT.json');wrapper=read(r/(phase+'-WRAPPER.json'));after=read(r/(phase+'-AFTER.json'))
        fail=[x for x in c['product'] if not x['passed']];code=1 if fail else 0
        assert result['qualified'] is True and result['errors']==[] and result['compile_exit']==0
        assert result['product_pass']==59-len(fail) and result['product_fail']==len(fail)
        assert result['runtime_exit']==result['runner_exit']==wrapper['childExit']==wrapper['exit']==code
        assert result['qualification_pass']==10 and result['qualification_fail']==0
        assert wrapper['qualifiedComponentCompletion'] is True and wrapper['inputsUnchanged'] is True
        assert wrapper['ownProcessGroup']==after['ownProcessGroup']==[] and wrapper['cleanup']==after['cleanup']==[]
        assert wrapper['componentResultSHA256']==sha((p/'RESULT.json').read_bytes())
        launch=read(r/(phase+'-LAUNCH.json'));launches[phase]=launch
        fit=read(r/(phase+'-FIT.json'));assert fit['admitted'] is True and fit['existing_own_scope']['rows']==[]
        assert launch['fitSHA256']==sha((r/(phase+'-FIT.json')).read_bytes())
        assert read(r/(phase+'-DISPATCH.json'))['controller_cwd']=='/Users/m1/builds'
        cmds=read(p/'COMMANDS.json');commands[phase]=cmds
        assert [x['kind'] for x in cmds]==['nib','compile','runtime']
        assert [x['exit'] for x in cmds]==[0,0,code]
        assert [x for x in cmds[1]['argv'] if x.endswith('.swift')]==m['compiler_inputs']
        for command in cmds:
            assert command['timeout'] is False and command['launch_error'] is None
            for stream in ['stdout','stderr']:
                b=(p/(command['kind']+'.'+stream)).read_bytes()
                assert sha(b)==command[stream+'_sha256'] and len(b)==command[stream+'_bytes']
            assert command['stderr_bytes']==0
        for resource in m['resource_outputs']:
            b=(p/'ResultWriterQueryComponent.app/Contents/Resources'/resource['path']).read_bytes()
            assert len(b)==resource['bytes'] and sha(b)==resource['sha256']
        reports[phase]={'result':result,'result_sha256':sha((p/'RESULT.json').read_bytes()),'failed_rows':fail,'wrapper':wrapper,'after':after,'binary':read(r/(phase+'-BINARY-RECEIPT.json'))}
    before,after=[(r/ph/'inputs'/PRODUCT).read_bytes() for ph in PHASES]
    assert before.count(b'let query = OptionSearchVC.query')==1
    assert before.replace(b'let query = OptionSearchVC.query',b'let query = self.query')==after
    assert sha(before)=='85c413c17032dd8b1175634623673a842d5ec728b375908858f15262bb0d426f'
    assert sha(after)=='4c48eae5e1d82f51884ed76fe867797aa83d5b9e9af716ffd6045b807351b93d'
    changes=[a['path'] for a,b in zip(manifests[PHASES[0]]['inputs'],manifests[PHASES[1]]['inputs']) if a['sha256']!=b['sha256']]
    assert changes==[PRODUCT]
    for name in ['ORIGINAL-MEMBERS.json','PRODUCER-INVERSE.json','EXPECTED-INVENTORY.json','OriginalComponent.swift','Controls.swift']:
        assert (r/PHASES[0]/name).read_bytes()==(r/PHASES[1]/name).read_bytes()
    assert manifests[PHASES[0]]['resource_outputs']==manifests[PHASES[1]]['resource_outputs']
    assert cases[PHASES[0]]['qualification']==cases[PHASES[1]]['qualification']
    actual_changes=[{'name':a['name'],'before':a['actual'],'after':b['actual'],'expected':b['expected']} for a,b in zip(cases[PHASES[0]]['product'],cases[PHASES[1]]['product']) if canon(a['actual'])!=canon(b['actual'])]
    assert [x['name'] for x in actual_changes]==[x['name'] for x in reports['baseline02']['failed_rows']]
    assert len(actual_changes)==12 and reports['candidate01']['failed_rows']==[]
    normalize=lambda value,phase:canon(value).replace('/'+phase+'/', '/PHASE/').replace('/'+phase+'-tmp','/PHASE-tmp')
    for key in ['python','compiler','sdk','child_environment']:
        assert normalize(launches[PHASES[0]][key],PHASES[0])==normalize(launches[PHASES[1]][key],PHASES[1]),key
    for i in range(3):assert normalize(commands[PHASES[0]][i]['argv'],PHASES[0])==normalize(commands[PHASES[1]][i]['argv'],PHASES[1])
    raw_index={'at':datetime.now(timezone.utc).isoformat(),'files':[raw[k] for k in sorted(raw)],'qualified_phases':PHASES,'count':len(raw),'exclusions':['private compiler caches','executables retained on Mac; recorded direct binary hashes only']}
    ip=ev/'RAW-INDEX.json';assert not ip.exists();ip.write_text(json.dumps(raw_index,indent=2)+'\n')
    archive=ev/'RAW-EVIDENCE.tar.gz';assert not archive.exists()
    with tarfile.open(archive,'w:gz') as t:
        for row in raw_index['files']:t.add(r/row['path'],arcname=row['path'],recursive=False)
        t.add(ip,arcname=ip.name,recursive=False)
    output={'schema':'otz-result-writer-query-pair/1','at':datetime.now(timezone.utc).isoformat(),'base':BASE,'status':'QUALIFIED_COMPONENT_PAIR','product':PRODUCT,'before_sha256':sha(before),'after_sha256':sha(after),'whole_file_inverse_exact':True,'raw_files':len(raw),'archive_members':len(raw)+1,'raw_index_sha256':sha(ip.read_bytes()),'archive_sha256':sha(archive.read_bytes()),'archive_bytes':archive.stat().st_size,'source_snapshots':40,'whole_originals_per_phase':12,'compile_inputs_per_phase':14,'original_member_entries_per_phase':9,'generated_reconstructed':4,'git_bindings':binding,'unchanged_inputs':19,'changed_inputs':changes,'reports':reports,'actual_changes':actual_changes,'fixed_product_inventory':list(EXPECTED),'fixed_qualification_inventory':[x['name'] for x in cases['baseline02']['qualification']],'literal_oracles_reconstructed':59,'setup_predicates_recomputed':True,'same_compiler_sdk_and_effective_recorded_environment':True,'normalized_commands_exact':True,'first_attempt':'baseline01 NOT_STARTED exit75; historical PID9357 identity UNKNOWN; self-observer cwd behavior reproduced, neutral cwd resolved without controller/guard changes. Separate refusal archive retained.','boundary':['Whole original AppKit controller/nib/viewDidLoad/native button and outline selection exercised without a window.','Exact original producer members/serializer/options inside explicit receiver shells; only two reversible factory substitutions.','Display/edited-name inputs supplied by setup; viewDidAppear/detached folder Task and super.dismiss not executed.','Storage/presentation/alerts/dismissal terminate at explicit memory ports; no DB/cloud/engine/App/SDK or mounted-popover acceptance.','Mutable nearDistance unchanged; entry capture is the original local let, endpoint reentry only.','Executables remain on Mac; direct native hashes recorded; system frameworks not separately hashed.'],'qualifier_sha256':sha(Path(__file__).read_bytes())}
    p=ev/'PAIR-QUALIFICATION.json';assert not p.exists();p.write_text(json.dumps(output,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps({'path':str(p),'sha256':sha(p.read_bytes()),'raw_files':len(raw),'archive_sha256':output['archive_sha256'],'archive_bytes':output['archive_bytes'],'product':[47,12,59,0],'qualification':10,'source_bindings':len(binding)}))

if __name__=='__main__':main()
