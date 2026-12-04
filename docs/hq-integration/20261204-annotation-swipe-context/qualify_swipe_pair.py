#!/usr/bin/env python3
"""Read-only binding of the existing original-source swipe component pair."""
import argparse
import datetime
import hashlib
import json
import pathlib
import runpy
import subprocess
import sys
import tarfile

sys.dont_write_bytecode = True
BASE = "9d7aa7a6f11d75a425c47ccc6262e1dc4ba1b5c1"
PRODUCT = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDelegate.swift"
RUNNER = "Tests/HQ/annotations/AnnotationSwipeDeleteRoutingControls.py"
BEFORE = "2037fd53d8cbc5ece5434b1f3fc19094b1231dd7910d3bb95fb65ba22cb632ec"
FIXTURE = "61cb6248956c9b3b141b0273fc8602896450d811b2ea70b540d7082aa8165ec6"
CONTROLLER = "05a12114dd76f8962d568e174dcf4dcf5b5a1741cf0173c212fee64cc48abcdb"
NATIVE = "/Users/m1/builds/Maktabah-9d7aa7a6-annotation-swipe-context-29cba681"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def read(path):
    return json.loads(path.read_bytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--evidence", type=pathlib.Path, required=True)
    parser.add_argument("--candidate-sha", required=True)
    parser.add_argument("--baseline", default="baseline01")
    parser.add_argument("--candidate", default="candidate01")
    parser.add_argument("--git-owner", default="ubuntu")
    args = parser.parse_args()
    W, E = args.repo.resolve(), args.evidence.resolve()
    R = E / "darwin-receipts"
    target = E / "PAIR-QUALIFICATION.json"
    assert not target.exists()
    archive = E / "NATIVE-RAW-EVIDENCE.tar.gz"
    index_bytes = (R / "RAW-INDEX.json").read_bytes()
    index = json.loads(index_bytes)
    with tarfile.open(archive) as tar:
        assert len(tar.getmembers()) == len(index["files"]) + 1
        assert tar.extractfile("RAW-INDEX.json").read() == index_bytes
        for row in index["files"]:
            p = pathlib.PurePosixPath(row["path"])
            assert not p.is_absolute() and ".." not in p.parts
            data = (R / p).read_bytes()
            assert len(data) == row["bytes"] and sha(data) == row["sha256"]
            assert data == tar.extractfile(row["path"]).read()

    assert sha((W / RUNNER).read_bytes()) == FIXTURE
    # Only immutable definitions and the pure original member extractor execute.
    # This never calls fixture main(), xcstringstool, swiftc or its native binary.
    fixture = runpy.run_path(str(W / RUNNER), run_name="otz_static_swipe_review")
    expected_product = fixture["PRODUCT_NAMES"]
    expected_setup = fixture["QUALIFICATION_NAMES"]
    assert len(expected_product) == len(set(expected_product)) == 61
    assert len(expected_setup) == len(set(expected_setup)) == 8
    assert sha((R / "launch_swipe_component.py").read_bytes()) == CONTROLLER
    original_cache, input_join, member_join, generated_join = {}, [], [], []

    def original(path):
        if path not in original_cache:
            command = ["runuser", "-u", args.git_owner, "--", "env",
                       "GIT_NO_LAZY_FETCH=1", "GIT_OPTIONAL_LOCKS=0", "git", "-C", str(W),
                       "cat-file", "blob", BASE + ":" + path]
            p = subprocess.run(command, capture_output=True, timeout=20)
            assert p.returncode == 0, p.stderr.decode(errors="replace")
            original_cache[path] = p.stdout
        return original_cache[path]

    phases, all_cases, phase_inputs, resources, symbols = {}, [], [], [], []
    for phase, source_sha, expected_exit in [
        (args.baseline, BEFORE, 1), (args.candidate, args.candidate_sha, 0)
    ]:
        P = R / phase
        result, cases = read(P / "RESULT.json"), read(P / "CASES.json")
        inputs, commands = read(P / "INPUTS.json"), read(P / "COMMANDS.json")
        launch, fit = read(R / (phase + "-LAUNCH.json")), read(R / (phase + "-FIT.json"))
        wrapper, after = read(R / (phase + "-WRAPPER.json")), read(R / (phase + "-AFTER.json"))
        assert result["qualified"] and result["inputs_unchanged"] and not result["setup_errors"]
        assert result["compile_exit"] == 0
        assert result["runtime_exit"] == result["strict_wrapper_exit"] == expected_exit
        assert result["qualification_pass"] == 8 and result["qualification_fail"] == 0
        assert after["ownProcessGroup"] == wrapper["ownProcessGroup"] == []
        assert wrapper["qualifiedComponentCompletion"] and wrapper["inputsUnchanged"]
        assert not wrapper["outerTimedOut"] and not wrapper["orchestrationError"]
        assert wrapper["cleanup"] == after["cleanup"] == []
        assert wrapper["childExit"] == wrapper["exit"] == expected_exit
        assert wrapper["componentResultSHA256"] == sha((P / "RESULT.json").read_bytes())
        assert launch["launcherSHA256"] == CONTROLLER and launch["runnerSHA256"] == FIXTURE
        assert launch["sourceSHA256"] == source_sha
        assert launch["fitSHA256"] == sha((R / (phase + "-FIT.json")).read_bytes())
        assert fit["admitted"] and fit["existing_own_scope"]["rows"] == []
        assert fit["reclaimableEstimateBytes"] == fit["pageSize"] * sum(
            fit["pages"][k] for k in ["Pages free", "Pages inactive", "Pages speculative"])
        assert len(inputs["inputs"]) == 14 and len(inputs["whole_originals"]) == 5
        assert inputs["whole_originals"] == fixture["WHOLE"]
        assert inputs["references"] == fixture["REFERENCES"]
        phase_map = {}
        for row in inputs["inputs"]:
            path = row["path"]
            data = (P / "inputs" / path).read_bytes()
            assert len(data) == row["bytes"] and sha(data) == row["sha256"] and blob(data) == row["blob"]
            if path == RUNNER:
                assert data == (W / RUNNER).read_bytes() and sha(data) == FIXTURE
            elif phase == args.baseline or path != PRODUCT:
                assert data == original(path)
            else:
                assert data == (W / PRODUCT).read_bytes() and sha(data) == args.candidate_sha
            phase_map[path] = sha(data)
            input_join.append({"phase": phase, "path": path, "bytes": len(data),
                               "sha256": sha(data), "blob": blob(data), "role": row["role"]})
        phase_inputs.append(phase_map)
        component, members, inverse = fixture["original_members"](P / "inputs")
        assert len(members) == 26 and sum(m.get("kind") == "declaration" for m in members) == 2
        assert read(P / "ORIGINAL-MEMBERS.json") == members
        assert read(P / "PROBE-INVERSE.json") == inverse and inverse["exact_inverse"]
        assert inverse["replacement_count"] == 1
        assert (P / "OriginalComponent.swift").read_bytes() == component.encode()
        assert (P / "Controls.swift").read_bytes() == fixture["DRIVER"].encode()
        for m in members:
            assert sha(m["content"].encode()) == m["sha256"]
            assert m["content"].encode() in (P / "inputs" / m["path"]).read_bytes()
            member_join.append({"phase": phase, **{k: m[k] for k in ["path", "marker", "bytes", "sha256"]}})
        phase_symbols = {}
        for row in inputs["generated"]:
            data = (P / row["path"]).read_bytes()
            assert len(data) == row["bytes"] and sha(data) == row["sha256"] and blob(data) == row["blob"]
            if row["path"] not in ["OriginalComponent.swift", "Controls.swift"]:
                assert row["path"].startswith("symbols/") and row["path"].endswith(".swift")
                phase_symbols[row["path"]] = sha(data)
            generated_join.append({"phase": phase, **row})
        assert phase_symbols
        symbols.append(phase_symbols)
        resource_map = {}
        for row in inputs["resource_outputs"]:
            data = (P / "SwipeRoutingComponent.app/Contents/Resources" / row["path"]).read_bytes()
            assert len(data) == row["bytes"] and sha(data) == row["sha256"]
            resource_map[row["path"]] = sha(data)
        assert resource_map
        resources.append(resource_map)
        assert read(P / "EXPECTED-INVENTORY.json") == {"product": expected_product, "qualification": expected_setup}
        for key, names in [("product", expected_product), ("qualification", expected_setup)]:
            assert [row["name"] for row in cases[key]] == names
            assert all(type(row["passed"]) is bool for row in cases[key])
        product_pass = sum(row["passed"] for row in cases["product"])
        assert (result["product_pass"], result["product_fail"]) == (product_pass, 61 - product_pass)
        assert all(row["passed"] for row in cases["qualification"])
        assert (product_pass < 61) if phase == args.baseline else (product_pass == 61)
        assert [c["kind"] for c in commands] == ["symbols", "catalog", "compile", "runtime"]
        for command in commands:
            assert not command["timeout"] and not command["launch_error"]
            assert command["exit"] == (expected_exit if command["kind"] == "runtime" else 0)
            for stream in ["stdout", "stderr"]:
                data = (P / (command["kind"] + "." + stream)).read_bytes()
                assert len(data) == command[stream + "_bytes"] and sha(data) == command[stream + "_sha256"]
        assert json.loads((P / "runtime.stdout").read_bytes()) == cases
        compile_command = commands[2]["argv"]
        actual_inputs = [arg for arg in compile_command if arg.endswith(".swift")]
        assert actual_inputs == inputs["compiler_inputs"]
        assert len(actual_inputs) == 7 + len(phase_symbols)
        assert compile_command[compile_command.index("-sdk") + 1] == launch["sdk"]["path"]
        for path in actual_inputs:
            relative = path.split("/" + phase + "/", 1)[1]
            assert (P / relative).is_file()
        normalize = lambda value: json.dumps(value, sort_keys=True).replace(NATIVE + "/" + phase, "<PHASE>")
        phases[phase] = {
            "result_sha256": sha((P / "RESULT.json").read_bytes()),
            "cases_sha256": sha((P / "CASES.json").read_bytes()),
            "inputs_sha256": sha((P / "INPUTS.json").read_bytes()),
            "product": {"pass": product_pass, "fail": 61 - product_pass, "total": 61},
            "separate_qualification": {"pass": 8, "fail": 0},
            "compiler_exit": 0, "runtime_exit": expected_exit, "wrapper_exit": expected_exit,
            "full_owned_group_terminal": True, "cleanup_signals": 0,
            "host": result["host"], "platform": result["platform"],
            "compiler": launch["compiler"], "sdk": launch["sdk"], "python": launch["python"],
            "effective_environment": normalize(launch["child_environment"]),
            "normalized_compile_command": normalize(compile_command),
            "commands": [{k: c[k] for k in ["kind", "exit", "seconds", "stdout_bytes", "stderr_bytes",
                         "stdout_sha256", "stderr_sha256"]} for c in commands],
        }
        all_cases.append(cases)

    for field in ["host", "platform", "compiler", "sdk", "python", "effective_environment", "normalized_compile_command"]:
        assert phases[args.baseline][field] == phases[args.candidate][field], field
    assert symbols[0] == symbols[1] and resources[0] == resources[1]
    assert phases[args.baseline]["product"] == {"pass": 39, "fail": 22, "total": 61}
    assert all_cases[0]["qualification"] == all_cases[1]["qualification"]
    warning_rows, normalized_warnings = [], []
    for phase, expected_bytes in [(args.baseline, 928), (args.candidate, 929)]:
        warning = (R / phase / "compile.stderr").read_bytes()
        assert len(warning) == expected_bytes
        normalized = warning.replace((NATIVE + "/" + phase).encode(), b"<PHASE>")
        assert b"weak variable 'weakOwner' was never mutated" in normalized
        assert b"Controls.swift:240:22" in normalized
        assert (R / phase / "runtime.stderr").read_bytes() == b""
        normalized_warnings.append(normalized)
        warning_rows.append({"phase": phase, "bytes": len(warning), "sha256": sha(warning)})
    assert normalized_warnings[0] == normalized_warnings[1]
    binaries = read(R / "BINARY-WITNESSES.json")
    assert [b["phase"] for b in binaries["binaries"]] == [args.baseline, args.candidate]
    assert [b["sha256"] for b in binaries["binaries"]] == [
        "cc3ff9ea9d1c2db0846b9194f7c0f9e6e920c691820baa2437addf51c3999f8f",
        "16e0e032755634190536fe72f97f9257c298547df42b1a05763fbbe44c6a7906"]
    assert all(b["magic_hex"] == "cffaedfe" and not b["archive_contains_binary"]
               for b in binaries["binaries"])
    assert [p for p in phase_inputs[0] if phase_inputs[0][p] != phase_inputs[1][p]] == [PRODUCT]
    changes = []
    for before, after in zip(all_cases[0]["product"], all_cases[1]["product"]):
        assert before["name"] == after["name"] and before["expected"] == after["expected"]
        if before["actual"] != after["actual"]:
            changes.append({"name": before["name"], "before": before["actual"],
                            "after": after["actual"], "expected": after["expected"]})
    assert [x["name"] for x in changes] == [x["name"] for x in all_cases[0]["product"] if not x["passed"]]
    before_cases = {r["name"]: r for r in all_cases[0]["product"]}
    after_cases = {r["name"]: r for r in all_cases[1]["product"]}
    assert before_cases["routing.context_ids"]["actual"] == [101, 202]
    assert after_cases["routing.context_ids"]["actual"] == [101, 303]
    assert before_cases["multi.context_ids"]["actual"] == [101, 202]
    assert after_cases["multi.context_ids"]["actual"] == [101, 202, 404]
    before, candidate = original(PRODUCT), (W / PRODUCT).read_bytes()
    assert sha(before) == BEFORE and sha(candidate) == args.candidate_sha
    insertion = (b"            let previousRepresentedObject = deleteMenuItem.representedObject\n"
                 b"            defer { deleteMenuItem.representedObject = previousRepresentedObject }\n")
    assert candidate.count(insertion) == 1 and candidate.replace(insertion, b"") == before
    record = {
        "schema": "otz-annotation-swipe-pair/1", "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "qualified_pair": True, "base": BASE,
        "product": {"path": PRODUCT, "before_sha256": BEFORE, "after_sha256": args.candidate_sha,
                    "exact_two_line_inverse": True},
        "runner": {"path": RUNNER, "sha256": FIXTURE}, "controller_sha256": CONTROLLER,
        "raw": {"archive": archive.name, "sha256": sha(archive.read_bytes()), "bytes": archive.stat().st_size,
                "files": len(index["files"]), "tar_members": len(index["files"]) + 1,
                "index_sha256": sha(index_bytes), "all_bytes_rehashed": True},
        "phases": phases, "input_snapshots": input_join, "original_members": member_join,
        "retained_compile_warning": {"raw": warning_rows,
            "normalized_sha256": sha(normalized_warnings[0]),
            "only_phase_path_differs": True, "runtime_stderr_empty_both": True,
            "meaning": "Unchanged test-only weakOwner declaration warning; no fixture cleanup or rerun."},
        "binary_witnesses": {"receipt_sha256": sha((R / "BINARY-WITNESSES.json").read_bytes()),
            "records": binaries["binaries"], "binaries_archived": False,
            "qualification": "Native-host hash witnesses retained; no second binary download claimed."},
        "generated_reconstructions": generated_join, "identical_symbol_outputs": symbols[0],
        "identical_catalog_resources": resources[0], "changed_product_observations": changes,
        "fixed_product_names": expected_product, "separate_qualification_names": expected_setup,
        "boundaries": [
            "Five whole original model/logger sources and 24 original members plus two declarations in an explicit class shell.",
            "Only the test-copy row-action constructor name changes; exact inverse is retained, original handler executes on the main actor and returns a genuine native row action.",
            "Real unmounted outline selection/rows and shared menu object; direct original handler and deleteItem invocation. No native gesture or NSApplication action dispatch claim.",
            "Original Store is reference-only. Request/error endpoints and between-command tree refresh are explicitly memory-only; no DB, CloudKit, editor, rendered cells or full-App acceptance.",
            "Native resources and symbols are generated from the unchanged original Annotation catalog. No new catalog or localization acceptance is claimed.",
            "Actual host/compiler/SDK/environment are bound; Apple framework binaries are not separately hashed.",
        ],
    }
    with target.open("x") as f:
        json.dump(record, f, ensure_ascii=False, indent=2); f.write("\n")
    print(json.dumps({"path": str(target), "sha256": sha(target.read_bytes()), "raw_files": len(index["files"]),
                      "product_pair": [phases[args.baseline]["product"], phases[args.candidate]["product"]],
                      "separate_setup": [8, 8], "changed_actuals": len(changes)}))


if __name__ == "__main__":
    main()
