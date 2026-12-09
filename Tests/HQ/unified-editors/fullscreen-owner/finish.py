#!/usr/bin/env python3
"""Qualify the reviewed successor: original23, seven lifetime controls, whole iOS host."""
import argparse,datetime,hashlib,importlib.util,json,subprocess,sys,time
from pathlib import Path
sys.dont_write_bytecode=True

NEW_CASES=['same-owner-hide-resume','published-aba-remains-unavailable','unpublished-gap-latches-unavailable',
           'callback-refusal-no-reservation','existing-reservation-refuses-second',
           'pending-hide-retains-and-resumes','uncertain-hide-retains-and-refuses-close']
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--repo',type=Path,required=True);ap.add_argument('--candidate',required=True)
    ap.add_argument('--review-base',required=True);ap.add_argument('--output',type=Path,required=True)
    ap.add_argument('--cache',type=Path,required=True)
    a=ap.parse_args();out=a.output;out.mkdir(parents=True,exist_ok=False)
    here=Path(__file__).parent
    report={'schema':'otz-fullscreen-owner-final-qualification/v1','scope':'Bounded original-source SwiftUI component and whole original iOS presentation-host typecheck. Explicit synthetic viewport/native/provider/store/workspace ports. No actual iPad, native mounting, data-store or SDK-provider acceptance.','startedAt':utc(),'status':'STARTED','runs':[]}
    def save():(out/'RESULT.json').write_text(json.dumps(report,indent=2)+'\n')
    save()
    cmd=[sys.executable,str(here/'run.py'),'--repo',str(a.repo),'--baseline','5cf3521ad13dfd80679193f0d0174aa783a06dc2','--candidate',a.candidate,'--candidate-only','--output',str(out/'current23'),'--cache',str(a.cache)]
    r=subprocess.run(cmd,capture_output=True,timeout=90)
    (out/'current23.stdout').write_bytes(r.stdout);(out/'current23.stderr').write_bytes(r.stderr)
    report['current23']={'exit':r.returncode,'resultPath':str(out/'current23/RESULT.json'),'resultSHA256':sha(out/'current23/RESULT.json')}
    save()
    spec=importlib.util.spec_from_file_location('original_component_runner',here/'run.py');module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    compiler=subprocess.check_output(['xcrun','--find','swiftc'],text=True).strip()
    sdk=subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
    flags=['-swift-version','6','-strict-concurrency=complete','-warnings-as-errors','-target','arm64-apple-macosx14.0','-sdk',sdk,'-module-cache-path',str(a.cache)]
    profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/Library/Group Containers")) (deny file-write* (subpath "/Users/m1/builds/otz-host-current-492f9042")) (deny file-write* (subpath "/Users/m1/builds/otz-release-archive-492f9042"))'
    for label,revision in [('review-base',a.review_base),('final',a.candidate)]:
        root=out/label;source=root/'source';source.mkdir(parents=True)
        for path in module.SOURCE_PATHS+module.PARENT_PATHS:
            p=source/path;p.parent.mkdir(parents=True,exist_ok=True)
            p.write_bytes(subprocess.check_output(['git','-C',str(a.repo),'show',revision+':'+path]))
        generated=root/'generated'
        r=subprocess.run([sys.executable,str(here/'prepare.py'),'--source',str(source),'--output',str(generated),'--source-commit',revision,'--source-state','exact-git-'+label],capture_output=True,timeout=10)
        (root/'prepare.stdout').write_bytes(r.stdout);(root/'prepare.stderr').write_bytes(r.stderr)
        assert r.returncode==0,'source preparation'
        carrier=(generated/'Controls.swift').read_text().split('@main struct FullScreenOwnerControls {')[0]
        (root/'Carrier.swift').write_text(carrier)
        fixture=root/'SuccessorControls.swift'
        fixture.write_bytes(subprocess.check_output(['git','-C',str(a.repo),'show',a.candidate+':Tests/HQ/unified-editors/fullscreen-owner/SuccessorControls.swift']))
        entry={'label':label,'sourceCommit':revision,'fixtureCommit':a.candidate,'inputSHA256':sha(generated/'INPUTS.json'),'carrierSHA256':sha(root/'Carrier.swift'),'successorTestSHA256':sha(fixture),'startedAt':utc(),'cases':[],'NOT_RUN':len(NEW_CASES)}
        report['runs'].append(entry);save()
        sources=[p for p in sorted(generated.glob('*.swift')) if p.name!='Controls.swift']+[root/'Carrier.swift',fixture]
        binary=root/'SuccessorControls';cmd=['/usr/bin/nice','-n','15',compiler,*flags,*map(str,sources),'-o',str(binary)]
        began=time.monotonic()
        with (root/'compile.stdout').open('wb') as stdout,(root/'compile.stderr').open('wb') as stderr:
            p=subprocess.Popen(cmd,stdout=stdout,stderr=stderr);entry['compilerPID']=p.pid;save()
            try:code=p.wait(timeout=35)
            except subprocess.TimeoutExpired:p.kill();code=p.wait();entry['compileTimedOut']=True
        entry.update(compileArgv=cmd,compileExit=code,compileSeconds=time.monotonic()-began,compilerEndedAt=utc())
        if code:entry['status']='COMPILE_FAILED';save();continue
        entry['binarySHA256']=sha(binary)
        for i,name in enumerate(NEW_CASES):
            cmd=['/usr/bin/sandbox-exec','-p',profile,str(binary),name]
            r=subprocess.run(cmd,capture_output=True,timeout=10)
            (root/f'{i+1:02d}.stdout').write_bytes(r.stdout);(root/f'{i+1:02d}.stderr').write_bytes(r.stderr)
            rows=[json.loads(l) for l in r.stdout.decode(errors='replace').splitlines() if l.startswith('{')]
            row=rows[0] if len(rows)==1 and rows[0].get('case')==name else {'case':name,'status':'INVALID_RESULT'}
            row['exit']=r.returncode;row['argv']=cmd
            if row.get('status') in ('PASS','FAIL') and ((row['status']=='PASS')!=(r.returncode==0)):row['status']='INVALID_EXIT'
            entry['cases'].append(row);entry['NOT_RUN']=len(NEW_CASES)-len(entry['cases']);save()
        entry['PASS']=sum(r['status']=='PASS' for r in entry['cases']);entry['FAIL']=sum(r['status']=='FAIL' for r in entry['cases'])
        entry['INVALID']=sum(r['status'] not in ('PASS','FAIL') for r in entry['cases']);entry['assertions']=sum(r.get('assertions',0) for r in entry['cases'])
        entry['status']='COMPLETE' if not entry['INVALID'] else 'INVALID_RUNTIME';entry['endedAt']=utc();save()
    final=out/'final';ios=out/'ios-whole-host';ios.mkdir()
    ports=ios/'IOSPorts.swift';ports.write_bytes(subprocess.check_output(['git','-C',str(a.repo),'show',a.candidate+':Tests/HQ/unified-editors/fullscreen-owner/IOSPorts.swift']))
    ios_sdk=subprocess.check_output(['xcrun','--sdk','iphonesimulator','--show-sdk-path'],text=True).strip()
    host=final/'source/Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPresentationHost.swift'
    dependencies=[final/'generated'/p for p in ['OriginalDeclarations.swift','OriginalMapping.swift','AnnotationEditorAvailability.swift','AnnotationEditorPreferences.swift','AnnotationEditorDraftSwitch.swift']]
    sources=[host,*dependencies,ports]
    command=['/usr/bin/nice','-n','15',compiler,'-typecheck','-swift-version','6','-strict-concurrency=complete','-warnings-as-errors','-target','arm64-apple-ios18.0-simulator','-sdk',ios_sdk,'-module-cache-path',str(a.cache),*map(str,sources)]
    started=utc();began=time.monotonic()
    with (ios/'typecheck.stdout').open('wb') as stdout,(ios/'typecheck.stderr').open('wb') as stderr:
        p=subprocess.Popen(command,stdout=stdout,stderr=stderr)
        report['iOSWholeHost']={'startedAt':started,'compilerPID':p.pid,'argv':command,'sources':[{'path':str(p),'bytes':p.stat().st_size,'sha256':sha(p)} for p in sources]};save()
        try:code=p.wait(timeout=35)
        except subprocess.TimeoutExpired:p.kill();code=p.wait();report['iOSWholeHost']['timedOut']=True
    report['iOSWholeHost'].update(exit=code,elapsedSeconds=time.monotonic()-began,endedAt=utc(),stdoutSHA256=sha(ios/'typecheck.stdout'),stderrSHA256=sha(ios/'typecheck.stderr'))
    current=json.loads((out/'current23/RESULT.json').read_text())
    ok=current['status']=='CANDIDATE_PASS' and len(report['runs'])==2 and all(r['status']=='COMPLETE' for r in report['runs']) and report['runs'][-1]['PASS']==len(NEW_CASES) and code==0
    report['status']='PASS' if ok else 'QUALIFICATION_FAILED';report['endedAt']=utc();report['candidateCommit']=a.candidate;save()
    print(json.dumps({'resultPath':str(out/'RESULT.json'),'resultSHA256':sha(out/'RESULT.json'),'status':report['status'],'candidate':a.candidate,'runs':[{k:v for k,v in r.items() if k not in ('compileArgv','cases')} for r in report['runs']],'iOSWholeHost':report['iOSWholeHost']}))
    return 0 if ok else 1
if __name__=='__main__':sys.exit(main())
