from pathlib import Path
import os,sys,json,hashlib,datetime,subprocess
B=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5")
P=B/"original-editor-producer";C=B/"original-editor-package-cache-control"
X=C/"Tools/OriginalEditor/ApplicationRelease";out=Path(__file__).parent
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
env_path=B/"original-editor-cohort-review/native-debug02-preparation-resume01/environment.json"
assert sha(env_path)=="050997fd8bf5962e3cfcc3043f52640c8a052fef2f66f9756348bffc98b27945"
original=json.loads(env_path.read_bytes())
keys=["OTZARIA_APPLICATION_REVIEW_BASELINE","OTZARIA_REVIEWED_SDK_BASELINE","OTZARIA_APPLICATION_SDK_VALIDATOR","OTZARIA_APPLICATION_SDK_PROOF","OTZARIA_APPLICATION_SDK_SOURCE"]
for k in keys:
 p=Path(original[k]);assert p.is_absolute() and p.resolve(strict=True)==p and not p.is_symlink()
 os.environ[k]=str(p)
os.environ.update(DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",PYTHONDONTWRITEBYTECODE="1",GIT_TERMINAL_PROMPT="0",GIT_OPTIONAL_LOCKS="0",GIT_ATTR_NOSYSTEM="1")
os.environ.pop("GIT_NO_LAZY_FETCH",None)
for key in ["GITHUB_SHA","GITHUB_RUN_ID","GITHUB_RUN_ATTEMPT"]:assert not os.environ.get(key)
for p in [P/"Tools/Hanlin",P/"Tools/OriginalEditor/SharedRuntime",P/"Tools/OriginalEditor",X]:sys.path.insert(0,str(p))
expected_files={"run_release.py":"94e6699b422ff8e08f1505ea9bd7d138f9b620d72a64d11509748ea28d9e6b79","release_contract.py":"7deff31fd0fdfb34f57df314be46da341da977c5fca6caf189d933f6d2b7dd51","CONTROL_ADAPTATION.json":"cde9739f0bd520dc9708259fac5f921de4254cf0a9e11577d6799a058e42754e","archived_packet_inputs.py":"e94586c70182fcedc4ed799e878ba0b8eaecc06078ba69c474eb53a696f78df4"}
assert {n:sha(X/n) for n in expected_files}==expected_files
from release_contract import controller_observation,admit_original_owner,verify_original_helpers
from archived_packet_inputs import debug_control_binding
control=controller_observation(C)
assert control["sha"]=="a4a52fb9d335420b429ec29b6046d10bbaab32e3" and control["tree"]=="9e5bd7cf5b6d1c341c8719a6c6996b3062c28efb"
assert hashlib.sha256(json.dumps(control["files"],sort_keys=True,separators=(",",":")).encode()).hexdigest()=="19f754af0fb480b0de17b02e981d325a5a8fe96401db929d1802ae380a2820d8"
helpers=verify_original_helpers(P,C)
E5=P/"build/application50b-postbuild03-evidence"
Q=P/"build/application50b-debug02-work/distribution/QUALIFICATION.json"
QSHA="dd0a210540d3056170c30f07aa524012e5e906cad64ed98f1bc580ef9fd4198c"
EXECSHA="a3c6c4a744b680a2705b59bc0157632ac3ad01e0b1e5ce360ac01f6983bce4c2"
ABISHA="8cbdf461729df36bfb63b3d39dbfdec9155d966499d5380dbe61d12f065168b1"
before,heart,environment=admit_original_owner(P,E5/"local-execution.json",EXECSHA,E5/"source-before.json",E5/"original-native-adoption.json",ABISHA,Q,QSHA,"f34d0ffecf613c1219ac5bab00ae2bde2ca03507")
binding=debug_control_binding(Q,QSHA,before)
assert controller_observation(C)==control
assert {n:sha(X/n) for n in expected_files}==expected_files
old=B/"original-editor-cohort-review/application50b-release-iphonesimulator-e4c21e0a-post-debug-custody-01-supervision/RESULT.json"
assert sha(old)=="2c30a3dde543cccaa6d34cb637f99fd1373c968b4548eb33110c7dfb13a3d06a"
prior=json.loads(old.read_bytes());assert prior["status"]=="HOLD" and prior["package_route"]=="ORIGINAL_COLD_RESOLUTION_NO_SUBSTITUTED_SEED"
argv=list(prior["command"]);name="application50b-release-iphonesimulator-9227dcfc01"
for flag,suffix in [("--evidence","-evidence"),("--work","-work")]:
 target=P/"build"/(name+suffix);assert not os.path.lexists(target);argv[argv.index(flag)+1]=str(target)
assert "--package-cache-seed" not in argv
input_flags=["--abi-execution","--abi-source-before","--abi-receipt","--simulator-qualification","--archived-component","--archived-verification"]
inputs={flag:{"path":argv[argv.index(flag)+1],"sha256":sha(Path(argv[argv.index(flag)+1])),"bytes":Path(argv[argv.index(flag)+1]).stat().st_size} for flag in input_flags}
wrapper=B/"original-editor-cohort-review/native-debug02/bin/xcodebuild"
assert sha(wrapper)=="74d75ef3ffcb0637f4f5c6889fdc732c1a025cd88e14d6e3b79feebea36aae88"
plan={"schema":"otzaria.original-release-executable-phase/1","status":"SOURCE_AND_ORIGINAL_DEBUG_OWNER_VERIFIED_NATIVE_NOT_RUN","source_sha":before["head_sha"],"control_sha":control["sha"],"control_tree":control["tree"],"control_files_sha256":"19f754af0fb480b0de17b02e981d325a5a8fe96401db929d1802ae380a2820d8","original_held_attempt_sha256":sha(old),"command":argv,"original_source_input_environment":{"path":str(env_path),"sha256":sha(env_path),"selected_keys":keys},"xcode_wrapper":{"path":str(wrapper),"sha256":sha(wrapper)},"immutable_inputs":inputs,"package_route":"ORIGINAL_COLD_RESOLUTION_NO_SUBSTITUTED_SEED","incremental_budget_bytes":24*1024**3,"os_margin_bytes":4*1024**3,"fresh_actual_peer_forecasts_required":True,"new_execution_descriptor":"ORIGINAL_RUNNER_CREATES_NEW_LOCAL_UUID","expected_original_debug_owner":before["run_id"],"source_is_original_host_bound":True,"native_compiler_executed":False}
(out/"EXECUTABLE-PHASE.json").write_text(json.dumps(plan,indent=2)+"\n")
(out/"CONTROLLER-OBSERVATION.json").write_text(json.dumps(control,indent=2)+"\n")
(out/"ORIGINAL-OWNER-ADMISSION.json").write_text(json.dumps({"source":before["head_sha"],"source_observation_sha256":sha(E5/"source-before.json"),"original_owner":before["execution_identity"],"admitted_heart":heart,"debug_control":binding},indent=2)+"\n")
value={"status":"PASS_ORIGINAL_RELEASE_SOURCE_AND_OWNER_ADMISSION","finished_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"source":before["head_sha"],"control":control["sha"],"controls_observed":len(control["files"]),"original_helpers_verified":len(helpers),"working_source_unchanged":True,"original_debug_owner":before["run_id"],"source_observation_sha256":sha(E5/"source-before.json"),"executable_phase_sha256":sha(out/"EXECUTABLE-PHASE.json"),"native_compiler_executed":False,"SDK_Release":"NOT_RUN","runtime":"NOT_RUN"}
(out/"RESULT.json").write_text(json.dumps(value,indent=2)+"\n")
print(json.dumps(value),flush=True)
