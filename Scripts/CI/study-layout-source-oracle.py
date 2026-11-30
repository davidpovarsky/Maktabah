#!/usr/bin/env python3
"""Seal and deliver independently observed original Study source inputs.

These files are test inputs, never UI acceptance. The retained two-provider pack
is byte-checked; Embedded observations come from their own real hosted RPC run.
"""
import argparse
import copy
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys

_CI = str(Path(__file__).resolve().parent)
if _CI not in sys.path:
    sys.path.insert(0, _CI)

from study_layout_source_contract import (
    ROOT, BACKENDS, basename, bounded_bytes, digest, evidence, original_pack,
    provider_objects, read_json, require, validate_case, verify_evidence,
)
from study_layout_embedded_oracle import derive_embedded, read_capture

def write_exact(path, raw):
    path = Path(path)
    require(not path.is_symlink(), "Cannot overwrite linked evidence")
    if path.exists():
        require(path.is_file() and path.read_bytes() == raw, "Refusing to replace different evidence: " + str(path))
    else:
        path.write_bytes(raw)
    return evidence(path)


def capture_context(path, root, objects):
    data = read_json(path)
    require(data.get("kind") == "ORIGINAL_HOSTED_EMBEDDED_SOURCE_OBSERVATION"
            and data.get("provider_objects") == objects
            and data.get("test_case") == "StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle"
            and data.get("bundle_id") == "com.davidpovarsky.chavrusatext"
            and re.fullmatch(r"[0-9a-f]{40}", data.get("source_sha", ""))
            and re.fullmatch(r"[0-9a-f]{64}", data.get("main_jsbundle_sha256", ""))
            and data.get("native_ui_acceptance") is False,
            "Missing exact original hosted capture source/resource context")
    require(provider_objects(root, data["source_sha"]) == objects,
            "Hosted capture source objects differ from the current original provider")
    for name in ["native_zero_skip_verification", "hosted_build_receipt"]:
        verify_evidence(Path(path).parent, data[name])
    native_path = verify_evidence(Path(path).parent, data["native_zero_skip_verification"])
    native = runpy.run_path(str(Path(root) / "Scripts/CI/verify-hosted-native-xctest.py"))["verify_receipt"](native_path)
    require(data["test_case"] in native["required_hosted_cases"],
            "The original embedded oracle was not actually executed by the hosted test target")
    return data


def context_files(path, context):
    directory = Path(path).parent
    files = [verify_evidence(directory, context[name])
             for name in ["native_zero_skip_verification", "hosted_build_receipt"]]
    native = read_json(files[0])
    files.extend(verify_evidence(directory, item) for item in native["inputs"].values())
    return files


