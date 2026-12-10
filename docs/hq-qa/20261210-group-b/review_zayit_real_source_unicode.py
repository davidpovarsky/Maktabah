#!/usr/bin/env python3
"""Independent source/receipt and immutable-SQL review of the retained Unicode pair.

No cargo/cc, index construction, native query, provider call, or app is executed.
Only the two actual source rows are independently decoded using the already
qualified QA raw-dictionary decoder. The original six-query pair is read only.
"""
import ast
import ctypes
import datetime
import hashlib
import json
import pathlib
import re
import sqlite3
import subprocess
import sys
import tomllib
import unicodedata
from collections import Counter

BASE = pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO = BASE / "search-unicode"
QA = BASE / "qa/docs/hq-qa/20261210-group-b"
RAW = BASE / "native-build/zayit-unicode/real-source-control-01"
BUILD = BASE / "native-build/zayit-unicode/build-01"
REF = "6421db1a0a64dae4b7d148805cb9f649748b688f"
UNIT_REF = "54d863cbae831f3eac8029c4ba41aee54e1cf567"
UNIT_CLEAN_REF = "68a3c3763f8000e173db839459aafec73489d929"
BASELINE_REF = "fd612841a44b792b2a6b6c94429143d9c8f1f181"
DB = BASE / "datasets/v42-20261206004418/seforim-schema7.db"
DB_SHA = "a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9"
LIB = pathlib.Path("/usr/lib/x86_64-linux-gnu/libzstd.so.1")
IDS = [6219669, 7705839]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def desc(data):
    return {"bytes": len(data), "sha256": sha(data)}

def file_desc(path):
    return {"path": str(path), **desc(path.read_bytes())}

def stat(path):
    value = path.stat()
    assert path.is_file() and not path.is_symlink()
    return {"bytes": value.st_size, "inode": value.st_ino, "mtime_ns": value.st_mtime_ns, "ctime_ns": value.st_ctime_ns}

def git(*args):
    return subprocess.check_output(["git", "-C", str(REPO), *args])

def blob(ref, path):
    return git("show", ref + ":" + path)

def read(path):
    return json.loads(path.read_bytes())

def canonical_rows(rows):
    return json.dumps(rows, ensure_ascii=False, separators=(",", ":"), default=lambda value: {"bytes_hex": value.hex()}).encode()

