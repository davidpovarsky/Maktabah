#!/usr/bin/env python3
"""Join retained original inputs and actual outputs; never compile or run Swift."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import pwd
import subprocess
import tarfile
import tempfile

BASE = 'b0bd0d4b260e9b7bb5333f0ce98fa5f1f7b68a43'
PRODUCT = 'Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift'
RUNNER_SHA = '0bca94ba7c5d5b96c0df82948f8c74e7352a0a7f070c260e443b45945402502a'
BEFORE = '493faa9900538d798bab1bc6ad88ce040a53784e078de8c36541ffe7d559b22a'
AFTER = 'd605ecd8bda986e1b399366c3437a61dd95db101f2f12b50620ea7c3c6d776a9'

def sha(raw): return hashlib.sha256(raw).hexdigest()
def blob(raw): return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
def read(path): return json.loads(path.read_text())

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('repo','raw','archive','runner','delta','out'):
        p.add_argument('--'+name,required=True,type=Path)
    a=p.parse_args()
    assert not a.out.exists()
    runner_raw=a.runner.read_bytes();assert sha(runner_raw)==RUNNER_SHA
    spec=importlib.util.spec_from_file_location('frozen_reader_jump_controls',a.runner)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    expected=module.inventory()
    assert len(expected['product'])==715 and len(expected['setup'])==269
    index=read(a.raw/'RAW-FILE-INDEX.json'); rows=index['files']
    assert len(rows)==len({r['path'] for r in rows})
    for r in rows:
        path=a.raw/r['path']; raw=path.read_bytes()
        assert not path.is_symlink() and len(raw)==r['bytes'] and sha(raw)==r['sha256'],r['path']
    with tarfile.open(a.archive,'r:gz') as tar:
        members=tar.getmembers()
        assert all(m.isfile() for m in members)
        assert len(members)==len(rows)+1
        assert {m.name for m in members}=={r['path'] for r in rows}|{'RAW-FILE-INDEX.json'}
        for r in rows:
            raw=tar.extractfile(r['path']).read()
            assert len(raw)==r['bytes'] and sha(raw)==r['sha256'],r['path']
        assert tar.extractfile('RAW-FILE-INDEX.json').read()==(a.raw/'RAW-FILE-INDEX.json').read_bytes()
    base_manifest=read(a.raw/'baseline01/INPUTS.json')
    owner=pwd.getpwuid(a.repo.stat().st_uid).pw_name
    git=['git','-C',str(a.repo)]
    if os.geteuid()!=a.repo.stat().st_uid: git=['runuser','-u',owner,'--',*git]
    env=dict(os.environ,GIT_OPTIONAL_LOCKS='0',GIT_NO_LAZY_FETCH='1')
    listing=subprocess.run([*git,'ls-tree','-r','-z',BASE,'--',*base_manifest['source_inputs']],capture_output=True,check=True,env=env).stdout
    tree={}
    for row in listing.split(b'\0'):
        if row:
            metadata,path=row.split(b'\t',1);tree[path.decode()]=metadata.decode().split()[2]
    assert set(tree)==set(base_manifest['source_inputs']) and len(tree)==44
    phases={};generated_count=0;extract_count=0
    for phase,count in [('baseline01',(401,314)),('candidate01',(715,0))]:
        root=a.raw/phase; manifest=read(root/'INPUTS.json'); result=read(root/'RESULT.json'); cases=read(root/'CASES.json')
        assert sha((root/'INPUTS.json').read_bytes())==result['input_manifest_sha256']
        assert (root/'runner.py').read_bytes()==runner_raw and manifest['runner_sha256']==RUNNER_SHA
        assert len(manifest['source_inputs'])==44 and len(manifest['whole_sources'])==29
        assert len(manifest['extractions'])==33 and len(manifest['compile_inputs'])==33
        assert cases['completed'] is True and cases['setupErrors']==result['setup_errors']==[]
        for label,key,result_key,n in [('product','checks','checks',715),('setup','setupChecks','setup_checks',269)]:
            checks=cases[key]
            assert checks==result[result_key] and len(checks)==n
            assert [{k:c[k] for k in ('group','name','expected')} for c in checks]==expected[label]
            assert len({(c['group'],c['name']) for c in checks})==n
            assert all(c['passed'] is (c['actual']==c['expected']) for c in checks)
        assert (sum(c['passed'] for c in cases['checks']),sum(not c['passed'] for c in cases['checks']))==count
        assert (result['passed'],result['failed'])==count
        assert result['setup_passed']==269 and result['setup_failed']==0
        assert result['compile_exit']==0
        exit_code=1 if phase=='baseline01' else 0
        assert result['runtime_exit']==result['runner_exit']==exit_code
        assert result['source_inputs_unchanged_after'] is True and result['dependency_unchanged_after'] is True
        wrapper=read(a.raw/(phase+'-WRAPPER.json'));after=read(a.raw/(phase+'-AFTER.json'))
        assert wrapper['started'] is True and wrapper['exit']==wrapper['childExit']==exit_code
        assert not wrapper['outerTimedOut'] and wrapper['orchestrationError'] is None
        assert wrapper['inputsUnchanged'] is True and wrapper['ownProcessGroup']==wrapper['cleanup']==[]
        assert after['ownProcessGroup']==after['cleanup']==[]
        assert sha((a.raw/(phase+'-wrapper.stdout')).read_bytes())==wrapper['stdoutSHA256']
        assert sha((a.raw/(phase+'-wrapper.stderr')).read_bytes())==wrapper['stderrSHA256']
        commands=read(root/'COMMANDS.json')
        assert [c['label'] for c in commands]==['version','sdk','compile','runtime']
        assert [c['exit_code'] for c in commands]==[0,0,0,exit_code]
        assert commands[2]['command']==manifest['compile_command']
        compile_start=manifest['compile_command'].index('-parse-as-library')+1
        assert manifest['compile_command'][compile_start:compile_start+33]==manifest['compile_inputs']
        assert manifest['compile_command'][compile_start+33]==manifest['dependency']['archive']
        for c in commands:
            for stream in ('stdout','stderr'):
                assert sha((root/(c['label']+'.'+stream)).read_bytes())==c[stream+'_sha256']
        assert (root/'compile.stderr').read_bytes()==b'' and (root/'runtime.stderr').read_bytes()==b''
        for path,record in manifest['source_inputs'].items():
            raw=(root/'inputs'/path).read_bytes()
            assert len(raw)==record['bytes'] and sha(raw)==record['sha256'] and blob(raw)==record['git_blob']
            if phase=='baseline01' or path!=PRODUCT: assert tree[path]==record['git_blob'],path
        for fragment in manifest['extractions']:
            source=(root/'inputs'/fragment['path']).read_text()
            assert sha(source[fragment['start']:fragment['end']].encode())==fragment['sha256']
            extract_count+=1
        with tempfile.TemporaryDirectory(prefix='jump-proof-join-',dir=a.out.parent) as temp:
            regenerated=Path(temp)/'derived'
            derived,_=module.prepare(root/'inputs',regenerated)
            for key in ('source_inputs','whole_sources','extractions','generated','boundary','runner_sha256','expected_inventory_sha256','coordinator_isolation','task_observations'):
                assert derived[key]==manifest[key],(phase,key)
            assert (regenerated/'EXPECTED-INVENTORY.json').read_bytes()==(root/'EXPECTED-INVENTORY.json').read_bytes()
            for name,digest in manifest['generated'].items():
                raw=(root/'generated'/name).read_bytes()
                assert sha(raw)==digest and raw==(regenerated/'generated'/name).read_bytes(),(phase,name)
                generated_count+=1
        phases[phase]={'manifest':manifest,'result':result,'cases':cases,'wrapper':wrapper}
    b=phases['baseline01'];c=phases['candidate01']
    assert b['manifest']['compiler']==c['manifest']['compiler']
    assert b['manifest']['compiler']['sha256']=='84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7'
    assert b['manifest']['dependency']==c['manifest']['dependency']
    changed_inputs=[p for p in b['manifest']['source_inputs'] if b['manifest']['source_inputs'][p]!=c['manifest']['source_inputs'][p]]
    assert changed_inputs==[PRODUCT]
    changed_generated=[p for p in b['manifest']['generated'] if b['manifest']['generated'][p]!=c['manifest']['generated'][p]]
    assert changed_generated==['OriginalReaderReceiver.swift']
    def normalized(command,phase): return [s.replace('/'+phase+'/','/PHASE/') for s in command]
    assert normalized(b['manifest']['compile_command'],'baseline01')==normalized(c['manifest']['compile_command'],'candidate01')
    before=(a.raw/'baseline01/inputs'/PRODUCT).read_bytes();after=(a.raw/'candidate01/inputs'/PRODUCT).read_bytes()
    assert sha(before)==BEFORE and sha(after)==AFTER and (a.repo/PRODUCT).read_bytes()==after
    delta=read(a.delta);assert set(delta['methods'])=={'jumpToPart','jumpToPage'}
    inverse=after.decode()
    for method in delta['methods'].values():
        assert inverse.count(method['after'])==before.decode().count(method['before'])==1
        inverse=inverse.replace(method['after'],method['before'],1)
    assert inverse.encode()==before and delta['whole_file_inverse_exact'] is True
    dependency=a.raw/'dependency-build01';dep=read(dependency/'RESULT.json');plan=read(dependency/'PLAN.json')
    assert (dependency/'PLAN.json').read_bytes()==(a.raw/'DEPENDENCY-PLAN01.json').read_bytes()
    assert dep['exit']==0 and dep['source_inputs_unchanged_after'] is True and len(dep['commands'])==32
    assert all(x['exit']==0 for x in dep['commands'])
    assert len(plan['commands'])==32
    for actual,planned in zip(dep['commands'],plan['commands']):
        assert all(actual[key]==value for key,value in planned.items())
        for stream in ('stdout','stderr'):
            assert sha((dependency/(actual['label']+'.'+stream)).read_bytes())==actual[stream+'_sha256']
        assert (dependency/(actual['label']+'.stderr')).read_bytes()==b''
    assert len(dep['objects'])==31
    for path,digest in dep['objects'].items():
        assert sha((dependency/path).read_bytes())==digest,path
    assert sha((dependency/'builder.py').read_bytes())==dep['builder_sha256']
    manifest=read(a.raw/'dependency-source01/MANIFEST.json')
    assert sha((a.raw/'dependency-source01/MANIFEST.json').read_bytes())=='8c04744f44692769db52d10e88622664e63e28f746eef2e71943ec7bab2198fe'
    assert len(manifest['entries'])==74
    for row in manifest['entries']:
        raw=(a.raw/'dependency-source01/source'/row['path']).read_bytes()
        assert sha(raw)==row['sha256'] and blob(raw)==row['blob'],row['path']
    archive=dependency/'libzstd-original-1.5.7.a'
    assert sha(archive.read_bytes())==dep['archive_sha256']==b['manifest']['dependency']['archive_sha256']
    assert dep['pin']==b['manifest']['dependency']['pin']=='f8745da6ff1ad1e7bab384bd1f9d742439278e99'
    for key,value in [('build_result_sha256',sha((dependency/'RESULT.json').read_bytes())),('source_manifest_sha256',sha((a.raw/'dependency-source01/MANIFEST.json').read_bytes()))]:
        assert b['manifest']['dependency'][key]==value
    changed=sum(x['actual']!=y['actual'] for x,y in zip(b['cases']['checks'],c['cases']['checks']))
    assert changed==314 and all(x['actual']==y['actual'] for x,y in zip(b['cases']['setupChecks'],c['cases']['setupChecks']))
    report={'verdict':'CLEAR','base':BASE,'product':PRODUCT,'before_sha256':BEFORE,'after_sha256':AFTER,
            'runner_sha256':RUNNER_SHA,'raw_files':len(rows),'archive_members':len(rows)+1,'archive_sha256':sha(a.archive.read_bytes()),
            'source_snapshots':88,'original_git_inputs':44,'extractions_verified':extract_count,'generated_verified':generated_count,
            'product_inventory':715,'setup_inventory':269,'baseline':{'passed':401,'failed':314,'setup_passed':269},
            'candidate':{'passed':715,'failed':0,'setup_passed':269},'changed_actuals':changed,
            'unchanged_other_inputs':43,'changed_generated':changed_generated,'same_compiler':b['manifest']['compiler'],
            'same_dependency':b['manifest']['dependency'],'dependency_original_files':74,'dependency_steps':32,
            'two_method_inverse_exact':True,'native_replayed':False,
            'limits':'Current-scope publication only; exact-source ABA and normal same-book arrivals allowed. Original reads/cache effects may precede rejection; snapshot sampling is not atomic. macOS disabled-adapter route only, no mounted UI/full App acceptance.'}
    a.out.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({'verdict':'CLEAR','report_sha256':sha(a.out.read_bytes()),'product_checks':715,'setup_checks':269,'native_replayed':False}))

if __name__=='__main__':main()