def seal(partial, embedded, context_path, output, root=ROOT):
    original, original_paths, objects = original_pack(partial, root)
    result, captured, capture_paths = read_capture(embedded)
    context = capture_context(context_path, root, objects)
    case = derive_embedded(result, captured)
    output = Path(output).absolute()
    require(not output.exists(), "Use a new owned oracle output directory; no replacement")
    output.mkdir(parents=True)
    files = {}
    for name, source in original_paths.items():
        files[name] = write_exact(output / name, bounded_bytes(source))
    copied = []
    for source in capture_paths:
        name = "embedded-" + source.name
        files[name] = write_exact(output / name, bounded_bytes(source))
        copied.append(files[name])
    case["evidence"] = copied
    for source in context_files(context_path, context):
        # Preserve original receipt basenames and bytes, including their nested
        # summary/test-tree/log references. A collision is an explicit error.
        files[source.name] = write_exact(output / source.name, bounded_bytes(source))
    context_item = write_exact(output / "embedded-capture-context.json",
        (json.dumps(context, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode())
    context_item["relativePath"] = "embedded-capture-context.json"
    data = {"schemaVersion": 1, "kind": "ACTUAL_PROVIDER_SOURCE_NOT_UI",
        "cases": copy.deepcopy(original["cases"]) + [case],
        "sourceBinding": {"sourceSHA": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
            "providerObjects": objects, "originalPartial": files[Path(partial).name],
            "embeddedCaptureContext": context_item},
        "nativeExecution": False, "nativeUIAcceptance": "NOT_RUN",
        "provenance": "Original two-provider pack preserved; third case independently derived from its fenced resident RPC responses"}
    manifest = write_exact(output / "oracle.json",
        (json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode())
    write_exact(output / "oracle.sha256", (manifest["sha256"] + "\n").encode())
    verify_manifest(output / "oracle.json", manifest["sha256"], root, require_build=False)
    return {"status": "SOURCE_INPUTS_SEALED_NOT_NATIVE_UI_ACCEPTANCE", "manifest": manifest,
            "providers": sorted(BACKENDS), "nativeUIAcceptance": False}


def verify_manifest(path, expected_sha256, root=ROOT, *, require_build=True):
    path = Path(path).absolute()
    data = read_json(path, expected_sha256)
    require(data.get("schemaVersion") == 1 and data.get("kind") == "ACTUAL_PROVIDER_SOURCE_NOT_UI"
            and data.get("nativeExecution") is False and data.get("nativeUIAcceptance") == "NOT_RUN",
            "Original source input must never claim native UI acceptance")
    cases = data.get("cases", [])
    require(len(cases) == 3 and {row.get("backend") for row in cases} == BACKENDS,
            "All three independently observed providers are mandatory")
    binding = data.get("sourceBinding", {})
    require(binding.get("providerObjects") == provider_objects(root), "Study source input belongs to changed provider/test source")
    partial_path = verify_evidence(path.parent, binding["originalPartial"])
    original, _, _ = original_pack(partial_path, root)
    require([row for row in cases if row["backend"] != "sefariaEmbedded"] == original["cases"],
            "Original retained Otzaria/Sefaria cases were changed or relabelled")
    context_path = verify_evidence(path.parent, binding["embeddedCaptureContext"])
    context = capture_context(context_path, root, binding["providerObjects"])
    all_files = {path.name: path, partial_path.name: partial_path, context_path.name: context_path}
    for source in context_files(context_path, context):
        all_files[source.name] = source
    for case in cases:
        validate_case(case)
        require(case.get("evidence"), "Original provider evidence is missing")
        for item in case["evidence"]:
            source = verify_evidence(path.parent, item); all_files[source.name] = source
    # Re-derive the Embedded case from the sealed raw response bytes in a temporary
    # read-only filename view. No legacy case is used in this derivation.
    embedded = next(row for row in cases if row["backend"] == "sefariaEmbedded")
    import tempfile
    with tempfile.TemporaryDirectory(prefix="study-original-capture-") as temp:
        for item in embedded["evidence"]:
            name = basename(item["relativePath"])
            require(name.startswith("embedded-"), "Embedded evidence is not its own capture")
            shutil.copyfile(path.parent / name, Path(temp) / name.removeprefix("embedded-"))
        observed, captured, _ = read_capture(Path(temp).resolve())
        derived = derive_embedded(observed, captured)
    require({key: value for key, value in embedded.items() if key != "evidence"} == derived,
            "Embedded source case differs from its own original RPC observations")
    if require_build:
        build = read_json(Path(root) / "build/hq-stage2/result.json")
        require(build.get("resource_inputs", {}).get("jsbundle_sha256") == context["main_jsbundle_sha256"],
                "Actual app Embedded JavaScript resource differs from the original capture")
    return data, all_files


def needs_study(selection):
    return any(case.split("/", 1)[0] in {"StudyLayoutPadAcceptanceTests", "StudyLayoutPhoneAcceptanceTests"} for case in selection)


def stage_inputs(root, container, label, selection, artifact_directory):
    if not needs_study(selection):
        return {}
    root = Path(root)
    path = Path(os.environ.get("STUDY_LAYOUT_SOURCE_ORACLE", str(root / "build/study-layout-source-oracle/oracle.json"))).absolute()
    sha = os.environ.get("STUDY_LAYOUT_SOURCE_ORACLE_SHA256")
    if sha is None:
        sha_path = path.with_name("oracle.sha256")
        sha = bounded_bytes(sha_path).decode("ascii").strip()
    data, files = verify_manifest(path, sha, root)
    # Only independent source input files are copied. App databases, account
    # state, annotations and original runtime resources are never seeded here.
    destination = Path(container) / "Documents" / ("StudyLayoutSourceOracle-" + label)
    require(not destination.exists(), "Source oracle destination already exists on the owned simulator")
    destination.mkdir(parents=True)
    for name, source in files.items():
        write_exact(destination / basename(name), bounded_bytes(source))
    target = destination / path.name
    require(digest(bounded_bytes(target)) == sha, "Delivered oracle bytes differ")
    receipt = {"status": "ACTUAL_PROVIDER_SOURCE_INPUTS_DELIVERED_NOT_UI_ACCEPTANCE",
        "source_sha256": sha, "sourceBinding": data["sourceBinding"], "providers": sorted(BACKENDS),
        "selectedStudyCases": [x for x in selection if x.split("/", 1)[0].startswith("StudyLayout")],
        "files": [evidence(destination / name) for name in sorted(files)],
        "nativeUIAcceptance": False}
    Path(artifact_directory).mkdir(parents=True, exist_ok=True)
    (Path(artifact_directory) / ("study-source-inputs-" + label + ".json")).write_text(
        json.dumps(receipt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return {"TEST_RUNNER_STUDY_LAYOUT_ORACLE_PATH": str(target),
            "TEST_RUNNER_STUDY_LAYOUT_ORACLE_SHA256": sha}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["audit-original-pack", "seal", "verify"])
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--partial", type=Path)
    parser.add_argument("--embedded", type=Path)
    parser.add_argument("--capture-context", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--sha256")
    args = parser.parse_args()
    if args.command == "audit-original-pack":
        _, files, objects = original_pack(args.partial, args.root)
        result = {"status": "ORIGINAL_TWO_PROVIDER_SOURCE_REUSE_VERIFIED",
            "files": len(files), "providerObjects": objects, "completeThreeProviderOracle": False,
            "nativeUIAcceptance": False}
    elif args.command == "seal":
        require(all([args.partial, args.embedded, args.capture_context, args.output]),
                "Seal requires the real partial pack, hosted capture, context and new output directory")
        result = seal(args.partial, args.embedded, args.capture_context, args.output, args.root)
    else:
        data, files = verify_manifest(args.manifest, args.sha256, args.root)
        result = {"status": "SOURCE_INPUTS_VERIFIED_NOT_UI_ACCEPTANCE", "files": len(files),
                  "providers": [row["backend"] for row in data["cases"]], "nativeUIAcceptance": False}
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
