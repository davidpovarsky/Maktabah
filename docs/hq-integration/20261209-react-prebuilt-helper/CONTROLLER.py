#!/usr/bin/env python3
"""Controls against an owned copy of the actual failed CocoaPods graph, without compiling."""
import hashlib, json, pathlib, shutil, subprocess, sys, time
ROOT=pathlib.Path('/Users/m1/builds/otz-react-helper-05536079/source')
ORIGINAL=pathlib.Path('/Users/m1/builds/otz-release-archive-492f9042/source')
OUT=ROOT/'build/react-helper-controls04'
RUBY='/opt/homebrew/opt/ruby@3.3/bin/ruby'
TEST=ROOT/'Source/ChavrusaText/SystemIntegration/Background/Verification/test-system-extension-prebuilt-helper.rb'
MANIFEST=pathlib.Path('Vendor/SefariaMobile/Integration/Patches/native-extension-compatibility-expo58-host-v3.json')
def sha(raw):return hashlib.sha256(raw).hexdigest()
assert not OUT.exists()
OUT.mkdir(parents=True)
manifest=json.loads((ORIGINAL/MANIFEST).read_text())
assert sha((ORIGINAL/MANIFEST).read_bytes())=='725f0fb209ab9f5b55ab012e4a9360424d06d1d881a75553582acb1579ac696f'
assert (ROOT/MANIFEST).read_bytes()==(ORIGINAL/MANIFEST).read_bytes()
files={MANIFEST,pathlib.Path('Pods/Pods.xcodeproj/project.pbxproj'),pathlib.Path('Vendor/SefariaMobile/Upstream/package-lock.json')}
for name,entry in manifest['packages'].items():
 if entry['origin']=='npm':
  files.add(pathlib.Path('Vendor/SefariaMobile/Upstream/node_modules')/entry['path']/'package.json')
 else:
  files.add(pathlib.Path('Pods/Local Podspecs')/(name+'.podspec.json'))
for entry in manifest['files']+manifest['supportingFiles']:
 owner=manifest['packages'][entry['package']]
 base=pathlib.Path('Vendor/SefariaMobile/Upstream/node_modules') if owner['origin']=='npm' else pathlib.Path('Pods')
 files.add(base/owner['path']/entry['path'])
for name in ['React-Core','React-Core-prebuilt','ReactNativeDependencies']:
 files.add(pathlib.Path('Pods/Local Podspecs')/(name+'.podspec.json'))
files.add(pathlib.Path('Pods/React-Core-prebuilt/React.xcframework/Info.plist'))
for slice_name in ['ios-arm64','ios-arm64_x86_64-simulator']:
 files.add(pathlib.Path('Pods/React-Core-prebuilt/React.xcframework')/slice_name/'React.framework/Headers/RCTUtils.h')
files.add(pathlib.Path('Pods/Target Support Files/React-Core-prebuilt/React-Core-prebuilt-xcframeworks.sh'))
remote_specs={}
for name,entry in manifest['packages'].items():
 if entry['origin']=='cocoapods':
  key=hashlib.md5(name.encode()).hexdigest()
  remote_specs[pathlib.Path('Pods/Local Podspecs')/(name+'.podspec.json')]=pathlib.Path.home()/'.cocoapods/repos/trunk/Specs'/key[0]/key[1]/key[2]/name/entry['version']/(name+'.podspec.json')
inventory=[]
for relative in sorted(files):
 source=remote_specs.get(relative,ORIGINAL/relative)
 assert source.is_file() and not source.is_symlink(),str(source)
 data=source.read_bytes()
 inventory.append({'path':str(relative),'source':str(source),'bytes':len(data),'sha256':sha(data)})
 for name in ['baseline','fixed']:
  fixture=OUT/name
  destination=fixture/relative
  destination.parent.mkdir(parents=True,exist_ok=True)
  destination.write_bytes(data)
for name in ['baseline','fixed']:
 fixture=OUT/name
 (fixture/'TEST-PROJECTION.json').write_text(json.dumps({'disposableTestProjection':True,'path':str(fixture),'original':str(ORIGINAL),'frameworkBinaryCopied':False})+'\n')
(OUT/'INPUTS.json').write_text(json.dumps({'original':str(ORIGINAL),'files':inventory},indent=2)+'\n')
baseline=OUT/'baseline-helper.rb'
baseline.write_bytes(subprocess.check_output(['git','-C',str(ROOT),'show','addc3826ea3087b3b31c01644bb746de52bb8baf:Scripts/CI/system-extension-native-sources.rb']))
commands=[
 ['original-failure',[RUBY,str(TEST),str(OUT/'baseline'),str(baseline),'--baseline']],
 ['fixed-graph',[RUBY,str(TEST),str(OUT/'fixed')]],
 ['original-transform-controls',[RUBY,str(ROOT/'Source/ChavrusaText/SystemIntegration/Background/Verification/test-system-extension-native-sources.rb')]]
]
results=[]
for name,command in commands:
 started=time.time()
 r=subprocess.run(command,cwd=ROOT,capture_output=True,text=True,timeout=40)
 (OUT/(name+'.stdout.json')).write_text(r.stdout)
 (OUT/(name+'.stderr.log')).write_text(r.stderr)
 item={'name':name,'command':command,'exitCode':r.returncode,'durationSeconds':round(time.time()-started,3)}
 try:item['result']=json.loads(r.stdout)
 except ValueError:pass
 results.append(item)
 print(json.dumps(item),flush=True)
 if r.returncode:break
unchanged=all(sha(pathlib.Path(item['source']).read_bytes())==item['sha256'] for item in inventory)
result={'status':'PASS' if len(results)==3 and all(x['exitCode']==0 for x in results) and unchanged else 'FAILED',
 'originalSource':'addc3826ea3087b3b31c01644bb746de52bb8baf','originalInputsUnchanged':unchanged,
 'originalManifestSHA256':sha((ROOT/MANIFEST).read_bytes()),'helperSHA256':sha((ROOT/'Scripts/CI/system-extension-native-sources.rb').read_bytes()),
 'testSHA256':sha(TEST.read_bytes()),'commands':results,'nativeCompilationPerformed':False,'appAcceptance':False}
(OUT/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'status':result['status'],'result':str(OUT/'RESULT.json'),'resultSHA256':sha((OUT/'RESULT.json').read_bytes())}),flush=True)
sys.exit(0 if result['status']=='PASS' else 1)
