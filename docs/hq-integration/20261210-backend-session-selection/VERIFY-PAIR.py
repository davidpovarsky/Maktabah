import pathlib,json,hashlib,subprocess,importlib.util,tarfile,re
b=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
w=b/'backend-session-selection';r=b/'backend-selection-controls-20261210'
git=lambda *a:subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false','-C',str(w),*a])
sha=lambda x:hashlib.sha256(x).hexdigest()
spec=importlib.util.spec_from_file_location('frozen_controls',w/'Tests/HQ/reader-session/backend_transition_selection_controls.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
variants={};inputs={};specs={};counts={};dynamic=[]
for name,head in [('baseline01','2e931ca25c438ec7459600383f8d00d23fcc8852'),('candidate01','e90a2b97053eb0c92e825f3341450148c28b5950')]:
    root=r/name;j=json.loads((root/'RESULT.json').read_bytes());i=json.loads((root/'INPUTS.json').read_bytes())
    assert j['source_head']==head and i['source_head']==head
    assert j['compile']['returncode']==0 and j['compile']['owned_process_group_empty'] and not j['compile']['timed_out']
    assert j['inputs_unchanged'] and not j['setup_errors'] and len(j['cases'])==14
    assert sha((root/'backend-transition-selection-controls').read_bytes())==j['binary_sha256']
    for p,meta in i['whole_inputs'].items():
        actual=(root/'original-source'/p).read_bytes()
        assert len(actual)==meta['bytes'] and sha(actual)==meta['sha256']
        assert git('show',head+':'+p)==actual
    for seam in i['constructor_seams']:
        raw=(root/'original-source'/seam['path']).read_bytes()
        compiled=(root/'compiled-source'/seam['path']).read_bytes()
        assert compiled.replace(seam['after'].encode(),seam['before'].encode())==raw
    for p in m.SOURCES:
        if p not in m.SEAMS: assert (root/'compiled-source'/p).read_bytes()==(root/'original-source'/p).read_bytes()
    nav=(root/'original-source'/m.NAV).read_text()
    project=(w/'Tests/HQ/reader-session/BackendTransitionSelectionBoundary.swift.in').read_text()
    for marker,value in [('__READER_TAB__',m.declaration(nav,'    struct ReaderTab:')),
                         ('__ACTIVE_TAB__',m.declaration(nav,'    var activeTab:')),
                         ('__METHODS__','\n\n'.join(m.declaration(nav,x) for x in m.METHODS))]:
        project=project.replace(marker,value)
    assert (root/'OriginalNavigationProjection.swift').read_bytes()==project.encode()
    assert sha(project.encode())==i['navigation_projection_sha256']
    for filename,key in [('BackendTransitionSelectionControls.swift','driver_sha256'),
                         ('BackendTransitionSelectionBoundary.swift.in','boundary_template_sha256'),
                         ('backend_transition_selection_controls.py','runner_sha256')]:
        assert sha((w/'Tests/HQ/reader-session'/filename).read_bytes())==i[key]
        assert git('show',head+':Tests/HQ/reader-session/'+filename)==(w/'Tests/HQ/reader-session'/filename).read_bytes()
    seen=[];pcount=fcount=0
    for case in j['cases']:
        child=case['evidence'];mode=child['scenario']
        assert child==json.loads((root/(mode+'.json')).read_bytes())
        assert case['owned_process_group_empty'] and not case['timed_out'] and not child.get('setupError')
        cp=sum(x['passed'] for x in child['checks']);cf=len(child['checks'])-cp;pcount+=cp;fcount+=cf
        assert case['returncode']==(1 if cf else 0)
        assert ('CASE '+mode+' PASS '+str(cp)+' FAIL '+str(cf)+' SETUP none') in (root/(mode+'.stdout')).read_text()
        for check in child['checks']:
            expected=check['expected']
            if check['name']=='failure.same-view-models':
                assert mode in ['late-resolve','participant-failure','third-participant-failure','cancelled','flush-rollback']
                assert re.fullmatch(r'\[ObjectIdentifier\(0x[0-9a-f]+\), ObjectIdentifier\(0x[0-9a-f]+\)\]',expected)
                addresses=re.findall(r'0x[0-9a-f]+',expected)
                assert len(set(addresses))==2 and check['actual']==expected and check['passed']
                dynamic.append({'variant':name,'scenario':mode,'check':check,
                                'meaning':'same two original object identities within this runtime; cross-process addresses need not match'})
                expected='<two unchanged, distinct per-process object identities>'
            seen.append((mode,check['name'],expected))
    assert len(seen)==383 and pcount==j['passed'] and fcount==j['failed']
    specs[name]=seen;inputs[name]=i
    counts[name]={'passed':pcount,'failed':fcount,'scenarioCount':14,'assertionCount':len(seen),'compileReturncode':0,
                  'runtimeReturncodes':[x['returncode'] for x in j['cases']]}
    variants[name]={'sourceHead':head,'resultSHA256':sha((root/'RESULT.json').read_bytes()),
                   'inputsSHA256':sha((root/'INPUTS.json').read_bytes()),'binarySHA256':j['binary_sha256'],
                   'counts':counts[name],'allOriginalSourcesJoined':True,'allCompiledWholeUnitsJoined':True,
                   'verbatimNavigationReconstruction':True,'rawCaseStdoutResultReturncodeJoins':True,'ownedGroupsDrained':True}
assert specs['baseline01']==specs['candidate01'] and len(dynamic)==10
assert counts['baseline01']['failed']==41 and counts['candidate01']['failed']==0
changed=[p for p in inputs['baseline01']['whole_inputs']
         if inputs['baseline01']['whole_inputs'][p]!=inputs['candidate01']['whole_inputs'][p]]
assert set(changed)=={'Source/ChavrusaText/Navigation/BackendNavigationAdapter.swift','Source/UI/iOS/Managers/iOSNavigationManager.swift'}
qual={'schema':'otz.backend-session-selection-original-component/1','task':'1219848601160933',
      'sourceBase':'e74e734f08ef5f8bb83acbf69c2c8afafbfe4035','variants':variants,
      'frozenExpectedCheckDefinitionsEqual':True,'literalExpectedChecksEqual':378,
      'dynamicIdentityExpectedChecksPerRun':5,'dynamicIdentityControls':dynamic,
      'expectedDefinitionSHA256':sha(json.dumps(specs['baseline01'],sort_keys=True).encode()),
      'sourceInputCount':len(inputs['baseline01']['whole_inputs']),'wholeCompiledProductionFiles':14,
      'changedProductionInputs':changed,'unchangedInputs':len(inputs['baseline01']['whole_inputs'])-len(changed),
      'originalNavigationMethodCount':len(m.METHODS),'acceptedSuiteReplays':0,
      'newComponentExecutions':{'compilations':2,'scenarioProcesses':28},
      'boundary':json.loads((r/'candidate01/RESULT.json').read_bytes())['boundary'],
      'AppleOnlyModes':'annotations/history excluded by original os(iOS) conditional on Linux; no Apple mode/scene/UI claim',
      'preservedVerificationFailure':'VERIFICATION-ATTEMPT-01.json records the invalid cross-process-address-equality assumption. Tests were unchanged and were not rerun.',
      'status':'PASS_FOCUSED_LINUX_ORIGINAL_COMPONENT'}
assert not (r/'PAIR.json').exists()
(r/'PAIR.json').write_text(json.dumps(qual,indent=2,sort_keys=True)+'\n')
files=[]
for p in sorted(r.rglob('*')):
    if p.is_file() and 'module-cache' not in p.parts and p.name not in ['PAYLOADS.json'] and p.suffix!='.gz':
        files.append({'path':str(p.relative_to(r)),'bytes':p.stat().st_size,'sha256':sha(p.read_bytes()),'mode':p.stat().st_mode&0o777})
(r/'PAYLOADS.json').write_text(json.dumps(files,indent=2,sort_keys=True)+'\n')
archive=r/'backend-selection-e90a2b97-original-pair.tar.gz'
assert not archive.exists()
with tarfile.open(archive,'w:gz',compresslevel=6) as tar:
    for f in files: tar.add(r/f['path'],arcname=f['path'],recursive=False)
    tar.add(r/'PAYLOADS.json',arcname='PAYLOADS.json',recursive=False)
with tarfile.open(archive,'r:gz') as tar:
    for f in files:
        member=tar.getmember(f['path']);data=tar.extractfile(member).read()
        assert len(data)==f['bytes'] and sha(data)==f['sha256'] and member.mode==f['mode']
    print(json.dumps({'pairSHA256':sha((r/'PAIR.json').read_bytes()),'variants':variants,
                      'sourceInputCount':qual['sourceInputCount'],'changedProductionInputs':changed,
                      'archive':str(archive),'archiveBytes':archive.stat().st_size,'archiveSHA256':sha(archive.read_bytes()),
                      'payloadFiles':len(files),'tarFiles':len(tar.getmembers()),'allPayloadsVerified':True,
                      'status':git('status','--porcelain').decode()}))
