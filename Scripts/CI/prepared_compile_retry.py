#!/usr/bin/env python3
"""Retain original failed-build preparation and resume only its compiler route.

This receipt never confers app, UI, runtime, archive, or distribution acceptance.
The original HQ still executes its native compiler and every post-build gate.
"""
import argparse
import ast
import base64
import copy
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import signal
import subprocess
import sys
import zipfile

SCHEMA = "otzaria.original-prepared-compiler-retry/1"
STATUS = "ORIGINAL_PREPARATION_CAPTURED_AFTER_COMPILER_FAILURE"
HQ = "Scripts/CI/hq-stage2-focused-apple.py"
INPUTS = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
EVIDENCE = "build/hq-stage2"
MUTABLE_CONFIG = {"application_source_sha", "application_trees", "final_product_source", "mac_shared_composition"}
COPY_FIELDS = ("native_context", "artifact_inputs", "resource_inputs", "hanlin_sdk_source",
               "generated_configuration", "package_alternates_relocation")


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"), timeout=90)


def owned(root, name, *, exists=True):
    relative = Path(name)
    require(isinstance(name, str) and relative.as_posix() == name and not relative.is_absolute()
            and relative.parts and all(x not in (".", "..") for x in relative.parts),
            "Invalid retained preparation path")
    path = root / relative
    require(path.resolve().is_relative_to(root) and not any(
        p.is_symlink() for p in (path, *path.parents) if p.is_relative_to(root)),
        "Retained preparation path is aliased")
    require(not exists or path.exists(), "Missing retained preparation path: " + name)
    return path


def modules(root):
    # Capture may be launched from the review worktree before the consumer moves.
    # Original SDK helpers must still resolve imports in that physical consumer.
    ci = owned(root, "Scripts/CI")
    if not sys.path or sys.path[0] != str(ci):
        sys.path.insert(0, str(ci))
    return (runpy.run_path(str(root / "Scripts/CI/mac-prepared-inputs.py")),
            runpy.run_path(str(root / "Scripts/CI/prepared_native_host_source.py")),
            runpy.run_path(str(root / "Scripts/CI/hq-original-editor-distribution.py")))


def failed_compilation(prior):
    require(prior.get("status") == "FAILED" and prior.get("scope") == "SIMULATOR_BUILD_FOR_REAL_UI"
            and prior.get("runtime") == "NOT_RUN" and prior.get("archive") is False
            and prior.get("distribution") is False, "Only a failed original Simulator compile may resume")
    require(prior.get("error") == "Focused command failed; inspect build/hq-stage2/simulator-build-for-testing.log",
            "Failure did not occur at the original native compiler")
    commands = prior.get("commands", [])
    require(commands and commands[-1][:2] == ["xcodebuild", "build-for-testing"]
            and "-disableAutomaticPackageResolution" in commands[-1],
            "Missing original final compiler invocation")
    require(prior.get("actual_source_inputs_verified", 0) > 0
            and prior.get("actual_package_checkouts")
            and isinstance(prior.get("prepared_native_host_source"), dict)
            and isinstance(prior.get("original_editor_distribution"), dict),
            "Failed compile lacks completed original preparation and SDK admission")
    return commands[-1]


