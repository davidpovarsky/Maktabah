#!/usr/bin/env python3
"""Read-only collector controls; these fixtures are never native acceptance."""
import argparse
import ast
import copy
import hashlib
import json
import pathlib
import re
import runpy
import sqlite3
import tempfile
import uuid

parser = argparse.ArgumentParser()
parser.add_argument("--baseline", required=True)
parser.add_argument("--candidate", required=True)
parser.add_argument("--result", required=True)
args = parser.parse_args()
baseline_path, candidate_path = map(pathlib.Path, [args.baseline, args.candidate])
baseline = runpy.run_path(str(baseline_path))
candidate = runpy.run_path(str(candidate_path))
records = []


def case(name, operation, refusal=None):
    error = None
    try:
        operation()
    except BaseException as actual:
        error = actual
    passed = (error is None if refusal is None else
              isinstance(error, ValueError) and re.search(refusal, str(error)) is not None)
    records.append({"name": name, "passed": passed, "expected_refusal": refusal,
                    "actual_exception": type(error).__name__ if error else None,
                    "actual_message": str(error) if error else None})


identities = [(101, "39FFB765-088C-4EAD-9A36-1AB915073D87", "Original clean שלום"),
              (102, "E458F521-D637-4A4F-B740-4A8CDD7E6159", "Original dirty שלום")]
observations = []
for (route, stages), (identity, record, text) in zip(candidate["FULLSCREEN_STAGES_BY_ROUTE"].items(), identities):
    for stage in stages:
        observations.append({"stage": stage, "annotation_id": identity, "annotation_uuid": record,
            "revision": 0, "payload_sha256": "", "native_body_bytes": 0, "native_body_sha256": "",
            "source_sha256": "", "mutation_id": "", "sqlite_open_mode": "read-only", "qualification_mode": False,
            "preview_sha256": hashlib.sha256(text.encode()).hexdigest()})


def exercise(rows=None, schema="complete", database_change=None):
    rows = copy.deepcopy(observations if rows is None else rows)
    with tempfile.TemporaryDirectory(prefix="otz-fullscreen-collector-control-") as temp:
        path = pathlib.Path(temp) / "control.sqlite"
        with sqlite3.connect(path) as db:
            db.execute("CREATE TABLE annotations (id INTEGER, ckRecordId TEXT, note TEXT)")
            db.executemany("INSERT INTO annotations VALUES (?, ?, ?)", identities)
            if schema != "none":
                db.execute("CREATE TABLE otzaria_annotation_exchange_heads (namespace TEXT, annotation_uuid TEXT)")
            if schema == "complete":
                db.execute("CREATE TABLE otzaria_annotation_exchange_versions (namespace TEXT, annotation_uuid TEXT)")
            if database_change:
                database_change(db)
        before = hashlib.sha256(path.read_bytes()).hexdigest()
        readonly = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)
        try:
            actual = candidate["verify_full_screen_owner_observations"](readonly, rows)
            assert len(actual) == 2
            assert [row["annotation_id"] for row in actual] == [101, 102]
        finally:
            readonly.close()
            assert hashlib.sha256(path.read_bytes()).hexdigest() == before, "Collector wrote to SQLite"


case("plain-only-schema-pass", lambda: exercise(schema="none"))
case("original-complete-schema-pass", exercise)
for key, value in {
    "annotation_id": 103, "annotation_uuid": str(uuid.uuid4()).upper(), "revision": 1,
    "payload_sha256": "a" * 64, "native_body_bytes": 50, "native_body_sha256": "b" * 64,
    "source_sha256": "c" * 64, "mutation_id": str(uuid.uuid4()), "sqlite_open_mode": "read-write",
    "qualification_mode": True, "preview_sha256": "d" * 64,
}.items():
    changed = copy.deepcopy(observations)
    changed[1][key] = value
    case("changed-stage-" + key, lambda changed=changed: exercise(changed), "changed saved storage")
