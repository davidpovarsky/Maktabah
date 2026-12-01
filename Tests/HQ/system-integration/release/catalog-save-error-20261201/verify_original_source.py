import pathlib,subprocess,json,hashlib,datetime,os,runpy,time,traceback,sys
root=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-r1-hosted-signing-review-20261201")
proof=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\r1-catalog-source-anchor-adoption-20261201\final-source")
head="89b02fd84c882bded8e3530a2e64b05af5e17713"
manifest="Scripts/CI/final-integration-source.inputs.json"
pin="8af22365d881a4e4b746578ac34d2d42876ec204d6f94a01cbc0e07e9889565c"
original="51284c1a43b6c2e1dbf2f82f9c86dcf60939ceda5863c9c4171984be53f85117"
def sha(x):return hashlib.sha256(x).hexdigest()
def git(*a):return subprocess.check_output(["git","-c","gc.auto=0","-C",str(root),*a],timeout=90)
def save(name,value):
 raw=(json.dumps(value,sort_keys=True,indent=2)+"\n").encode()
 with (proof/name).open("xb") as f:f.write(raw);f.flush();os.fsync(f.fileno())
 return sha(raw)
assert not proof.exists()
assert git("rev-parse","HEAD").decode().strip()==head and not git("status","--porcelain")
validator=root/"Scripts/CI/final_integration_source.py"
assert sha(validator.read_bytes())==original and validator.read_bytes()==git("show","HEAD:Scripts/CI/final_integration_source.py")
assert sha((root/manifest).read_bytes())==pin
proof.mkdir()
start=time.monotonic()
record={"schema":"otzaria.r1-unchanged-final-source-verification/1","head":head,"manifestSHA256":pin,"validatorSHA256":original,
 "startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"nativeAcceptance":False,"sdkAcceptance":False,"testflightUploaded":False}
save("START.json",record)
try:
 result=runpy.run_path(str(validator))["verify"](root,manifest,pin)
 assert git("rev-parse","HEAD").decode().strip()==head and not git("status","--porcelain")
 result_sha=save("ORIGINAL_RESULT.json",result)
 record.update(status="PASS_ORIGINAL_SOURCE_GATE_ONLY",originalResultSHA256=result_sha,
  productObjectsVerified=result["additional_product_objects_verified"],newNativeBuildRequired=result["new_native_build_required"],
  newRuntimeAcceptanceRequired=result["new_runtime_acceptance_required"])
except BaseException as error:
 record.update(status="FAIL_ORIGINAL_SOURCE_GATE",errorType=type(error).__name__,error=str(error))
 raw=traceback.format_exc().encode()
 with (proof/"traceback.log").open("xb") as f:f.write(raw);f.flush();os.fsync(f.fileno())
 record["tracebackSHA256"]=sha(raw)
 raise
finally:
 record.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),elapsedSeconds=round(time.monotonic()-start,3))
 digest=save("RESULT.json",record)
 print(json.dumps({"result":record,"sha256":digest},sort_keys=True),flush=True)