def verify_test_additions_rebinding(root, captured_checkout, before, after):
    """Authenticate the original preparer's source-review-only digest change.

    The manifest remains a pinned engine/test input. Only its current project
    review may be regenerated from the actual committed product source, with
    the exact prior review and original engine/exclusion verifiers retained.
    """
    root = Path(root).resolve(strict=True)
    additions = "Scripts/CI/hq-stage2-otzaria-test-additions.json"
    binding_path = "Scripts/CI/final_integration_source.py"
    project = "Maktabah.xcodeproj/project.pbxproj"
    require(re.fullmatch(r"[a-f0-9]{40}", captured_checkout or ""),
            "Derived test-additions binding needs the captured source identity")
    old_raw = git(root, "show", captured_checkout + ":" + additions)
    current_raw = owned(root, additions).read_bytes()
    require(current_raw == git(root, "show", "HEAD:" + additions),
            "Derived test-additions input is not committed")
    lf = lambda raw: raw.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n").encode("utf-8")
    require(hashlib.sha256(lf(old_raw)).hexdigest() == before["otzaria_test_additions_sha256"]
            and hashlib.sha256(lf(current_raw)).hexdigest() == after["otzaria_test_additions_sha256"],
            "Original or current derived test-additions digest differs")
    old, current = json.loads(old_raw), json.loads(current_raw)
    source = after["application_source_sha"]
    source_input = json.loads(git(root, "show", source + ":" + additions))
    retained = lambda value: {key: item for key, item in value.items()
                              if key != "final_integrated_project_review"}
    require(retained(old) == retained(source_input) == retained(current),
            "An engine test, producer input, exclusion or historical contract changed")
    previous_profile = json.loads(git(root, "show",
        source + ":Scripts/CI/final-integration-source.inputs.json"))
    project_blob = git(root, "rev-parse", source + ":" + project).decode().strip()
    require(git(root, "rev-parse", "HEAD:" + project).decode().strip() == project_blob,
            "Derived source review changed the canonical project")
    patch = git(root, "diff", "--binary", "--full-index", "--no-ext-diff",
                previous_profile["application_source_sha"], source, "--", project)
    review = current["final_integrated_project_review"]
    require(set(review) == {"application_source_sha", "reviewed_project_blob", "native_acceptance",
                "standalone_engine_tests_not_in_app_target", "previous_review_preserved",
                "project_delta_from_previous_review", "source_review_scope"}
            and review["application_source_sha"] == source
            and review["reviewed_project_blob"] == project_blob
            and review["native_acceptance"] == "NOT_CLAIMED"
            and review["standalone_engine_tests_not_in_app_target"] is True
            and review["previous_review_preserved"] == source_input["final_integrated_project_review"]
            and review["project_delta_from_previous_review"] == {
                "bytes": len(patch), "sha256": hashlib.sha256(patch).hexdigest()}
            and isinstance(review["source_review_scope"], str) and review["source_review_scope"].strip(),
            "Derived project review is not the exact original source transition")
    hq_raw, binding_raw = owned(root, HQ).read_bytes(), owned(root, binding_path).read_bytes()
    require(hq_raw == git(root, "show", "HEAD:" + HQ)
            and binding_raw == git(root, "show", "HEAD:" + binding_path)
            and original_functions(hq_raw) == original_functions(git(
                root, "show", captured_checkout + ":" + HQ))
            and original_functions(binding_raw)["verify_additions"] == original_functions(git(
                root, "show", captured_checkout + ":" + binding_path))["verify_additions"],
            "Original additions/exclusion verifier changed")
    binding = runpy.run_path(str(root / binding_path))
    baseline = json.loads(git(root, "show", binding["INTEGRATION_BASE"] + ":" + additions))
    binding["verify_additions"](baseline, current, project_blob)
    original_hq = runpy.run_path(str(root / HQ))
    require(original_hq["ROOT"] == root and original_hq["TEST_ADDITIONS_MANIFEST"] == root / additions,
            "Original additions verifier resolved a different source")
    observed = original_hq["verify_otzaria_test_additions"](after)
    require(observed["manifest_sha256_lf"] == after["otzaria_test_additions_sha256"]
            and observed["producer_sha"] == before["engine_producer_sha"]
            and owned(root, additions).read_bytes() == current_raw,
            "Original engine additions observation changed")
    return {"scope": "ORIGINAL_SOURCE_REVIEW_METADATA_ONLY",
        "before_sha256": before["otzaria_test_additions_sha256"],
        "after_sha256": after["otzaria_test_additions_sha256"],
        "captured_checkout": captured_checkout, "application_source_sha": source,
        "preserved_review_source": source_input["final_integrated_project_review"]["application_source_sha"],
        "original_engine_verification": observed, "native_qualified": False}


