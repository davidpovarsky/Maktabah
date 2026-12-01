#!/usr/bin/env python3
"""Exact Study presentation lookup controls; original data, no native app claim."""
from __future__ import annotations
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import shutil
import subprocess
import sys
import tarfile
import time

ROOT = pathlib.Path(__file__).resolve().parents[3]
HERE = pathlib.Path(__file__).resolve().parent
BASE = "e4982e89c08ac558dea43d34b2ff733715e50916"
MODELS = "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift"
CONTROLLER = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift"
PANE = "Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift"
ORIGINAL = {
    MODELS: "30c2fc698a5f9acaed20156dc20a2e8a015893a18bc104f52f66f70dc04d39bc",
    CONTROLLER: "cdaf53b87ad566221ac92caf29d6aea4802eda1fa4070ef51ace86dda143626d",
    PANE: "52384a13a18409831478a9d929058c7d5adbce57d92e111ac37453f63b6e8295",
}
CAPSULE = "Tests/HQ/study-layout/full-v40-preparation/full-v40-pinned-review.tar.gz"
CAPSULE_SHA = "01deb2d513fb67fb20eee21d66997559737c01c881ac4f8a4ec8ecc19366aad6"
MEMBERS = {
    "complete-pinned-workloads.json": "1eb82b9e8fd1b8d3a16ea274181da4f1331ce7b338557b64d6cec13874471fa1",
    "installed-sql-memberships.json": "df459bf697c39603e3e0e7e750f217ecf15ed53ae7d5f3e27ab3b12451db170a",
}
PRODUCTION = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    MODELS,
]
TESTS = ["OriginalStudyPresentation.swift", "StudyPresentationIndexChecks.swift", "ProductionGraphCases.swift"]

def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)

def write_json(path: pathlib.Path, value) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

def inverse_scope() -> dict:
    oracle_bytes = (HERE / TESTS[0]).read_bytes()
    oracle = oracle_bytes.decode("utf-8")
    baseline = json.loads((HERE / "BASELINE.json").read_text())
    require(baseline["base"] == BASE and baseline["source_sha256"] == ORIGINAL[CONTROLLER],
            "Original baseline identity changed")
    require(digest(oracle_bytes) == baseline["oracle_sha256"], "Original controller oracle bytes changed")
    block = oracle[oracle.index("struct LibraryStudySourceBlock:"):oracle.index("struct OriginalStudyPresentation")]
    methods = oracle[oracle.index("    func links(for locator:"):oracle.rindex("}\n")]
    require(digest(block.encode()) == baseline["source_block_sha256"], "Original source block changed")
    require(digest(methods.encode()) == baseline["exact_methods_sha256"], "Original method bodies changed")
    result = {}
    model = (ROOT / MODELS).read_text()
    a = model.index("\n/// Reader-owned lookup for presentation")
    b = model.index("/// Opt-in batch path.", a)
    result[MODELS] = digest((model[:a] + model[b:]).encode())
    controller = (ROOT / CONTROLLER).read_text()
    for added in [
        "    @ObservationIgnored private var presentationIndex: LibraryStudyPresentationIndex?\n",
        "        presentationIndex = nil\n",
        "                presentationIndex = LibraryStudyPresentationIndex(graph: result, sourceLocators: blocks.map(\\.locator))\n",
    ]:
        require(controller.count(added) == 1, "Expected one precise controller seam: " + added.strip())
        controller = controller.replace(added, "", 1)
    a = controller.index("    func displayedLinks(for locator:")
    b = controller.index("    func restoreOriginalReader", a)
    original_displayed = methods[methods.index("    func displayedLinks(for locator:"):]
    controller = controller[:a] + original_displayed + controller[b:]
    result[CONTROLLER] = digest(controller.encode())
    pane = (ROOT / PANE).read_text()
    added = "        model.displayedBlocks(groups: groupIDs)"
    require(pane.count(added) == 1, "Expected single commentary row-presence seam")
    pane = pane.replace(added,
        "        model.blocks.filter { !model.displayedLinks(for: $0.locator, groups: groupIDs).isEmpty }", 1)
    result[PANE] = digest(pane.encode())
    require(result == ORIGINAL, "Product delta extends beyond reviewed additive index seams")
    return {"status": "PASS", "restored_original_sha256": result,
            "original_method_sha256": baseline["exact_methods_sha256"],
            "scope": "Mechanical exact-diff proof; not a runtime assertion"}

