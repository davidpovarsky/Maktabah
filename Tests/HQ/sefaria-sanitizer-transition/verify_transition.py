#!/usr/bin/env python3
"""Exercise the actual closed source guard; no native application credit."""
import argparse
import copy
from contextlib import contextmanager
import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import tarfile
import tempfile
import traceback


def refusal(function, expected):
    error = None
    try:
        function()
    except Exception as caught:
        error = caught
    return {"pass": error is not None and expected in str(error),
            "observed_refusal": error is not None,
            "error_type": type(error).__name__ if error is not None else None,
            "error": str(error) if error is not None else None}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", required=True)
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    os.environ["GIT_ATTR_NOSYSTEM"] = "1"
    root = Path(args.root).resolve(strict=True)
    out = Path(args.output).resolve()
    out.mkdir(parents=True, exist_ok=False)
    gate = runpy.run_path(str(root / "Scripts/CI/final_integration_source.py"))
    current = gate["current_native15_module"]()
    sanitizer = runpy.run_path(str(root / "Scripts/CI/reviewed_sefaria_sanitizer.py"))
    head = gate["text"](root, "rev-parse", "HEAD")
    rows = []
    result = {"source": head, "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "scope": "ORIGINAL_SOURCE_REPLAY_AND_CLOSED_SANITIZER_REFUSAL_CONTROLS",
              "native_acceptance": False, "status": "FAIL", "cases": rows}
    bindings = {}
    for path in (sanitizer["MODULE_PATH"], sanitizer["ORIGINAL_MODULE"], sanitizer["REVIEW_PATH"],
                 sanitizer["RESOURCE_PATH"], "Scripts/CI/final_integration_source.py",
                 "Scripts/CI/prepare-current-sefaria-source.py",
                 "Scripts/CI/current-sefaria-source-preparer.inputs.json"):
        raw = gate["committed_bytes"](root, path)
        bindings[path] = {"bytes": len(raw), "sha256": gate["sha"](raw)}
    result["input_bindings"] = bindings

    def check(name, condition, detail=None):
        rows.append({"name": name, "pass": bool(condition), "detail": detail})

    def reject(name, function, expected):
        rows.append(dict(name=name, **refusal(function, expected)))

    try:
        self_check = refusal(lambda: None, "refusal")
        check("refusal harness rejects a nonthrowing operation", not self_check["pass"]
              and not self_check["observed_refusal"], self_check)
        review = current["load_review"](root, current["REFERENCE"], gate)
        identity = current["verify_source_objects"](
            root, head, review, gate, gate["composed_vendor_module"](),
            gate["integration_release_vendor_module"](), gate["selected15_vendor_module"](),
            gate["selected15_overlay_module"]())
        (out / "SOURCE-OBSERVATION.json").write_text(json.dumps(identity, sort_keys=True, indent=2) + "\n")
        check("unchanged original native15 replay plus complete current inverse",
              identity["observed_head"] == head and identity["vendor_tree"] == sanitizer["TREE"]
              and len(identity["entries"]) == 219)
        check("original current producer-scope verifier",
              identity["producer_scopes"]["sefaria"]["current_tree"]
                  == gate["text"](root, "rev-parse", head + ":Vendor/SefariaMobile"))
        transition = current["sefaria_build_transition"](root, head, review, gate)
        (out / "BUILD-TRANSITION.json").write_text(json.dumps(transition, sort_keys=True, indent=2) + "\n")
        before = gate["strict_json"](gate["git"](root, "show", gate["INTEGRATION_BASE"] + ":" + gate["INPUTS"]))
        after = dict(before, sefaria_gitlink=sanitizer["AFTER"])
        check("unchanged original build verifier receives exact historical projection",
              current["verify_sefaria_build_transition"](before, after, transition, gate) == before)
        check("all seven current original resources retain original contract",
              len(transition["resources"]) == 7 and transition["resources"] == before["resources"])
        observation = {"vendor_tree": identity["vendor_tree"],
                       "native_test_api_transition": identity["native_test_api_transition"],
                       "sefaria_build_source": transition}
        check("current source observation carries exact retained native-test history",
              current["observation_vendor_tree"](observation, gate) == sanitizer["TREE"])
        profile = current["application_transition"](root, head, current["REFERENCE"], gate,
                    gate["composed_vendor_module"](), gate["integration_release_vendor_module"](),
                    gate["selected15_vendor_module"]())
        check("original profile explicitly binds all three new source inputs",
              all(p in profile["profile_input_paths"] for p in
                  (sanitizer["MODULE_PATH"], sanitizer["REVIEW_PATH"], sanitizer["RESOURCE_PATH"])))
        controller = runpy.run_path(str(root / "Scripts/CI/prepare-current-sefaria-source.py"))
        checked, _ = controller["checked_controller"](root)
        check("unchanged original preparation controller records actual guard",
              checked["guard"]["sha256"] == bindings[sanitizer["ORIGINAL_MODULE"]]["sha256"])

        for name, edit, expected in [
            ("refuse arbitrary current Vendor tree", lambda x: x.update(vendor_tree="0" * 40), "exact sanitizer transition"),
            ("refuse missing retained native-test history", lambda x: x.pop("native_test_api_transition"), "exact sanitizer transition"),
            ("refuse changed retained native-test assertion inventory", lambda x: x["native_test_api_transition"].update(assertions_preserved=15), "exact sanitizer transition"),
            ("refuse relabeled sanitizer native acceptance", lambda x: x["sefaria_build_source"]["sanitizer_source_transition"].update(native_acceptance=True), "exact sanitizer transition"),
            ("refuse unbound source transition review", lambda x: x["sefaria_build_source"]["sanitizer_source_transition"]["review"].update(sha256="0" * 64), "exact sanitizer transition"),
        ]:
            value = copy.deepcopy(observation); edit(value)
            reject(name, lambda value=value: current["observation_vendor_tree"](value, gate), expected)
        for name, edit, expected in [
            ("refuse a different current Sefaria build pin", lambda x: x.update(after="0" * 40), "exact sanitizer source transition"),
            ("refuse changed original predecessor pin", lambda x: x["original_sefaria_build_transition"].update(after="0" * 40), "relabeled"),
            ("refuse changed original resource proof", lambda x: x["original_sefaria_build_transition"]["resource_proof"].update(sha256="0" * 64), "original resource contract"),
            ("refuse arbitrary new transition field", lambda x: x.update(waive_original=True), "exact sanitizer source transition"),
            ("refuse substituted current metadata resource", lambda x: x["resources"].update({next(iter(x["resources"])):{"size":1,"sha256":"0"*64}}), "relabeled"),
            ("refuse missing original predecessor transition", lambda x: x.pop("original_sefaria_build_transition"), "exact sanitizer source transition"),
        ]:
            value = copy.deepcopy(transition); edit(value)
            reject(name, lambda value=value: current["verify_sefaria_build_transition"](before, after, value, gate), expected)

        # Independent temporary Git index/HEAD. Production and prepared roots
        # are never mutated by the negative controls.
        names = list(dict.fromkeys(["Scripts/CI", *sanitizer["IDENTITY_PATHS"],
                     current["PROOF_PATH"], current["SEFARIA_RESOURCE_PROOF"]]))
        archive = gate["git"](root, "archive", "--format=tar", head, "--", *names)
        with tempfile.TemporaryDirectory(prefix="otz-sanitizer-refusal-") as directory:
            fixture = Path(directory).resolve()
            def git(*args, input=None):
                return subprocess.check_output(["git", *args], cwd=fixture, input=input,
                    env=dict(os.environ, GIT_NO_LAZY_FETCH="1"), timeout=120)
            git("init", "-q")
            objects = gate["text"](root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
            (fixture / ".git/objects/info/alternates").write_text(objects + "\n")
            git("config", "core.autocrlf", "false")
            git("config", "core.hooksPath", str(fixture / ".empty-hooks"))
            git("config", "user.name", "OTZ bounded source fixture")
            git("config", "user.email", "source-fixture@invalid.example")
            git("read-tree", head); git("update-ref", "HEAD", head)
            with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as packed:
                for member in packed.getmembers():
                    assert not Path(member.name).is_absolute() and ".." not in Path(member.name).parts
                    assert member.isfile() or member.isdir()
                    p = fixture / member.name
                    if member.isdir(): p.mkdir(parents=True, exist_ok=True)
                    else:
                        p.parent.mkdir(parents=True, exist_ok=True)
                        p.write_bytes(packed.extractfile(member).read()); p.chmod(member.mode & 0o777)
            fgate = runpy.run_path(str(fixture / "Scripts/CI/final_integration_source.py"))
            fm = runpy.run_path(str(fixture / sanitizer["MODULE_PATH"]))
            def validate(source=head):
                return fm["verify_current_vendor"](fixture, source, git("rev-parse", "HEAD").decode().strip(), fgate)
            check("independent real Git fixture starts on exact accepted source", validate()[0]["source"] == sanitizer["COMPONENT"])

            @contextmanager
            def mutation(path, replacement, commit=False):
                p = fixture / path; existed = p.exists(); old = p.read_bytes() if existed else None
                p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(replacement)
                if commit:
                    git("add", "--", path)
                    tree = git("write-tree").decode().strip()
                    changed_head = git("commit-tree", tree, "-p", head, input=b"Bounded refusal fixture\n").decode().strip()
                    git("update-ref", "HEAD", changed_head)
                try:
                    yield
                finally:
                    git("update-ref", "HEAD", head); git("read-tree", head)
                    if existed: p.write_bytes(old)
                    else: p.unlink()

            for name, path in [
                ("refuse an uncommitted new helper", sanitizer["MODULE_PATH"]),
                ("refuse an uncommitted transition manifest", sanitizer["REVIEW_PATH"]),
                ("refuse an uncommitted dispatch helper", sanitizer["ORIGINAL_MODULE"]),
                ("refuse an uncommitted historical descriptor", current["REVIEW_PATH"]),
            ]:
                with mutation(path, (fixture / path).read_bytes() + b"\n"):
                    reject(name, validate, "Uncommitted")
            with mutation("Source/SefariaEmbedded/UI/SefariaEmbeddedSurfaceContract.swift",
                          (fixture / "Source/SefariaEmbedded/UI/SefariaEmbeddedSurfaceContract.swift").read_bytes() + b"\n", True):
                reject("refuse a committed readiness predicate outside the identity-only inverse", validate, "identity pin")
            with mutation("Vendor/SefariaMobile/Integration/JS/ChavrusaRoot.js",
                          (fixture / "Vendor/SefariaMobile/Integration/JS/ChavrusaRoot.js").read_bytes() + b"\n", True):
                reject("refuse an extra committed Vendor source change", validate, "whole Vendor tree")
            original_guard = (fixture / sanitizer["ORIGINAL_MODULE"]).read_bytes()
            with mutation(sanitizer["ORIGINAL_MODULE"], original_guard.replace(b'assertions_preserved": 16', b'assertions_preserved": 15', 1), True):
                reject("refuse a rewritten historical native15 predicate", validate, "historical native15 predicate")
            reject("refuse source predating the real sanitizer component", lambda: validate(sanitizer["BASE"]), "ancestry")
            check("all negative controls restore the exact independent Git fixture", validate()[0]["source"] == sanitizer["COMPONENT"]
                  and git("rev-parse", "HEAD").decode().strip() == head)
        check("original source and inputs remained unchanged", gate["text"](root, "rev-parse", "HEAD") == head
              and all(gate["sha"](gate["committed_bytes"](root, p)) == row["sha256"] for p, row in bindings.items()))
        result["status"] = "PASS" if all(row["pass"] for row in rows) else "FAIL"
    except Exception as error:
        result.update(error_type=type(error).__name__, error=str(error), traceback=traceback.format_exc())
    result.update(finished_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                  total=len(rows), passed=sum(row["pass"] for row in rows),
                  failed=sum(not row["pass"] for row in rows),
                  actual_refusals=sum(row.get("observed_refusal", False) for row in rows))
    (out / "RESULT.json").write_text(json.dumps(result, sort_keys=True, indent=2) + "\n")
    print(json.dumps(result, sort_keys=True))
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