def stable_configuration(before, after, *, root=None, captured_checkout=None):
    derived = "otzaria_test_additions_sha256"
    changed = before.get(derived) != after.get(derived)
    fields = MUTABLE_CONFIG | ({derived} if changed else set())
    require({k:v for k,v in before.items() if k not in fields}
            == {k:v for k,v in after.items() if k not in fields},
            "A dependency/engine/resource preparation input changed")
    require(before["application_trees"]["Maktabah.xcodeproj"]
            == after["application_trees"]["Maktabah.xcodeproj"],
            "Canonical native project changed; original Pods preparation is required")
    if changed:
        require(root is not None and captured_checkout is not None,
                "Changed test-additions digest requires original source authentication")
        return verify_test_additions_rebinding(root, captured_checkout, before, after)
    return None


def original_functions(raw):
    tree = ast.parse(raw)
    return {node.name: ast.dump(node, include_attributes=False) for node in tree.body
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name != "main"}


def approved_vendor_delta(changed, bundle_plan):
    overlays = bundle_plan.get("overlay_paths", [])
    require(bundle_plan.get("mode") == "REBUILD_EXACT_REVIEWED_JS" or not changed,
            "Changed Vendor input has no original reviewed bundle plan")
    require(set(changed).issubset(overlays),
            "Prepared Vendor producer changed outside the exact reviewed JavaScript overlays")
    return bool(changed)


def capture(root, output):
    root = Path(root).resolve(strict=True)
    target = owned(root, output, exists=False)
    require(output.startswith("build/") and not target.exists(), "Capture must use a new owned build directory")
    warm, prepared, sdk = modules(root)
    prior_path = owned(root, EVIDENCE + "/result.json")
    prior_raw = prior_path.read_bytes()
    prior = json.loads(prior_raw)
    command = failed_compilation(prior)
    head = git(root, "rev-parse", "HEAD").decode().strip()
    require(head == prior["checkout_sha"], "Capture must precede changing the failed checkout")
    config = json.loads(owned(root, INPUTS).read_bytes())
    prepared["verify"](root, config, prior)
    sdk["require_unchanged"](root, prior["original_editor_distribution"])
    exported = json.loads(owned(root, EVIDENCE + "/original-editor/actual-exported-api.json").read_bytes())
    require(exported.get("status") == "ACTUAL_EXPORTED_API_TYPECHECK_PASS",
            "Original exported SDK compiler admission did not finish")
    tools = warm["toolchain"]()
    # HQ records stdout; the complete prepared toolchain also retains stderr
    # (the Swift driver reports its own version there). Compare like receipts.
    original_hq = runpy.run_path(str(root / HQ))
    require(original_hq["capture"]("xcodebuild", "-version") == prior["xcode"]
            and original_hq["capture"]("xcrun", "swiftc", "--version") == prior["swift"]
            and tools["sdk_version"] == prior["sdk_version"],
            "Original compiler/toolchain changed before capture")
    inventory = warm["inventory"](root, warm["INPUT_ROOTS"])
    target.mkdir()
    snapshot = target / "hq-evidence"
    snapshot.mkdir()
    # APFS clones preserve exact original evidence without another cache copy.
    # Immutable artifact ZIP/TAR inputs stay at their existing managed paths.
    for child in sorted((root / EVIDENCE).iterdir()):
        if child.name != "inputs":
            subprocess.run(["/bin/cp", "-cR", str(child), str(snapshot / child.name)], check=True)
    require((snapshot / "result.json").read_bytes() == prior_raw, "Failed receipt snapshot differs")
    relative = snapshot.relative_to(root).as_posix()
    saved = warm["inventory"](root, [relative])
    original_roots = [p.relative_to(root).as_posix() for p in sorted((root / EVIDENCE).iterdir())
                      if p.name != "inputs"]
    original = warm["inventory"](root, original_roots)
    restored = {EVIDENCE + name[len(relative):]: value for name, value in saved.items()
                if name != relative}
    warm["compare_inventory"](original, restored)
    producers = {name: digest(root / name) for name in prepared["PRODUCERS"]
                 if name not in (HQ, INPUTS)}
    producers.update({name: digest(root / name) for name in (
        "Scripts/CI/mac-prepared-inputs.py", "Scripts/CI/prepared_native_host_source.py")})
    value = {"schema": SCHEMA, "status": STATUS, "root": str(root),
        "captured_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "captured_checkout_sha": head, "helper_sha256": digest(__file__),
        "prior_build": {"path": relative + "/result.json", "sha256": hashlib.sha256(prior_raw).hexdigest()},
        "prior_evidence": relative, "evidence_inventory": saved,
        "prior_configuration": config, "preparation_producers": producers,
        "original_hq_functions": original_functions(git(root, "show", head + ":" + HQ)),
        "canonical_project": warm["canonical_project"](root),
        "input_roots": warm["INPUT_ROOTS"], "prepared_inventory": inventory,
        "toolchain": tools, "compiler_command": command,
        "sdk_admission_path": prior["original_editor_distribution"]["admission_path"],
        "app_build_accepted": False, "runtime_accepted": False}
    result = target / "capture.json"
    with result.open("x") as stream:
        json.dump(value, stream, sort_keys=True, indent=2)
        stream.write("\n")
    require(prior_path.read_bytes() == prior_raw and git(root, "rev-parse", "HEAD").decode().strip() == head,
            "Original failed source/receipt changed during capture")
    return {"status": STATUS, "manifest": result.relative_to(root).as_posix(), "sha256": digest(result),
            "prior_build_sha256": value["prior_build"]["sha256"],
            "prepared_entries": len(inventory), "retained_evidence_entries": len(saved),
            "app_build_accepted": False, "runtime_accepted": False}


