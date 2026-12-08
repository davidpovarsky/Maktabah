import pathlib,subprocess,json,hashlib,os
w=pathlib.Path('/Users/m1/builds/otz-original-namespace-475cf768/source')
p=w/'Scripts/CI/verify-otzaria-xcode-project.py'
old=p.read_bytes()
needle=b"# from the 19-source manifest; its source ownership remains identical.\n"
assert old.count(needle)==1
updated=old.replace(needle,needle+b"# The reviewed namespace relocation changes only three component source paths;\n# the default graph and these exact four SPM-only source owners are unchanged.\n",1)
pin=b"    'bf1cddbc04fa4e1b803ab22c15be52fc4db805424f18910b29589ca303ab152b',\n"
assert updated.count(pin)==1
updated=updated.replace(pin,pin+b"    '122619661f9b59861717118e18f9109297efb3f501f88aa316d2a154fd44fcdc',\n",1)
assert hashlib.sha256((w/'Package.swift').read_bytes()).hexdigest()=='122619661f9b59861717118e18f9109297efb3f501f88aa316d2a154fd44fcdc'
p.write_bytes(updated)
out=w.parent/'validation02';out.mkdir(exist_ok=False)
py='/opt/homebrew/opt/python@3.12/bin/python3.12'
wrapper="""import pathlib,runpy,sys
from unittest import mock
root=pathlib.Path.cwd()
original=pathlib.Path.read_bytes
def changed(path):
 data=original(path)
 return data+b'\\n' if path==root/'Package.swift' else data
sys.argv=['Scripts/CI/verify-otzaria-xcode-project.py']
with mock.patch.object(pathlib.Path,'read_bytes',changed):
 runpy.run_path(str(root/'Scripts/CI/verify-otzaria-xcode-project.py'),run_name='__main__')
"""
runs=[]
for name,args,env,expected,reason in [
 ('original-reviewed-manifest',[py,'-B',str(p)],dict(os.environ),0,'Verified Maktabah-iOS app/package source ownership'),
 ('unreviewed-single-byte-manifest',[py,'-B','-c',wrapper],dict(os.environ),1,'Root SPM ownership changed'),
 ('component-graph-env-refusal',[py,'-B',str(p)],dict(os.environ,OTZARIA_COMPONENT_SHARED_ROOT=str(w.parent/'unadmitted-component-root')),1,'Root SPM app ownership requires the original non-component package graph')]:
 r=subprocess.run(args,cwd=w,env=env,capture_output=True,text=True)
 (out/(name+'.stdout.log')).write_text(r.stdout);(out/(name+'.stderr.log')).write_text(r.stderr)
 assert r.returncode==expected and reason in r.stdout+r.stderr,(name,r.returncode,r.stdout,r.stderr)
 runs.append({'case':name,'exit_code':r.returncode,'expected_exit_code':expected,'observed_required_reason':reason,'status':'PASS','stdout_sha256':hashlib.sha256(r.stdout.encode()).hexdigest(),'stderr_sha256':hashlib.sha256(r.stderr.encode()).hexdigest()})
result={'status':'REVIEWED_MANIFEST_AND_EXACT_OWNERSHIP_CONTROLS_PASS','reviewed_manifest_sha256':hashlib.sha256((w/'Package.swift').read_bytes()).hexdigest(),'verifier_before_sha256':hashlib.sha256(old).hexdigest(),'verifier_after_sha256':hashlib.sha256(updated).hexdigest(),'allowed_change':'One independently reviewed digest plus scope comment; original predicates and four-file ownership map unchanged','controls':runs,'native_acceptance':False}
(out/'RESULT.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n')
print(json.dumps(result,indent=2))
