import pathlib,subprocess,json,hashlib,time,sys,os,re
root=pathlib.Path('/mnt/development/projects/worktrees/Maktabah-otz-final03-native-20261203')
own=pathlib.Path('/mnt/development/projects/worktrees/Maktabah-otz-final03-spotlight-20261203')
stage=pathlib.Path('/mnt/development/projects/worktrees/Maktabah-otz-final03-target-perf-verify-20261203')
e=pathlib.Path('/mnt/development/projects/evidence/otz-final03-target-generator-20261203')
def git(p,*args,input=None):
 r=subprocess.run(['git','-c','safe.directory='+str(p),'-C',str(p),*args],input=input,capture_output=True)
 if r.returncode: raise RuntimeError(str(args)+' '+r.stderr.decode())
 return r.stdout
assert not stage.exists(),stage
assert not e.exists(),e
head=git(root,'rev-parse','HEAD').decode().strip()
files=['Scripts/CI/system-integration-project.py','Scripts/CI/system-integration-targets.py','Source/ChavrusaText/SystemIntegration/Targets/targets.json','Source/ChavrusaText/SystemIntegration/Targets/engine-sources.txt','Maktabah.xcodeproj/project.pbxproj']
inputs={n:(root/n).read_bytes() for n in files}
assert git(root,'rev-parse','HEAD').decode().strip()==head
assert all((root/n).read_bytes()==b for n,b in inputs.items())
patch=git(own,'diff','--','Scripts/CI/system-integration-targets.py')
assert patch and b'_system_target_phases' in patch
git(root,'worktree','add','--detach','--no-checkout',str(stage),head)
for n,b in inputs.items():
 p=stage/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
git(stage,'apply','--check','-',input=patch)
git(stage,'apply','-',input=patch)
e.mkdir(parents=True)
(e/'cache.patch').write_bytes(patch)
inputdir=e/'inputs';inputdir.mkdir()
for n,b in inputs.items():
 p=inputdir/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