def prepare_original_data(out: pathlib.Path) -> dict:
    capsule = ROOT / CAPSULE
    require(digest(capsule.read_bytes()) == CAPSULE_SHA, "Original full-v40 capsule hash mismatch")
    extracted = {}
    with tarfile.open(capsule, "r:gz") as archive:
        manifest = json.load(archive.extractfile("CAPSULE-FILES.json"))
        recorded = {row["relativePath"]: row for row in manifest["files"]}
        for name, expected in MEMBERS.items():
            raw = archive.extractfile(name).read()
            require(digest(raw) == expected == recorded[name]["sha256"], "Original member hash mismatch: " + name)
            require(len(raw) == recorded[name]["bytes"], "Original member size mismatch: " + name)
            extracted[name] = raw
    workloads = json.loads(extracted["complete-pinned-workloads.json"])
    sql = json.loads(extracted["installed-sql-memberships.json"])
    require(sql["databaseSHA256"] == "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01",
            "Different production database")
    require([t["completeRelationshipCount"] for t in workloads["targets"]] == [100, 500, 2006],
            "Original workloads changed or were truncated")
    summaries = []
    for target, observed in zip(workloads["targets"], sql["targets"], strict=True):
        require(target["bookID"] == observed["bookID"], "Original target identity mismatch")
        require(target["sourceLineIndices"] == observed["sourceLineIndices"], "Original source order mismatch")
        actual = {tuple(row) for row in observed["completeMembership"]}
        ordered = target["orderedCompleteTriples"]
        require(len(ordered) == target["completeRelationshipCount"] == len(actual),
                "Original membership cardinality mismatch")
        require(set(map(tuple, ordered)) == actual, "Original SQL membership mismatch")
        occurrences = target["anchoredOccurrences"]
        require(len(occurrences) == target["anchoredOccurrenceCount"], "Anchored occurrence count mismatch")
        from_anchors = {(r["linkID"], r["linkedBookID"], r["linkedLineID"]) for r in occurrences}
        require(from_anchors == actual, "Anchored coverage lost original relationship membership")
        graph_ids = {(r["linkID"], r["matchedSide"], r["linkedBookID"], r["linkedLineID"]) for r in occurrences}
        require(len(graph_ids) == target["completeRelationshipCount"], "Graph side/identity cardinality differs")
        for row in occurrences:
            require(row["anchorLineIndex"] in target["sourceLineIndices"], "Source anchor outside original unit")
            require(row["anchorLocator"] ==
                    f"otzaria|{target['workKey']}|line:{row['anchorLineIndex']}", "Canonical source identity mismatch")
            require(row["targetLocator"] ==
                    f"otzaria|book:{row['linkedBookID']}|line:{row['linkedLineIndex']}", "Canonical target identity mismatch")
        summaries.append({key: target[key] for key in [
            "bookID", "requestedCount", "completeRelationshipCount", "anchoredOccurrenceCount",
            "selectableWorkCount", "sourceLineIndices", "rawMembershipSHA256"]})
    metadata_path = out / "complete-pinned-workloads.json"
    metadata_path.write_bytes(extracted["complete-pinned-workloads.json"])
    return {"status": "PASS", "archive_sha256": CAPSULE_SHA, "original_members_sha256": MEMBERS,
            "database_sha256": sql["databaseSHA256"], "targets": summaries,
            "input": str(metadata_path), "original_service_reexecuted": False,
            "scope": "Reused authentic captured metadata; independently matched complete original SQL memberships"}

def run_command(command, out: pathlib.Path, name: str, timeout: int) -> dict:
    start = time.monotonic()
    try:
        process = subprocess.run(command, cwd=ROOT, capture_output=True, timeout=timeout)
        stdout, stderr, code = process.stdout, process.stderr, process.returncode
        error = None
    except (OSError, subprocess.TimeoutExpired) as problem:
        stdout = problem.stdout or b"" if isinstance(problem, subprocess.TimeoutExpired) else b""
        stderr = problem.stderr or b"" if isinstance(problem, subprocess.TimeoutExpired) else b""
        code, error = None, str(problem)
    (out / (name + ".stdout.log")).write_bytes(stdout)
    (out / (name + ".stderr.log")).write_bytes(stderr)
    return {"command": list(map(str, command)), "exit_code": code, "error": error,
            "seconds": time.monotonic() - start,
            "stdout_sha256": digest(stdout), "stderr_sha256": digest(stderr)}

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    require(not (out / "RESULT.json").exists(), "Use a fresh output path to retain prior evidence")
    sources = [ROOT / p for p in PRODUCTION] + [HERE / p for p in TESTS]
    inspected = [ROOT / CONTROLLER, ROOT / PANE, HERE / "BASELINE.json", pathlib.Path(__file__)]
    receipt = {
        "schema": 1, "base": BASE,
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "platform": {"system": platform.system(), "machine": platform.machine(), "release": platform.release()},
        "compiled_sources": {str(p.relative_to(ROOT)): digest(p.read_bytes()) for p in sources},
        "inspected_sources": {str(p.relative_to(ROOT)): digest(p.read_bytes()) for p in inspected},
        "native_ui_executed": False, "prior_suites_reexecuted": False,
    }
    receipt["source_inverse"] = inverse_scope()
    receipt["original_data"] = prepare_original_data(out)
    if args.prepare_only:
        receipt["status"] = "PREPARED_NOT_COMPILED"
        write_json(out / "RESULT.json", receipt)
        print(json.dumps({"status": receipt["status"], "receipt": str(out / "RESULT.json")}))
        return 0
    compiler = args.swiftc or shutil.which("swiftc")
    require(bool(compiler), "No Swift compiler; parent owns toolchain and Apple dispatch")
    receipt["toolchain"] = run_command([compiler, "--version"], out, "toolchain", 20)
    if receipt["toolchain"]["exit_code"] != 0:
        receipt["status"] = "TOOLCHAIN_FAILED"
    else:
        executable = out / "study-presentation-index"
        command = [compiler, "-j1", "-swift-version", "6", "-parse-as-library", "-O",
                   "-Xfrontend", "-strict-concurrency=complete", *map(str, sources), "-o", str(executable)]
        receipt["compile"] = run_command(command, out, "compile", 150)
        if receipt["compile"]["exit_code"] != 0:
            receipt["status"] = "COMPILE_FAILED"
        else:
            receipt["run"] = run_command([str(executable), receipt["original_data"]["input"]], out, "run", 120)
            if receipt["run"]["exit_code"] == 0:
                receipt["observed"] = json.loads((out / "run.stdout.log").read_text())
                require(receipt["observed"]["status"] == "PASS", "Component did not report PASS")
                receipt["status"] = "PASS"
            else:
                receipt["status"] = "FAILED"
    write_json(out / "RESULT.json", receipt)
    print(json.dumps({"status": receipt["status"], "receipt": str(out / "RESULT.json")}))
    return 0 if receipt["status"] == "PASS" else 1

if __name__ == "__main__":
    raise SystemExit(main())
