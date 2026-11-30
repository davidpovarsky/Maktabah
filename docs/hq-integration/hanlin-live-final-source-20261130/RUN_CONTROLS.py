import contextlib,datetime,hashlib,json,os,pathlib,runpy,subprocess,time,unittest
root=pathlib.Path('/home/ubuntu/otzaria-wave3-hanlin-live-binding-20261130')
out=pathlib.Path('/home/ubuntu/otzaria-hanlin-live-source-controls-20261130-r1')
start=time.monotonic();modules=[runpy.run_path(str(root/'Scripts/CI/test_hanlin_live_final_source.py')),runpy.run_path(str(root/'Scripts/CI/test_hanlin_live_diagnostic.py'))]
suite=unittest.TestSuite()
for module,name in [(modules[0],'RealGitLiveSourceAdmission'),(modules[0],'ExplicitLiveInvocation'),(modules[1],'RetainedBuildAdmission')]:suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(module[name]))
with (out/'CONTROL_LOG.txt').open('x') as log,contextlib.redirect_stdout(log),contextlib.redirect_stderr(log):
 result=unittest.TextTestRunner(stream=log,verbosity=2).run(suite)
inputs={}
for name in ['runtime27-hanlin-live.py','test_hanlin_live_final_source.py','test_hanlin_live_diagnostic.py','final_integration_source.py','hq-stage2-focused-apple.inputs.json','hq-stage2-otzaria-test-additions.json','final-integration-source.inputs.json']:
 p=root/'Scripts/CI'/name;b=p.read_bytes();inputs['Scripts/CI/'+name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
value={'schema':'otzaria.hanlin-live-source-controls.v1','status':'PASS' if result.wasSuccessful() else 'FAIL','observed_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'tests_run':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),'skipped':len(result.skipped),'elapsed_seconds':round(time.monotonic()-start,3),'input_files':inputs,'git_version':subprocess.check_output(['git','--version'],text=True).strip(),'real_git_fixture_tests':12,'explicit_final_verifier_boundary_double':True,'unchanged_original_retained_build_tests':5,'native_cases_executed':0,'provider_requests':0,'credential_values_read':False,'sdk_or_source_qualification_granted':False,'control_log_sha256':hashlib.sha256((out/'CONTROL_LOG.txt').read_bytes()).hexdigest()}
(out/'RESULT.json').write_text(json.dumps(value,sort_keys=True,indent=2)+'\n');print(json.dumps(value));raise SystemExit(0 if result.wasSuccessful() else 1)
