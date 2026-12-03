#!/usr/bin/env python3
"""Focused actual-Git controls for the one additive original Notebook intake.

Run the ENTIRE entrypoint as the worktree owner (ubuntu on Google). All mutation
controls use a new isolated local clone under --evidence-directory. Neither the
source worktree nor a peer SDK is edited. No SDK or app build/test is invoked.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
from datetime import datetime, timezone


def command(root, *args, data=None, env=None):
    return subprocess.check_output(["git", *args], cwd=root, input=data,
                                   env=env, stderr=subprocess.PIPE, timeout=90)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--evidence-directory", required=True, type=Path)
    args = parser.parse_args()
    source = args.source_root.resolve(strict=True)
    evidence = args.evidence_directory.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    source_sha = command(source, "rev-parse", "HEAD").decode().strip()
    fixture = evidence / "isolated-git-fixture"
    subprocess.run(["git", "clone", "--shared", "--no-checkout", str(source), str(fixture)],
                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=90)
    command(fixture, "update-ref", "--no-deref", "HEAD", source_sha)
    command(fixture, "sparse-checkout", "init", "--cone")
    command(fixture, "sparse-checkout", "set", "Scripts/CI", "Vendor")
    command(fixture, "read-tree", "-mu", "HEAD")
    module_path = fixture / "Scripts/CI/final_integration_source.py"
    module = runpy.run_path(str(module_path))
    sdk = fixture / module["NOTEBOOK_GITLINK"]
    subprocess.run(["git", "clone", "--shared", "--no-checkout",
                    str(source / module["NOTEBOOK_GITLINK"]), str(sdk)],
                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=90)
    command(sdk, "remote", "set-url", "origin", module["NOTEBOOK_REPOSITORY"])
    command(sdk, "checkout", "--detach", module["NOTEBOOK_PIN"])
    reference = {"manifest": module["NOTEBOOK_REVIEW_PATH"], "sha256": module["NOTEBOOK_REVIEW_SHA256"]}
    results = []
    started = datetime.now(timezone.utc).isoformat()

    def record(name, passed, detail):
        row = {"name": name, "passed": passed, "detail": detail}
        results.append(row)
        with (evidence / "cases.jsonl").open("a") as log:
            log.write(json.dumps(row, sort_keys=True) + "\n")
        print(json.dumps(row, sort_keys=True), flush=True)

    def gate(source_revision=source_sha, ref=reference):
        return module["verify_reviewed_vendor"](fixture, source_revision, ref)

    def reject(name, operation, required_message):
        try:
            operation()
        except RuntimeError as error:
            record(name, required_message in str(error), str(error))
        except Exception as error:
            record(name, False, "Wrong failure: " + repr(error))
        else:
            record(name, False, "Invalid input was admitted")

    # The one full positive is the NEW source transition, including all original
    # predecessor validations. It does not rerun any historical native suite.
    accepted = gate()
    assert accepted["native_qualified"] is False
    assert accepted["new_metro_bundle_required"] is False
    assert accepted["producer_inputs_changed_from_predecessor"] is False
    assert accepted["vendor_tree"] == module["NOTEBOOK_REVIEW_TREE"]
    predecessor = accepted["historical_predecessor"]
    assert predecessor["application_source_sha"] == module["HANLIN_REVIEW_SOURCE"]
    assert predecessor["vendor_tree"] == module["HANLIN_REVIEW_TREE"]
    assert predecessor["native_qualified"] is False
    assert predecessor["new_metro_bundle_required"] is True
    (evidence / "accepted-source-identity.json").write_text(json.dumps(accepted, sort_keys=True, indent=2) + "\n")
    record("exact-additive-original-sdk-source", True,
           "New source identity only; complete historical predecessor retained at its original SHA")

    previous = module["vendor_entries"](fixture, module["HANLIN_REVIEW_SOURCE"])
    existing = next(path for path, entry in sorted(previous.items()) if entry["mode"] == "100644")

    def mutation(name, path, mode=None, raw=None, object_id=None):
        index = evidence / ("index-" + name)
        env = dict(os.environ, GIT_INDEX_FILE=str(index))
        command(fixture, "read-tree", source_sha, env=env)
        if mode is None:
            command(fixture, "update-index", "--force-remove", path, env=env)
        else:
            if object_id is None:
                object_id = command(fixture, "hash-object", "-w", "--stdin", data=raw).decode().strip()
            command(fixture, "update-index", "--add", "--cacheinfo", mode + "," + object_id + "," + path, env=env)
        tree = command(fixture, "write-tree", env=env).decode().strip()
        return command(fixture, "-c", "user.name=PRO-03 source gate checks", "-c", "user.email=pro-03@localhost",
                       "commit-tree", tree, "-p", source_sha, "-m", "Rejected fixture: " + name).decode().strip()

    def reject_commit(name, revision, message, declared=None):
        command(fixture, "update-ref", "HEAD", revision, source_sha)
        try:
            reject(name, lambda: gate(declared or revision), message)
        finally:
            command(fixture, "update-ref", "HEAD", source_sha, revision)

    for name, path, mode, raw, object_id in [
        ("changed-original-vendor-content", existing, "100644", b"changed original input\n", None),
        ("changed-original-vendor-mode", existing, "100755", None, previous[existing]["object"]),
        ("removed-original-vendor-input", existing, None, None, None),
        ("additional-unreviewed-vendor-input", "Vendor/unreviewed-pro03-fixture.txt", "100644", b"extra\n", None),
        ("removed-notebook-gitlink", module["NOTEBOOK_GITLINK"], None, None, None),
        ("wrong-notebook-gitlink-pin", module["NOTEBOOK_GITLINK"], "160000", None, "e7ac497c3a89d38ea57347814bca2dc7a781ba20"),
        ("notebook-gitlink-replaced-by-file", module["NOTEBOOK_GITLINK"], "100644", b"copied SDK is not a gitlink\n", None),
    ]:
        revision = mutation(name, path, mode, raw, object_id)
        reject_commit(name, revision, "Current Vendor tree differs")

    bad_head = mutation("head-drift", existing, "100644", b"head only drift\n")
    reject_commit("declared-source-cannot-hide-actual-head-drift", bad_head, "Current Vendor tree differs", declared=source_sha)

    modules = (fixture / ".gitmodules").read_bytes()
    for name, raw in [
        ("wrong-canonical-submodule-url", modules.replace(module["NOTEBOOK_REPOSITORY"].encode(), b"https://example.invalid/copied-sdk.git")),
        ("duplicate-submodule-section", modules + module["NOTEBOOK_GITMODULES_ADDITION"]),
        ("changed-existing-submodule-url", modules.replace(b"https://github.com/Sefaria/Sefaria-Mobile.git", b"https://example.invalid/changed-original.git")),
    ]:
        revision = mutation(name, ".gitmodules", "100644", raw)
        reject_commit(name, revision, "submodule declaration changed beyond")

    old_reference = {"manifest": module["HANLIN_REVIEW_PATH"], "sha256": module["HANLIN_REVIEW_SHA256"]}
    reject("old-reference-cannot-downgrade-new-checkout", lambda: gate(module["HANLIN_REVIEW_SOURCE"], old_reference),
           "Missing exact additive Notebook review")
    reject("old-public-hanlin-entry-keeps-original-tree-predicate",
           lambda: module["verify_hanlin_vendor"](fixture, module["HANLIN_REVIEW_SOURCE"], old_reference),
           "Current Vendor tree differs from the exact Hanlin source")

    review = module["load_notebook_vendor_review"](fixture, reference)
    old_origin = command(sdk, "config", "--get", "remote.origin.url").decode().strip()
    command(sdk, "remote", "set-url", "origin", "https://example.invalid/foreign-sdk.git")
    try:
        reject("actual-sdk-origin-must-be-canonical", lambda: module["verify_notebook_sdk_checkout"](fixture, review),
               "origin differs")
    finally:
        command(sdk, "remote", "set-url", "origin", old_origin)

    command(sdk, "checkout", "--detach", "e7ac497c3a89d38ea57347814bca2dc7a781ba20")
    try:
        reject("actual-sdk-checkout-must-match-current-pin", lambda: module["verify_notebook_sdk_checkout"](fixture, review),
               "not its own exact original Git checkout")
    finally:
        command(sdk, "checkout", "--detach", module["NOTEBOOK_PIN"])

    package = "Packages/NotebookKit/Package.swift"
    original = (sdk / package).read_bytes()
    command(sdk, "update-index", "--assume-unchanged", package)
    (sdk / package).write_bytes(original + b"\n// hidden dirty source fixture\n")
    try:
        reject("actual-package-bytes-checked-despite-index-assume-unchanged",
               lambda: module["verify_notebook_sdk_checkout"](fixture, review), "Actual source bytes or mode differ")
    finally:
        (sdk / package).write_bytes(original)
        command(sdk, "update-index", "--no-assume-unchanged", package)

    untracked = sdk / "Packages/NotebookKit/Sources/NotebookKit/Pro03UnreviewedFixture.swift"
    assert not untracked.exists()
    untracked.write_text("// untracked source must not enter a pinned SDK build\n")
    try:
        reject("untracked-nested-sdk-source-is-rejected", lambda: module["verify_notebook_sdk_checkout"](fixture, review),
               "dirty or untracked nested source")
    finally:
        untracked.unlink()

    original = (fixture / existing).read_bytes()
    command(fixture, "update-index", "--assume-unchanged", existing)
    (fixture / existing).write_bytes(original + b"\nchanged preserved input\n")
    try:
        reject("actual-preserved-vendor-bytes-cannot-hide-behind-index-flags", gate,
               "Actual source bytes or mode differ")
    finally:
        (fixture / existing).write_bytes(original)
        command(fixture, "update-index", "--no-assume-unchanged", existing)

    # Recheck clean identity without rerunning the positive acceptance route.
    assert command(fixture, "rev-parse", "HEAD").decode().strip() == source_sha
    assert not command(fixture, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
    assert not command(sdk, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
    assert command(source, "rev-parse", "HEAD").decode().strip() == source_sha
    receipt = {"owner": "PRO-03-source-anchors", "source_sha": source_sha,
               "verifier_sha256": hashlib.sha256(module_path.read_bytes()).hexdigest(),
               "review_sha256": reference["sha256"], "started_at": started,
               "finished_at": datetime.now(timezone.utc).isoformat(),
               "passed": sum(row["passed"] for row in results), "failed": sum(not row["passed"] for row in results),
               "cases": results, "native_qualified": False,
               "scope": "additive source-admission controls only; no SDK, app, UI or release acceptance"}
    (evidence / "receipt.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps({key: receipt[key] for key in ("source_sha", "passed", "failed", "native_qualified")}), flush=True)
    return 0 if not receipt["failed"] else 1



def composed_main():
    """Portable changed-boundary controls; no Notebook checkout/native replay."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--focused-composed", action="store_true")
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--candidate-root", required=True, type=Path)
    parser.add_argument("--evidence-directory", required=True, type=Path)
    args = parser.parse_args()
    source = args.source_root.resolve(strict=True)
    candidate = args.candidate_root.resolve(strict=True)
    evidence = args.evidence_directory.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    fixture = evidence / "isolated-git-fixture"
    started = datetime.now(timezone.utc).isoformat()
    subprocess.run(["git", "clone", "--shared", "--no-checkout", str(source), str(fixture)],
                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=90)
    f14 = "f14bc210f2dd72b86f9714e74f8f3f9913cd1027"
    donor = "57f2adb6323992c14fb56fa9b149eca4cac3d548"
    command(fixture, "read-tree", f14)
    for relative in [
        "Scripts/CI/final_integration_source.py",
        "Scripts/CI/reviewed_composed_notebook_vendor.py",
        "Scripts/CI/reviewed-composed-notebook-vendor.inputs.json",
        "Scripts/CI/reviewed-notebook-editor.inputs.json",
    ]:
        raw = (candidate / relative).read_bytes()
        target = fixture / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        oid = command(fixture, "hash-object", "-w", "--stdin", data=raw).decode().strip()
        command(fixture, "update-index", "--add", "--cacheinfo", "100644," + oid + "," + relative)
    for relative in ["Scripts/CI/reviewed_system_vendor.py",
                     "Scripts/CI/reviewed-system-vendor.inputs.json"]:
        target = fixture / relative
        target.write_bytes(command(fixture, "show", f14 + ":" + relative))
    modules = command(fixture, "show", donor + ":.gitmodules")
    (fixture / ".gitmodules").write_bytes(modules)
    oid = command(fixture, "rev-parse", donor + ":.gitmodules").decode().strip()
    command(fixture, "update-index", "--add", "--cacheinfo", "100644," + oid + ",.gitmodules")
    pin = "718d21f2127c0b2e561f807f2ffed81f202e3ca8"
    command(fixture, "update-index", "--add", "--cacheinfo",
            "160000," + pin + ",Vendor/NotebookEditorSDK")
    tree = command(fixture, "write-tree").decode().strip()
    baseline = command(fixture, "-c", "user.name=PRO-03 isolated source controls",
                       "-c", "user.email=pro-03@localhost", "commit-tree", tree,
                       "-p", f14, "-p", donor, "-m",
                       "DISPOSABLE TEST FIXTURE: exact original Vendor composition").decode().strip()
    command(fixture, "update-ref", "--no-deref", "HEAD", baseline)
    module = runpy.run_path(str(fixture / "Scripts/CI/final_integration_source.py"))
    system = module["system_vendor_module"]()
    composed = module["composed_vendor_module"]()
    for path, entry in module["vendor_entries"](fixture, f14).items():
        if entry["kind"] != "blob":
            continue
        target = fixture / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(command(fixture, "show", f14 + ":" + path))
        target.chmod(0o755 if entry["mode"] == "100755" else 0o644)
    reference = composed["REFERENCE"]
    review = composed["load_review"](fixture, reference, module, system)
    results = []

    def record(name, passed, detail):
        row = {"name": name, "passed": passed, "detail": detail}
        results.append(row)
        with (evidence / "cases.jsonl").open("a") as log:
            log.write(json.dumps(row, sort_keys=True) + "\n")
        print(json.dumps(row, sort_keys=True), flush=True)

    def reject(name, operation, message):
        try:
            operation()
        except RuntimeError as error:
            record(name, message in str(error), str(error))
        except Exception as error:
            record(name, False, "Wrong failure: " + repr(error))
        else:
            record(name, False, "Invalid input was admitted")

    def exact_tree(declared=baseline):
        return composed["verify_composed_tree"](
            fixture, declared, command(fixture, "rev-parse", "HEAD").decode().strip(),
            review, module, system)

    physical, notebook, gitmodules_hash = exact_tree()
    record("closed-real-git-union-and-215-physical-original-files",
           len(physical) == 215 and gitmodules_hash == hashlib.sha256(modules).hexdigest(),
           "Real original f14 leaves + original Notebook gitlink; disposable merge fixture, not product acceptance")
    scopes = composed["verify_zayit_transition"](fixture, baseline, review, module, system)
    record("original-current-zayit-and-sefaria-source-scope-checks",
           set(scopes) == {"zayit", "sefaria"} and len(review["zayit_transition"]) == 4,
           "Unchanged original verify_vendor_scope on actual Git source/patches; no compiled binary credit")

    old = {"manifest": module["HANLIN_REVIEW_PATH"], "sha256": module["HANLIN_REVIEW_SHA256"]}
    reject("legacy-reference-cannot-downgrade-composed-head",
           lambda: module["verify_reviewed_vendor"](fixture, module["HANLIN_REVIEW_SOURCE"], old),
           "Missing exact composed Vendor review")
    reject("changed-composed-reference-is-rejected",
           lambda: composed["load_review"](fixture, dict(reference, sha256="0" * 64), module, system),
           "Missing exact composed Vendor review")
    reject("old-public-notebook-tree-predicate-is-preserved",
           lambda: module["verify_notebook_vendor"](fixture, baseline, {
               "manifest": module["NOTEBOOK_REVIEW_PATH"], "sha256": module["NOTEBOOK_REVIEW_SHA256"]}),
           "Current Vendor tree differs from the exact additive Notebook intake")
    reject("new-route-refuses-missing-genuine-notebook-checkout-before-historical-replay",
           lambda: module["verify_reviewed_vendor"](fixture, baseline, reference),
           "Missing or aliased original Notebook SDK checkout")

    def mutation(name, path, mode=None, raw=None, oid=None):
        index = evidence / ("index-" + name)
        env = dict(os.environ, GIT_INDEX_FILE=str(index))
        command(fixture, "read-tree", baseline, env=env)
        if mode is None:
            command(fixture, "update-index", "--force-remove", path, env=env)
        else:
            if oid is None:
                oid = command(fixture, "hash-object", "-w", "--stdin", data=raw).decode().strip()
            command(fixture, "update-index", "--add", "--cacheinfo",
                    mode + "," + oid + "," + path, env=env)
        changed_tree = command(fixture, "write-tree", env=env).decode().strip()
        return command(fixture, "-c", "user.name=PRO-03 isolated source controls",
                       "-c", "user.email=pro-03@localhost", "commit-tree", changed_tree,
                       "-p", baseline, "-m", "Rejected disposable fixture: " + name).decode().strip()

    entries = module["vendor_entries"](fixture, f14)
    regular = next(path for path in sorted(entries) if entries[path]["kind"] == "blob")
    for name, path, mode, raw, oid in [
        ("changed-preserved-source", regular, "100644", b"wrong source\n", None),
        ("changed-preserved-mode", regular, "100755", None, entries[regular]["object"]),
        ("removed-preserved-source", regular, None, None, None),
        ("additional-vendor-leaf", "Vendor/unreviewed.txt", "100644", b"extra\n", None),
        ("wrong-notebook-pin", module["NOTEBOOK_GITLINK"], "160000", None, f14),
        ("notebook-gitlink-replaced-by-copy", module["NOTEBOOK_GITLINK"], "100644", b"copy\n", None),
    ]:
        revision = mutation(name, path, mode, raw, oid)
        command(fixture, "update-ref", "HEAD", revision, baseline)
        try:
            reject(name, lambda: exact_tree(revision), "Current Vendor tree differs")
        finally:
            command(fixture, "update-ref", "HEAD", baseline, revision)
    revision = mutation("actual-head-drift", regular, "100644", b"head only\n")
    command(fixture, "update-ref", "HEAD", revision, baseline)
    try:
        reject("declared-source-cannot-hide-head-drift", exact_tree, "Current Vendor tree differs")
    finally:
        command(fixture, "update-ref", "HEAD", baseline, revision)

    for name, value in [
        ("foreign-notebook-url", modules.replace(module["NOTEBOOK_REPOSITORY"].encode(),
                                               b"https://example.invalid/foreign.git")),
        ("duplicate-notebook-declaration", modules + module["NOTEBOOK_GITMODULES_ADDITION"]),
    ]:
        revision = mutation(name, ".gitmodules", "100644", value)
        command(fixture, "update-ref", "HEAD", revision, baseline)
        try:
            reject(name, lambda: exact_tree(revision), "submodule declaration changed beyond")
        finally:
            command(fixture, "update-ref", "HEAD", baseline, revision)

    original = (fixture / regular).read_bytes()
    command(fixture, "update-index", "--assume-unchanged", regular)
    (fixture / regular).write_bytes(original + b"\nhidden physical drift\n")
    try:
        reject("physical-source-cannot-hide-behind-index-flags", exact_tree,
               "Actual source bytes or mode differ")
    finally:
        (fixture / regular).write_bytes(original)
        command(fixture, "update-index", "--no-assume-unchanged", regular)

    # These delegate controls intentionally use the pinned System contract as
    # data, not a fabricated historical execution receipt. They exercise only
    # original pure consumer/build-input predicates, not the full source gate.
    system_review = json.loads((fixture / system["REVIEW_PATH"]).read_bytes())
    previous = {"manifest": system["REVIEW_PATH"], "manifest_sha256": system["REVIEW_SHA256"],
                "native_qualified": False, "consumer_inputs": system["CONSUMERS"],
                "build_inputs": system_review["build_inputs"]}
    consumer = {"manifest": composed["REVIEW_PATH"], "manifest_sha256": composed["REVIEW_SHA256"],
                "native_qualified": False,
                "compiled_producer_admission": "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE",
                "historical_predecessor": previous}
    js, native = module["reviewed_vendor_consumer_paths"](consumer)
    extra = composed["additional_consumer_paths"](consumer, module, system)
    record("current-system-consumer-inventory-is-preserved",
           js == system["JS_PATHS"] and len(js) == 7 and native == system["NATIVE_PATHS"]
           and extra == system["additional_consumer_paths"](previous, module),
           "Exact original7 JS/2 native plus build-time/support inventories")
    before = json.loads(command(fixture, "show", module["INTEGRATION_BASE"] + ":" + module["INPUTS"]))
    after = dict(before, embedded_js_overlay_paths=list(system["JS_PATHS"]))
    transition = module["verify_reviewed_build_inputs"](before, after, consumer)
    record("original-system-build-input-transition-is-delegated",
           transition["after"] == system["JS_PATHS"],
           "Pure exact original binding predicate; no source or producer execution receipt minted")
    key = next(key for key in system_review["build_inputs"]["baseline_common"]
               if key != "embedded_js_overlay_paths")
    changed = dict(after)
    changed[key] = "unreviewed-fixture-input"
    reject("changed-original-artifact-or-build-input-is-refused",
           lambda: module["verify_reviewed_build_inputs"](before, changed, consumer),
           "Unreviewed R2 engine, resource, artifact or build input")
    reject("native-credit-cannot-be-injected-into-source-consumer-plan",
           lambda: module["reviewed_vendor_consumer_paths"](dict(consumer, native_qualified=True)),
           "Unpinned composed source consumer plan")
    assert command(fixture, "rev-parse", "HEAD").decode().strip() == baseline
    receipt = {"started_at": started, "finished_at": datetime.now(timezone.utc).isoformat(),
               "disposable_fixture_commit": baseline, "fixture_vendor_tree": composed["VENDOR_TREE"],
               "original_source_parents": [f14, donor],
               "passed": sum(row["passed"] for row in results),
               "failed": sum(not row["passed"] for row in results),
               "cases": results, "native_qualified": False,
               "scope": "new composed source-boundary controls; original full System gate and physical Notebook SDK positive NOT_RUN",
               "borrowed_objects": str(source),
               "input_hashes": {str(path.relative_to(candidate)): hashlib.sha256(path.read_bytes()).hexdigest()
                               for path in candidate.rglob("*") if path.is_file()}}
    (evidence / "receipt.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"passed": receipt["passed"], "failed": receipt["failed"],
                      "scope": receipt["scope"]}), flush=True)
    return 0 if not receipt["failed"] else 1

