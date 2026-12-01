#!/usr/bin/env python3
"""Bounded real-Git proposal controls; all actual profiles remain unfinalized."""
from datetime import datetime, timezone
from pathlib import Path
import hashlib, importlib.util, json, platform, sys, traceback, unittest
ROOT=Path('/home/ubuntu/otzaria-wave3-v40-profile-preparation-20261130')
OUT=ROOT/'docs/hq-integration/v40-profile-proposal-20261130/attempt1'
NAMES=['Scripts/CI/prepare-reader-full-v40-profile.py','Scripts/CI/test_prepare_reader_full_v40_profile.py']
GUARDS=['Scripts/CI/reader-full-v40-ui-observation.py','Scripts/CI/reader-full-v32-ui-observation.py','Scripts/CI/final_integration_source.py','Scripts/CI/original_editor_sdk_routes.py','Scripts/CI/reader-full-v40-ui-observation.inputs.json']
def pins(names):
 return {n:{'bytes':len((ROOT/n).read_bytes()),'sha256':hashlib.sha256((ROOT/n).read_bytes()).hexdigest()} for n in names}
def ids(suite):
 for case in suite:
  if isinstance(case,unittest.TestSuite):yield from ids(case)
  else:yield case.id()
started=datetime.now(timezone.utc).isoformat(); before=pins(NAMES); original=pins(GUARDS)
result=None;cases=[];setup_error=None
with (OUT/'CONTROLS.log').open('x') as log:
 try:
  spec=importlib.util.spec_from_file_location('v40_profile_proposal_actual',ROOT/NAMES[1])
  module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
  suite=unittest.defaultTestLoader.loadTestsFromModule(module);cases=list(ids(suite))
  result=unittest.TextTestRunner(stream=log,verbosity=2).run(suite)
 except BaseException as error:
  setup_error=type(error).__name__;traceback.print_exc(file=log)
same=pins(NAMES)==before and pins(GUARDS)==original
passed=result is not None and result.wasSuccessful() and same and setup_error is None
receipt={'schema':'otzaria.full-v40.profile-proposal-controls/1','status':'PASS' if passed else 'FAIL',
 'base_source':'734ee587667b1c80054ce6c0407c303f9463403d','started_at':started,'finished_at':datetime.now(timezone.utc).isoformat(),
 'host_system':platform.system(),'python':sys.version,'source_inputs':before,'original_inputs':original,
 'source_inputs_unchanged':same,'tests_run':result.testsRun if result else 0,
 'failures':len(result.failures) if result else 0,'errors':len(result.errors) if result else 1,
 'skipped':len(result.skipped) if result else 0,'setup_error':setup_error,'test_ids':cases,
 'controls_log_sha256':hashlib.sha256((OUT/'CONTROLS.log').read_bytes()).hexdigest(),
 'required_extension_contract_sha256':'50cb6ae296ceb4f0078f7a0883d52974027a590dba491317f4c933fef7221fd7',
 'scope':'Real isolated Git ancestry, product trees and committed source bytes. Actual unchanged v40 load_core/source_context(require_frozen=True) executes. Prior full-final-source/SDK qualification is an explicitly named double in synthetic test repositories; production calls remain mandatory.',
 'actual_integration_profile_generated':False,'actual_profile_unchanged':same,
 'native_cases_executed':0,'SDK_builds':0,'network_requests':0,'downloads':0,'workflow_dispatches':0,
 'sdk_qualification':False,'v40_native_acceptance':False,'release114_acceptance':False,'testflight_upload':False}
with (OUT/'RESULT.json').open('x') as stream:stream.write(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
print(json.dumps(receipt))
if not passed:print((OUT/'CONTROLS.log').read_text())
raise SystemExit(0 if passed else 1)
