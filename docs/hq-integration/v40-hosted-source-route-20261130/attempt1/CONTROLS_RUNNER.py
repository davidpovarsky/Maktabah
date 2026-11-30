#!/usr/bin/env python3
"""Focused portable boundary controls; no Apple/native/network execution."""
from datetime import datetime, timezone
from pathlib import Path
import hashlib, importlib.util, json, platform, sys, unittest
ROOT=Path('/home/ubuntu/otzaria-wave3-v40-hosted-source-20261130')
OUT=ROOT/'docs/hq-integration/v40-hosted-source-route-20261130/attempt1'
NAMES=['Scripts/CI/library_v40_hosted_source.py','Scripts/CI/library-v40-focused-native.py','Scripts/CI/test_library_v40_hosted_source.py']
GUARDS=['Scripts/CI/final_integration_source.py','Scripts/CI/original_editor_mac_projection.py','Scripts/CI/original_editor_sdk_routes.py','Scripts/run-otzaria-native-bootstrap-acceptance.sh']
def pins(names):
 return {n:{'bytes':len((ROOT/n).read_bytes()),'sha256':hashlib.sha256((ROOT/n).read_bytes()).hexdigest()} for n in names}
def cases(suite):
 for case in suite:
  if isinstance(case,unittest.TestSuite):yield from cases(case)
  else:yield case.id()
start=datetime.now(timezone.utc).isoformat()
before=pins(NAMES);guard_before=pins(GUARDS)
spec=importlib.util.spec_from_file_location('v40_hosted_boundary_actual',ROOT/'Scripts/CI/test_library_v40_hosted_source.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
suite=unittest.defaultTestLoader.loadTestsFromModule(module)
ids=list(cases(suite))
with (OUT/'CONTROLS.log').open('x') as output:
 result=unittest.TextTestRunner(stream=output,verbosity=2).run(suite)
same=pins(NAMES)==before and pins(GUARDS)==guard_before
receipt={'schema':'otzaria.v40-hosted-source-route-controls/1','status':'PASS' if result.wasSuccessful() and same else 'FAIL',
 'base_source':'efb765baf793dfc3f81b8fc14e19a3623c3c3838','started_at':start,'finished_at':datetime.now(timezone.utc).isoformat(),
 'host_system':platform.system(),'python':sys.version,'source_inputs':before,'original_verifier_inputs':guard_before,
 'source_inputs_unchanged':same,'tests_run':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
 'skipped':len(result.skipped),'test_ids':ids,'controls_log_sha256':hashlib.sha256((OUT/'CONTROLS.log').read_bytes()).hexdigest(),
 'scope':'Real isolated Git/filesystem; actual original route-receipt validator and projection admission guard. Prior SDK catalogue and unrelated native verifier stages are explicit test doubles.',
 'native_cases_executed':0,'SDK_builds':0,'network_requests':0,'downloads':0,'workflow_dispatches':0,
 'sdk_qualification':False,'v40_native_acceptance':False,'release114_acceptance':False,'testflight_upload':False}
(OUT/'RESULT.json').write_text(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
print(json.dumps(receipt))
if not result.wasSuccessful():print((OUT/'CONTROLS.log').read_text())
raise SystemExit(0 if receipt['status']=='PASS' else 1)