def retained_capture(root, manifest, expected_sha256):
    root = Path(root).resolve(strict=True)
    path = owned(root, manifest)
    require(manifest.startswith("build/") and re.fullmatch(r"[a-f0-9]{64}", expected_sha256 or "")
            and digest(path) == expected_sha256, "Retained preparation manifest identity changed")
    value = json.loads(path.read_bytes())
    require(value.get("schema") == SCHEMA and value.get("status") == STATUS
            and value.get("root") == str(root) and value.get("helper_sha256") == digest(__file__)
            and value.get("app_build_accepted") is False and value.get("runtime_accepted") is False,
            "Unsupported or relocated failed-preparation capture")
    for name, expected in value["preparation_producers"].items():
        require(digest(owned(root, name)) == expected
                and (root / name).read_bytes() == git(root, "show", "HEAD:" + name),
                "Original preparation producer changed: " + name)
    warm, prepared, sdk = modules(root)
    require(value.get("input_roots") == warm["INPUT_ROOTS"], "Retained preparation membership changed")
    prior_path = owned(root, value["prior_build"]["path"])
    require(digest(prior_path) == value["prior_build"]["sha256"], "Original failed receipt changed")
    prior = json.loads(prior_path.read_bytes())
    require(failed_compilation(prior) == value["compiler_command"]
            and prior["checkout_sha"] == value["captured_checkout_sha"],
            "Original compiler/source receipt changed")
    return root, value, prior, warm, prepared, sdk


def verify_retained_inventory(root, value, warm):
    warm["compare_inventory"](value["evidence_inventory"],
        warm["inventory"](root, [value["prior_evidence"]]))
    warm["compare_inventory"](value["prepared_inventory"], warm["inventory"](root, value["input_roots"]))


