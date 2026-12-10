#!/usr/bin/env python3
"""Inspect frozen Books Updates inputs and original native receipts without tests."""
from pathlib import Path
import ast
import hashlib
import io
import json
import subprocess
import tarfile
from datetime import datetime, timezone

REPO = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/data-library")
CURRENT = "20c6e99a4d2159f83da5366978e993fd806a0f96"
SCALAR = "f4d2ed030fc41e95510ee4c7f5a193581bec287a"
COPY = "docs/hq-integration/20261208-book-update-sqlite-copy/"
NASS = "docs/hq-integration/20261208-book-nass-conversion/"

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git(ref, path):
    return subprocess.check_output(["git", "-C", str(REPO), "show", ref + ":" + path])

def original_archive(path, inventory, expected_hash, expected_bytes):
    b = git(CURRENT, path)
    assert len(b) == expected_bytes and sha(b) == expected_hash
    with tarfile.open(fileobj=io.BytesIO(b), mode="r:gz") as t:
        files = {m.name: m for m in t.getmembers()}
        assert len(files) == len(t.getmembers()) == len(inventory)
        assert set(files) == set(inventory)
        raw = {}
        for name, e in inventory.items():
            assert files[name].isfile()
            content = t.extractfile(files[name]).read()
            assert len(content) == e["bytes"] and sha(content) == e["sha256"], name
            raw[name] = content
    return raw, {"path": path, "bytes": len(b), "sha256": sha(b),
                 "members_verified": len(inventory), "hashes_and_sizes_match": True}

def project(ref, compressed):
    # Run only the reviewed pure source projection function in an in-memory
    # filesystem. Do not import main(), invoke a compiler or create fixtures.
    generated = {}
    class VirtualPath:
        def __init__(self, path):
            self.path = path
        def __truediv__(self, tail):
            return VirtualPath(self.path + ("/" if self.path else "") + tail)
        def read_bytes(self):
            return generated[self.path] if self.path.startswith("@") else git(ref, self.path)
        def read_text(self, encoding="utf-8"):
            return self.read_bytes().decode(encoding)
        def write_text(self, text, encoding="utf-8"):
            assert self.path.startswith("@generated/")
            generated[self.path] = text.encode(encoding)
        def relative_to(self, root):
            assert root.path == ""
            return self.path
        def __hash__(self):
            return hash(self.path)
        def __eq__(self, other):
            return isinstance(other, VirtualPath) and self.path == other.path
    tree = ast.parse(git(ref, "tools/hq-sqlite-acceptance.py").decode())
    functions = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "book_copy_sources"]
    assert len(functions) == 1
    only_function = ast.Module(body=functions, type_ignores=[])
    scope = {"ROOT": VirtualPath(""), "hashlib": hashlib,
             "digest": lambda p: sha(p.read_bytes())}
    exec(compile(only_function, "<reviewed-source-projection-only>", "exec"), scope)
    if len(functions[0].args.args) == 1:
        assert not compressed
        path, report = scope["book_copy_sources"](VirtualPath("@generated"))
    else:
        path, report = scope["book_copy_sources"](VirtualPath("@generated"), compressed_nass=compressed)
    return path.read_bytes(), report

