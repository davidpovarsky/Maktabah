#!/usr/bin/env python3
"""Run only the new source-preparation boundary, not UIKit/App/SDK acceptance."""
import argparse,datetime,hashlib,json,os,pathlib,platform,subprocess,sys,traceback
a=argparse.ArgumentParser()
a.add_argument("--repo",required=True)
a.add_argument("--out",required=True)
a.add_argument("--swiftc",required=True)
a.add_argument("--source-sha256",required=True)
args=a.parse_args()
repo=pathlib.Path(args.repo).resolve(); out=pathlib.Path(args.out).resolve()
assert not out.exists(), "Use a fresh immutable attempt path"
out.mkdir(parents=True)
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b): return hashlib.sha256(b).hexdigest()
def write(name,value): (out/name).write_text(json.dumps(value,indent=2,ensure_ascii=False)+"\n")
def block(text, marker):
    start=text.index(marker); brace=text.index("{",start); depth=0
    for pos in range(brace,len(text)):
        if text[pos]=="{":depth+=1
        elif text[pos]=="}":
            depth-=1
            if depth==0:return text[start:pos+1]+"\n"
    raise RuntimeError("Unclosed source declaration")
result={"schema":"hanlin-preparation-focused-source-controls-v1","started_at":started,
        "scope":"Verbatim new production preparation, original private Registration/source observation/projector and original Observation/Mutex latch, surrounded by explicit test-only native/backend/SDK identity ports. Not whole-file, UIKit, original native model execution, SDK ABI or App qualification.",
        "native":"NOT_RUN","whole_app_compile":"NOT_RUN","sdk_compile":"NOT_RUN","tests_executed":False}
try:
    source_path="Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift"
    observation_path="Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift"
    fixture_path=pathlib.Path(__file__).with_name("Fixture.swift.in")
    source=(repo/source_path).read_bytes()
    assert digest(source)==args.source_sha256
    obs=(repo/observation_path).read_bytes()
    assert digest(obs)=="24ff00ddfc80351456bda7270ecb7a5bb48e2029fa9991721e3aa1d8d3a35e3f"
    text=source.decode()
    original_preparation=text[text.index("    /// An immutable comparison key from the SAME private native projector."):text.index("    /// The existing profile/group and native mapping own the SDK namespace.")]
    snippets={
        "ORIGINAL_OBSERVATION":obs.decode().replace("import OtzariaUIRouting\n",""),
        "ORIGINAL_REGISTRATION":block(text,"    private struct Registration {"),
        "ORIGINAL_SOURCE_OBSERVATION":block(text,"    fileprivate struct HanlinSourceObservation: Equatable {"),
        "ORIGINAL_PREPARATION":original_preparation,
        "ORIGINAL_PROJECTOR":block(text,"    private func hanlinSource(sceneID:"),
    }
    fixture=fixture_path.read_bytes(); generated=fixture.decode()
    for name,value in snippets.items():
        marker="/* "+name+" */"
        assert generated.count(marker)==1
        generated=generated.replace(marker,value)
    actual=out/"ActualPreparationControls.swift"; actual.write_text(generated)
    source_bindings={"inputs":[{"path":source_path,"bytes":len(source),"sha256":digest(source)},
                               {"path":observation_path,"bytes":len(obs),"sha256":digest(obs)},
                               {"path":str(fixture_path.relative_to(repo)),"bytes":len(fixture),"sha256":digest(fixture)}],
                     "extractions":{name:{"bytes":len(value.encode()),"sha256":digest(value.encode())} for name,value in snippets.items()},
                     "only_observation_transformation":"Remove its import OtzariaUIRouting because test-only surrounding identity/error declarations occupy this single source-control module. All original observation/publication class declarations are otherwise byte-exact.",
                     "generated":{"bytes":actual.stat().st_size,"sha256":digest(actual.read_bytes())}}
    write("SOURCE-BINDING.json",source_bindings)
    (out/"PRODUCTION-PREPARATION.swift").write_text(original_preparation)
    command=[args.swiftc,"-swift-version","6","-strict-concurrency=complete","-parse-as-library",str(actual),"-o",str(out/"preparation-controls")]
    version=subprocess.run([args.swiftc,"--version"],capture_output=True,text=True,timeout=10)
    (out/"swift-version.stdout").write_text(version.stdout)
    (out/"swift-version.stderr").write_text(version.stderr)
    result["machine"]=platform.machine();result["compiler"]=args.swiftc
    result["swift_version_exit"]=version.returncode
    result["compile_command"]=command
    begin=datetime.datetime.now(datetime.timezone.utc).isoformat()
    compiled=subprocess.run(command,capture_output=True,text=True,timeout=90)
    (out/"compile.stdout").write_text(compiled.stdout);(out/"compile.stderr").write_text(compiled.stderr)
    result["compile"]={"started_at":begin,"finished_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"exit_code":compiled.returncode}
    if compiled.returncode:
        result["status"]="COMPILE_FAIL"
    else:
        result["tests_executed"]=True
        run=subprocess.run([str(out/"preparation-controls")],capture_output=True,text=True,timeout=30)
        (out/"controls.stdout").write_text(run.stdout);(out/"controls.stderr").write_text(run.stderr)
        result["runtime_exit"]=run.returncode
        result["pass_lines"]=[line for line in run.stdout.splitlines() if line.startswith("PASS ")]
        result["fail_lines"]=[line for line in run.stdout.splitlines() if line.startswith("FAIL ")]
        result["status"]="PASS" if run.returncode==0 and len(result["pass_lines"])==20 and not result["fail_lines"] else "CONTROL_FAIL"
except BaseException as exc:
    result["status"]="DRIVER_FAIL";result["error"]=str(exc)
    (out/"driver-error.txt").write_text(traceback.format_exc())
result["finished_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
result["files"]=[{"path":str(p.relative_to(out)),"bytes":p.stat().st_size,"sha256":digest(p.read_bytes())}
                 for p in sorted(out.iterdir()) if p.is_file()]
write("RESULT.json",result)
print(json.dumps({"status":result["status"],"result":str(out/"RESULT.json"),"sha256":digest((out/"RESULT.json").read_bytes())}))
sys.exit(0 if result["status"]=="PASS" else 1)
