#!/usr/bin/env python3
"""Independent review of the retained schema3 admission execution; no replay.

Reads frozen product/test inputs, original logs and closed binaries. Reuses the
prior verified two-row source witness by exact fixture/source-record hash.
Only tiny retained package frames are decoded to compare source ranges.
"""
import ctypes
import datetime
import hashlib
import json
import os
import pathlib
import subprocess
import sys

BASE = pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO = BASE / "search-unicode-compat"
QA = BASE / "qa/docs/hq-qa/20261210-group-b"
RAW = BASE / "native-build/zayit-unicode/schema3-admission-01"
PRIOR = BASE / "native-build/zayit-unicode/real-source-control-01"
REF = "33f6f451455accd433ee4210a90254da5738fac3"
PRODUCT = "5a32b3cdbec82f2e66fea3199e9c984f3306d232"
OLD = "6421db1a0a64dae4b7d148805cb9f649748b688f"
CRATE = "Vendor/ZayitSearchPort/Rust/"
METADATA = "zayit-index-metadata.json"
NAMES = ["schema3", "actual_old_schema2", "missing_metadata", "malformed_metadata", "missing_schema", "schema4", "string_schema3", "boolean_schema"]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def desc(data):
    return {"bytes": len(data), "sha256": sha(data)}

def witness(path):
    return {"path": str(path), **desc(path.read_bytes())}

def read(path):
    return json.loads(path.read_bytes())

def git(*args):
    return subprocess.check_output(["git", "-C", str(REPO), *args])

def blob(ref, path):
    return git("show", ref + ":" + path)

def payloads(root):
    return {str(path.relative_to(root)): path.read_bytes()
            for path in sorted(root.rglob("*")) if path.is_file() and not path.name.startswith(".")}