def main():
    job = json.loads(sys.argv[1])
    result = read(RAW / "RESULT.json")
    inputs = read(RAW / "INPUTS.json")
    subset_receipt = read(RAW / "SUBSET.json")
    source_rows = read(RAW / "REAL_SOURCE_ROWS.json")
    cases = read(RAW / "CASES.json")
    assert sha((RAW / "RESULT.json").read_bytes()) == "2e4e06ae82c9fb4adc3684da71f96fc1497ef4dee6ea1aec5a96d54c48773852"
    assert result["status"] == "PASS" and result["passed"] == 6 and result["failed"] == 0
    assert all(check["passed"] for check in result["checks"])
    assert inputs["head"] == result["head"] == REF
    assert job["id"] == "job_1c9e881747db" and job["exit_code"] == 0 and job["status"] == "succeeded"
    assert json.loads(job["output"]) == result
    assert sha((RAW / "CASES.json").read_bytes()) == result["cases_sha256"]
    assert sha((RAW / "REAL_SOURCE_ROWS.json").read_bytes()) == result["source_sha256"] == subset_receipt["source_rows_sha256"]
    assert (RAW / "ACTUAL_RUNNER.py").read_bytes() == blob(REF, "Tests/HQ/search/run_current_zayit_real_unicode.py")
    assert sha((RAW / "ACTUAL_RUNNER.py").read_bytes()) == inputs["runner_sha256"]
    source_join = []
    for row in inputs["original_inputs"]:
        actual = (RAW / "original-product-inputs" / row["path"]).read_bytes()
        assert desc(actual) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        assert actual == blob(REF, row["path"])
        source_join.append(row)
    assert len(source_join) == 18
    commands = read(RAW / "COMMANDS.json")
    assert commands == result["commands"] and len(commands) == 4
    for command in commands:
        assert command["exit"] == 0
        for stream in ("stdout", "stderr"):
            assert sha((RAW / (command["label"] + "." + stream)).read_bytes()) == command[stream + "_sha256"]

    # Original focused native build is a separate observation; do not replay it.
    unit_inputs = read(BUILD / "INPUTS.json")
    unit_result = read(BUILD / "RESULT.json")
    custody = read(BUILD / "CUSTODY-SUPPLEMENT.json")
    ledger_path = BUILD.parent / "COMMIT-MESSAGE-ONLY-AMEND.json"
    ledger = read(ledger_path)
    assert unit_inputs["source_head"] == unit_result["source_head"] == custody["source_head"] == UNIT_REF
    assert ledger["old_commit"] == UNIT_REF and ledger["new_commit"] == UNIT_CLEAN_REF
    assert git("rev-parse", UNIT_REF + "^{tree}") == git("rev-parse", UNIT_CLEAN_REF + "^{tree}")
    assert unit_result["status"] == "PASS"
    for row in unit_inputs["inputs"]:
        actual = (BUILD / "closed-source" / row["path"]).read_bytes()
        assert desc(actual) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        assert actual == blob(UNIT_REF, row["path"]) == blob(UNIT_CLEAN_REF, row["path"])
    assert len(unit_inputs["inputs"]) == 18
    changed_since_unit = [
        row["path"] for row in unit_inputs["inputs"]
        if blob(UNIT_REF, row["path"]) != blob(REF, row["path"])
    ]
    assert changed_since_unit == ["Vendor/ZayitSearchPort/Rust/src/bin/zayit_index_builder.rs"]
    unit_commands = read(BUILD / "COMMANDS.json")
    assert unit_commands == unit_result["commands"]
    for command in unit_commands:
        assert command["exit"] == 0 and command["stop_reason"] is None
        assert sha((BUILD / (command["stage"] + ".log")).read_bytes()) == command["log_sha256"]
    norm_log = (BUILD / "hebrew_text.log").read_text()
    snippet_log = (BUILD / "source_snippet.log").read_text()
    assert "test result: ok. 4 passed; 0 failed" in norm_log
    assert "test result: ok. 2 passed; 0 failed" in snippet_log
    native_join = []
    for row in custody["binaries"]:
        path = pathlib.Path(row["closed_copy"])
        assert desc(path.read_bytes()) == {"bytes": row["bytes"], "sha256": row["sha256"]}
        native_join.append({"path": str(path), "bytes": row["bytes"], "sha256": row["sha256"], "original_observation": row.get("provenance", "Original build result and later byte-exact closed copy")})
    for row in unit_result["binaries"]:
        match = next(record for record in native_join if pathlib.Path(record["path"]).name == pathlib.Path(row["path"]).name)
        assert match["sha256"] == row["sha256"] and match["bytes"] == row["bytes"]
    staticlib = BASE / "native-build/zayit-unicode/target/release/libmaktabah_zayit_search.a"
    assert sha(staticlib.read_bytes()) == "7c40248a2c959042cf57902d259372c5820338c56ebb4db3f1931e1db14b026f"
    consumer_source = REPO / "Tests/HQ/search/CurrentZayitFFIQueryConsumer.c"
    assert consumer_source.read_bytes() == blob(REF, "Tests/HQ/search/CurrentZayitFFIQueryConsumer.c") == blob(BASELINE_REF, "Tests/HQ/search/CurrentZayitFFIQueryConsumer.c")
    binary_join = []
    for name in ("candidate_builder", "candidate_consumer"):
        row = result[name]
        path = pathlib.Path(row["path"])
        assert sha(path.read_bytes()) == row["sha256"]
        binary_join.append({"role": name, **file_desc(path)})
    assert cases[0]["builder_sha256"] == "e79637ebd9c08e682755f6e213988877068576231238df8720832f139c750163"
    assert cases[0]["consumer_sha256"] == "bc29521c0d108f7e8d35d75f898869991acd3fdfb9ebdec961a373d07039ad47"
    for role, path in [
        ("baseline_builder", BASE / "native-build/zayit-v42/target/release/zayit-index-builder"),
        ("baseline_consumer", BASE / "native-build/zayit-v42/current-zayit-ffi-consumer"),
    ]:
        expected = cases[0]["builder_sha256" if role.endswith("builder") else "consumer_sha256"]
        assert sha(path.read_bytes()) == expected
        binary_join.append({"role": role, **file_desc(path)})
    lock = tomllib.loads(blob(REF, "Vendor/ZayitSearchPort/Rust/Cargo.lock").decode())
    packages = {item["name"]: item for item in lock["package"] if item["name"] in ("unicode-normalization", "tinyvec")}
    assert packages["unicode-normalization"]["version"] == "0.1.26"
    assert packages["tinyvec"]["version"] == "1.13.3"
    dependency_join = []
    for name, package in sorted(packages.items()):
        path = BASE / "toolchain/cargo-home/registry/cache/index.crates.io-1949cf8c6b5b557f" / (name + "-" + package["version"] + ".crate")
        assert sha(path.read_bytes()) == package["checksum"]
        dependency_join.append({"name": name, "version": package["version"], **file_desc(path)})

    # New independent bounded SQL witness, not a product query or fixture rebuild.
    before = stat(DB)
    assert before == inputs["database_before"] == result["database_after"] == subset_receipt["source"]
    subset_path = RAW / "actual-v42-two-rows.db"
    subset_before = stat(subset_path)
    assert desc(subset_path.read_bytes()) == {"bytes": subset_receipt["subset_bytes"], "sha256": subset_receipt["subset_sha256"]}
    src = sqlite3.connect("file:" + str(DB) + "?mode=ro&immutable=1", uri=True)
    sub = sqlite3.connect("file:" + str(subset_path) + "?mode=ro&immutable=1", uri=True)
    sql_observations = []
    def observe(table, predicate, values):
        schema = src.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name=?", (table,)).fetchone()[0]
        assert sub.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name=?", (table,)).fetchone()[0] == schema
        query = 'SELECT * FROM "' + table + '"' + predicate + " ORDER BY id"
        original = src.execute(query, values).fetchall()
        copied = sub.execute('SELECT * FROM "' + table + '" ORDER BY id').fetchall()
        assert original == copied
        assert len(original) == subset_receipt["table_rows"][table]
        sql_observations.append({"table": table, "source_query": query, "parameters": values, "rows": len(original), "original_schema_sha256": sha(schema.encode()), "typed_rows_sha256": sha(canonical_rows(original)), "subset_byte_values_equal": True})
        return original
    books = observe("book", " WHERE id IN (?,?)", [110, 3021])
    observe("category", "", [])
    lines = observe("line", " WHERE id IN (?,?)", IDS)
    contents = observe("line_content", " WHERE id IN (?,?)", IDS)
    dictionaries = observe("zstd_dict", "", [])
    decoder_path = QA / "review_v42_study_observation.py"
    decoder_source = decoder_path.read_text()
    node = next(node for node in ast.parse(decoder_source).body if isinstance(node, ast.ClassDef) and node.name == "RawDictionaryDecoder")
    decoder_class = ast.get_source_segment(decoder_source, node)
    namespace = {"ctypes": ctypes, "LIB": LIB, "Counter": Counter, "sha": sha}
    exec(compile(decoder_class, str(decoder_path), "exec"), namespace)
    decoder = namespace["RawDictionaryDecoder"]([row[1] for row in dictionaries])
    decoded = {}
    source_witnesses = []
    for line_id, content in contents:
        text, witness = decoder.text(content)
        original = next(row for row in source_rows if row["line_id"] == line_id)
        assert text == original["raw"]
        assert sha(text.encode()) == original["raw_sha256"]
        assert sha(content if isinstance(content, bytes) else content.encode()) == original["stored_content_sha256"]
        decoded[line_id] = text
        source_witnesses.append({"line_id": line_id, "book_id": original["book_id"], "line_index": original["line_index"], "text_utf8": desc(text.encode()), "storage": witness})
    assert decoder.counts["dictionaryCompressedBlob"] == 2
    decoder.close()
    metadata = {row[0]: row for row in src.execute("SELECT l.id,l.bookId,l.lineIndex,COALESCE(l.heRef,''),b.title,b.isBaseBook FROM line l JOIN book b ON b.id=l.bookId WHERE l.id IN (?,?) ORDER BY l.id", IDS)}
    src.close()
    sub.close()
    assert stat(DB) == before and stat(subset_path) == subset_before

    queries = [request["query"] for request in cases[0]["requests"]]
    assert len(queries) == 3 and len({query.encode() for query in queries}) == 3
    assert len({unicodedata.normalize("NFD", query) for query in queries}) == 1
    assert cases[0]["requests"] == cases[1]["requests"]
    response_rows = []
    for case in cases:
        label = case["label"]
        frames = [json.loads(line) for line in (RAW / (label + "-query.stdout")).read_text().splitlines()]
        assert len(frames) == 4 and frames[0]["ok"] is True and frames[1:] == case["responses"]
        got_sets = []
        for query_index, response in enumerate(frames[1:]):
            got = sorted({hit["line_id"] for hit in response["hits"]})
            assert response["total_hits"] == len(response["hits"]) == len(got)
            assert response["is_last_page"] is True
            got_sets.append(got)
            for hit in response["hits"]:
                row = metadata[hit["line_id"]]
                assert hit["book_id"] == row[1] and hit["line_index"] == row[2]
                assert hit["reference"] == row[3] and hit["book_title"] == row[4]
                assert hit["is_base_book"] == bool(row[5])
                assert hit["stable_book_key"] == "book:" + str(row[1])
                # These two complete short source lines are preserved; remove only
                # original/added bold tags to compare all remaining UTF-8 bytes.
                assert re.sub(r"</?b>", "", hit["snippet_html"]) == re.sub(r"</?b>", "", decoded[hit["line_id"]])
                if hit["line_id"] == 7705839:
                    assert "<b>בּראשית</b>" in hit["snippet_html"]
            response_rows.append({"variant": label, "query_index": query_index, "total_hits": response["total_hits"], "source_ids": got, "metadata_exact": True, "whole_source_text_preserved_after_bold_tags_removed": True})
        assert got_sets == case["source_line_sets"]
        assert got_sets == ([[6219669], [6219669], [7705839]] if label == "baseline" else [IDS, IDS, IDS])
    assert cases[1]["responses"][0] == cases[1]["responses"][1] == cases[1]["responses"][2]
    metadata_rows = []
    for label in ("baseline", "candidate"):
        path = RAW / (label + "-index") / "zayit-index-metadata.json"
        metadata_record = read(path)
        assert metadata_record["schema_version"] == 2
        assert metadata_record["database_sha256"] == subset_receipt["subset_sha256"]
        assert metadata_record["database_release_tag"] == "isolated-two-real-v42-source-rows"
        assert metadata_record["books_indexed"] == metadata_record["lines_indexed"] == 2
        assert metadata_record["index_documents"] == 4
        metadata_rows.append({"variant": label, **file_desc(path), "original_metadata": metadata_record})
    assert "threads=2, memory_budget_bytes=256000000" in (RAW / "candidate-build.stderr").read_text()
    raw_inventory = [
        {"path": str(path.relative_to(RAW)), **desc(path.read_bytes())}
        for path in sorted(RAW.rglob("*")) if path.is_file()
    ]
    report = {
        "schema": "otz.independent.real-source-unicode-review/1",
        "status": "PASS_RETAINED_TWO_REAL_SOURCE_ROWS_WITH_SCHEMA3_AND_FULL_CORPUS_GATES_OPEN",
        "reviewed_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "reviewer": "/root/performance_native_qa", "source": REF, "raw_root": str(RAW),
        "original_result": file_desc(RAW / "RESULT.json"),
        "original_job_readback": {key: job[key] for key in ("id", "status", "exit_code", "started_at", "finished_at")},
        "source_inputs": source_join, "actual_runner": file_desc(RAW / "ACTUAL_RUNNER.py"),
        "commands": commands, "binary_joins": binary_join,
        "focused_unit_build": {
            "source": UNIT_REF, "equivalent_clean_message_source": UNIT_CLEAN_REF,
            "tree_equivalence": True, "result": file_desc(BUILD / "RESULT.json"),
            "original_normalization_tests": 4, "original_snippet_tests": 2,
            "retained_commands": unit_commands, "closed_binaries": native_join,
            "custody_supplement": file_desc(BUILD / "CUSTODY-SUPPLEMENT.json"),
            "only_product_input_difference_before_pair": changed_since_unit,
            "normalization_snippet_and_library_sources_equal": True,
        },
        "new_dependencies_locked_and_local_archive_hashes_joined": dependency_join,
        "immutable_database": {"path": str(DB), "original_canonical_sha256": DB_SHA, "identity": before, "full_database_hash_repeated": False},
        "subset": {"path": str(subset_path), **desc(subset_path.read_bytes()), "copied_rows_and_schemas_joined_to_actual_source": sql_observations},
        "independent_raw_dictionary_decoder": {"script": file_desc(decoder_path), "class_sha256": sha(decoder_class.encode()), "library": file_desc(LIB), "actual_rows_decoded": 2},
        "source_text_witnesses": source_witnesses,
        "query_equivalence": {"queries": queries, "utf8_hex": [query.encode().hex() for query in queries], "python_unicode_database": unicodedata.unidata_version, "distinct_utf8_count": 3, "nfd_form_count": 1},
        "responses": response_rows, "original_index_metadata": metadata_rows,
        "original_pair_check_count": 6,
        "original_pair_checks": result["checks"],
        "source_assessment": [
            "The same original normalizer is used by the builder and consumer. The correction canonically decomposes Hebrew presentation-form code points before the existing mark removal/final-letter policy, while preserving compatibility ligatures and unrelated scripts.",
            "The mapped normalizer associates emitted normalized characters with each original UTF-8 start; the original snippet highlighter uses the same folding for query terms. The actual pair preserves both full source strings, including the presentation-form character.",
            "Both corrected builder and corrected C ABI consumer are exercised against a newly isolated two-row fixture made from unmodified original compressed database rows. No synthetic replacement text is used.",
            "The optional writer setting is limited in source to one or two workers, defaults to the prior constant, and the actual candidate builder logs two. No full-corpus speed or invalid-configuration runtime claim follows.",
        ],
        "custody_limits": [
            "The C consumer source is byte-identical to frozen and earlier accepted Git input at review time; the pair pre-build Rust input inventory does not separately capture that C source. Actual cc argv, tool version, consumer binary digest and raw C ABI frames are retained.",
            "The focused unit test binary digest in CUSTODY-SUPPLEMENT is explicitly a later observation; it is not presented as an original pre-execution hash.",
            "CASES.json looked for a different metadata filename and records index_metadata null. This review reads and hashes the actual retained zayit-index-metadata.json for both indexes.",
            "The pair executes schema version 2 and predates the distinct schema3 compatibility correction. It does not prove old-index rejection or current full index admission.",
        ],
        "remaining_gates": ["Separate schema3 compatibility guards and their original tests", "Corrected complete v42 producer and current distribution package", "Actual application admission, Apple consumers, search UI/source opening and physical devices"],
        "raw_local_file_inventory": raw_inventory,
        "qa_execution_scope": {"new_product_or_query_executions": 0, "new_builds": 0, "new_indexes": 0, "new_test_replays": 0, "new_independent_immutable_source_decodes": 2, "source_database_unchanged": True},
    }
    path = QA / "ZAYIT-REAL-SOURCE-UNICODE-INDEPENDENT-REVIEW.json"
    path.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": report["status"], "report": str(path), **desc(path.read_bytes()), "raw_files": len(raw_inventory), "decoded_original_rows": 2, "original_pair_checks": 6, "new_engine_executions": 0}, ensure_ascii=False))

if __name__ == "__main__":
    main()
