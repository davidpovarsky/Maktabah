import datetime,hashlib,importlib.util,json,pathlib,sys,unittest,platform
root=pathlib.Path('/home/ubuntu/otzaria-wave1-full-v40-hosted-20261130')
out=pathlib.Path(__file__).parent
sys.path.insert(0,str(root/'Scripts/CI'))
paths=['Scripts/CI/current_full_v40_hosted.py','Scripts/CI/retain-current-full-v40-evidence.py','Scripts/CI/test_current_full_v40_hosted.py','.github/workflows/otzaria-current-full-v40-native.yml']
records={p:{'bytes':len((root/p).read_bytes()),'sha256':hashlib.sha256((root/p).read_bytes()).hexdigest()} for p in paths}
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
suite=unittest.TestSuite([unittest.defaultTestLoader.loadTestsFromName(name) for name in ['test_current_full_v40_hosted.ProcessOwnership.test_many_surviving_groups_cannot_extend_absolute_drain_budget','test_current_full_v40_hosted.ProcessOwnership.test_cleanup_exception_does_not_restart_drain_allowance','test_current_full_v40_hosted.ReviewedBoundaryRegressions']])
result=unittest.TextTestRunner(verbosity=2).run(suite)
receipt={'schema':'otzaria.full-v40-hosted.portable-controls/1','status':'PASS' if result.wasSuccessful() else 'FAIL','source_inputs':records,'started_at':started,'finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'tests':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),'skipped':len(result.skipped),'host':platform.system(),'scope':'Actual Git/filesystem/portable owned-process controls; synthetic GitHub/phase transport metadata only','apple_commands_executed':0,'native_cases_executed':0,'sdk_downloads':0,'network_calls':0,'workflow_dispatches':0,'native_acceptance':False}
(out/'RESULT.json').write_text(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
raise SystemExit(0 if result.wasSuccessful() else 1)
