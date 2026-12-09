#!/usr/bin/env python3
import hashlib,json,pathlib,subprocess,sys,time
root=pathlib.Path('/Users/m1/builds/otz-normal-sdk-ci-05536079/source')
out=root/'build/normal-sdk-ci-controls01'
assert not out.exists();out.mkdir(parents=True)
python=str(root.parent/'python-controls/bin/python')
runner=root/'docs/hq-integration/20261209-current-original-sdk-ci/RUN-WORKFLOW-CONTROLS.py'
commands=[
 ('RED',[python,str(runner),'addc3826ea3087b3b31c01644bb746de52bb8baf',str(out/'RED.json')],1),
 ('GREEN',[python,str(runner),'working',str(out/'GREEN.json')],0),
 ('CURRENT-ORIGINAL-SOURCE',[python,str(root/'Scripts/CI/prepare-hanlin-sdk.py'),'--mode','application-v1','--application-contract','package-graph-sdk15-v1','--sha','284b54803ab9708526cb19afcd5b89f36b72b141','--source-repository','/Users/m1/builds/otz-sdk-successor-475cf768/source/Dependencies/Hanlin','--contract-only','--output',str(out/'CURRENT-ORIGINAL-SOURCE.json')],0),
 ('STALE-PIN',[python,str(root/'Scripts/CI/prepare-hanlin-sdk.py'),'--mode','application-v1','--application-contract','package-graph-sdk15-v1','--sha','e00498e33f106cc43be0476ffa2e09329c8ca300','--source-repository','/Users/m1/builds/otz-sdk-successor-475cf768/source/Dependencies/Hanlin','--contract-only','--output',str(out/'STALE-PIN.json')],1)
]
results=[]
for name,command,expected in commands:
 started=time.time()
 r=subprocess.run(command,cwd=root,capture_output=True,text=True,timeout=120)
 (out/(name+'.stdout.log')).write_text(r.stdout);(out/(name+'.stderr.log')).write_text(r.stderr)
 item={'name':name,'command':command,'exitCode':r.returncode,'expectedExitCode':expected,'durationSeconds':round(time.time()-started,3)}
 results.append(item);print(json.dumps(item),flush=True)
 if r.returncode!=expected:break
passed=len(results)==4 and all(x['exitCode']==x['expectedExitCode'] for x in results)
if passed:
 red=json.loads((out/'RED.json').read_text());green=json.loads((out/'GREEN.json').read_text())
 assert not red['errors'] and red['failures'] and green['status']=='PASS_SOURCE_CONTRACT_ONLY'
 assert not (out/'STALE-PIN.json').exists()
 assert 'Explicit SHA differs from the committed application contract' in (out/'STALE-PIN.stderr.log').read_text()
result={'status':'PASS' if passed else 'FAILED','commands':results,'nativeExecuted':False,'sdkMaterialized':False,
 'baseSource':'addc3826ea3087b3b31c01644bb746de52bb8baf',
 'inputSHA256':{p:hashlib.sha256((root/p).read_bytes()).hexdigest() for p in ['.github/workflows/ios-build.yml','Scripts/CI/test-normal-ios-toolchain.py','Scripts/CI/prepare-hanlin-sdk.py','Scripts/CI/hanlin_application_source.py','Scripts/CI/hanlin-application-sdk15.inputs.json']}}
(out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'status':result['status'],'result':str(out/'RESULT.json')}))
sys.exit(0 if passed else 1)
