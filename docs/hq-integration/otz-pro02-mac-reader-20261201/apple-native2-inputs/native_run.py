#!/usr/bin/env python3
import argparse,hashlib,json,pathlib,subprocess,platform,sys
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main(inputs,output,swiftc,sdk):
 inputs=pathlib.Path(inputs).resolve();output=pathlib.Path(output).resolve();output.mkdir(parents=True,exist_ok=False)
 manifest=json.loads((inputs/"INPUTS.json").read_text())
 for e in manifest["entries"]:
  p=(inputs/e["name"]) if e.get("test") else (inputs/"sources"/e["name"])
  assert p.stat().st_size==e["bytes"] and sha(p)==e["sha256"],e["name"]
 result={"scope":manifest["scope"],"inputs_sha256":sha(inputs/"INPUTS.json"),"runner_sha256":sha(pathlib.Path(__file__).resolve()),"platform":platform.platform(),"machine":platform.machine(),"status":"STARTED"}
 def save():(output/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
 def invoke(argv,timeout):
  try:
   p=subprocess.run(argv,capture_output=True,text=True,timeout=timeout);return p.returncode,p.stdout,p.stderr
  except subprocess.TimeoutExpired as e:
   dec=lambda b:b.decode(errors="replace") if isinstance(b,bytes) else b or ""
   return None,dec(e.stdout),dec(e.stderr)+"\nTIMEOUT\n"
  except OSError as e:return None,"",str(e)
 save()
 code,out,err=invoke([swiftc,"--version"],30)
 (output/"toolchain.txt").write_text(out+err);result.update(toolchain_exit=code,toolchain=out.strip());save()
 if code!=0:return 1
 if sdk is None:
  code,out,err=invoke(["xcrun","--sdk","macosx","--show-sdk-path"],30)
  (output/"sdk.txt").write_text(out+err);result["sdk_exit"]=code;save()
  if code!=0:return 1
  sdk=out.strip()
 arch="arm64" if platform.machine()=="arm64" else "x86_64"
 argv=[swiftc,"-j","1","-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-parse-as-library","-sdk",sdk,"-target",arch+"-apple-macosx15.0","-D","MAC_READER_BOUNDARY","-D","MAC_READER_CANDIDATE","-module-cache-path",str(output/"ModuleCache")]
 argv += [str(p)for p in sorted((inputs/"sources").glob("*.swift"))]+[str(inputs/"NativeQueueMain.swift"),"-o",str(output/"native-queue")]
 result.update(compile_argv=argv,status="COMPILING");save()
 code,out,err=invoke(argv,240);(output/"compile.stdout").write_text(out);(output/"compile.stderr").write_text(err)
 result.update(compile_exit=code,status="COMPILED" if code==0 else "NOT_COMPILED");save()
 if code!=0:return 1
 code,out,err=invoke([str(output/"native-queue")],90)
 (output/"run.stdout").write_text(out);(output/"run.stderr").write_text(err)
 result.update(run_exit=code,binary_sha256=sha(output/"native-queue"),status="PASS" if code==0 else "FAILED");save()
 for line in out.splitlines():
  if line.startswith("CHECKS "):
   checks=json.loads(line[7:]);result.update(checks=checks,passed=sum(x["passed"]for x in checks),failed=sum(not x["passed"]for x in checks))
 save();print(json.dumps({k:result.get(k)for k in ["status","compile_exit","run_exit","passed","failed"]}))
 return 0 if code==0 else 1
if __name__=="__main__":
 p=argparse.ArgumentParser();p.add_argument("--inputs",required=True);p.add_argument("--output",required=True);p.add_argument("--swiftc",required=True);p.add_argument("--sdk")
 a=p.parse_args();sys.exit(main(a.inputs,a.output,a.swiftc,a.sdk))