for name, change in [
    ("missing", lambda rows: rows.pop()),
    ("reordered", lambda rows: rows.reverse()),
    ("duplicate", lambda rows: rows.__setitem__(1, copy.deepcopy(rows[0]))),
    ("extra", lambda rows: rows.append(copy.deepcopy(rows[0]))),
    ("unrecognized-field", lambda rows: rows[0].__setitem__("asserted_native_pass", True)),
]:
    rows = copy.deepcopy(observations); change(rows)
    case(name + "-observation", lambda rows=rows: exercise(rows), "schema|stages")
for name, key, value in [
    ("bool-id", "annotation_id", True), ("bool-revision", "revision", False),
    ("bool-body-size", "native_body_bytes", False), ("integer-qualification", "qualification_mode", 0),
    ("short-preview", "preview_sha256", "a"), ("lowercase-uuid", "annotation_uuid", identities[0][1].lower()),
]:
    rows = copy.deepcopy(observations)
    for row in rows[:3]: row[key] = value
    case(name, lambda rows=rows: exercise(rows), "saved plain row")
rows = copy.deepcopy(observations)
for row in rows[:3]: row["preview_sha256"] = "e" * 64
case("consistent-fabricated-preview-refused-by-real-sqlite", lambda: exercise(rows), "plain text changed")
case("partial-exchange-schema", lambda: exercise(schema="partial"), "partial original exchange schema")
for name, sql, parameters in [
    ("canonical-text-changed", "UPDATE annotations SET note = ? WHERE id = ?", ("private draft wrongly persisted", 101)),
    ("canonical-uuid-changed", "UPDATE annotations SET ckRecordId = ? WHERE id = ?", (str(uuid.uuid4()), 101)),
    ("canonical-row-missing", "DELETE FROM annotations WHERE id = ?", (101,)),
    ("canonical-row-duplicate", "INSERT INTO annotations SELECT * FROM annotations WHERE id = ?", (101,)),
    ("rich-head-created", "INSERT INTO otzaria_annotation_exchange_heads VALUES (?, ?)", ("otzaria.local.annotation", identities[0][1].lower())),
    ("orphan-rich-version-created", "INSERT INTO otzaria_annotation_exchange_versions VALUES (?, ?)", ("otzaria.local.annotation", identities[0][1])),
]:
    case(name, lambda sql=sql, parameters=parameters: exercise(database_change=lambda db: db.execute(sql, parameters)),
         "plain text changed|Exactly one original|rich version")
rows = copy.deepcopy(observations)
for row in rows[3:]:
    for key, value in observations[0].items():
        if key != "stage": row[key] = value
case("two-native-paths-cannot-reuse-one-row", lambda: exercise(rows), "distinct UI-created saved notes")


