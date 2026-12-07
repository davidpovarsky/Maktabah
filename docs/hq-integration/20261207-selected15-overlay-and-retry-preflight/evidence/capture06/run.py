import pathlib,runpy,json,datetime,hashlib,sys
root=pathlib.Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
out=pathlib.Path(__file__).parent
module=runpy.run_path('/Users/m1/builds/otz-hq11-shared-contract-9227dcfc/Scripts/CI/prepared_compile_retry.py')
assert hashlib.sha256(pathlib.Path('/Users/m1/builds/otz-hq11-shared-contract-9227dcfc/Scripts/CI/prepared_compile_retry.py').read_bytes()).hexdigest()=='b8da910fc60eefadaaa7be4f4ee34bba7dec114717334019afb77082905792e8'
capture=module['capture'](root,'build/hq11-preserved-9227dcfc04')
(out/'CAPTURE.json').write_text(json.dumps(capture,indent=2)+'\n')
print(json.dumps(capture),flush=True)
prior=json.loads((root/'build/hq-stage2/result.json').read_bytes())
config=json.loads((root/'Scripts/CI/hq-stage2-focused-apple.inputs.json').read_bytes())
before=hashlib.sha256((root/'build/hq-stage2/result.json').read_bytes()).hexdigest()
value,observed,regenerate=module['inspect'](root,capture['manifest'],capture['sha256'],config,prior,prior['original_editor_distribution']['admission_path'])
module['validate_command']({'value':value},prior['commands'][-1])
sdk_helper=pathlib.Path(sys.modules['original_editor_saved_body_abi'].__file__).resolve()
assert sdk_helper==root/'Scripts/CI/original_editor_saved_body_abi.py'
negative=[]
try:
 module['inspect'](root,capture['manifest'],'0'*64,config,prior,prior['original_editor_distribution']['admission_path'])
except RuntimeError as error:negative.append(str(error))
else:raise AssertionError('Changed manifest hash admitted')
try:
 module['validate_command']({'value':value},prior['commands'][-1]+['-skipMacroValidation'])
except RuntimeError as error:negative.append(str(error))
else:raise AssertionError('Changed compiler command admitted')
after=hashlib.sha256((root/'build/hq-stage2/result.json').read_bytes()).hexdigest()
assert before==after
result={'status':'UNCHANGED_SOURCE_READ_ONLY_RETRY_ADMISSION_PASS','finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'capture':capture,'prior_build_sha256':before,'source_sha':prior['checkout_sha'],'prior_build_status':prior['status'],
 'original_source_and_preparation_unchanged':True,'verified_prepared_entries':len(value['prepared_inventory']),
 'verified_retained_evidence_entries':len(value['evidence_inventory']),'preparation_producers':value['preparation_producers'],'retry_helper_sha256':value['helper_sha256'],'compiler_command_exact':True,
 'original_sdk_import_path':str(sdk_helper),'original_sdk_import_sha256':hashlib.sha256(sdk_helper.read_bytes()).hexdigest(),
 'rejected_controls':negative,'new_source_admitted':False,'app_build_executed':False,'runtime':'NOT_RUN'}
(out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result),flush=True)
