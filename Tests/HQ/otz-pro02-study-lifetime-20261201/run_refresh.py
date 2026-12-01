#!/usr/bin/env python3
"""Focused predecessor/fix proof for blocked Study refresh identity."""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PREVIOUS = "e6f69ea881d13cc9e5bfc22565ecaf1b74705905"
PREVIOUS_SHA = "8f34eecbfa2b3a2bc0c8140ed3a66b84018eb9a83cf0c9ea09d62a8ada4a24c4"
spec = importlib.util.spec_from_file_location("retained_lifetime_runner", HERE / "run.py")
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    inputs.mkdir()
    previous = subprocess.check_output(["git", "show", PREVIOUS + ":" + base.SUBJECT], cwd=ROOT)
    assert base.sha(previous) == PREVIOUS_SHA
    candidate = (ROOT / base.SUBJECT).read_bytes()
    marker = "    private func refreshLifetime()"
    old_block = base.exact_block(previous.decode(), marker)
    new_block = base.exact_block(candidate.decode(), marker)
    assert previous.decode().replace(old_block, new_block, 1) == candidate.decode(), \
        "Follow-up product delta must be confined to actual refreshLifetime body"
    manifest = {
        "previous_commit": PREVIOUS, "subject": base.SUBJECT,
        "previous_sha256": base.sha(previous), "candidate_sha256": base.sha(candidate),
        "exact_blocks": {}, "production": {},
        "scope": "Only refreshLifetime changed; all lifetime and guard bytes preserved",
    }
    files = []
    for relative in base.PRODUCTION:
        raw = (ROOT / relative).read_bytes()
        target = inputs / Path(relative).name
        target.write_bytes(raw)
        files.append(str(target))
        manifest["production"][relative] = {"bytes": len(raw), "sha256": base.sha(raw)}
    for variant, raw in [("previous", previous), ("candidate", candidate)]:
        # Reuse the established carrier; no tested method body is rewritten.
        generated, hashes = base.envelope(raw.decode(), "candidate")
        if variant == "previous":
            generated = generated.replace("CandidateEnvelope", "PreviousEnvelope")
        seam = "            identity: { parent.lifetime.id },"
        assert generated.count(seam) == 1
        generated = generated.replace(seam, seam + "\n            objectIdentity: { ObjectIdentifier(parent.lifetime) },", 1)
        target = inputs / (variant + "-envelope.swift")
        target.write_text(generated)
        files.append(str(target))
        manifest["exact_blocks"][variant] = hashes
    original_carrier = (HERE / "StudyLifetimeChecks.swift").read_text()
    carrier = original_carrier.split("@MainActor func exercise(", 1)[0]
    seam = "    let identity: () -> UUID"
    assert carrier.count(seam) == 1
    carrier = carrier.replace(seam, seam + "\n    let objectIdentity: () -> ObjectIdentifier", 1)
    target = inputs / "PublicationBoundary.swift"
    target.write_text(carrier)
    files.append(str(target))
    manifest["retained_boundary_source_sha256"] = base.sha(original_carrier.encode())
    manifest["generated_boundary_sha256"] = base.sha(carrier.encode())
    harness = HERE / "StudyLifetimeRefreshChecks.swift"
    target = inputs / harness.name
    target.write_bytes(harness.read_bytes())
    files.append(str(target))
    manifest["harness_sha256"] = base.sha(harness.read_bytes())
    base.write_json(out / "INPUTS.json", manifest)
    result = {
        "kind": "ACTUAL_REFRESH_BODY_OBJECT_IDENTITY_COMPONENT_PROOF",
        "previous_commit": PREVIOUS, "source_sha256": manifest["candidate_sha256"],
        "native_lifecycle_executed": False,
        "scope": "Repeated calls to exact refresh bodies; no SwiftUI/UIKit execution",
        "historical43_receipts_preserved": True,
        "historical43_rerun": False,
    }
    result["compiler"] = base.command([args.swiftc, "--version"], out, "compiler", 30)
    binary = out / "study-lifetime-refresh-checks"
    result["compile"] = base.command(
        [args.swiftc, "-j1", "-swift-version", "6", "-parse-as-library",
         "-Xfrontend", "-strict-concurrency=complete", "-O", *files, "-o", str(binary)],
        out, "compile", 180)
    passed = False
    if result["compile"]["exit_code"] == 0:
        result["execution"] = base.command([str(binary)], out, "checks", 30)
        if result["execution"]["exit_code"] == 0:
            reports = json.loads((out / "checks.stdout").read_text())
            result["reports"] = {}
            for report in reports:
                failed = [x["id"] for x in report["checks"] if not x["passed"]]
                result["reports"][report["variant"]] = {
                    "checks": len(report["checks"]), "passed": len(report["checks"]) - len(failed),
                    "failed": len(failed), "failed_ids": failed,
                    "blocked_replacements": report["blockedReplacementCounts"],
                    "recovery_replacements": report["recoveryReplacementCounts"],
                }
            previous_report = result["reports"]["previous"]
            fixed = result["reports"]["candidate"]
            passed = (all(n == 32 for n in previous_report["blocked_replacements"].values())
                      and fixed["failed"] == 0
                      and all(n == 0 for n in fixed["blocked_replacements"].values())
                      and all(n == 1 for n in fixed["recovery_replacements"].values()))
    result["status"] = "PASS" if passed else "FAIL"
    base.write_json(out / "RESULT.json", result)
    print(json.dumps({"status": result["status"], "out": str(out),
                      "result_sha256": base.sha((out / "RESULT.json").read_bytes()),
                      "reports": result.get("reports"), "compile": result["compile"]["exit_code"]}))
    return 0 if passed else 1

if __name__ == "__main__":
    sys.exit(main())
