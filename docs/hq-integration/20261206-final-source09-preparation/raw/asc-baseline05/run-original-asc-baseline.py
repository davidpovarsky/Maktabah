from pathlib import Path
import datetime,hashlib,importlib.util,json,os,subprocess,sys
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
OUT=Path(__file__).resolve().parent
SOURCE=ROOT/'Scripts/CI/wait-for-testflight-build.py'
EXPECTED='2bf288ebceb5a6e4e8c2e6818de964462d2ea18e'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert os.getuid()==501
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()==EXPECTED
raw=SOURCE.read_bytes();assert raw==subprocess.check_output(['git','show','HEAD:Scripts/CI/wait-for-testflight-build.py'],cwd=ROOT)
spec=importlib.util.spec_from_file_location('otz_original_testflight_wait',SOURCE);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
original=m.Client;responses=[];counter=0
class RecordingClient(original):
 def get(self,path):
  global counter
  observed=now()
  result=super().get(path)
  counter+=1
  name='GET-%02d.json'%counter
  encoded=(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2)+'\n').encode()
  (OUT/name).write_bytes(encoded)
  responses.append({'method':'GET','path':m.api_path(path),'requested_at':observed,'received_at':now(),'response':name,'bytes':len(encoded),'sha256':hashlib.sha256(encoded).hexdigest(),'request_headers_or_authentication_recorded':False})
  (OUT/'GET-INDEX.json').write_text(json.dumps(responses,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
  return result
m.Client=RecordingClient
for key in ['ASC_KEY_PATH','ASC_KEY_ID','ASC_ISSUER_ID']:assert os.environ.get(key),'Existing ASC helper is missing required setting name '+key
receipt=OUT/'ORIGINAL-VERIFIER-RESULT.json'
sys.argv=[str(SOURCE),'--key-path',os.environ['ASC_KEY_PATH'],'--key-id',os.environ['ASC_KEY_ID'],'--issuer-id',os.environ['ASC_ISSUER_ID'],'--bundle-id','com.davidpovarsky.chavrusatext','--version','1.0.0','--build-number','11301','--internal-group-id','04958ecd-edac-4820-b277-8cc626e1ff64','--require-group-build-relationship','--timeout-seconds','90','--interval-seconds','15','--output',str(receipt)]
start=now();code=m.main()
report={'status':'ORIGINAL_GET_ONLY_VERIFIER_PASS' if code==0 else 'ORIGINAL_GET_ONLY_VERIFIER_FAILED','exit_code':code,'started':start,'finished':now(),'source':EXPECTED,'original_verifier_sha256':hashlib.sha256(raw).hexdigest(),'request_count':len(responses),'group_relationship_required':True,'original_validation_logic_changed':False,'recording_scope':'Successful original Client.get JSON responses only; original same-origin/no-redirect/authentication retained. No request headers, private key, token or credential values captured.','write_requests':0,'new_build_number_allocated':False,'new_build_uploaded':False,'physical_device_acceptance':False,'verifier_result':str(receipt)}
(OUT/'RESULT.json').write_text(json.dumps(report,sort_keys=True,indent=2)+'\n');print(json.dumps(report));raise SystemExit(code)
