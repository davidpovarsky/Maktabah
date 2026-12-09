#!/usr/bin/env python3
"""Run original WorkflowContract only; never execute a workflow or native build."""
import hashlib, importlib.util, json, pathlib, subprocess, sys, unittest
root=pathlib.Path(__file__).resolve().parents[3]
# This runner is archived under docs/hq-integration/<scope>.
test=root/'Scripts/CI/test-normal-ios-toolchain.py'
source_ref=sys.argv[1] if len(sys.argv)>1 else 'working'
output=pathlib.Path(sys.argv[2])
spec=importlib.util.spec_from_file_location('original_normal_ios_controls',test)
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
module.WORKFLOW_TEXT=(module.git_text(source_ref,module.WORKFLOW) if source_ref!='working'
                      else (root/module.WORKFLOW).read_text())
suite=unittest.defaultTestLoader.loadTestsFromTestCase(module.WorkflowContract)
result=unittest.TextTestRunner(verbosity=2,resultclass=module.Result).run(suite)
report={'status':'PASS_SOURCE_CONTRACT_ONLY' if result.wasSuccessful() else 'FAIL_SOURCE_CONTRACT',
        'source_ref':source_ref,'test_methods_run':result.testsRun,'passed_methods':result.passed,
        'failures':[(case.id(),detail) for case,detail in result.failures],
        'errors':[(case.id(),detail) for case,detail in result.errors],
        'workflowSHA256':hashlib.sha256(module.WORKFLOW_TEXT.encode()).hexdigest(),
        'testSHA256':hashlib.sha256(test.read_bytes()).hexdigest(),
        'native_executed':0,'sdk_materialized':0,
        'boundary':'Parsed actual workflow; executed only its small placeholder step in private temporary files. Native/source installer is not dispatched.'}
output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps({key:report[key] for key in ['status','source_ref','test_methods_run','native_executed','sdk_materialized']}))
sys.exit(0 if result.wasSuccessful() else 1)