def main():
    job = json.loads(sys.argv[1])
    result = read(RAW / "RESULT.json")
    assert desc((RAW / "RESULT.json").read_bytes()) == {"bytes": 10841, "sha256": "a4b117bc21526395fc5d855904768e17c471a7262c1b7d3d4537076df5231e57"}
    assert result["head"] == REF and result["status"] == "PASS"
    assert result["passed"] == len(result["checks"]) == 33 and result["failed"] == 0
    assert all(check["passed"] for check in result["checks"])
    assert job["id"] == "job_60cbea0ad127" and job["status"] == "succeeded" and job["exit_code"] == 0
    assert json.loads(job["output"]) == result
    assert git("diff", "--name-only", PRODUCT, REF, "--", "Source", "Vendor", "Scripts") == b""
    inputs = read(RAW / "INPUTS.json")
    assert inputs["head"] == REF
    assert (RAW / "ACTUAL_RUNNER.py").read_bytes() == blob(REF, "Tests/HQ/search/run_zayit_schema3_admission.py")
    assert sha((RAW / "ACTUAL_RUNNER.py").read_bytes()) == inputs["runner_sha256"]
    source_rows = []
    for row in inputs["original_inputs"]:
        data = (RAW / "original-product-inputs" / row["path"]).read_bytes()
        assert desc(data) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        assert data == blob(REF, row["path"]) == blob(PRODUCT, row["path"])
        source_rows.append(row)
    assert len(source_rows) == 18
    changed_rust = [row["path"] for row in source_rows if blob(OLD, row["path"]) != blob(REF, row["path"])]
    assert sorted(changed_rust) == sorted([CRATE + "src/bin/zayit_index_builder.rs", CRATE + "src/engine.rs", CRATE + "src/index_schema.rs"])
    contract_rows = read(RAW / "CONTRACT-INPUTS.json")
    assert len(contract_rows) == 7
    for row in contract_rows:
        data = (RAW / "contract-inputs" / row["path"]).read_bytes()
        assert desc(data) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        assert data == blob(REF, row["path"])
    projection_receipt = read(RAW / "MANIFEST-PROJECTION.json")
    distribution_path = "Source/ZayitSearch/ZayitSearchDistribution.swift"
    distribution = blob(REF, distribution_path).decode()
    assert sha(distribution.encode()) == projection_receipt["whole_source_sha256"]
    start = distribution.index(projection_receipt["start_marker"])
    end = distribution.index(projection_receipt["end_marker"])
    projection = ("import Foundation\n\n" + distribution[start:end]).encode()
    assert projection == (RAW / "OriginalManifestDeclaration.swift").read_bytes()
    assert sha(projection) == projection_receipt["compiled_projection_sha256"]
    commands = read(RAW / "COMMANDS.json")
    assert commands == result["commands"] and len(commands) == 7
    for command in commands:
        assert command["exit"] == 0
        for stream in ("stdout", "stderr"):
            assert sha((RAW / (command["label"] + "." + stream)).read_bytes()) == command[stream + "_sha256"]
    compiled_swift = next(command for command in commands if command["label"] == "compile-original-swift-admission")
    swift_paths = [path for path in compiled_swift["argv"] if path.endswith(".swift")]
    assert swift_paths == [
        str(REPO / "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift"),
        str(REPO / "Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift"),
        str(RAW / "OriginalManifestDeclaration.swift"),
        str(REPO / "Tests/HQ/search/ZayitIndexVersionAdmission.swift"),
    ]
    compiler = read(RAW / "SWIFT-COMPILER.json")
    assert compiler["sha256"] == "af1677fded5375ea13562c192426a847958228870ba4a26648d7f79086da835e"
    assert compiled_swift["argv"][0] == compiler["path"]
    closed = read(RAW / "CLOSED-BINARIES.json")
    assert len(closed) == 5
    for row in closed:
        path = pathlib.Path(row["closed_path"])
        assert path.is_relative_to(RAW / "closed-binaries") and not path.is_symlink()
        assert desc(path.read_bytes()) == {"bytes": row["bytes"], "sha256": row["sha256"]}
    closed_by_name = {pathlib.Path(row["closed_path"]).name: row for row in closed}
    assert closed_by_name["zayit-index-builder"]["sha256"] == result["candidate_builder"]["sha256"]
    assert closed_by_name["current-zayit-ffi-consumer"]["sha256"] == result["candidate_consumer"]["sha256"]

    # Exact same already independently verified source fixture: no new DB scan/decode.
    subset = RAW / "actual-v42-two-rows.db"
    subset_receipt = read(RAW / "SUBSET.json")
    prior_subset = read(PRIOR / "SUBSET.json")
    assert desc(subset.read_bytes()) == {"bytes": 2580480, "sha256": "9f017e5784c47abcd703cf6e97a795146724fe1a19191252b00f6accf6995c28"}
    assert subset_receipt == prior_subset
    assert (RAW / "REAL_SOURCE_ROWS.json").read_bytes() == (PRIOR / "REAL_SOURCE_ROWS.json").read_bytes()
    assert sha((RAW / "REAL_SOURCE_ROWS.json").read_bytes()) == result["source_sha256"]
    assert inputs["database_before"] == result["database_after"] == subset_receipt["source"]
    prior_review = QA / "ZAYIT-REAL-SOURCE-UNICODE-INDEPENDENT-REVIEW.json"
    assert sha(prior_review.read_bytes()) == "90028a486652e4ac5bac6e894e6183b12a68bb26544bd42d3afe20edcf7af353"
    cases = read(RAW / "CASES.json")
    prior_cases = read(PRIOR / "CASES.json")
    assert sha((RAW / "CASES.json").read_bytes()) == result["cases_sha256"]
    for case, prior_case in zip(cases, prior_cases, strict=True):
        label = case["label"]
        assert case["requests"] == prior_case["requests"]
        assert case["responses"] == prior_case["responses"]
        assert case["source_line_sets"] == prior_case["source_line_sets"]
        frames = [json.loads(line) for line in (RAW / (label + "-query.stdout")).read_text().splitlines()]
        assert frames[0]["ok"] and frames[1:] == case["responses"]
        assert case["index_metadata"] == read(RAW / (label + "-index") / METADATA)
        assert case["index_metadata"]["schema_version"] == (2 if label == "baseline" else 3)

    variants = read(RAW / "VARIANTS.json")
    native = read(RAW / "NATIVE-ADMISSION.json")
    swift_checks = read(RAW / "SWIFT-CHECKS.json")
    assert [v["name"] for v in variants] == [v["name"] for v in native] == NAMES
    assert len(swift_checks) == 17 and all(row["passed"] for row in swift_checks)
    assert "PASS 17 original Swift metadata admission checks" in (RAW / "original-swift-admission.stdout").read_text()
    native_rows = []
    candidate_metadata = read(RAW / "candidate-index" / METADATA)
    for variant, observation in zip(variants, native, strict=True):
        name = variant["name"]
        folder = pathlib.Path(variant["folder"])
        expected_allowed = name == "schema3"
        assert variant["expected"] == expected_allowed
        assert folder == RAW / "variants" / name
        assert (folder / "seforim.db").is_symlink() and (folder / "seforim.db").resolve() == subset
        assert (folder / "lexical.db").is_symlink() and (folder / "lexical.db").resolve() == BASE / "datasets/lexical-v0.4.1/lexical.db"
        expected_root = RAW / ("baseline-index" if name == "actual_old_schema2" else "candidate-index")
        copied = payloads(folder / "zayit-search-index")
        original = payloads(expected_root)
        if name == "missing_metadata":
            assert METADATA not in copied
            original.pop(METADATA)
        elif name == "malformed_metadata":
            assert copied[METADATA] == b"{ malformed"
            copied.pop(METADATA); original.pop(METADATA)
        elif name == "missing_schema":
            assert json.loads(copied[METADATA]) == {}
            copied.pop(METADATA); original.pop(METADATA)
        elif name in ("schema4", "string_schema3", "boolean_schema"):
            expected_metadata = dict(candidate_metadata)
            expected_metadata["schema_version"] = {"schema4": 4, "string_schema3": "3", "boolean_schema": True}[name]
            assert json.loads(copied[METADATA]) == expected_metadata
            copied.pop(METADATA); original.pop(METADATA)
        assert copied == original, name
        raw_frames = [json.loads(line) for line in (RAW / (name + ".stdout")).read_text().splitlines()]
        assert raw_frames == observation["frames"] and len(raw_frames) == 1
        assert (RAW / (name + ".stderr")).read_bytes() == b""
        path_argument = json.loads(observation["argv"][1])
        assert observation["argv"][0] == str(RAW / "current-zayit-ffi-consumer")
        assert path_argument == {"seforim_db": str(subset), "lexical_db": str(BASE / "datasets/lexical-v0.4.1/lexical.db"), "index_dir": str(folder / "zayit-search-index")}
        frame = raw_frames[0]
        if expected_allowed:
            assert observation["exit"] == 0 and frame == {"engine_id": 1, "ok": True}
            reason = "original native factory admitted schema3"
        else:
            assert observation["exit"] == 3 and frame["ok"] is False and "engine_id" not in frame
            reason = frame["error"]["message"]
            assert reason.startswith("invalid Zayit data folder: missing=[], errors=[")
            if name in ("actual_old_schema2", "schema4"):
                schema = 2 if name == "actual_old_schema2" else 4
                assert f"schema {schema} is incompatible with required schema 3" in reason
            elif name == "missing_metadata":
                assert "zayit-index-metadata.json is missing" in reason
            else:
                assert "invalid Zayit index metadata: decode Zayit index metadata" in reason
        for path_kind in ("managed", "manual"):
            check = next(row for row in swift_checks if row["name"] == name + "/" + path_kind)
            assert check["observedAllowed"] == expected_allowed and check["passed"]
        native_rows.append({"variant": name, "expected_allowed": expected_allowed, "native_exit": observation["exit"], "original_error_or_admission": reason, "swift_managed_allowed": expected_allowed, "swift_manual_allowed": expected_allowed, "all_non_metadata_payloads_match_control": True})
    assert swift_checks[-1]["name"] == "managed and generic schema3"
    assert swift_checks[-1]["passed"]

    # Independent byte validation of the tiny actual packaged fixture.
    package = RAW / "mini-schema3-package"
    manifest = read(package / "zayit-search-manifest.json")
    assert manifest["profileID"] == "miniTest10" and manifest["profileVersion"] == 1
    assert manifest["counts"] == {"books": 2, "documents": 4, "lines": 2, "splitLines": 0}
    assert manifest["engine"]["indexSchemaVersion"] == 3 and manifest["engine"]["builderCommit"] == REF
    assert manifest["version"] == manifest["requiredDatabase"]["releaseTag"] == "isolated-two-real-v42-source-rows"
    assert manifest["requiredDatabase"]["canonicalSHA256"] == subset_receipt["subset_sha256"]
    identity_input = dict(manifest); identity_input["artifactIdentity"] = ""
    canonical = json.dumps(identity_input, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    assert sha(canonical) == manifest["artifactIdentity"]
    lib = ctypes.CDLL("/usr/lib/x86_64-linux-gnu/libzstd.so.1")
    lib.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
    lib.ZSTD_decompress.restype = ctypes.c_size_t
    lib.ZSTD_isError.argtypes = [ctypes.c_size_t]; lib.ZSTD_isError.restype = ctypes.c_uint
    ranges = {}
    parts = []
    for row in manifest["parts"]:
        name = pathlib.PurePosixPath(row["assetName"])
        destination = pathlib.PurePosixPath(row["destinationPath"])
        assert not name.is_absolute() and len(name.parts) == 1
        assert not destination.is_absolute() and ".." not in destination.parts
        path = package / str(name)
        data = path.read_bytes()
        assert desc(data) == {"bytes": row["packagedBytes"], "sha256": row["sha256"]}
        assert row["compression"] == "zstd"
        length = row["uncompressedBytes"]
        assert 0 < length < 1024 * 1024
        source_buffer = ctypes.create_string_buffer(data)
        output_buffer = ctypes.create_string_buffer(length)
        decoded_length = lib.ZSTD_decompress(output_buffer, length, source_buffer, len(data))
        assert not lib.ZSTD_isError(decoded_length) and decoded_length == length
        decoded = output_buffer.raw[:decoded_length]
        expected_path = RAW / "package-input" / str(destination)
        expected_bytes = expected_path.read_bytes()
        assert expected_bytes == (RAW / "candidate-index" / str(destination)).read_bytes()
        offset = row["destinationOffset"]
        assert decoded == expected_bytes[offset:offset + length]
        ranges.setdefault(str(destination), []).append((offset, length))
        parts.append({"asset": str(name), "destination": str(destination), "offset": offset, "uncompressed_bytes": length, "compressed": desc(data), "decoded_sha256": sha(decoded), "exact_source_range": True})
    assert len(parts) == 14
    for path, positions in ranges.items():
        expected_offset = 0
        for offset, length in sorted(positions):
            assert offset == expected_offset
            expected_offset += length
        assert expected_offset == (RAW / "package-input" / path).stat().st_size
    assert set(ranges) == set(payloads(RAW / "package-input"))
    assert sum(row["compressed"]["bytes"] for row in parts) == manifest["packagedBytes"] == 4298
    assert sum(row["uncompressed_bytes"] for row in parts) == manifest["extractedBytes"] == 10482
    old_package = read(RAW / "OLD-PACKAGE-REJECTION.json")
    assert old_package["exit"] == 1 and not (RAW / "rejected-old-package").exists()
    assert "RuntimeError: only Zayit index schema 3 can be published" in (RAW / "old-package.stderr").read_text()
    assert (RAW / "old-package.stdout").read_bytes() == b""
    file_inventory = []
    for path in sorted(RAW.rglob("*")):
        if path.is_symlink():
            file_inventory.append({"path": str(path.relative_to(RAW)), "symlink_target": os.readlink(path)})
        elif path.is_file():
            file_inventory.append({"path": str(path.relative_to(RAW)), **desc(path.read_bytes())})
    report = {
        "schema": "otz.independent.schema3-admission-review/1",
        "status": "PASS_ORIGINAL_SCHEMA3_COMPONENT_AND_ISOLATED_PACKAGE_WITH_FULL_CORPUS_AND_APP_GATES_OPEN",
        "reviewer": "/root/performance_native_qa", "reviewed_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "source": REF, "product": PRODUCT, "result": witness(RAW / "RESULT.json"),
        "original_job": {key: job[key] for key in ("id", "status", "exit_code", "started_at", "finished_at")},
        "rust_inputs": source_rows, "changed_rust_inputs_since_prior_pair": changed_rust,
        "contract_inputs": contract_rows, "actual_runner": witness(RAW / "ACTUAL_RUNNER.py"),
        "complete_manifest_projection": desc(projection), "swift_compiler_original_receipt": compiler,
        "original_commands": commands, "closed_binaries": closed,
        "actual_original_checks": {"real_source_pair": 6, "native_admission": 8, "swift_manual_managed_and_constant": 17, "packaging": 2, "total": 33, "failed": 0},
        "variant_results": native_rows, "native_rejections_are_structured_exit3_not_crashes": True,
        "reused_source_qualification": {"prior_review": witness(prior_review), "subset": witness(subset), "raw_source_records": witness(RAW / "REAL_SOURCE_ROWS.json"), "exact_prior_subset_bytes_and_record_bytes": True, "new_sql_reads_or_decodes": 0},
        "actual_candidate_query_frames_equal_prior_verified_frames": True,
        "package": {"manifest": witness(package / "zayit-search-manifest.json"), "artifact_identity_independently_recomputed": manifest["artifactIdentity"], "profile": "miniTest10", "profile_version": 1, "actual_books": 2, "actual_lines": 2, "parts": parts, "decoded_total_bytes": 10482, "packaged_total_bytes": 4298, "source_ranges_complete_contiguous_nonoverlapping": True},
        "old_package_rejection": {"exit": 1, "expected_schema_guard": True, "output_directory_absent": True},
        "source_only_paths": [
            "Distribution service uses the version3 manifest constant at original discovery/compatibility/publication gates; this execution compiles the complete manifest declaration, not the entire service.",
            "Session configuration stamp includes version3; actual ready-model cache invalidation and full application lifecycle are source-reviewed, not executed by these controls.",
        ],
        "boundaries": [
            "Original Rust native factory/builder/C ABI consumer and complete original Swift Models/Validator run on Linux.",
            "Swift host defines only the production profile identifier needed by the complete manifest declaration; actual active profile switching/distribution service is outside this component.",
            "The real-source fixture contains two original v42 rows under an explicit isolated test release/profile. It is not the production corpus or a complete miniTest10 acceptance.",
            "These source changes justify the owner's new focused execution. The earlier schema2 pair remains retained in its original scope.",
        ],
        "remaining": ["Corrected full-v42 producer/index and distribution package", "Original current-source managed corpus transaction/installation gate", "Apple compilation, application state/scene/cache behavior and native error localization", "Full UI, actual OS windows, VoiceOver and physical devices"],
        "raw_local_inventory": file_inventory,
        "qa_execution_scope": {"new_product_or_query_executions": 0, "new_builds_or_test_replays": 0, "new_indexes": 0, "new_sql_source_reads_or_decodes": 0, "tiny_retained_package_frames_decoded_for_byte_comparison": 14},
    }
    target = QA / "ZAYIT-SCHEMA3-INDEPENDENT-REVIEW.json"
    target.write_text(json.dumps(report, indent=2, sort_keys=True, ensure_ascii=False) + "\n")
    print(json.dumps({"status": report["status"], "report": str(target), **desc(target.read_bytes()), "original_checks": 33, "native_structured_rejections": 7, "verified_tiny_package_parts": 14, "raw_inventory_entries": len(file_inventory)}, ensure_ascii=False))

if __name__ == "__main__":
    main()