candidate=(stage/'Scripts/CI/system-integration-targets.py').read_bytes()
(e/'candidate-system-integration-targets.py').write_bytes(candidate)
report={'scope':'Actual original project generator only; no Apple build/native acceptance',
 'sourceHead':head,'root':str(root),'isolatedRoot':str(stage),
 'candidateGeneratorSHA256':hashlib.sha256(candidate).hexdigest(),
 'inputFiles':{n:{'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b)} for n,b in inputs.items()},
 'runs':[],'nativeAcceptance':'NOT_RUN'}
(e/'STARTED.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
env=dict(os.environ);env['PYTHONDONTWRITEBYTECODE']='1'
command=['python3','Scripts/CI/system-integration-targets.py']
for run_number in (1,2):
 out=e/('run'+str(run_number)+'.stdout.log');err=e/('run'+str(run_number)+'.stderr.log')
 started=time.monotonic()
 with out.open('wb') as o,err.open('wb') as z:
  process=subprocess.Popen(command,cwd=stage,stdout=o,stderr=z,env=env)
  reason=None
  try:code=process.wait(timeout=180)
  except subprocess.TimeoutExpired:
   process.terminate()
   try:code=process.wait(timeout=10)
   except subprocess.TimeoutExpired:process.kill();code=process.wait()
   reason='timeout'
 result={'run':run_number,'command':command,'cwd':str(stage),'exitCode':code,'reason':reason,
  'seconds':round(time.monotonic()-started,4),'stdout':out.read_text(),'stderr':err.read_text()}
 report['runs'].append(result)
 if code:
  report['status']='GENERATOR_FAILED'
  (e/'RESULT.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
  print(json.dumps(report));raise SystemExit(code if code>0 else 1)
 generated=(stage/'Maktabah.xcodeproj/project.pbxproj').read_bytes()
 result['pbxSHA256']=hashlib.sha256(generated).hexdigest()
 result['schemeSHA256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (stage/'Maktabah.xcodeproj/xcshareddata/xcschemes').glob('*.xcscheme')}
 (e/('generated-run'+str(run_number)+'.pbxproj')).write_bytes(generated)
 (e/'PROGRESS.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
 if run_number==1:
  print(json.dumps({'phase':'first-generation-complete','result':result}),flush=True)
assert report['runs'][0]['pbxSHA256']==report['runs'][1]['pbxSHA256']
assert report['runs'][0]['schemeSHA256']==report['runs'][1]['schemeSHA256']
import importlib.util
sys.dont_write_bytecode=True
spec=importlib.util.spec_from_file_location('project',stage/'Scripts/CI/system-integration-project.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
project=module.Project(stage/'Maktabah.xcodeproj/project.pbxproj')
manifest=json.loads((stage/'Source/ChavrusaText/SystemIntegration/Targets/targets.json').read_text())
engine=[v for v in (stage/manifest['engineSources']).read_text().splitlines() if v.strip() and not v.startswith('#')]
memberships={}
package_ids=set()
for section in ['XCLocalSwiftPackageReference','XCRemoteSwiftPackageReference']:
 body=project.text.split('/* Begin '+section+' section */',1)[1].split('/* End '+section+' section */',1)[0]
 package_ids.update(re.findall(r'(?m)^\s*([A-F0-9]{24}) /\*',body))
for definition in manifest['targets']:
 name=definition['name'];target_id,target=project.target(name)
 details={'targetID':target_id,'bundleIdentifier':definition['bundleIdentifier'],'sources':sorted(set(engine+definition['sources'])),'resources':sorted(set(definition['resources'])),'packages':definition['packages']}
 for role,key in [('Sources','sources'),('Resources','resources')]:
  phase=re.search(r'([A-F0-9]{24}) /\* '+role+r' \*/',target).group(1)
  block=project.block(phase).group()
  actual=re.findall(r'(?m)^\t{4}([A-F0-9]{24})\b',block)
  expected=[project.identifier('build:'+target_id+':'+path) for path in details[key]]
  assert len(actual)==len(set(actual))==len(expected),(name,role,'count',len(actual),len(expected))
  assert set(actual)==set(expected),(name,role,'membership')
  details[key+'Count']=len(actual)
 products=re.search(r'(?ms)packageProductDependencies = \((.*?)\);',target).group(1)
 actual=re.findall(r'(?m)^\t{4}([A-F0-9]{24})\b',products)
 expected=[project.identifier('package-product:'+target_id+':'+v) for v in definition['packages']]
 assert len(actual)==len(set(actual))==len(expected) and set(actual)==set(expected),(name,'package membership')
 bindings={}
 for product,identifier in zip(definition['packages'],expected):
  block=project.block(identifier).group()
  package_id=re.search(r'\bpackage = ([A-F0-9]{24});',block).group(1)
  assert package_id in package_ids,(name,product,'dangling package',package_id)
  bindings[product]=package_id
 details['packageBindings']=bindings
 for config in ('Debug','Release'):
  identifier=project.identifier('config:'+name+':'+config);block=project.block(identifier).group()
  assert 'PRODUCT_BUNDLE_IDENTIFIER = '+json.dumps(definition['bundleIdentifier'])+';' in block
  assert 'CODE_SIGN_ENTITLEMENTS = '+json.dumps(definition['entitlements'])+';' in block
  assert 'APPLICATION_EXTENSION_API_ONLY = "YES";' in block
 memberships[name]=details
report['status']='FOUR_TARGET_GENERATION_IDEMPOTENT_MEMBERSHIPS_VERIFIED'
report['idempotentPBXAndSchemes']=True;report['memberships']=memberships
report['generatedPBX']={'path':str(stage/'Maktabah.xcodeproj/project.pbxproj'),'sha256':hashlib.sha256((stage/'Maktabah.xcodeproj/project.pbxproj').read_bytes()).hexdigest(),'bytes':(stage/'Maktabah.xcodeproj/project.pbxproj').stat().st_size}
(e/'RESULT.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':report['status'],'sourceHead':head,'candidateGeneratorSHA256':report['candidateGeneratorSHA256'],'generatedPBX':report['generatedPBX'],'runs':report['runs'],'membershipCounts':{n:{k:v for k,v in d.items() if k.endswith('Count')} for n,d in memberships.items()},'evidence':str(e)}))
