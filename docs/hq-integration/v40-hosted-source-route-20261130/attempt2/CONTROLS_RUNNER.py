#!/usr/bin/env python3
"""Only the corrected preparation provenance and directly affected regression."""
from datetime import datetime, timezone
from pathlib import Path
import hashlib, importlib.util, json, platform, sys, unittest
ROOT=Path('/home/ubuntu/otzaria-wave3-v40-hosted-source-20261130')
OUT=ROOT/'docs/hq-integration/v40-hosted-source-route-20261130/attempt2'
PRIOR=ROOT/'docs/hq-integration/v40-hosted-source-route-20261130/attempt1/RESULT.json'
NAMES=['Scripts/CI/library_v40_hosted_source.py','Scripts/CI/library-v40-focused-native.py','Scripts/CI/test_library_v40_hosted_source.py']
GUARDS=['Scripts/CI/final_integration_source.py','Scripts/CI/original_editor_mac_projection.py','Scripts/CI/original_editor_sdk_routes.py','Scripts/run-otzaria-native-bootstrap-acceptance.sh']
def pins(names):
 return {n:{'bytes':len((ROOT/n).read_bytes()),'sha256':hashlib.sha256((ROOT/n).read_bytes()).hexdigest()} for n in names}
start=datetime.now(timezone.utc).isoformat()
before=pins(NAMES);guard_before=pins(GUARDS)
prior=hashlib.sha256(PRIOR.read_bytes()).hexdigest()
if prior!='2f3552f86e38dc61cd73854a9016f0e764fc476c60bc687fc32429bbb23c165d':
 raise RuntimeError('Original first-run receipt changed')
spec=importlib.util.spec_from_file_location('v40_hosted_provenance_actual',ROOT/'Scripts/CI/test_library_v40_hosted_source.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
names=['test_linux_prepare_only_reports_source_preparation_and_actual_host',
       'test_hosted_provenance_is_truthful_and_never_claims_authenticated_job_admission']
suite=unittest.TestSuite(module.CurrentV40Route(name) for name in names)
ids=[case.id() for case in suite]
with (OUT/'CONTROLS.log').open('x') as output:
 result=unittest.TextTestRunner(stream=output,verbosity=2).run(suite)
same=pins(NAMES)==before and pins(GUARDS)==guard_before
receipt={'schema':'otzaria.v40-hosted-source-provenance-followup/1','status':'PASS' if result.wasSuccessful() and same else 'FAIL',
 'base_source':'efb765baf793dfc3f81b8fc14e19a3623c3c3838','started_at':start,'finished_at':datetime.now(timezone.utc).isoformat(),
 'host_system':platform.system(),'python':sys.version,'source_inputs':before,'original_verifier_inputs':guard_before,
 'source_inputs_unchanged':same,'tests_run':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
 'skipped':len(result.skipped),'test_ids':ids,'controls_log_sha256':hashlib.sha256((OUT/'CONTROLS.log').read_bytes()).hexdigest(),
 'prior_result_sha256':prior,'prior_result_relabelled':False,
 'scope':'Only corrected Linux prepare-only provenance and the directly affected original hosted/native provenance control. Existing 15-control receipt remains bound to its original source bytes.',
 'native_cases_executed':0,'SDK_builds':0,'network_requests':0,'downloads':0,'workflow_dispatches':0,
 'sdk_qualification':False,'v40_native_acceptance':False,'release114_acceptance':False,'testflight_upload':False}
with (OUT/'RESULT.json').open('x') as output:output.write(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
print(json.dumps(receipt))
if not result.wasSuccessful():print((OUT/'CONTROLS.log').read_text())
raise SystemExit(0 if receipt['status']=='PASS' else 1)