def phase(raw, result_bytes):
    matches = [name for name, b in raw.items() if name.endswith("/RESULT.json") and b == result_bytes]
    assert len(matches) == 1
    report = json.loads(result_bytes)
    prefix = matches[0].rsplit("/", 1)[0]
    actual = report["actual_sqlite"]
    assert report["compile_exit"] == 0
    assert report["execute_exit"] == (0 if actual["failed"] == 0 else 1)
    assert actual["passed"] + actual["failed"] == len(actual["cases"])
    projection = report["component_source_projection"]["generated_sha256"]
    units = [name for name, b in raw.items() if name.startswith(prefix + "/") and name.endswith("/OriginalBookCopy.swift") and sha(b) == projection]
    assert len(units) == 1
    native_reports = [name for name, b in raw.items() if name.startswith(prefix + "/owned-fixture-") and name.endswith("/RESULT.json")]
    assert len(native_reports) == 1
    assert json.loads(raw[native_reports[0]]) == actual
    assert json.loads(raw[prefix + "/tests.log"]) == actual
    return {"result_sha256": sha(result_bytes), "archive_path": matches[0],
            "passed": actual["passed"], "failed": actual["failed"],
            "compile_exit": report["compile_exit"], "execute_exit": report["execute_exit"],
            "sqlite_version": actual.get("sqlite_version"),
            "original_projection_sha256": projection,
            "raw_nested_result_and_stdout_match": True,
            "cases": [{"name": c["name"], "status": c["status"]} for c in actual["cases"]]}, report, raw[units[0]]