def system_replay_main():
    """Exercise the new real-Git replay boundary, never the full System gate."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--focused-system-replay", action="store_true", required=True)
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--candidate-root", required=True, type=Path)
    parser.add_argument("--evidence-directory", required=True, type=Path)
    args = parser.parse_args()
    source = args.source_root.resolve(strict=True)
    candidate = args.candidate_root.resolve(strict=True)
    evidence = args.evidence_directory.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    source_sha = command(source, "rev-parse", "HEAD").decode().strip()
    source_status = command(source, "status", "--porcelain=v1", "--untracked-files=all")
    gate = runpy.run_path(str(source / "Scripts/CI/final_integration_source.py"))
    system = gate["system_vendor_module"]()
    helper_path = candidate / "Scripts/CI/reviewed_composed_notebook_vendor.py"
    test_path = candidate / "Tests/HQ/unified-documents-source-admission/test_notebook_vendor_admission.py"
    frozen = {str(path.relative_to(candidate)): hashlib.sha256(path.read_bytes()).hexdigest()
              for path in (helper_path, test_path)}
    module = runpy.run_path(str(helper_path))
    product = system["REVIEW_SOURCE"]
    metadata = module["SYSTEM_METADATA_SOURCE"]
    assert metadata == "9b62fad8ccb20a37e1e1f7f8b43d2d6c002038ca"
    paths = [system["MODULE_PATH"], system["REVIEW_PATH"], gate["VENDOR_REVIEW_PATH"],
             gate["SEMANTIC_REVIEW_PATH"], gate["HANLIN_REVIEW_PATH"]]
    fixture = evidence / "isolated-real-git-fixture"
    clone = subprocess.run(["git", "clone", "--shared", "--no-checkout", str(source), str(fixture)],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=90)
    (evidence / "clone.stdout").write_bytes(clone.stdout)
    (evidence / "clone.stderr").write_bytes(clone.stderr)
    clone.check_returncode()
    command(fixture, "update-ref", "--no-deref", "HEAD", source_sha)
    for path in paths:
        target = fixture / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(command(fixture, "show", source_sha + ":" + path))
    started = datetime.now(timezone.utc).isoformat()
    results, delegate_calls = [], []
    replay = module["replay_original_system"]
    # runpy's returned mapping need not be the live function globals.
    replay_globals = replay.__globals__
    assert replay_globals["SYSTEM_METADATA_SOURCE"] == metadata

    def record(name, passed, detail):
        row = {"name": name, "passed": passed, "detail": detail}
        results.append(row)
        with (evidence / "cases.jsonl").open("a") as log:
            log.write(json.dumps(row, sort_keys=True) + "\n")
        print(json.dumps(row, sort_keys=True), flush=True)

    def observe_delegate(snapshot, original_product, reference, original_gate):
        """Explicit final-delegate double: inspect bytes, run only load_review."""
        assert original_gate is gate and reference == system["REFERENCE"]
        assert original_product == product
        assert command(snapshot, "rev-parse", "HEAD").decode().strip() == metadata
        assert command(snapshot, "rev-parse", "HEAD:Vendor").decode().strip() == system["REVIEW_TREE"]
        objects = command(fixture, "rev-parse", "--path-format=absolute",
                          "--git-path", "objects").decode().strip()
        assert (snapshot / ".git/objects/info/alternates").read_bytes() == (objects + "\n").encode()
        for path in paths:
            assert (snapshot / path).read_bytes() == command(fixture, "show", metadata + ":" + path)
        review = system["load_review"](snapshot, reference, gate)
        assert review["reviewed_product_source"] == product and review["native_qualified"] is False
        physical = {}
        for path, entry in gate["vendor_entries"](fixture, product).items():
            if entry["kind"] == "commit":
                assert (snapshot / path).is_dir()
                continue
            raw = (snapshot / path).read_bytes()
            assert hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == entry["object"]
            physical[path] = hashlib.sha256(raw).hexdigest()
        assert len(physical) == 214
        assert not command(snapshot, "diff", "--name-only", "--ignore-submodules=all",
                           "HEAD", "--", "Vendor")
        observation = {"metadata_head": metadata, "product_argument": original_product,
                       "physical_vendor_files": len(physical),
                       "physical_vendor_sha256": physical,
                       "original_load_review": "PASS",
                       "full_original_System_gate": "NOT_RUN",
                       "delegate": "explicit observation double, not an admission receipt"}
        delegate_calls.append(observation)
        return {"application_source_sha": product, "reviewed_product_source": product,
                "vendor_tree": system["REVIEW_TREE"], "native_qualified": False}

    observed_system = dict(system, verify_system_vendor=observe_delegate)

    def invoke():
        return replay(fixture, gate, observed_system)

    try:
        returned = invoke()
        record("authentic-metadata-head-retains-original-product-argument",
               len(delegate_calls) == 1 and returned["application_source_sha"] == product,
               {"metadata_head": metadata, "product_argument": product,
                "physical_vendor_files": 214, "original_load_review": "PASS",
                "full_original_System_gate": "NOT_RUN"})
    except Exception as error:
        record("authentic-metadata-head-retains-original-product-argument", False, repr(error))

    def reject(name, operation, required_message):
        before = len(delegate_calls)
        try:
            operation()
        except RuntimeError as error:
            record(name, required_message in str(error) and len(delegate_calls) == before, str(error))
        except Exception as error:
            record(name, False, "Wrong failure: " + repr(error))
        else:
            record(name, False, "Invalid input reached or passed the final delegate")

    def wrong_carrier(name, revision, message):
        replay_globals["SYSTEM_METADATA_SOURCE"] = revision
        try:
            reject(name, invoke, message)
        finally:
            replay_globals["SYSTEM_METADATA_SOURCE"] = metadata

    wrong_carrier("product-without-later-metadata-is-refused", product,
                  "A retained original System metadata object changed")
    wrong_carrier("first-carrier-with-unfixed-original-helper-is-refused",
                  "40883d1109797772649e646602204964416f0847",
                  "A retained original System metadata object changed")
    wrong_carrier("later-product-tree-cannot-substitute-for-metadata",
                  module["F14_SOURCE"],
                  "Original System metadata carrier changed the product Vendor tree")

    for name, path in [
        ("physical-system-contract-drift-is-refused", system["REVIEW_PATH"]),
        ("physical-original-helper-drift-is-refused", system["MODULE_PATH"]),
        ("physical-prior-contract-drift-is-refused", gate["HANLIN_REVIEW_PATH"]),
    ]:
        target = fixture / path
        original = target.read_bytes()
        target.write_bytes(original + b"\n")
        try:
            reject(name, invoke, "Uncommitted admission input: " + path)
        finally:
            target.write_bytes(original)

    assert command(fixture, "rev-parse", "HEAD").decode().strip() == source_sha
    assert command(source, "rev-parse", "HEAD").decode().strip() == source_sha
    assert command(source, "status", "--porcelain=v1", "--untracked-files=all") == source_status
    assert all(hashlib.sha256((candidate / path).read_bytes()).hexdigest() == digest
               for path, digest in frozen.items())
    assert all((fixture / path).read_bytes() == command(fixture, "show", source_sha + ":" + path)
               for path in paths)
    receipt = {
        "started_at": started, "finished_at": datetime.now(timezone.utc).isoformat(),
        "actual_source_head": source_sha, "product_argument": product,
        "metadata_head": metadata, "input_hashes": frozen,
        "passed": sum(row["passed"] for row in results),
        "failed": sum(not row["passed"] for row in results),
        "cases": results, "delegate_observations": delegate_calls,
        "scope": "new replay provenance/materialization boundary with real Git and original load_review",
        "full_original_System_gate": "NOT_RUN", "historical_20_controls": "NOT_RERUN",
        "native_qualified": False,
        "borrowed_objects": str(source),
        "retained_original_red": "Root source-prepare18; no duplicate full gate invocation",
    }
    (evidence / "receipt.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"passed": receipt["passed"], "failed": receipt["failed"],
                      "scope": receipt["scope"]}), flush=True)
    return 0 if not receipt["failed"] else 1


def application_main():
    """New transition controls: real Git; final SDK inspection explicitly doubled."""
    import copy
    from unittest.mock import patch

    parser = argparse.ArgumentParser()
    parser.add_argument("--focused-application", action="store_true")
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--candidate-root", required=True, type=Path)
    parser.add_argument("--evidence-directory", required=True, type=Path)
    parser.add_argument("--original-hanlin-source", required=True, type=Path)
    args = parser.parse_args()
    source = args.source_root.resolve(strict=True)
    candidate = args.candidate_root.resolve(strict=True)
    original_source = args.original_hanlin_source.resolve(strict=True)
    evidence = args.evidence_directory.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    started = datetime.now(timezone.utc).isoformat()
    migration = "4a4523ada4e4991149e535d5abf6a7eecbfd844f"
    source_head = command(source, "rev-parse", "HEAD").decode().strip()
    assert source_head == migration
    paths = [
        "Scripts/CI/reviewed_composed_notebook_vendor.py",
        "Scripts/CI/final_integration_source.py",
        "Scripts/CI/reviewed-composed-hanlin99-vendor.inputs.json",
        "Scripts/CI/hanlin_application_source.py",
    ]
    frozen = {name: hashlib.sha256((candidate / name).read_bytes()).hexdigest() for name in paths}
    fixture = evidence / "isolated-git-fixture"
    subprocess.run(["git", "clone", "--shared", "--no-checkout", str(source), str(fixture)],
                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=90)
    command(fixture, "config", "core.autocrlf", "false")
    command(fixture, "config", "core.hooksPath", str(evidence / "empty-hooks"))
    command(fixture, "update-ref", "--no-deref", "HEAD", migration)
    command(fixture, "read-tree", migration)
    for name in paths:
        raw = (candidate / name).read_bytes()
        oid = command(fixture, "hash-object", "-w", "--stdin", data=raw).decode().strip()
        command(fixture, "update-index", "--add", "--cacheinfo", "100644," + oid + "," + name)
    tree = command(fixture, "write-tree").decode().strip()
    baseline = command(fixture, "-c", "user.name=PRO-03 isolated transition controls",
                       "-c", "user.email=pro-03@localhost", "commit-tree", tree, "-p", migration,
                       "-m", "DISPOSABLE CONTROL: original migration plus proposed admission").decode().strip()
    command(fixture, "update-ref", "--no-deref", "HEAD", baseline)
    command(fixture, "sparse-checkout", "init", "--cone")
    command(fixture, "sparse-checkout", "set", "Scripts/CI", "Vendor")
    command(fixture, "checkout", "--detach", "--force", baseline)
    gate = runpy.run_path(str(fixture / "Scripts/CI/final_integration_source.py"))
    composed, system = gate["composed_vendor_module"](), gate["system_vendor_module"]()
    reference = composed["APPLICATION_REFERENCE"]
    review = composed["load_application_review"](fixture, reference, gate)
    prior = composed["load_review"](fixture, composed["REFERENCE"], gate, system)
    results = []

    def record(name, passed, detail):
        row = {"name": name, "passed": bool(passed), "detail": detail}
        results.append(row)
        with (evidence / "cases.jsonl").open("a") as stream:
            stream.write(json.dumps(row, sort_keys=True) + "\n")
        print(json.dumps(row, sort_keys=True), flush=True)

    def reject(name, operation, message, exception=(RuntimeError, ValueError, FileNotFoundError)):
        try:
            operation()
        except exception as error:
            record(name, message in str(error), type(error).__name__ + ": " + str(error))
        except Exception as error:
            record(name, False, "Wrong failure: " + repr(error))
        else:
            record(name, False, "Invalid input was admitted")

    def exact_tree(declared=baseline):
        return composed["verify_application_tree"](
            fixture, declared, command(fixture, "rev-parse", "HEAD").decode().strip(),
            review, prior, gate, system)

    physical, notebook, modules = exact_tree()
    transition = gate["application_vendor_transition"](fixture, baseline, reference)
    record("real-migration-and-complete-retained-physical-leaves",
           len(physical) == 215 and len(review["application"]["products"]) == 14
           and transition["hanlin_source"] == review["application"]["revision"]
           and transition["hanlin_source_mode"] == "application-v1"
           and transition["profile_input_paths"] == [
               composed["APPLICATION_REVIEW_PATH"], review["application"]["verifier"]["path"],
               review["application"]["contract"]["path"], ".gitignore"],
           {"migration": migration, "disposable_head": baseline,
            "preserved_vendor_leaves": review["preserved_inventory"],
            "physical_regular_files": len(physical), "gitmodules_sha256": modules,
            "full_original_installation": "NOT_EXECUTED"})
    reject("new-head-cannot-downgrade-to-old-composed-reference",
           lambda: gate["verify_reviewed_vendor"](fixture, composed["APPLICATION_BASE"], composed["REFERENCE"]),
           "Missing exact managed Hanlin application Vendor review")
    reject("changed-new-reference-is-refused",
           lambda: gate["application_vendor_transition"](fixture, baseline, dict(reference, sha256="0" * 64)),
           "Missing exact managed Hanlin application Vendor review")
    reject("old-public-composed-tree-predicate-is-unchanged",
           lambda: composed["verify_composed_vendor"](fixture, baseline, composed["REFERENCE"], gate, system),
           "Current Vendor tree differs from the exact composed intake")

    def mutation(name, path, mode, raw=None, oid=None):
        index = evidence / ("index-" + name)
        env = dict(os.environ, GIT_INDEX_FILE=str(index))
        command(fixture, "read-tree", baseline, env=env)
        if oid is None:
            oid = command(fixture, "hash-object", "-w", "--stdin", data=raw).decode().strip()
        command(fixture, "update-index", "--add", "--cacheinfo", mode + "," + oid + "," + path, env=env)
        changed_tree = command(fixture, "write-tree", env=env).decode().strip()
        return command(fixture, "-c", "user.name=PRO-03 isolated transition controls",
                       "-c", "user.email=pro-03@localhost", "commit-tree", changed_tree,
                       "-p", baseline, "-m", "DISPOSABLE CONTROL: " + name).decode().strip()

    for name, path, mode, raw, oid in [
        ("foreign-vendor-leaf", sorted(physical)[0], "100644", b"CONTROL CHANGE\n", None),
        ("wrong-hanlin-pin", "Vendor/HanlinSDK", "160000", None,
         review["gitlink_transition"]["before"]["object"]),
    ]:
        changed = mutation(name, path, mode, raw=raw, oid=oid)
        command(fixture, "update-ref", "--no-deref", "HEAD", changed)
        try:
            reject(name + "-is-refused", lambda: exact_tree(changed),
                   "Managed Hanlin Vendor tree differs from the exact migration")
        finally:
            command(fixture, "update-ref", "--no-deref", "HEAD", baseline)
    contract_path = fixture / composed["APPLICATION_REVIEW_PATH"]
    raw_contract = contract_path.read_bytes()
    contract_path.write_bytes(raw_contract + b"\n")
    try:
        reject("uncommitted-transition-contract-is-refused",
               lambda: composed["load_application_review"](fixture, reference, gate),
               "Uncommitted admission input")
    finally:
        contract_path.write_bytes(raw_contract)
    reject("missing-original-notebook-cannot-reach-sdk-admission",
           lambda: gate["verify_reviewed_vendor"](fixture, baseline, reference),
           "Notebook SDK is not its own exact original Git checkout")

    # A genuine original99 Git index, with only root files sparsely checked out,
    # supplies an honest submodule status fixture. This is NOT an installation.
    sdk = fixture / "Vendor/HanlinSDK"
    sdk.mkdir(parents=True, exist_ok=True)
    command(sdk, "init", "--quiet")
    objects = command(original_source, "rev-parse", "--path-format=absolute",
                      "--git-path", "objects").decode().strip()
    assert Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects
    (sdk / ".git/objects/info/alternates").write_bytes((objects + "\n").encode())
    command(sdk, "remote", "add", "origin", "https://github.com/davidpovarsky/hanlin-ai.git")
    command(sdk, "config", "core.autocrlf", "false")
    command(sdk, "config", "core.hooksPath", str(evidence / "empty-hooks"))
    pin = review["application"]["revision"]
    command(sdk, "update-ref", "--no-deref", "HEAD", pin)
    command(sdk, "sparse-checkout", "init", "--cone")
    command(sdk, "sparse-checkout", "set")
    command(sdk, "read-tree", "-mu", pin)
    original_app = runpy.run_path(str(fixture / review["application"]["verifier"]["path"]))
    reject("absent-managed-marker-refuses-without-installer",
           lambda: composed["original_application_observation"](fixture, review, gate),
           "maktabah-application-source.json")
    contract, contract_bytes = original_app["read_contract"](fixture)
    profile = original_app["qualified_profile"](contract)
    observed = {
        "schema": original_app["SCHEMA"], "mode": "application-v1",
        "revision": pin, "tree": contract["tree"], "products": contract["products"],
        "contractSHA256": hashlib.sha256(contract_bytes).hexdigest(),
        "profileQualification": profile,
        "nativeManagedSourceSHA256": review["application"]["native_prepared_source_sha256"],
        "acceptance": review["application"]["acceptance"],
        "nativeAcceptance": False, "originalAppAdmission": False,
        "inventory": {"CONTROL_ONLY": {"sha256": hashlib.sha256(b"delegate observation").hexdigest()}},
    }
    marker = sdk / original_app["MARKER"]
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.write_text(json.dumps(observed, sort_keys=True) + "\n")
    # This deliberate foreign file would be rejected by real installed_inventory.
    # It creates a stable actual Git M for the final-delegate observer controls.
    (sdk / "CONTROL-UNTRACKED-NOT-INSTALLED").write_text("NOT A MANAGED SDK\n")
    actual_status = composed["application_host_status"](fixture, gate)
    assert actual_status == " M Vendor/HanlinSDK\0"
    calls = []
    delegate_state = {"observed": observed, "error": None}
    actual_run_path = runpy.run_path
    actual_app_path = str(fixture / review["application"]["verifier"]["path"])

    def observe_prepare(root, revision, **options):
        calls.append({"root": str(root), "revision": revision, "options": options})
        assert Path(root) == fixture and revision == pin and options == {"check": True}
        if delegate_state["error"] is not None:
            raise ValueError(delegate_state["error"])
        return copy.deepcopy(delegate_state["observed"])

    def observe_load(path, *args, **kwargs):
        actual = actual_run_path(path, *args, **kwargs)
        if str(path) == actual_app_path:
            actual["prepare_application"] = observe_prepare
        return actual

    # Only the final original installation inspector is replaced. Real contract,
    # qualified profile, original path checks, bytes and host Git remain active.
    with patch.object(runpy, "run_path", side_effect=observe_load):
        first, marker_sha = composed["original_application_observation"](fixture, review, gate)
        prior_review = {
            "scope": review["scope"], "manifest": reference["manifest"],
            "manifest_sha256": reference["sha256"], "native_qualified": False,
            "compiled_producer_admission": review["compiled_producer_admission"],
            "application_source_sha": baseline, "observed_head": baseline,
            "vendor_tree": composed["APPLICATION_VENDOR_TREE"],
            "hanlin_source_mode": "application-v1", "host_status": actual_status,
            "original_hanlin_application": first, "original_hanlin_marker_sha256": marker_sha,
        }
        final = gate["verify_application_vendor_host_status"](fixture, prior_review)
        record("final-sdk-check-is-fresh-and-json-safe",
               final == actual_status and json.loads(json.dumps(final)) == actual_status
               and len(calls) == 2 and all(row["options"] == {"check": True} for row in calls),
               {"scope": "FINAL_ORIGINAL_INSPECTION_DELEGATE_OBSERVER",
                "original_calls": calls, "outer_status": final,
                "real_materialization_or_native_acceptance": False})
        changed_observation = copy.deepcopy(observed)
        changed_observation["inventory"]["CONTROL_ONLY"]["sha256"] = hashlib.sha256(b"changed observation").hexdigest()
        delegate_state["observed"] = changed_observation
        marker.write_text(json.dumps(changed_observation, sort_keys=True) + "\n")
        reject("internal-inventory-drift-with-same-outer-M-is-refused",
               lambda: gate["verify_application_vendor_host_status"](fixture, prior_review),
               "inventory or marker drifted after admission")
        delegate_state["observed"] = observed
        marker.write_text(json.dumps(observed, sort_keys=True) + "\n\n")
        reject("marker-byte-drift-with-same-json-and-outer-M-is-refused",
               lambda: gate["verify_application_vendor_host_status"](fixture, prior_review),
               "inventory or marker drifted after admission")
        marker.write_text(json.dumps(observed, sort_keys=True) + "\n")
        delegate_state["error"] = "CONTROL original managed inspection refused changed bytes"
        reject("original-inspector-refusal-is-propagated",
               lambda: gate["verify_application_vendor_host_status"](fixture, prior_review),
               "original managed inspection refused")
        delegate_state["error"] = None

    # Real host/index changes, never a fabricated porcelain response.
    dirty = fixture / ".gitignore"
    old_ignore = dirty.read_bytes()
    dirty.write_bytes(old_ignore + b"\n# CONTROL DIRTY\n")
    try:
        reject("unrelated-host-working-change-is-refused",
               lambda: composed["application_host_status"](fixture, gate),
               "Only the original managed Hanlin")
        command(fixture, "add", "--", ".gitignore")
        reject("staged-host-change-is-refused",
               lambda: composed["application_host_status"](fixture, gate),
               "Staged host changes")
    finally:
        command(fixture, "reset", "-q", "HEAD", "--", ".gitignore")
        dirty.write_bytes(old_ignore)
    unrelated = fixture / "CONTROL-OUTER-UNTRACKED"
    unrelated.write_text("CONTROL ONLY\n")
    try:
        reject("unrelated-untracked-host-file-is-refused",
               lambda: composed["application_host_status"](fixture, gate),
               "Only the original managed Hanlin")
    finally:
        unrelated.unlink()

    system_definition = system["load_review"](fixture, system["REFERENCE"], gate)
    predecessor = {
        "manifest": system["REVIEW_PATH"], "manifest_sha256": system["REVIEW_SHA256"],
        "native_qualified": False, "consumer_inputs": system["CONSUMERS"],
        "build_inputs": system_definition["build_inputs"],
    }
    before = json.loads(command(fixture, "show", gate["INTEGRATION_BASE"] + ":" + gate["INPUTS"]))
    after = json.loads(command(fixture, "show", migration + ":" + gate["INPUTS"]))
    after.update(hanlin_gitlink=pin, hanlin_source_mode="application-v1")
    reviewed = dict(prior_review, historical_predecessor=predecessor)
    accepted = gate["verify_reviewed_build_inputs"](before, after, reviewed)
    record("only-new-mode-delegates-unchanged-original-build-predicates",
           accepted["hanlin_application"]["revision"] == pin
           and accepted["original_system"]["after"] == list(system["JS_PATHS"]),
           {"scope": "ORIGINAL_BUILD_INPUT_FUNCTION_ONLY", "transition": accepted})
    for name, changed, message in [
        ("missing-mode", {k: v for k, v in after.items() if k != "hanlin_source_mode"},
         "Only the exact original full application build mode"),
        ("legacy-mode", dict(after, hanlin_source_mode="packages-v1"),
         "Only the exact original full application build mode"),
        ("unrelated-engine-key", dict(after, permit_other_engine=True),
         "Unreviewed R2 engine, resource, artifact or build input"),
    ]:
        reject(name + "-is-refused",
               lambda value=changed: gate["verify_reviewed_build_inputs"](before, value, reviewed), message)

    assert command(source, "rev-parse", "HEAD").decode().strip() == source_head
    assert command(fixture, "rev-parse", "HEAD").decode().strip() == baseline
    assert all(hashlib.sha256((candidate / name).read_bytes()).hexdigest() == value
               for name, value in frozen.items())
    receipt = {
        "started_at": started, "finished_at": datetime.now(timezone.utc).isoformat(),
        "source_head": source_head, "disposable_fixture_head": baseline,
        "candidate_sha256": frozen, "passed": sum(row["passed"] for row in results),
        "failed": sum(not row["passed"] for row in results), "cases": results,
        "original_delegate_observations": calls,
        "physical_original_vendor_sha256": physical,
        "scope": "NEW_SOURCE_TRANSITION_WITH_REAL_GIT_AND_EXPLICIT_FINAL_INSPECTOR_OBSERVER",
        "actual_managed_sdk_installation": "NOT_RUN",
        "complete_original_historical_System_replay": "NOT_RERUN",
        "old_test_groups": "NOT_RERUN", "native_qualified": False,
    }
    (evidence / "receipt.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"passed": receipt["passed"], "failed": receipt["failed"],
                      "scope": receipt["scope"]}), flush=True)
    return 0 if not receipt["failed"] else 1


if __name__ == "__main__":
    if "--focused-application" in sys.argv:
        sys.exit(application_main())
    if "--focused-system-replay" in sys.argv:
        sys.exit(system_replay_main())
    if "--focused-composed" in sys.argv:
        sys.exit(composed_main())
    sys.exit(main())
