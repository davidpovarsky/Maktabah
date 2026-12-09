#!/usr/bin/env python3
"""Run authentic baseline/candidate host units; native/provider/store ports stay explicit."""
import argparse, datetime, hashlib, json, os, platform, subprocess, sys, time
from pathlib import Path

CASES=["current-owner","stale-before-opening","full-screen-profile","full-screen-workspace",
       "full-screen-scene","full-screen-aba","full-screen-retired","full-screen-busy-profile",
       "full-screen-uncertain-profile","sidebar-profile","window-profile","sidebar-busy-profile",
       "window-uncertain-profile","dirty-current-owner","dirty-profile","dirty-aba","dirty-busy-profile",
       "dirty-uncertain-profile","dirty-native-refusal","dirty-invalidated-before-delivery",
       "dirty-cancelled-before-delivery","missing-presenter","invalidation-during-delivery"]
BASE="Source/ChavrusaText/Annotations/UnifiedEditors/"
SOURCE_PATHS=[BASE+p for p in ["AnnotationEditorPresentationHost.swift","AnnotationEditorChoiceUI.swift",
    "Notebook/NotebookAnnotationEditorUI.swift","AnnotationEditorPreferences.swift","AnnotationEditorAvailability.swift",
    "AnnotationEditorDraftSwitch.swift"]]+["Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift"]
