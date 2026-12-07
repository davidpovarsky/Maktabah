import pathlib,subprocess,sys,hashlib,json,datetime,time,re
out=pathlib.Path(__file__).parent
review=out.parent/'hq12-supervisor-review02'
paths={'supervisor':review/'supervise-original-hq-debug-app.py','controls':review/'test_supervisor_evidence.py'}
expected={'supervisor':'8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad','controls':'53e31be727eb2dea1a2a15c5347c006157f6016019cba7d50cdb944acaca06a1'}
before={key:hashlib.sha256(path.read_bytes()).hexdigest() for key,path in paths.items()};assert before==expected
started=time.monotonic()
r=subprocess.run([sys.executable,'-B',str(paths['controls'])],cwd=review,capture_output=True,text=True,timeout=240)
text=r.stdout+r.stderr
(out/'controls.log').write_text(text)
names=re.findall(r'^(test_[A-Za-z0-9_]+) \(',text,re.M)
after={key:hashlib.sha256(path.read_bytes()).hexdigest() for key,path in paths.items()}
valid=r.returncode==0 and len(names)==13 and len(set(names))==13 and after==before and 'Ran 13 tests' in text
value={'status':'PASS' if valid else 'FAILED','scope':'HQ12_SUPERVISOR_PHYSICAL_EVIDENCE_AND_OWNED_CHILD_CONTROLS','finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'seconds':time.monotonic()-started,'exit_code':r.returncode,'unique_controls':len(set(names)),'executed_controls':names,'source_hashes':before,'source_unchanged':before==after,'log_sha256':hashlib.sha256((out/'controls.log').read_bytes()).hexdigest(),'platform':sys.platform,'app_build_executed':False,'SDK_compiler_executed':False,'runtime':'NOT_RUN','old_CI_controls_repeated':False,'shared_primitive_controls_repeated':False}
(out/'RESULT.json').write_text(json.dumps(value,indent=2)+'\n')
print(text,flush=True);print(json.dumps(value),flush=True)
raise SystemExit(0 if valid else 1)
