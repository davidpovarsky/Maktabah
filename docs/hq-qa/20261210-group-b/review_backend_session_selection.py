#!/usr/bin/env python3
"""Read-only independent review of the original backend session component pair.

Reads immutable Git blobs and the retained tar packet. It does not compile,
execute a product binary, replay controls, call a provider, or alter user data.
Only this review report is written in the QA documentation directory.
"""
import datetime
import hashlib
import io
import json
import pathlib
import re
import subprocess
import sys
import tarfile

BASE = pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO = BASE / "backend-session-selection"
OUT = BASE / "qa/docs/hq-qa/20261210-group-b"
REF = "5300f3b4339c710cc5711de52ecfd7dffad48d2f"
BASELINE = "2e931ca25c438ec7459600383f8d00d23fcc8852"
CANDIDATE = "e90a2b97053eb0c92e825f3341450148c28b5950"
PRODUCT_BASE = "e74e734f08ef5f8bb83acbf69c2c8afafbfe4035"
DOC = "docs/hq-integration/20261210-backend-session-selection/"
TEST = "Tests/HQ/reader-session/"
NAV = "Source/UI/iOS/Managers/iOSNavigationManager.swift"
CLEAN = "Source/Core/TextProcessing/String+TextCleaning.swift"
ADAPTER = "Source/ChavrusaText/Navigation/BackendNavigationAdapter.swift"
METHODS = [
    "    func prepareTransition(from currentBackend:",
    "    func prepareTransitionAsync(from currentBackend:",
    "    func publishTransition(to targetBackend:",
    "    func completeTransition(to targetBackend:",
    "    func abortTransition(from currentBackend:",
    "    private func clearTabsForBackendSwitch() {",
    "    private func createTabSessions(from tabs:",
    "    func persistCurrentSession(immediate:",
]
SCENARIOS = [
    "roundtrip-remote", "roundtrip-embedded", "roundtrip-reverse",
    "missing-active", "stale-active", "empty-target", "invalid-mode", "clean-target",
    "late-resolve", "participant-failure", "third-participant-failure",
    "cancelled", "flush-rollback", "default-adapter-contract",
]
DYNAMIC = {"late-resolve", "participant-failure", "third-participant-failure", "cancelled", "flush-rollback"}

def sha(data):
    return hashlib.sha256(data).hexdigest()

def git(*args):
    return subprocess.check_output(["git", "-C", str(REPO), *args])

def blob(ref, path):
    return git("show", ref + ":" + path)

def desc(data):
    return {"bytes": len(data), "sha256": sha(data)}

def declaration(text, marker):
    assert text.count(marker) == 1, marker
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise AssertionError(marker)

