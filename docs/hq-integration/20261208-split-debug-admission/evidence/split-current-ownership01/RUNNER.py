import pathlib,subprocess,json,hashlib,datetime,sys,runpy,traceback
r=pathlib.Path('/Users/m1/builds/otz-debug-sdk-admission-492f9042')
out=r/'build/split-current-ownership01';out.mkdir(exist_ok=False)
start=datetime.datetime.now(datetime.timezone.utc).isoformat()
cmd=['/opt/homebrew/bin/python3.12','-B','-m','unittest','-v','test_original_editor_split_application_ownership']
p=subprocess.run(cmd,cwd=r/'Scripts/CI',text=True,capture_output=True)
(out/'test.stdout.log').write_text(p.stdout);(out/'test.stderr.log').write_text(p.stderr)
result={'schema':'otzaria.split-debug-current-ownership-observation/1','started_at':start,'command':cmd,'unit_exit':p.returncode,'git_head':subprocess.check_output(['git','rev-parse','HEAD'],cwd=r,text=True).strip(),'app_acceptance':False,'native_build_executed':False}
try:
 if p.returncode: raise RuntimeError('Current ownership controls failed; inspect raw test stderr')
 sys.path.insert(0,str(r/'Scripts/CI'))
 import test_original_editor_split_application_ownership as controls
 import original_editor_application_ownership as ownership
 c,q,a=controls.metadata()
 distribution=pathlib.Path('/Users/m1/builds/otz-sdk-successor-475cf768/source/build/split-compiler01-work/distribution')
 actualq=(distribution/'QUALIFICATION.json').read_bytes()
 assert hashlib.sha256(actualq).hexdigest()==c['qualification_sha256']
 assert json.loads(actualq)==q
 proof=ownership.distribution_proof(c,json.loads(actualq),a,distribution,controls.CONTRACT)
 proof_path=out/'ACTUAL-DISTRIBUTION-OWNERSHIP.json';proof_path.write_text(json.dumps(proof,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
 result.update(status='PASS_CURRENT_ADMISSION_AND_ACTUAL_ORIGINAL_LOGGING_IMAGES',unit_cases=9,actual_distribution=str(distribution),qualification_sha256=hashlib.sha256(actualq).hexdigest(),distribution_proof_sha256=hashlib.sha256(proof_path.read_bytes()).hexdigest())
 routes=runpy.run_path(str(r/'Scripts/CI/original_editor_sdk_routes.py'))
 expected=routes['packet_members'](c)
 members={}
 for rel,claimed in expected.items():
  path=r/rel
  assert path.is_file() and not path.is_symlink() and path.resolve()==path
  rec={'bytes':path.stat().st_size,'sha256':hashlib.file_digest(path.open('rb'),'sha256').hexdigest()}
  assert all(rec[k]==v for k,v in claimed.items()),rel
  members[rel]=rec
 manifest={'schema':'otzaria.local-sdk-transport-packet/1','admission_sha256':hashlib.sha256((r/controls.REVIEW['admission']['path']).read_bytes()).hexdigest(),'files':members}
 packet=r/'build/original-editor-split-debug-917570b6/PACKET.json'
 assert not packet.exists()
 packet.write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
 result['packet']={'path':str(packet),'sha256':hashlib.sha256(packet.read_bytes()).hexdigest(),'bytes':packet.stat().st_size,'files':len(members),'payload_bytes':sum(x['bytes'] for x in members.values())}
except Exception as exc:
 result.update(status='FAIL',error=str(exc),traceback=traceback.format_exc())
result['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat()
result['logs']={name:{'bytes':(out/name).stat().st_size,'sha256':hashlib.sha256((out/name).read_bytes()).hexdigest()} for name in ['test.stdout.log','test.stderr.log']}
(out/'RESULT.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
print(json.dumps(result,sort_keys=True))
sys.exit(0 if result['status'].startswith('PASS') else 1)
