#!/usr/bin/env python3
"""Compile unchanged original services, then publish/recover a real v40 pair.
No network/index build/app signing/UI is performed by this acceptance boundary.
Prepared source bytes and every command/result are retained in RESULT.json.
"""
import argparse, datetime, hashlib, json, os, pathlib, platform, signal, subprocess, sys, time

def digest(path):
    data = path.read_bytes()
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}

def main():
    parser=argparse.ArgumentParser()
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument("--compile-only",action="store_true")
    modes.add_argument("--run-only",action="store_true")
    args=parser.parse_args()
    root=pathlib.Path(__file__).resolve().parent
    source=root/"source"
    receipt=json.loads((root/"INPUTS.json").read_text())
    actual={name:digest(source/name) for name in receipt["inputs"]}
    if actual!=receipt["inputs"]:
        raise RuntimeError("Source bytes differ from the exact export receipt")
    result={"source":receipt,"host":platform.platform(),"started_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "scope":"full-v40-original-service-boundary","signed_app":False,"commands":[],
            "runner":digest(pathlib.Path(__file__)),"mode":vars(args)}
    def command(args,name,timeout=600,env=None):
        started=time.monotonic()
        with (root/(name+".log")).open("w") as log:
            run=subprocess.Popen(args,cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            try:
                run.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                os.killpg(run.pid,signal.SIGTERM)
                try:run.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    os.killpg(run.pid,signal.SIGKILL);run.wait()
                result["commands"].append({"command":args,"exit":run.returncode,"timeout":timeout,
                                           "owned_process_group_stopped":True,"log":name+".log"})
                raise
        result["commands"].append({"command":args,"exit":run.returncode,"seconds":time.monotonic()-started,"log":name+".log"})
        (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
        if run.returncode:
            print((root/(name+".log")).read_text()[-16000:],flush=True)
            raise RuntimeError(name+" failed with exit "+str(run.returncode))
        print(name+" PASS",flush=True)
    try:
        binary=root/"FullV40PublicationAcceptance"
        if args.run_only:
            compiled=json.loads((root/"COMPILE-RESULT.json").read_text())
            if compiled["status"]!="COMPILE_ONLY_PASS" or compiled["source"]["inputs"]!=actual or digest(binary)!=compiled["binary"]:
                raise RuntimeError("Transferred compiled binary/source identity differs")
            result["compiled_on_other_host"]=compiled
        else:
            command(["xcrun","swiftc","--version"],"toolchain",30)
            modules=root/"modules";modules.mkdir(exist_ok=True)
            lib=root/"original-background";lib.mkdir(exist_ok=True)
            common=["xcrun","swiftc","-swift-version","5","-module-cache-path",str(modules)]
            reused=root/"REUSED-BACKGROUND.json"
            if reused.exists():
                reuse=json.loads(reused.read_text())
                original=reuse["compiler_result"]["source"]["inputs"][receipt["background_source"]]
                if original!=actual[receipt["background_source"]] or {name:digest(lib/name) for name in reuse["files"]}!=reuse["files"]:
                    raise RuntimeError("Previously compiled original background module identity differs")
                result["reused_background"]=reuse
            else:
                command(common+["-parse-as-library","-emit-library","-static","-emit-module","-module-name","MaktabahBackgroundCore",
                                str(source/receipt["background_source"]),"-emit-module-path",str(lib/"MaktabahBackgroundCore.swiftmodule"),
                                "-o",str(lib/"libMaktabahBackgroundCore.a")],"compile-background",300)
            binary=root/"FullV40PublicationAcceptance"
            command(common+["-parse-as-library","-I",str(lib),"-L",str(lib),"-lMaktabahBackgroundCore",
                            "-L","/opt/homebrew/lib","-lzstd"]+
                    [str(source/f) for f in receipt["source_files"]]+
                    [str(source/"FullV40ComponentBoundary.swift"),str(source/"FullV40PublicationAcceptance.swift"),"-o",str(binary)],
                    "compile-services",600)
        result["binary"]=digest(binary)
        if args.compile_only:
            result["status"]="COMPILE_ONLY_PASS"
            return
        corpus=pathlib.Path("/Users/m1/validation/otz-final01-corpus-v40-20261203")
        restored=json.loads((corpus/"FULLV40-RESTORE.json").read_text())
        if restored["status"]!="PASS" or restored["databaseSHA256"]!="8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01" or restored["quick_check"]!="ok":
            raise RuntimeError("Original corpus restoration/integrity evidence missing")
        result["existing_corpus_integrity"]=restored
        result["existing_corpus_integrity_receipt"]=digest(corpus/"FULLV40-RESTORE.json")
        result["existing_index_parts_receipt"]=digest(corpus/"ZAYIT-PARTS-RESTORE.json")
        managed=root/"managed-corpus"
        env={**os.environ,"OTZARIA_DATA_PROFILE":"production"}
        command([str(binary),"publish","/Users/m1/validation/otz-final01-corpus-v40-20261203",str(managed),str(root)],
                "full-publication",1800,env)
        sandbox="/usr/bin/sandbox-exec"
        if not pathlib.Path(sandbox).is_file():
            raise RuntimeError("Offline process network-denial tool unavailable; keep publication evidence")
        command([sandbox,"-p","(version 1) (allow default) (deny network*)",str(binary),"verify",str(managed),str(root)],
                "offline-fresh-process",120,env)
        result["network_denied_during_fresh_process"]=True
        result["publication"]=json.loads((root/"PUBLICATION.json").read_text())
        result["fresh_process"]=json.loads((root/"FRESH-PROCESS.json").read_text())
        after={name:digest(source/name) for name in receipt["inputs"]}
        if after!=actual:raise RuntimeError("Compiler inputs changed during acceptance")
        result["status"]="FULL_V40_ORIGINAL_SERVICE_PASS"
    except Exception as error:
        result["status"]="FAILED";result["error"]=str(error)
        raise
    finally:
        result["finished_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
        (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps({"status":result["status"],"receipt":str(root/"RESULT.json")}),flush=True)
if __name__=="__main__":main()
