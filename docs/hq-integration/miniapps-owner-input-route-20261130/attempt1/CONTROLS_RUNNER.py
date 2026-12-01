#!/usr/bin/env python3
"""Actual portable controls; host and GitHub observations are explicit doubles."""
from datetime import datetime, timezone
import hashlib, importlib.util, json, platform, subprocess, sys, unittest
from pathlib import Path
ROOT = Path('/home/ubuntu/otzaria-wave1-miniapps-owner-route-20261130')
OUT = ROOT / 'docs/hq-integration/miniapps-owner-input-route-20261130/attempt1'
PATHS = ["Scripts/CI/miniapps_private_input_routes.py","Scripts/CI/test_miniapps_private_input_routes.py","Scripts/CI/restore-miniapps-private-producer.py","Scripts/CI/run-current-miniapps-native.py","Scripts/CI/test-retain-current-miniapps-final-evidence.py","Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-final-completion.inputs.json",".github/workflows/otzaria-current-miniapps-native.yml"]
def snapshot():
 return {p:{'bytes':len((ROOT/p).read_bytes()),'sha256':hashlib.sha256((ROOT/p).read_bytes()).hexdigest()} for p in PATHS}
def load(name, filename):
 spec=importlib.util.spec_from_file_location(name, ROOT/'Scripts/CI'/filename)
 module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module
def cases(suite):
 for item in suite:
  if isinstance(item, unittest.TestSuite):yield from cases(item)
  else:yield item.id()
started=datetime.now(timezone.utc).isoformat()
before=snapshot()
suite=unittest.TestSuite()
new=load('owner_routes_actual','test_miniapps_private_input_routes.py')
suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(new.PrivateInputRoutes))
caller=load('owner_routes_caller','test_current_miniapps_runner.py')
suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(caller.ExistingBuildControls))
suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(caller.FailureRetentionControls))
transport=load('owner_routes_transport','test_miniapps_private_transport.py')
suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(transport.PrivateMiniAppsTransport))
selector=load('owner_routes_selector','test_miniapps_producer_routes.py')
suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(selector.ProducerRoutes))
workflow=load('owner_routes_workflow','test-retain-current-miniapps-final-evidence.py')
suite.addTest(workflow.FinalMiniAppsTests('test_workflow_opt_in_preserves_default_and_dispatches_only_literal_retainer_commands'))
selected=list(cases(suite))
with (OUT/'CONTROLS.log').open('x') as log:
 result=unittest.TextTestRunner(stream=log,verbosity=2).run(suite)
after=snapshot()
same=before==after
value={'schema':'otzaria.miniapps-owner-input-route-controls/1',
 'status':'PASS' if result.wasSuccessful() and same else 'FAIL',
 'started_at':started,'finished_at':datetime.now(timezone.utc).isoformat(),
 'base_source':'97ed7adc89be7ae809ed05b9f2661291ee69d616',
 'worktree':str(ROOT),'host_system':platform.system(),'python':sys.version,
 'tests_run':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
 'skipped':len(result.skipped),'test_ids':selected,'source_inputs':before,
 'source_inputs_unchanged':same,'original_hosted_config_sha256':hashlib.sha256((ROOT/'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json').read_bytes()).hexdigest(),
 'controls_log_sha256':hashlib.sha256((OUT/'CONTROLS.log').read_bytes()).hexdigest(),
 'native_cases_executed':0,'SDK_builds':0,'network_requests':0,'downloads':0,'runner_registrations':0,
 'synthetic_scope':'Explicit GitHub/host metadata doubles plus actual isolated Git/filesystem and original Python predicates only',
 'sdk_acceptance':False,'miniapps_native_acceptance':False,'testflight_upload':False}
(OUT/'RESULT.json').write_text(json.dumps(value,sort_keys=True,indent=2)+'\n')
print(json.dumps(value))
if not result.wasSuccessful():print((OUT/'CONTROLS.log').read_text())
raise SystemExit(0 if value['status']=='PASS' else 1)
