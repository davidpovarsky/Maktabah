#!/usr/bin/env python3
"""Run only deterministic original-adapter recovery ownership controls on Apple Swift."""
from pathlib import Path
import argparse, hashlib, json, os, subprocess, sys, time

CASES = (
    "second_scene_cannot_enter_live_recovery",
    "external_import_rejected_during_recovery",
    "managed_install_rejected_before_preparation_during_recovery",
    "normal_disabled_restore_releases_owner",
    "normal_enabled_restore_releases_owner",
    "recovery_error_releases_owner",
    "cancelled_restore_finishes_original_recovery_and_releases_owner",
    "interrupted_promotion_success_releases_owner",
    "failed_activation_retains_original_rollback_route_and_releases_owner",
    "running_installation_still_excludes_scene_recovery",
)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--repo",required=True,type=Path)
    parser.add_argument("--output",required=True,type=Path)
    parser.add_argument("--expected-product-sha",required=True)
    args=parser.parse_args()
    repo=args.repo.resolve(); out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
    paths=[
        repo/"Source/Otzaria/Bootstrap/OtzariaBootstrapAdapter.swift",
        repo/"Tests/HQ/updates/BootstrapRestoreOwnershipFixtures.swift",
        repo/"Tests/HQ/updates/BootstrapRestoreOwnershipControls.swift",
    ]
    inputs=[{"path":str(p),"bytes":p.stat().st_size,
             "sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in paths]
    assert inputs[0]["sha256"]==args.expected_product_sha, inputs[0]
    (out/"SOURCE-INPUTS.json").write_text(json.dumps(inputs,indent=2)+"\n")
    compiler=subprocess.check_output(["/usr/bin/xcrun","--find","swiftc"],text=True).strip()
    version=subprocess.check_output([compiler,"--version"],text=True)
    (out/"SWIFT-VERSION.txt").write_text(version)
    binary=out/"BootstrapRestoreOwnershipControls"
    modules=out/"module-cache";modules.mkdir()
    command=[compiler,"-swift-version","6","-strict-concurrency=complete","-warnings-as-errors",
             "-module-cache-path",str(modules),*[str(p) for p in paths],"-o",str(binary)]
    start=time.monotonic()
    compiled=subprocess.run(command,capture_output=True,timeout=120)
    (out/"compile.stdout").write_bytes(compiled.stdout)
    (out/"compile.stderr").write_bytes(compiled.stderr)
    commands=[{"argv":command,"exit":compiled.returncode}]
    rows=[]
    if compiled.returncode==0:
        cases=out/"cases";cases.mkdir()
        profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-release-82e3b3e5"))'
        for name in CASES:
            argv=["/usr/bin/sandbox-exec","-p",profile,str(binary),name,str(cases/name)]
            result=subprocess.run(argv,capture_output=True,timeout=20)
            (out/(name+".stdout")).write_bytes(result.stdout)
            (out/(name+".stderr")).write_bytes(result.stderr)
            commands.append({"argv":argv,"exit":result.returncode})
            parsed=[json.loads(line) for line in result.stdout.decode().splitlines() if line.startswith("{")]
            if len(parsed)!=1 or parsed[0].get("case")!=name:
                rows.append({"case":name,"status":"FAIL","exit":result.returncode,"error":"Missing or ambiguous original control result"})
            else:
                row=parsed[0]; row["exit"]=result.returncode
                if (row["status"]=="PASS") != (result.returncode==0):
                    row.update(status="FAIL",error="Exit and control result disagree")
                rows.append(row)
    assert all(hashlib.sha256(p.read_bytes()).hexdigest()==entry["sha256"] for p,entry in zip(paths,inputs))
    passed=sum(r["status"]=="PASS" for r in rows)
    failed=sum(r["status"]!="PASS" for r in rows)
    report={"status":"COMPILE_FAILED" if compiled.returncode else ("PASS" if failed==0 else "FAIL"),
            "compileExit":compiled.returncode,"PASS":passed,"FAIL":failed,
            "NOT_RUN":len(CASES)-len(rows),"SKIP":0,"cases":rows,
            "elapsedSeconds":time.monotonic()-start,"sourceInputs":inputs,
            "compiler":version,"binarySHA256":hashlib.sha256(binary.read_bytes()).hexdigest() if binary.exists() else None,
            "scope":"Entire original adapter and actual Swift MainActor/Task scheduling; explicit recovery/service/bridge boundaries. No SQL/installer/network/UI/application acceptance."}
    (out/"COMMANDS.json").write_text(json.dumps(commands,indent=2)+"\n")
    (out/"RESULT.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report))
    return 0 if report["status"]=="PASS" else 1

if __name__=="__main__":
    sys.exit(main())
