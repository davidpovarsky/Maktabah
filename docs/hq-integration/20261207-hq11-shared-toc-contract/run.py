import pathlib,subprocess,json,hashlib,os,datetime
root=pathlib.Path(__file__).resolve().parents[2]
out=pathlib.Path(__file__).resolve().parent
env=os.environ.copy();env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer"
results=[]
def run(name,argv):
    p=subprocess.run(argv,cwd=root,env=env,capture_output=True,text=True,timeout=90)
    log=out/(name+".log");log.write_text(p.stdout+p.stderr)
    record={"name":name,"argv":argv,"exit_code":p.returncode,"log_sha256":hashlib.sha256(log.read_bytes()).hexdigest()}
    results.append(record);print(json.dumps(record),flush=True)
    if p.returncode:print((p.stdout+p.stderr)[-5000:],flush=True)
    return p.returncode
sdk='/Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator27.2.sdk'
common=['/Applications/Xcode_27.2.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc',"-swift-version","6","-strict-concurrency=complete","-parse-as-library","-D","MAKTABAH_EXTENSION","-module-cache-path",str(out/"module-cache")]
models=str(root/"Source/LibraryBackend/LibraryBackendModels.swift");witness=str(out/"Witness.swift")
code=run("ios-extension-contract",common+["-sdk",sdk,"-target","arm64-apple-ios27.2-simulator","-typecheck",models,witness])
if code==0:code=run("native-contract-build",common+[models,witness,"-o",str(out/"shared-toc-contract")])
if code==0:code=run("native-contract-run",[str(out/"shared-toc-contract")])
if code==0:code=run("project-target-verifier",["/opt/homebrew/opt/python@3.12/bin/python3.12","Scripts/CI/verify-otzaria-xcode-project.py"])
report={"finished":datetime.datetime.now(datetime.timezone.utc).isoformat(),"head":subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip(),"checks":results,"exit_code":code,"scope":"Shared original model compiler/runtime and explicit app/extension Sources closure; not full app or UI acceptance"}
(out/"RESULT.json").write_text(json.dumps(report,indent=2)+"\n")
raise SystemExit(code)
