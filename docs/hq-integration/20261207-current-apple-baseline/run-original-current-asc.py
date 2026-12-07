from pathlib import Path
import datetime,hashlib,importlib.util,json,os,subprocess,sys,urllib.parse
ROOT=Path('/Users/m1/builds/otz-resume-integration-e4c21e0a')
OUT=Path(__file__).resolve().parent
SOURCE=ROOT/'Scripts/CI/wait-for-testflight-build.py'
EXPECTED='552ec1d1caed70ea122f296eeb25d570a5d50602'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert os.getuid()==501
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()==EXPECTED
raw=SOURCE.read_bytes()
assert hashlib.sha256(raw).hexdigest()=='8f2e997aaa0246ef3ab379d422dc58c25a986c084914ba17e328772cd581c4b2'
assert raw==subprocess.check_output(['git','show','HEAD:Scripts/CI/wait-for-testflight-build.py'],cwd=ROOT)
spec=importlib.util.spec_from_file_location('otz_original_testflight_wait',SOURCE);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
responses=[]
class RecordingClient(m.Client):
 def get(self,path):
  observed=now();result=super().get(path);name='GET-%02d.json'%(len(responses)+1)
  encoded=(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2)+'\n').encode()
  (OUT/name).write_bytes(encoded)
  responses.append({'method':'GET','path':m.api_path(path),'requested_at':observed,'received_at':now(),'response':name,'bytes':len(encoded),'sha256':hashlib.sha256(encoded).hexdigest(),'request_headers_or_authentication_recorded':False})
  (OUT/'GET-INDEX.json').write_text(json.dumps(responses,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
  return result
for key in ['ASC_KEY_PATH','ASC_KEY_ID','ASC_ISSUER_ID']:assert os.environ.get(key),'Existing ASC helper missing setting name '+key
client=RecordingClient(Path(os.environ['ASC_KEY_PATH']),os.environ['ASC_KEY_ID'],os.environ['ASC_ISSUER_ID'])
start=now();result={'started':start,'source':EXPECTED,'original_verifier_sha256':hashlib.sha256(raw).hexdigest(),'write_requests':0,'new_build_number_allocated':False,'new_build_uploaded':False,'physical_device_acceptance':False}
code=1
try:
 baseline=m.query(client,'com.davidpovarsky.chavrusatext','1.0.0','11301',internal_group_id='04958ecd-edac-4820-b277-8cc626e1ff64',require_group_build_relationship=True)
 assert baseline is not None
 m.write_result(OUT/'ORIGINAL-VERIFIER-RESULT.json',baseline)
 query=urllib.parse.urlencode({'filter[app]':baseline['appId'],'sort':'-uploadedDate','limit':'20','fields[builds]':'version,uploadedDate,processingState,expired,preReleaseVersion,app','include':'preReleaseVersion,app','fields[preReleaseVersions]':'version,platform','fields[apps]':'bundleId'})
 latest=client.get('/v1/builds?'+query)
 assert isinstance(latest.get('data'),list)
 for row in latest['data']:
  m.resource(row,'builds');assert m.related_id(row,'app','apps')==baseline['appId']
 result.update(baseline=baseline,latest_twenty=[{'id':r['id'],**m.attributes(r)} for r in latest['data']],latest_page_has_older=bool(latest.get('links',{}).get('next')),status='ORIGINAL_GET_ONLY_CURRENT_BASELINE_AND_LATEST_OBSERVED',original_validation_logic_changed=False)
 code=0 if baseline['processingState']=='VALID' and baseline['verificationState']=='VERIFIED' else 1
except Exception as e:
 result.update(status='READ_ONLY_ASC_CHECK_FAILED',error_type=type(e).__name__,error=str(e)[:700])
finally:
 assert SOURCE.read_bytes()==raw
 result.update(exit_code=code,finished=now(),request_count=len(responses))
 (OUT/'RESULT.json').write_text(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
 print(json.dumps(result,ensure_ascii=False))
raise SystemExit(code)