PARENT_PATHS=["Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift",
              "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift",
              "Source/UI/iOS/MaktabahApp.swift"]
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def utc(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def allocated(p): return int(subprocess.check_output(["du","-sk",str(p)],text=True).split()[0])*1024

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--repo',type=Path,required=True);ap.add_argument('--baseline',required=True)
    ap.add_argument('--candidate',required=True);ap.add_argument('--output',type=Path,required=True)
    ap.add_argument('--cache',type=Path,required=True)
    ap.add_argument('--candidate-only',action='store_true')
    a=ap.parse_args();assert platform.system()=="Darwin" and a.cache.is_dir()
    out=a.output.resolve();out.mkdir(parents=True,exist_ok=False)
    report={"schema":"otz-fullscreen-original-owner-pair/v1","scope":"Original chooser/admission/mapping/retained SwiftUI content and original draft coordinator. Synthetic viewport, workspace adapter, native callbacks and provider/storage ports. No application, provider, persistent-store or iPad acceptance.",
        "status":"STARTED","startedAt":utc(),"pid":os.getpid(),"cases":CASES,"runs":[]}
    def save(): (out/'RESULT.json').write_text(json.dumps(report,indent=2)+'\n')
    save();before=allocated(a.cache)
    compiler=subprocess.check_output(['xcrun','--find','swiftc'],text=True).strip()
    sdk=subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
    report['toolchain']={"compiler":compiler,"version":subprocess.check_output([compiler,'--version'],text=True),"SDK":sdk}
    profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/Library/Group Containers")) (deny file-write* (subpath "/Users/m1/builds/otz-host-current-492f9042")) (deny file-write* (subpath "/Users/m1/builds/otz-release-archive-492f9042")) (deny file-write* (subpath "/Users/m1/builds/otz-sdk-successor-475cf768"))'
    plans=[('candidate',a.candidate)] if a.candidate_only else [('baseline',a.baseline),('candidate',a.candidate)]
    for label,revision in plans:
        commit=subprocess.check_output(['git','-C',str(a.repo),'rev-parse',revision+'^{commit}'],text=True).strip()
        root=out/label;source=root/'source';source.mkdir(parents=True)
        original=[]
        for path in SOURCE_PATHS+PARENT_PATHS:
            p=source/path;p.parent.mkdir(parents=True,exist_ok=True)
            p.write_bytes(subprocess.check_output(['git','-C',str(a.repo),'show',commit+':'+path]))
            original.append({'path':path,'bytes':p.stat().st_size,'sha256':sha(p)})
        (root/'SOURCE.json').write_text(json.dumps({'commit':commit,'files':original},indent=2)+'\n')
        inputs=root/'generated'
        cmd=[sys.executable,str(Path(__file__).with_name('prepare.py')),'--source',str(source),'--output',str(inputs),'--source-commit',commit,'--source-state','exact-git-'+label]
        r=subprocess.run(cmd,capture_output=True,timeout=10)
        (root/'prepare.stdout').write_bytes(r.stdout);(root/'prepare.stderr').write_bytes(r.stderr)
        if r.returncode: raise RuntimeError('authentic source preparation failed: '+label)
        packet=json.loads((inputs/'INPUTS.json').read_text())
        entry={'label':label,'sourceCommit':commit,'sourceManifestSHA256':sha(root/'SOURCE.json'),'inputSHA256':sha(inputs/'INPUTS.json'),'status':'COMPILING','startedAt':utc(),'cases':[],'NOT_RUN':len(CASES)}
        report['runs'].append(entry);save()
        binary=root/'Controls'
        cmd=['/usr/bin/nice','-n','15',compiler,'-swift-version','6','-strict-concurrency=complete','-warnings-as-errors','-target','arm64-apple-macosx14.0','-sdk',sdk,'-module-cache-path',str(a.cache),*[str(inputs/f['path']) for f in packet['generated']],'-o',str(binary)]
        began=time.monotonic()
        with (root/'compile.stdout').open('wb') as stdout,(root/'compile.stderr').open('wb') as stderr:
            p=subprocess.Popen(cmd,stdout=stdout,stderr=stderr)
            entry['compilerPID']=p.pid;entry['compileArgv']=cmd;save()
            try:code=p.wait(timeout=35)
            except subprocess.TimeoutExpired:p.kill();code=p.wait();entry['compileTimedOut']=True
        entry.update(compileExit=code,compileSeconds=time.monotonic()-began,compilerEndedAt=utc())
        if code:
            entry['status']='COMPILE_FAILED';entry['endedAt']=utc();save();continue
        entry['binarySHA256']=sha(binary)
        for index,name in enumerate(CASES):
            cmd=['/usr/bin/sandbox-exec','-p',profile,str(binary),name]
            r=subprocess.run(cmd,capture_output=True,timeout=10)
            (root/(f'{index+1:02d}.stdout')).write_bytes(r.stdout);(root/(f'{index+1:02d}.stderr')).write_bytes(r.stderr)
            rows=[json.loads(l) for l in r.stdout.decode(errors='replace').splitlines() if l.startswith('{')]
            row=rows[0] if len(rows)==1 and rows[0].get('case')==name else {'case':name,'status':'INVALID_RESULT'}
            row['exit']=r.returncode;row['argv']=cmd
            if row.get('status') in ('PASS','FAIL') and ((row['status']=='PASS')!=(r.returncode==0)):row['status']='INVALID_EXIT'
            entry['cases'].append(row);entry['NOT_RUN']=len(CASES)-len(entry['cases']);save()
        entry['PASS']=sum(r['status']=='PASS' for r in entry['cases'])
        entry['FAIL']=sum(r['status']=='FAIL' for r in entry['cases'])
        entry['INVALID']=sum(r['status'] not in ('PASS','FAIL') for r in entry['cases'])
        entry['assertions']=sum(r.get('assertions',0) for r in entry['cases'])
        entry['status']='COMPLETE' if not entry['INVALID'] else 'INVALID_RUNTIME'
        for f in original:assert sha(source/f['path'])==f['sha256'],f['path']
        for f in packet['generated']:assert sha(inputs/f['path'])==f['sha256'],f['path']
        entry['sourceInputsUnchanged']=True;entry['endedAt']=utc();save()
    report['endedAt']=utc();report['cacheGrowthBytes']=allocated(a.cache)-before;report['fixtureAllocatedBytes']=allocated(out)
    if len(report['runs'])==len(plans) and all(r['status']=='COMPLETE' for r in report['runs']) and report['runs'][-1]['PASS']==len(CASES):
        report['status']='CANDIDATE_PASS' if a.candidate_only else 'CANDIDATE_PASS_BASELINE_RETAINED'
    else:report['status']='QUALIFICATION_FAILED'
    save()
    print(json.dumps({'resultPath':str(out/'RESULT.json'),'resultSHA256':sha(out/'RESULT.json'),**{k:v for k,v in report.items() if k not in ('runs','cases')},'runs':[{k:v for k,v in r.items() if k not in ('compileArgv','cases')} for r in report['runs']]}))
    return 0 if report['status'] in ('CANDIDATE_PASS','CANDIDATE_PASS_BASELINE_RETAINED') else 1
if __name__=='__main__':sys.exit(main())