def main():
    copy_manifest = json.loads(git(CURRENT, COPY + "RAW-NATIVE-INVENTORY.json"))
    copy_raw, copy_archive = original_archive(COPY + "RAW-NATIVE.tar.gz", copy_manifest["members"],
                                              copy_manifest["sha256"], copy_manifest["bytes"])
    nass_manifest = json.loads(git(CURRENT, NASS + "RAW-FILE-INDEX.json"))
    nass_meta = json.loads(git(CURRENT, NASS + "RAW-ARCHIVE.json"))
    nass_inventory = {e["path"]: e for e in nass_manifest["files"]}
    nass_raw, nass_archive = original_archive(NASS + "RAW-EVIDENCE.tar.gz", nass_inventory,
                                              nass_meta["sha256"], nass_meta["bytes"])
    before_copy, _, _ = phase(copy_raw, git(CURRENT, COPY + "baseline-RESULT.json"))
    after_copy, after_copy_full, old_copy_unit = phase(copy_raw, git(CURRENT, COPY + "candidate-RESULT.json"))
    before_nass, _, _ = phase(nass_raw, git(CURRENT, NASS + "readable/before/run/RESULT.json"))
    after_nass, after_nass_full, old_nass_unit = phase(nass_raw, git(CURRENT, NASS + "readable/after/run/RESULT.json"))
    assert (before_copy["passed"], before_copy["failed"], after_copy["passed"], after_copy["failed"]) == (2, 11, 13, 0)
    assert (before_nass["passed"], before_nass["failed"], after_nass["passed"], after_nass["failed"]) == (2, 6, 8, 0)
    scalar_unit, scalar_projection = project(SCALAR, False)
    final_nass_unit, final_nass_projection = project(CURRENT, True)
    assert scalar_unit == old_copy_unit
    assert final_nass_unit == old_nass_unit
    assert sha(final_nass_unit) == "17ada16816f0146ea664932e8e4698d56eacc3f7e3c9178300ea8aec3f8bd79f"
    original_members = {(m["path"], m["marker"]): m["sha256"] for m in after_nass_full["component_source_projection"]["exact_original_members"]}
    assert len(original_members) == len(final_nass_projection["exact_original_members"]) == 15
    assert all(original_members[m["path"], m["marker"]] == m["sha256"] for m in final_nass_projection["exact_original_members"])
    input_rows = []
    for path, e in json.loads(git(CURRENT, NASS + "readable/after/INPUTS.json")).items():
        b = git(CURRENT, path)
        input_rows.append({"path": path, "expected_sha256": e["sha256"],
                           "current_sha256": sha(b), "whole_file_equal": sha(b) == e["sha256"] and len(b) == e["bytes"]})
    assert len(input_rows) == 14
    changed = [e["path"] for e in input_rows if not e["whole_file_equal"]]
    assert set(changed) == {"Source/Core/Database/ArchiveDatabaseTools.swift", "tools/hq-sqlite-acceptance.py"}
    current_scalar_unit, current_scalar_projection = project(CURRENT, False)
    old_members = {(m["path"], m["marker"]): m["sha256"] for m in after_copy_full["component_source_projection"]["exact_original_members"]}
    scalar_differences = [m["marker"] for m in current_scalar_projection["exact_original_members"] if old_members.get((m["path"],m["marker"])) != m["sha256"]]
    assert set(scalar_differences) == {"private func copyRowsCompressingNass(", "private func bindCompressedNass("}
    assert sha(git(CURRENT, "Tests/HQ/sqlite/BookUpdateSQLiteCopyAcceptance.swift")) == "c7997d39d920ccb32271dcc325974f69ef68e2f7be1b534300295c0cedb91ce7"
    assert git(CURRENT, "Source/ChavrusaText/BookUpdates/MaktabahBookUpdateSafety.swift") == git(SCALAR, "Source/ChavrusaText/BookUpdates/MaktabahBookUpdateSafety.swift")
    return {
        "schema": "otz.qa.independent-books-update-intake.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "current": CURRENT, "scalar_stage": SCALAR,
        "status": "QUALIFIED_ORIGINAL_COMPONENT_EVIDENCE_WITH_EXPLICIT_SOURCE_SCOPES",
        "new_product_test_runs": 0, "new_native_compiles": 0,
        "scalar13": {"original_commit": "ab852cc313efd786b92780c8d512f7cc0c0696df",
                     "archive": copy_archive, "baseline": before_copy, "candidate": after_copy,
                     "scalar_stage_generated_unit_equals_actual_original": True,
                     "final_generated_unit_equals_original_scalar13": False,
                     "final_changed_projected_members": scalar_differences,
                     "reuse_limit": "Original scalar binder/transaction behavior remains exact. The later NASS binder and its throwing caller intentionally change the final scalar test closure; no claim of an identical complete final13 closure or a fresh13 execution."},
        "nass8": {"original_commit": "a4c3a8888b2d6a51f77e4772c9e318bea861a93b",
                  "archive": nass_archive, "baseline": before_nass, "candidate": after_nass,
                  "whole_file_joins": input_rows, "whole_files_exact": 12,
                  "all15_projected_members_exact": True,
                  "full_current_generated_unit_equals_actual_original": True,
                  "current_generated_sha256": sha(final_nass_unit),
                  "original_native_zstd_receipt": after_nass_full["reused_original_zstd_native"]},
        "source_review": [
            "Original sqlite3_bind_value preserves the original SQLite value storage class and byte length without roundtripping arbitrary text/blob through Swift conversion.",
            "Scalar bind errors and non-DONE terminal reads propagate to the original transaction instead of accepting a partial copy.",
            "The NASS binder distinguishes SQL NULL from decode/compress failure; it preserves empty BLOB, checks Int32 length, and propagates real SQLite binding errors.",
            "The final15-member NASS projection is byte-identical to the actually compiled original unit despite unrelated whole-file FTS changes.",
            "The runner's current additional FTS suite does not change the reconstructed original Books projection; source and original raw failure evidence remain separately attributed.",
        ],
        "limits": [
            "Real Apple SQLite and original pinned Zstd component evidence does not qualify current full installed-library updates or native UI.",
            "Scalar13 uses an unexecuted fail-on-call compression boundary; NASS8 uses the actual original pinned native compressor.",
            "Provider authentication/preflight is not executed by these fixtures; current refusal behavior is unchanged.",
            "No current production database, full update workflow, multiwindow, crash/soak or physical acceptance is claimed.",
            "This review rehashes retained raw containers and original reports; it does not claim a new encrypted remote restoration of these two older containers.",
        ],
        "tasks_closed": False,
    }

if __name__ == "__main__":
    import sys
    result = main()
    out = Path(sys.argv[1])
    if out.exists():
        raise RuntimeError("Preserve previous review")
    out.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"path": str(out), "sha256": sha(out.read_bytes()),
                      "scalar_archive_members": result["scalar13"]["archive"]["members_verified"],
                      "nass_archive_members": result["nass8"]["archive"]["members_verified"],
                      "status": result["status"], "new_test_runs": 0}))