def original_predicates_unchanged():
    old_tree = ast.parse(baseline_path.read_text())
    new_tree = ast.parse(candidate_path.read_text())
    names = ["source_context", "qualified_build_context", "owned_container", "original_debug_database"]
    for name in names:
        old = next(n for n in old_tree.body if isinstance(n, ast.FunctionDef) and n.name == name)
        new = next(n for n in new_tree.body if isinstance(n, ast.FunctionDef) and n.name == name)
        assert ast.dump(old) == ast.dump(new), name
    old_class = next(n for n in old_tree.body if isinstance(n, ast.ClassDef) and n.name == "OrdinaryEvidence")
    new_class = next(n for n in new_tree.body if isinstance(n, ast.ClassDef) and n.name == "OrdinaryEvidence")
    for name in ["redact_evidence", "capture"]:
        old = next(n for n in old_class.body if isinstance(n, ast.FunctionDef) and n.name == name)
        new = next(n for n in new_class.body if isinstance(n, ast.FunctionDef) and n.name == name)
        if name == "redact_evidence":
            assert ast.dump(old.body[0]) == ast.dump(new.body[1])
        else:
            old_loop = next(n for n in ast.walk(old) if isinstance(n, ast.For)
                            and ast.unparse(n.iter) == "STAGES_BY_SELECTOR.items()")
            new_loop = next(n for n in ast.walk(new) if isinstance(n, ast.For)
                            and ast.unparse(n.iter) == "STAGES_BY_SELECTOR.items()")
            assert ast.dump(old_loop) == ast.dump(new_loop)
    assert candidate["ORIGINAL_SELECTORS"] == baseline["SELECTORS"]
    assert candidate["STAGES_BY_SELECTOR"] == baseline["STAGES_BY_SELECTOR"]
    assert candidate["STAGES"] == baseline["STAGES"]
    assert candidate["FIELDS"] == baseline["FIELDS"]
    # The original two-note distinctness assertion still checks exactly two,
    # while an additional assertion requires all four independent note UUIDs.
    old_capture = next(n for n in old_class.body if isinstance(n, ast.FunctionDef) and n.name == "capture")
    new_capture = next(n for n in new_class.body if isinstance(n, ast.FunctionDef) and n.name == "capture")
    def count_node(node):
        return next(n for n in ast.walk(node) if isinstance(n, ast.Call) and len(n.args) == 2
                    and isinstance(n.args[1], ast.Constant)
                    and n.args[1].value == "The two actual UI-created saved notes must remain distinct")
    expected = copy.deepcopy(count_node(old_capture))
    for node in ast.walk(expected):
        if isinstance(node, ast.Name) and node.id == "SELECTORS": node.id = "ORIGINAL_SELECTORS"
    assert ast.dump(expected) == ast.dump(count_node(new_capture))


case("original-source-sdk-container-and-two-rich-verifiers-unchanged", original_predicates_unchanged)


def observe(lines):
    handler = candidate["OrdinaryEvidence"]()
    handler.persist = lambda: None  # Explicit evidence sink port; no source, UI or SQLite substitution.
    for line in lines: handler.redact_evidence(line)
    return handler


line = candidate["FULLSCREEN_PREFIX"] + json.dumps(observations[0])
case("full-screen-real-log-schema", lambda: observe([line]))
case("duplicate-full-screen-log", lambda: observe([line, line]), "duplicate original full-screen")
case("mixed-storage-log-prefix", lambda: observe([line + candidate["PREFIX"]]), "Ambiguous")
case("oversized-full-screen-log", lambda: observe([candidate["FULLSCREEN_PREFIX"] + "x" * 8193]), "Oversized")
bad = copy.deepcopy(observations[0]); bad["qualification_mode"] = True
case("log-refuses-qualification-mode", lambda: observe([candidate["FULLSCREEN_PREFIX"] + json.dumps(bad)]), "schema")
# The harness must report failure when the tested operation does not throw.
case("harness-no-throw-probe", lambda: None, "must refuse")
probe = records.pop()
case("harness-refusal-requires-real-exception", lambda: (
    None if probe["passed"] is False and probe["actual_exception"] is None else
    (_ for _ in ()).throw(AssertionError("No-throw refusal probe incorrectly passed"))))

result = {"schema": "otzaria.original-full-screen-native-collector-controls/1",
          "status": "PASS" if all(row["passed"] for row in records) else "FAIL",
          "passed": sum(row["passed"] for row in records), "failed": sum(not row["passed"] for row in records),
          "native_cases_executed": 0, "actual_app_acceptance": False,
          "fixture_scope": "Ephemeral controlled SQLite, exact original collector source; no app or provider inputs",
          "baseline": {"path": str(baseline_path), "sha256": hashlib.sha256(baseline_path.read_bytes()).hexdigest()},
          "candidate": {"path": str(candidate_path), "sha256": hashlib.sha256(candidate_path.read_bytes()).hexdigest()},
          "harness_no_throw_probe": probe, "cases": records}
pathlib.Path(args.result).write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2))
raise SystemExit(result["failed"] != 0)