def preflight(root, manifest, expected_sha256, config, original_preflight):
    """Run the unchanged clean-source gate with reversible authenticated custody.

    No source status is filtered and no prepared file is silently allowed. Only
    exact prior generated outputs are held; all original source gates execute.
    """
    root, value, prior, warm, prepared, _ = retained_capture(root, manifest, expected_sha256)
    derived = stable_configuration(value["prior_configuration"], config, root=root,
                                   captured_checkout=value["captured_checkout_sha"])
    require(owned(root, INPUTS).read_bytes() == git(root, "show", "HEAD:" + INPUTS)
            and config == json.loads(owned(root, INPUTS).read_bytes()),
            "Preflight configuration is not the exact committed input")
    require(warm["canonical_project"](root) == value["canonical_project"]
            and owned(root, HQ).read_bytes() == git(root, "show", "HEAD:" + HQ)
            and original_functions(owned(root, HQ).read_bytes()) == value["original_hq_functions"],
            "Original canonical project or source-only preflight implementation changed")
    verify_retained_inventory(root, value, warm)
    result = generated_preflight_custody(root, manifest, expected_sha256, value, prior,
                                         prepared, original_preflight)
    if derived is not None:
        result["prepared_test_additions_source_rebind"] = derived
    return result


def generated_preflight_custody(root, manifest, expected_sha256, value, prior, prepared, original_preflight):
    """Preserve exact physical outputs after the caller authenticates capture."""
    head = git(root, "rev-parse", "HEAD")
    custody = owned(root, EVIDENCE + "/preflight-custody-" + expected_sha256[:16], exists=False)
    require(not custody.exists(), "This capture already has a preflight custody record")
    custody.mkdir()
    rows = []
    state = {"status": "HOLDING_ORIGINAL_GENERATED_OUTPUTS", "manifest": manifest,
             "manifest_sha256": expected_sha256, "source_sha": head.decode().strip(),
             "app_build_accepted": False, "rows": rows}
    receipt = custody / "CUSTODY.json"

    def save():
        owned(root, receipt.relative_to(root).as_posix(), exists=False)
        temporary = owned(root, receipt.with_name("CUSTODY.tmp").relative_to(root).as_posix(), exists=False)
        with temporary.open("x") as stream:
            stream.write(json.dumps(state, indent=2) + "\n")
        temporary.replace(receipt)

    def identity(path):
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                "Generated-output custody is not a physical regular file")
        info = path.stat()
        return {"inode": info.st_ino, "device": info.st_dev, "mode": info.st_mode,
                "uid": info.st_uid, "gid": info.st_gid, "bytes": info.st_size,
                "mtime_ns": info.st_mtime_ns, "sha256": digest(path)}

    save()
    try:
        for index, name in enumerate(prepared["OUTPUTS"]):
            path = owned(root, name)
            row = {"path": name, "held": str(index), "original": identity(path), "restored": False}
            canonical = git(root, "show", "HEAD:" + name) if name in prepared["TRACKED"] else None
            if canonical is not None:
                expected = (value["canonical_project"]["sha256"] if name == prepared["PROJECT"]
                            else prior["generated_configuration"][0]["original_sha256"])
                require(hashlib.sha256(canonical).hexdigest() == expected,
                        "Original canonical source changed under a generated output")
                row["canonical_sha256"] = expected
            rows.append(row)
            save()
            path.rename(custody / row["held"])
            row["held_complete"] = True
            save()
            if canonical is not None:
                temporary = custody / (str(index) + ".canonical")
                with temporary.open("xb") as stream:
                    stream.write(canonical)
                row["canonical_identity"] = identity(temporary)
                save()
                temporary.replace(path)
        state["status"] = "ORIGINAL_CLEAN_SOURCE_PREFLIGHT_RUNNING"
        save()
        result = original_preflight()
        require(git(root, "rev-parse", "HEAD") == head, "Source changed during original preflight")
        state["original_preflight_passed"] = True
        return result
    finally:
        # The original supervisor uses SIGINT for a bounded cancellation. Defer
        # it only across the seven-file restoration, then restore the original
        # signal mask so cancellation propagates after custody is recorded.
        prior_mask = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT})
        try:
            errors = []
            for row in reversed(rows):
                try:
                    path = owned(root, row["path"], exists=False)
                    held = owned(root, (custody / row["held"]).relative_to(root).as_posix(), exists=False)
                    if not held.exists():
                        require(not row.get("held_complete") and identity(path) == row["original"],
                                "An original generated output lost its custody identity")
                        row["restored"] = True
                        save()
                        continue
                    require(identity(held) == row["original"], "Original held generated output changed")
                    if "canonical_sha256" in row:
                        require(not path.is_symlink() and (not path.exists()
                                or (path.is_file() and identity(path) == row.get("canonical_identity"))),
                                "Original preflight replaced or changed its temporary canonical source")
                    else:
                        require(not path.exists() and not path.is_symlink(),
                                "Original preflight unexpectedly created a held generated output")
                    held.replace(path)
                    require(identity(path) == row["original"], "Original generated output did not restore exactly")
                    row["restored"] = True
                    save()
                except Exception as error:
                    errors.append({"path": row["path"], "error": str(error)})
            state["status"] = ("ORIGINAL_GENERATED_OUTPUTS_RESTORED" if not errors
                               else "ORIGINAL_OUTPUTS_RETAINED_RESTORATION_BLOCKED")
            state["all_original_outputs_restored"] = all(row["restored"] for row in rows)
            state["restoration_errors"] = errors
            save()
            require(not errors, "Generated-output restoration blocked; originals retained in " + str(custody))
        finally:
            signal.pthread_sigmask(signal.SIG_SETMASK, prior_mask)


