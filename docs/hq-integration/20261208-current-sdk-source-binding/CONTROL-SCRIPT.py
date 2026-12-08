import pathlib,subprocess,json,hashlib,sys
w=pathlib.Path('/Users/m1/builds/otz-original-namespace-475cf768/source');out=w.parent/'sdk-source-binding01'/'controls01';out.mkdir(exist_ok=False)
py='/opt/homebrew/opt/python@3.12/bin/python3.12'
tests=[('original-ownership-controls',[py,'-B','Scripts/CI/test_original_editor_application_ownership.py'])]
exact="""import json,pathlib,subprocess,sys
root=pathlib.Path.cwd();sys.path.insert(0,str(root/'Scripts/CI'))
import original_editor_application_ownership as gate
current=json.loads((root/gate.REVIEW['admission']['path']).read_bytes())
previous=json.loads(subprocess.check_output(['git','show','49f107bfcbaab2007eb7f1925fb96f658c35baaf:'+gate.REVIEW['admission']['path']],cwd=root))
assert gate.selected(current) is True
try:
 gate.selected(previous)
except RuntimeError as error:
 assert 'exact explicit source selector' in str(error);reason=str(error)
else:
 raise AssertionError('Historical stale binding was incorrectly accepted')
print(json.dumps({'current_exact_metadata':'PASS','historical_binding':'REFUSED','reason':reason,'native_acceptance':False}))
"""
tests.append(('current-and-historical-binding',[py,'-B','-c',exact]))
rows=[]
for name,args in tests:
 r=subprocess.run(args,cwd=w,capture_output=True,text=True)
 (out/(name+'.stdout.log')).write_text(r.stdout);(out/(name+'.stderr.log')).write_text(r.stderr)
 rows.append({'name':name,'exit_code':r.returncode,'stdout_sha256':hashlib.sha256(r.stdout.encode()).hexdigest(),'stderr_sha256':hashlib.sha256(r.stderr.encode()).hexdigest(),'stdout':r.stdout,'stderr':r.stderr})
 assert r.returncode==0,(name,r.stdout,r.stderr)
result={'status':'ORIGINAL_OWNERSHIP_POLICY_AND_BINDING_CONTROLS_PASS','source_changes':'CURRENT_METADATA_AND_SINGLE_REVIEW_PIN_ONLY','rows':rows,'native_acceptance':False,'new_sdk_runtime_acceptance':False,'app_compile':'NOT_RUN','fixture_boundary':'Original published qualification metadata; symbol/image tests explicitly use fake observation boundaries as documented in the unchanged original suite.'}
(out/'RESULT.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n')
print(json.dumps(result,indent=2))