def main():
    observed_jobs = json.loads(sys.argv[1])
    archive_name = "backend-selection-e90a2b97-original-pair.tar.gz"
    archive = blob(REF, DOC + archive_name)
    assert desc(archive) == {"bytes": 1746273, "sha256": "4618d57c96e819d2236cc16c5119faa3aae852f59208c609bfc8ba2defa5c41f"}
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as tar:
        members = tar.getmembers()
        assert all(m.isfile() for m in members)
        assert len({m.name for m in members}) == len(members)
        assert all(not pathlib.PurePosixPath(m.name).is_absolute() and ".." not in pathlib.PurePosixPath(m.name).parts for m in members)
        files = {m.name: tar.extractfile(m).read() for m in members}
        modes = {m.name: m.mode for m in members}
    inventory_data = blob(REF, DOC + "PAYLOADS.json")
    assert files["PAYLOADS.json"] == inventory_data
    inventory = json.loads(inventory_data)
    assert len(inventory) == 228 and len(files) == 229
    assert set(files) == {row["path"] for row in inventory} | {"PAYLOADS.json"}
    for row in inventory:
        assert desc(files[row["path"]]) == {"bytes": row["bytes"], "sha256": row["sha256"]}, row["path"]
        assert modes[row["path"]] == row["mode"], row["path"]
    for name in ("PAIR.json", "VERIFY-PAIR.py", "VERIFICATION-ATTEMPT-01.json"):
        assert files[name] == blob(REF, DOC + name)
    pair = json.loads(files["PAIR.json"])
    assert sha(files["PAIR.json"]) == "ffadc2d73898a243ddd36b97f36aacb4a5bb927edad1014793c63bc9f0e40a87"
    changed = git("diff", "--name-only", BASELINE, CANDIDATE, "--", "Source").decode().splitlines()
    assert changed == sorted([ADAPTER, NAV])
    assert git("diff", "--name-only", PRODUCT_BASE, BASELINE, "--", "Source") == b""
    diff = git("diff", BASELINE, CANDIDATE, "--", "Source")
    originals = {}
    variants = {}
    results = {}
    expected = {}
    for variant, ref, wanted_pass, wanted_fail, job_id in (
        ("baseline01", BASELINE, 342, 41, "job_01362902be01"),
        ("candidate01", CANDIDATE, 383, 0, "job_182aeb94ae23"),
    ):
        inputs_data = files[variant + "/INPUTS.json"]
        inputs = json.loads(inputs_data)
        result_data = files[variant + "/RESULT.json"]
        result = json.loads(result_data)
        results[variant] = result
        assert inputs["source_head"] == result["source_head"] == ref
        assert inputs["cases"] == SCENARIOS
        assert len(inputs["whole_inputs"]) == 16
        source_join = {}
        for path, witness in inputs["whole_inputs"].items():
            actual = files[variant + "/original-source/" + path]
            assert desc(actual) == witness
            assert actual == blob(ref, path) == blob(REF, path) if path not in changed else actual == blob(ref, path)
            source_join[path] = witness
        originals[variant] = source_join
        seams = {row["path"]: row for row in inputs["constructor_seams"]}
        assert len(seams) == 2
        compiled = []
        for name, unit in files.items():
            prefix = variant + "/compiled-source/"
            if not name.startswith(prefix):
                continue
            path = name[len(prefix):]
            original = files[variant + "/original-source/" + path]
            if path in seams:
                seam = seams[path]
                before, after = seam["before"].encode(), seam["after"].encode()
                assert original.count(before) == unit.count(after) == 1
                assert original.replace(before, after) == unit
                assert unit.replace(after, before) == original
                assert sha(unit) == seam["compiled_sha256"] and sha(original) == seam["original_sha256"]
            else:
                assert unit == original
            compiled.append({"path": path, **desc(unit), "constructor_seam": path in seams})
        assert len(compiled) == 14
        runner = blob(ref, TEST + "backend_transition_selection_controls.py")
        driver = blob(ref, TEST + "BackendTransitionSelectionControls.swift")
        boundary = blob(ref, TEST + "BackendTransitionSelectionBoundary.swift.in")
        assert sha(runner) == inputs["runner_sha256"]
        assert sha(driver) == inputs["driver_sha256"]
        assert sha(boundary) == inputs["boundary_template_sha256"]
        assert driver == files[variant + "/BackendTransitionSelectionControls.swift"]
        for path in ("backend_transition_selection_controls.py", "BackendTransitionSelectionControls.swift", "BackendTransitionSelectionBoundary.swift.in"):
            assert blob(BASELINE, TEST + path) == blob(CANDIDATE, TEST + path) == blob(REF, TEST + path)
        nav = files[variant + "/original-source/" + NAV].decode()
        methods = {marker: declaration(nav, marker) for marker in METHODS}
        assert {marker: desc(value.encode()) for marker, value in methods.items()} == inputs["original_navigation_members"]
        reader_tab = declaration(nav, "    struct ReaderTab:")
        active_tab = declaration(nav, "    var activeTab:")
        assert sha(reader_tab.encode()) == inputs["reader_tab_sha256"]
        assert sha(active_tab.encode()) == inputs["active_tab_sha256"]
        projection = boundary.decode()
        for marker, value in [
            ("__READER_TAB__", reader_tab), ("__ACTIVE_TAB__", active_tab),
            ("__METHODS__", "\n\n".join(methods.values())),
        ]:
            assert projection.count(marker) == 1
            projection = projection.replace(marker, value)
        assert projection.encode() == files[variant + "/OriginalNavigationProjection.swift"]
        assert sha(projection.encode()) == inputs["navigation_projection_sha256"]
        helper = declaration(files[variant + "/original-source/" + CLEAN].decode(), "    func removingHarakat() -> String {")
        assert sha(helper.encode()) == inputs["text_helper_sha256"]
        assert ("import Foundation\nextension String {\n" + helper + "\n}\n").encode() == files[variant + "/OriginalTextHelper.swift"]
        # Join every original runner inventory entry without invoking the runner.
        file_inventory = json.loads(files[variant + "/FILES.json"])
        for row in file_inventory:
            assert desc(files[variant + "/" + row["path"]]) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        binary = files[variant + "/backend-transition-selection-controls"]
        assert desc(binary) == {"bytes": result["binary_bytes"], "sha256": result["binary_sha256"]}
        build = result["compile"]
        assert build["returncode"] == 0 and not build["timed_out"] and build["owned_process_group_empty"]
        assert result["inputs_unchanged"] and not result["setup_errors"]
        assert result["cpu_affinity"] == [0]
        prefix = str(BASE / "backend-selection-controls-20261210" / variant) + "/"
        swift_argv = [p[len(prefix):] for p in build["argv"] if p.startswith(prefix) and p.endswith(".swift")]
        assert set(swift_argv) == {"compiled-source/" + row["path"] for row in compiled} | {"OriginalNavigationProjection.swift", "OriginalTextHelper.swift", "BackendTransitionSelectionControls.swift"}
        assert len(swift_argv) == 17
        assert len(result["cases"]) == 14
        scenario_rows = []
        expectations = {}
        for terminal in result["cases"]:
            child = terminal["evidence"]
            scenario = child["scenario"]
            assert scenario not in expectations
            assert json.loads(files[variant + "/" + scenario + ".json"]) == child
            assert not child.get("setupError")
            checks = child["checks"]
            names = [check["name"] for check in checks]
            assert len(set(names)) == len(names)
            assert all(check["passed"] == (check["actual"] == check["expected"]) for check in checks)
            count_pass = sum(check["passed"] for check in checks)
            count_fail = len(checks) - count_pass
            assert terminal["returncode"] == int(count_fail > 0)
            assert terminal["owned_process_group_empty"] and not terminal["timed_out"]
            expected_line = f"CASE {scenario} PASS {count_pass} FAIL {count_fail} SETUP none"
            assert expected_line in files[variant + "/" + scenario + ".stdout"].decode().splitlines()
            assert terminal["argv"] == [prefix + "backend-transition-selection-controls", prefix + "fixtures/" + scenario, scenario, prefix + scenario + ".json"]
            expectations[scenario] = {check["name"]: check for check in checks}
            scenario_rows.append({"scenario": scenario, "assertions": len(checks), "passed": count_pass, "failed": count_fail, "returncode": terminal["returncode"], "failed_checks": [check["name"] for check in checks if not check["passed"]]})
        assert list(expectations) == SCENARIOS
        assert sum(row["assertions"] for row in scenario_rows) == 383
        assert sum(row["passed"] for row in scenario_rows) == result["passed"] == wanted_pass
        assert sum(row["failed"] for row in scenario_rows) == result["failed"] == wanted_fail
        expected[variant] = expectations
        supervisor = json.loads(files["supervisor-" + variant + "/RESULT.json"])
        assert supervisor["returncode"] == int(wanted_fail > 0)
        job = observed_jobs[job_id]
        assert job["id"] == job_id and job["exit_code"] == supervisor["returncode"]
        assert json.loads(job["output"]) == supervisor
        variants[variant] = {
            "source": ref, "inputs": desc(inputs_data), "result": desc(result_data),
            "original_source_count": len(source_join), "compiled_whole_sources": compiled,
            "projection": desc(projection.encode()), "verbatim_navigation_methods": inputs["original_navigation_members"],
            "driver": desc(driver), "runner_frozen_git": desc(runner), "boundary_template": desc(boundary),
            "binary": desc(binary), "compiler": {key: result[key] for key in ("compiler", "compiler_sha256", "compiler_version")},
            "compiler_stdout": desc(files[variant + "/compile.stdout"]),
            "compiler_stderr": desc(files[variant + "/compile.stderr"]),
            "compile_returncode": 0, "scenario_count": 14, "assertion_count": 383,
            "passed": wanted_pass, "failed": wanted_fail, "scenario_rows": scenario_rows,
            "owned_compiler_and_runtime_groups_drained": True,
            "original_job_readback": {key: job.get(key) for key in ("id", "status", "exit_code", "started_at", "finished_at")},
            "supervisor": {key: supervisor[key] for key in ("returncode", "maxrss_kib", "output_exists")},
        }
    changed_whole_inputs = [path for path in originals["baseline01"] if originals["baseline01"][path] != originals["candidate01"][path]]
    assert sorted(changed_whole_inputs) == changed
    literal_count = dynamic_count = 0
    dynamic_controls = []
    for scenario in SCENARIOS:
        before = expected["baseline01"][scenario]
        after = expected["candidate01"][scenario]
        assert list(before) == list(after)
        for name in before:
            old, new = before[name], after[name]
            if scenario in DYNAMIC and name == "failure.same-view-models":
                for check in (old, new):
                    identities = re.findall(r"ObjectIdentifier\((0x[0-9a-f]+)\)", check["expected"])
                    assert len(identities) == len(set(identities)) == 2
                    assert check["passed"] and check["actual"] == check["expected"]
                dynamic_controls.append({"scenario": scenario, "assertion": name, "both_original_runs_passed": True, "cross_process_address_equality_required": False})
                dynamic_count += 1
            else:
                assert old["expected"] == new["expected"], (scenario, name)
                literal_count += 1
    assert (literal_count, dynamic_count) == (378, 5)
    assert results["baseline01"]["compiler_sha256"] == results["candidate01"]["compiler_sha256"]
    failure_receipt = json.loads(files["VERIFICATION-ATTEMPT-01.json"])
    assert failure_receipt["failedVerification"]["structuredContent"]["returncode"] == 1
    report = {
        "schema": "otz.independent.backend-session-selection-review/1",
        "reviewed_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "reviewer": "/root/performance_native_qa",
        "status": "PASS_BOUNDED_ORIGINAL_LINUX_COMPONENT_WITH_NATIVE_UI_GATES_OPEN",
        "task": "1219848601160933", "frozen_packet": REF, "product_base": PRODUCT_BASE,
        "baseline": BASELINE, "candidate": CANDIDATE, "product_diff": desc(diff),
        "changed_production_paths": changed,
        "archive": {"path": DOC + archive_name, **desc(archive), "payload_files_verified": 228, "tar_files_including_inventory": 229, "hashes_sizes_and_modes_verified": True, "inventory": desc(inventory_data)},
        "pair_receipt": desc(files["PAIR.json"]), "source_input_count_per_variant": 16,
        "unchanged_whole_inputs_between_variants": 14, "variants": variants,
        "frozen_assertion_definitions": {"literal_expected_values_equal": literal_count, "dynamic_identity_checks_per_run": dynamic_count, "dynamic_checks": dynamic_controls},
        "preserved_verification_only_failure": {"receipt": desc(files["VERIFICATION-ATTEMPT-01.json"]), "reason": "The first packet verifier incorrectly required independently allocated ObjectIdentifier addresses to match across separate processes. Actual control source and runtime outputs did not change.", "test_replay": False},
        "independent_assessment": [
            "The original destination active UUID and selected AppMode are captured only after complete sanitized-session resolution. The adapter's absent callback retains first-tab fallback, and the publisher applies the mode only after all retained books can form tabs.",
            "Actual baseline selection/mode and emitted target-snapshot consequences fail, while all five late-error/cancellation/rollback scenarios already pass. The same frozen controls pass in the candidate.",
            "The original source retains currentMode, selectedBook, openTabs and activeTabId native publication hooks. Those properties are plain receivers in the Linux projection, so the receipt does not execute or qualify the native hooks.",
            "The two complete constructor substitutions select fixture snapshot roots and a dedicated defaults suite. The original snapshot files, byte-exact rollback, codecs, coordinator and session DTO run; no user data is used.",
            "The provider resolver is a declared deterministic book receiver. Source fixtures carry original BooksData/locator types, but these controls do not establish real-provider catalog or transport behavior.",
            "The iOS session manager is an emitted-DTO receiver. A successful round trip also verifies a real backend snapshot file, but the global iOS persistence writer and cold launch are not executed.",
        ],
        "remaining_gates": [
            "Apple compilation and iOS-only annotations/history AppMode cases",
            "Actual native property publications, scene/observer interaction, group selection and active reader presentation",
            "Actual provider catalog and asynchronous content/TOC loading",
            "Global iOS persistence writer, cold launch, OS multi-window and physical-device acceptance",
            "Full BATCH task acceptance and performance/soak gates",
        ],
        "qa_execution_scope": {"new_product_or_test_executions": 0, "new_compilations": 0, "archive_replays": 0, "database_reads": 0, "mutations": "QA report only"},
        "encrypted_custody": "Not independently established by this frozen packet; owner tracks subsequent custody separately.",
    }
    target = OUT / "BACKEND-SESSION-SELECTION-INDEPENDENT-REVIEW.json"
    target.write_text(json.dumps(report, indent=2, ensure_ascii=False, sort_keys=True) + "\n")
    print(json.dumps({"status": report["status"], "report": str(target), **desc(target.read_bytes()), "archive_payloads": 228, "scenarios_per_run": 14, "baseline_assertions": [342,41], "candidate_assertions": [383,0], "literal_expected_equal": literal_count, "dynamic_identity_per_run": dynamic_count}, ensure_ascii=False))

if __name__ == "__main__":
    main()