def inspect(root, manifest, expected_sha256, config, report, admission):
    root, value, prior, warm, prepared, sdk = retained_capture(root, manifest, expected_sha256)
    require(value["sdk_admission_path"] == admission, "Original SDK admission route changed")
    derived = stable_configuration(value["prior_configuration"], config, root=root,
                                   captured_checkout=value["captured_checkout_sha"])
    require(derived is None or report.get("prepared_test_additions_source_rebind") == derived,
            "Current preflight lacks its exact original additions source proof")
    require(warm["canonical_project"](root) == value["canonical_project"], "Canonical project changed")
    require(original_functions(owned(root, HQ).read_bytes()) == value["original_hq_functions"],
            "Original preparation/compiler/post-build functions changed")
    require(owned(root, HQ).read_bytes() == git(root, "show", "HEAD:" + HQ),
            "HQ retry entrypoint is not committed")
    require(report["checkout_sha"] == git(root, "rev-parse", "HEAD").decode().strip(),
            "Current source checkout changed")
    subprocess.run(["git", "merge-base", "--is-ancestor", prior["application_source_sha"],
                    config["application_source_sha"]], cwd=root, check=True)
    changed = git(root, "diff", "--name-only", prior["checkout_sha"], "HEAD", "--", "Vendor").decode().splitlines()
    regenerate_bundle = approved_vendor_delta(changed, report.get("embedded_bundle_build", {}))
    warm["compare_inventory"](value["evidence_inventory"],
        warm["inventory"](root, [value["prior_evidence"]]))
    warm["compare_inventory"](value["prepared_inventory"], warm["inventory"](root, value["input_roots"]))
    require(value["toolchain"] == warm["toolchain"](), "Original toolchain or macro authorization changed")
    sdk["require_unchanged"](root, prior["original_editor_distribution"])
    require(prior["package_pins"] == report["package_pins"] and prior["hanlin_gitlink"] == report["hanlin_gitlink"],
            "Original dependency identity changed")
    return value, prior, regenerate_bundle


def admit(root, manifest, expected_sha256, config, report, out, admission):
    root = Path(root).resolve(strict=True)
    require(Path(out) == root / EVIDENCE, "Retry must retain the original build/evidence layout")
    value, prior, regenerate_bundle = inspect(root, manifest, expected_sha256, config, report, admission)
    preserved = owned(root, value["prior_evidence"])
    current_witness = root / EVIDENCE / "generated-expo-provider-generation.json"
    historical_witness = current_witness.with_name("generated-expo-provider-generation.before-retry-" +
                                                 expected_sha256[:12] + ".json")
    require(not historical_witness.exists() and current_witness.is_file(),
            "This capture has already started its compiler retry")
    require(current_witness.read_bytes() == (preserved / current_witness.name).read_bytes(),
            "Original generation witness changed after capture")
    baseline = (preserved / "generated-Maktabah-project.pbxproj").read_bytes()
    require(hashlib.sha256(baseline).hexdigest() ==
            prior["prepared_native_host_source"]["outputs"]["Maktabah.xcodeproj/project.pbxproj"]["sha256"],
            "Original pre-SDK CocoaPods project changed")
    generation = json.loads((preserved / "generated-expo-provider-generation.json").read_bytes())
    provider_inputs = {}
    for row in generation["targets"]:
        raw = base64.b64decode(row["before_base64"], validate=True)
        require(hashlib.sha256(raw).hexdigest() == row["before_sha256"]
                and digest(owned(root, row["provider_path"])) == row["after_sha256"],
                "Original bootstrap/provider witness changed")
        provider_inputs[row["provider_path"]] = raw
    original_bundle = None
    if regenerate_bundle:
        items = [row for row in config["artifacts"] if "tar" not in row]
        require(len(items) == 1, "Original resource artifact identity is ambiguous")
        item = items[0]
        archive = owned(root, EVIDENCE + "/inputs/" + str(item["id"]) + ".zip")
        require(digest(archive) == item["sha256"], "Original resource archive changed")
        with zipfile.ZipFile(archive) as packed:
            matches = [entry for entry in packed.infolist() if entry.filename == "build/jsbundle/main.jsbundle"]
            require(len(matches) == 1, "Original resource archive lost its exact bundle")
            original_bundle = packed.read(matches[0])
        require(hashlib.sha256(original_bundle).hexdigest() == config["resource_bundle_sha256"],
                "Original baseline bundle member changed")
    # All retained bytes and current inputs have been verified before mutation.
    # Restore only exact original producer inputs, never synthesized substitutes.
    current_witness.rename(historical_witness)
    (root / "Maktabah.xcodeproj/project.pbxproj").write_bytes(baseline)
    for name, raw in provider_inputs.items():
        owned(root, name).write_bytes(raw)
    for key in COPY_FIELDS:
        if key in prior:
            report[key] = copy.deepcopy(prior[key])
    report["native_context"].pop("pre_original_editor_project_sha256", None)
    report["native_context"]["generated_project_sha256"] = hashlib.sha256(baseline).hexdigest()
    if original_bundle is not None:
        owned(root, "build/jsbundle/main.jsbundle").write_bytes(original_bundle)
    else:
        report["embedded_bundle_build"] = copy.deepcopy(prior["embedded_bundle_build"])
    report["prepared_compiler_retry"] = {
        "manifest": manifest, "manifest_sha256": expected_sha256,
        "prior_build": value["prior_build"], "prior_status": prior["status"],
        "prior_checkout_sha": prior["checkout_sha"], "current_checkout_sha": report["checkout_sha"],
        "original_preparation_only": True, "prior_app_build_accepted": False,
        "regenerate_original_expo_targets": len(generation["targets"]),
        "regenerate_reviewed_embedded_bundle": regenerate_bundle,
        "pod_install_repeated": False, "package_resolution_repeated": False,
        "original_sdk_admission_required": True, "native_build_skipped": False}
    return {"value": value, "regenerate_bundle": regenerate_bundle}


def validate_command(admission, command):
    require(command == admission["value"]["compiler_command"],
            "Compiler retry changed the original native invocation or acceptance profile")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("command", choices=["capture"])
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    print(json.dumps(capture(args.root, args.output), indent=2))
