#!/usr/bin/env python3
"""Read actual original recovery evidence; never write a bridge result or app database."""
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import plistlib
import re
import sqlite3
import subprocess
import time
import uuid

BUNDLE = "com.davidpovarsky.chavrusatext"
PRODUCER = "com.itorah.hanlinminiapps"
SELECTOR = "MiniAppsAnnotationAcceptanceTests/testPendingTextStudioResultResumesAfterOriginalAnnotationFolderReturns"
LABEL = "11-reader"
NEGATIVE = "miniapps-recovery-actual-wrong-library-sqlite"
COMMIT = "miniapps-recovery-original-library-durable-commit"
REPEAT = "miniapps-recovery-repeated-foreground-one-receipt"
PHASES = ("miniapps-recovery-wrong-library-kept-real-result",
          "miniapps-recovery-original-library-same-process",
          "miniapps-recovery-repeated-foreground-unchanged")
PASS = "ACTUAL_RECOVERY_WIRE_SQLITE_AND_CASE_ATTACHMENTS_PASS"
METADATA = ".com.apple.mobile_container_manager.metadata.plist"
UUID_PATTERN = r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"


def require(value, message):
    if not value:
        raise RuntimeError(message)


def canonical_uuid(value):
    require(isinstance(value, str) and re.fullmatch(UUID_PATTERN, value), "Invalid actual UUID")
    return str(uuid.UUID(value)).upper()


def positive(value):
    return type(value) is int and value > 0


def regular(path, maximum=2 * 1024 * 1024):
    path = Path(path)
    require(path.is_absolute() and path.is_file() and not path.is_symlink()
            and path.resolve(strict=True) == path and 0 < path.stat().st_size <= maximum,
            "Missing, aliased or unbounded original evidence: " + str(path))
    return path


def directory(path):
    path = Path(path)
    require(path.is_absolute() and path.is_dir() and not path.is_symlink()
            and path.resolve(strict=True) == path, "Missing or aliased actual directory: " + str(path))
    return path


def digest(path):
    with Path(path).open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def read(path):
    return json.loads(regular(path).read_bytes())


def witness(path, root=None, maximum=2 * 1024 * 1024):
    path = regular(path, maximum)
    return {"path": path.relative_to(root).as_posix() if root else str(path),
            "bytes": path.stat().st_size, "sha256": digest(path)}


def write_once(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    require(path.parent.resolve(strict=True) == path.parent, "Evidence output directory is aliased")
    with path.open("x", encoding="utf-8") as output:
        output.write(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def source_container(path):
    path = directory(path)
    metadata = regular(path / METADATA)
    require(plistlib.loads(metadata.read_bytes()).get("MCMMetadataIdentifier") == BUNDLE,
            "Actual matrix container belongs to another app")
    directory(path / "Documents")
    return {"source_container": str(path), "source_container_metadata": witness(metadata)}


def observe_stage(container, shared_group, corpus_group, expected_corpus_sha, udid):
    """Called only with the original matrix/provider's simctl-observed directories."""
    observed = source_container(container)
    shared_group, corpus_group = directory(shared_group), directory(corpus_group)
    require(re.fullmatch(r"[a-f0-9]{64}", expected_corpus_sha), "Missing original miniTest10 source hash")
    candidates = []
    for database in corpus_group.rglob("seforim.db"):
        if any(part.startswith(".") for part in database.relative_to(corpus_group).parts):
            continue
        installation = database.parent / "seforim-installation.json"
        if not installation.is_file():
            continue
        profile = read(installation)
        if profile.get("profileID", profile.get("effectiveProfileID")) == "miniTest10":
            candidates.append((database, installation))
    require(len(candidates) == 1, "Exactly one installed original miniTest10 corpus is required")
    database, installation = candidates[0]
    regular(database, 1024 ** 3)
    require(database.is_relative_to(corpus_group) and digest(database) == expected_corpus_sha,
            "Actual original installed corpus differs from its admitted source")
    return {"schema": "original-miniapps-recovery-stage/1", "label": LABEL,
            "udid": canonical_uuid(udid), **observed, "shared_group": str(shared_group),
            "corpus_group": str(corpus_group), "corpus_database": witness(database, maximum=1024 ** 3),
            "corpus_installation": witness(installation), "expected_corpus_sha256": expected_corpus_sha,
            "observed_at": datetime.now(timezone.utc).isoformat(),
            "container_origin": "ORIGINAL_MATRIX_SIMCTL_SOURCE_DATA_CONTAINER", "app_data_written": False}


def named_attachment(name, prefix, suffix):
    return re.fullmatch(re.escape(prefix) + r"_[0-9]+_" + UUID_PATTERN + re.escape(suffix), name) is not None


def read_case_attachments(captures, udid):
    captures = directory(captures)
    manifest = read(captures / "manifest.json")
    require(isinstance(manifest, list), "Unknown actual XCTest export manifest")
    selected = [entry for entry in manifest if entry.get("testIdentifier", "").removesuffix("()") == SELECTOR]
    require(len(selected) == 1, "Exactly one actual selected recovery case is required")
    attachments = selected[0].get("attachments")
    require(isinstance(attachments, list) and len(attachments) <= 1000, "Unbounded recovery case attachments")
    values, screenshots, processes, retained = {}, {}, {}, {}
    for attachment in attachments:
        name = attachment.get("suggestedHumanReadableName", "")
        json_name = next((prefix for prefix in (NEGATIVE, COMMIT, REPEAT)
                          if named_attachment(name, prefix, ".json")), None)
        png_name = next((phase for phase in PHASES if named_attachment(name, phase, ".png")), None)
        marker_name = re.fullmatch(re.escape("actual-image-origin-process-" + BUNDLE + "-")
            + r"[0-9]+_[0-9]+_" + UUID_PATTERN + r"\.txt", name)
        if json_name is None and png_name is None and marker_name is None:
            continue
        filename = attachment.get("exportedFileName", "")
        suffix = ".json" if json_name else ".png" if png_name else ".txt"
        require(re.fullmatch(UUID_PATTERN + re.escape(suffix), filename)
                and canonical_uuid(attachment.get("deviceId")) == canonical_uuid(udid),
                "Unowned or unsafe original recovery attachment")
        path = regular(captures / filename, 20 * 1024 * 1024 if png_name else 2 * 1024 * 1024)
        if json_name:
            require(json_name not in values, "Duplicate actual recovery JSON proof")
            values[json_name] = read(path)
        elif png_name:
            require(png_name not in screenshots and path.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n",
                    "Missing/duplicate native recovery screenshot")
            screenshots[png_name] = filename
        else:
            marker = re.fullmatch(r"OTZARIA_MINIAPPS_IMAGE_PID bundle=" + re.escape(BUNDLE)
                + r" pid=([0-9]+) phase=(\S+)\s*", path.read_text())
            if marker is None or marker.group(2) not in PHASES:
                continue
            pid, phase = int(marker.group(1)), marker.group(2)
            require(positive(pid) and phase not in processes
                    and name.startswith("actual-image-origin-process-" + BUNDLE + "-" + str(pid) + "_"),
                    "Duplicate or mismatched original source-process proof")
            processes[phase] = pid
        require(filename not in retained, "One attachment was reused as another recovery proof")
        retained[filename] = {**witness(path), "original_attachment": attachment}
    require(set(values) == {NEGATIVE, COMMIT, REPEAT} and set(screenshots) == set(PHASES)
            and set(processes) == set(PHASES), "Required actual recovery attachments are incomplete")
    return {"values": values, "screenshots": screenshots, "processes": processes,
            "retained": retained, "export_manifest": witness(captures / "manifest.json")}


def original_database_paths(stage, document, negative):
    base = Path(stage["source_container"]) / "Documents"
    original = Path(document["profile"])
    require(original.is_absolute() and original.parent.parent == base and original.name == "Annotations.sqlite"
            and re.fullmatch(r"MiniApps-Recovery-" + UUID_PATTERN + "-A", original.parent.name),
            "Recovery receipt is outside the actual source app's isolated A folder")
    foreign = base / (original.parent.name[:-1] + "B") / "Annotations.sqlite"
    require(negative.get("originalDatabase") == str(original)
            and negative.get("foreignDatabase") == str(foreign),
            "Wrong-library proof is not the original A/B migration pair")
    return original, foreign


def validate_wire_and_case(stage, record, observed, attachments):
    """Cross-check the actual bridge, read-only SQL observation and original case attachments."""
    request, result = record["request"], record["result"]
    source = request["source"]
    request_id = request["id"]
    canonical_uuid(request_id)
    require(request.get("appID") == "nativeapp.textstudio" and request.get("operation") == "insert"
            and source.get("appID") == BUNDLE and source.get("kind") == "annotation"
            and record.get("acknowledged") is True and result.get("requestID") == request_id
            and result.get("status") == "success" and result.get("operation") == "insert",
            "Actual recovery record is not the original acknowledged TextStudio note result")
    document = json.loads(source["metadata"]["otzaria.annotation.v1"])
    require(positive(document.get("annotationID")) and document.get("isReaderSelection") is False
            and source.get("documentID") == document.get("annotationUUID"),
            "Actual recovery request changed its original annotation owner")
    original = source.get("documentText")
    require(isinstance(original, str) and original.startswith("Original recovery note שלום ")
            and original == document.get("draftNote"), "Actual original recovery draft is missing")
    items = result.get("items")
    require(isinstance(items, list) and len(items) == 1 and isinstance(items[0].get("text"), str)
            and items[0]["text"].startswith("Recovered MiniApps שלום ")
            and not items[0].get("attachmentID"), "Actual recovery result is not its original returned text")
    returned = items[0]["text"]
    encoded = original.encode("utf-16-le")
    selection = source.get("selection") or {"location": len(encoded) // 2, "length": 0}
    offset = selection.get("location")
    require(type(offset) is int and 0 <= offset <= len(encoded) // 2
            and type(selection.get("length")) is int and selection["length"] == 0,
            "Original recovery insertion point is invalid")
    expected_note = (encoded[:offset * 2] + returned.encode("utf-16-le") + encoded[offset * 2:]).decode("utf-16-le")
    negative, committed, repeated = (attachments["values"][name] for name in (NEGATIVE, COMMIT, REPEAT))
    database, foreign = original_database_paths(stage, document, negative)
    require(negative.get("requestID") == request_id and type(negative.get("foreignReceiptCount")) is int
            and negative["foreignReceiptCount"] == 0 and negative.get("foreignAnnotationUnchanged") is True
            and negative.get("acknowledged") is False and positive(negative.get("sourcePID"))
            and set(attachments["processes"].values()) == {negative["sourcePID"]},
            "Actual wrong-library suppression/same-process proof is incomplete")
    rows = observed.get("rows")
    require(observed.get("database") == str(database) and observed.get("request_id") == request_id
            and observed.get("query_mode") == "SQLITE_READ_ONLY_TRANSACTION" and observed.get("request_count") == 1
            and isinstance(rows, list) and len(rows) == 1 and len(rows[0]) == 10,
            "Original read-only SQLite receipt observation is incomplete")
    row = rows[0]
    anchors = [document[key] for key in ("bookID", "contentID", "rangeLocation", "rangeLength", "context")]
    require(row[0] == document["annotationID"] and row[1] == row[2] == document["annotationUUID"]
            and row[3] == expected_note and json.loads(row[4]) == result and row[5:] == anchors,
            "Actual original SQLite receipt/content/source anchors differ from the returned result")
    expected_receipt = {"requestID": request_id, "annotationID": row[0], "annotationUUID": row[1],
        "note": row[3], "receiptCount": 1, "savedResultJSON": row[4],
        **dict(zip(("bookID", "contentID", "rangeLocation", "rangeLength", "context"), row[5:]))}
    require(committed == repeated == expected_receipt, "Actual repeated foreground changed the one durable receipt")
    return {"request_id": request_id, "annotation_id": row[0], "annotation_uuid": row[1],
            "source_pid": negative["sourcePID"], "original_database": str(database), "foreign_database": str(foreign),
            "durable_receipt_count": 1, "expected_note_sha256": hashlib.sha256(expected_note.encode()).hexdigest(),
            "foreign_receipt_count_observed_by_actual_case": 0, "same_process_across_recovery": True}


def observe_sqlite(database, request_id):
    database = regular(database, 1024 ** 3)
    connection = sqlite3.connect(database.as_uri() + "?mode=ro", uri=True, timeout=10)
    try:
        connection.execute("PRAGMA query_only = ON")
        connection.execute("BEGIN")
        count = connection.execute("SELECT COUNT(*) FROM miniapps_result_receipts WHERE request_id=?", (request_id,)).fetchone()[0]
        rows = connection.execute(
            "SELECT r.annotation_id,r.annotation_uuid,a.ckRecordId,a.note,r.result_json,"
            "a.bkId,a.contentId,a.startIndex,a.length,a.context "
            "FROM miniapps_result_receipts r JOIN annotations a ON a.id=r.annotation_id "
            "WHERE r.request_id=?", (request_id,)).fetchall()
        return {"database": str(database), "request_id": request_id, "request_count": count,
                "rows": [list(row) for row in rows], "query_mode": "SQLITE_READ_ONLY_TRANSACTION",
                "observed_at": datetime.now(timezone.utc).isoformat()}
    finally:
        connection.close()


def xcresult_inventory(result):
    result = directory(result)
    files, total = {}, 0
    for path in sorted(result.rglob("*")):
        require(not path.is_symlink() and path.resolve(strict=True) == path, "Actual xcresult contains an alias")
        if path.is_dir():
            continue
        require(path.is_file(), "Unexpected xcresult file type")
        size = path.stat().st_size
        total += size
        require(len(files) < 50000 and total <= 2 * 1024 ** 3, "Unbounded one-case xcresult")
        files[path.relative_to(result).as_posix()] = {"bytes": size, "sha256": digest(path)}
    require(files, "Actual recovery xcresult is empty")
    return {"files": files, "bytes": total}


def capture(root, out, stage, before_request_ids, current_container):
    root, out = directory(root), directory(out)
    report = {"status": "INCOMPLETE", "selector": SELECTOR, "label": LABEL,
              "fixture_producer": False, "synthetic_results_written": False,
              "app_database_writes": 0, "original_three_case_acceptance": False}
    try:
        require(source_container(current_container) == {key: stage[key] for key in
                ("source_container", "source_container_metadata")}, "Actual source container changed during recovery")
        stage_path = out / "recovery-stage.json"
        require(read(stage_path) == stage, "Original provider stage receipt changed")
        result = root / "build/artifacts/result-11-reader.xcresult"
        directory(result)
        captures = root / "build/artifacts/visual-miniapps-recovery"
        require(not captures.exists() and not captures.is_symlink(), "Retain the previous recovery export")
        command = ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result), "--output-path", str(captures)]
        started = time.monotonic()
        export = {"command": command, "exit_code": None, "result_bundle": result.relative_to(root).as_posix()}
        try:
            with (out / "recovery-attachment-export.stdout.log").open("x") as stdout, \
                 (out / "recovery-attachment-export.stderr.log").open("x") as stderr:
                completed = subprocess.run(command, cwd=root, stdout=stdout, stderr=stderr, timeout=180)
            export["exit_code"] = completed.returncode
        except Exception as error:
            export["error"] = type(error).__name__ + ": " + str(error)
            raise
        finally:
            export["elapsed_seconds"] = time.monotonic() - started
            export["logs"] = {stream: {"path": (out / ("recovery-attachment-export." + stream + ".log")).relative_to(root).as_posix(),
                "bytes": (out / ("recovery-attachment-export." + stream + ".log")).stat().st_size,
                "sha256": digest(out / ("recovery-attachment-export." + stream + ".log"))}
                for stream in ("stdout", "stderr")}
            write_once(out / "recovery-attachment-export.json", export)
        require(export["exit_code"] == 0, "Original xcresult attachment export failed")
        attachments = read_case_attachments(captures, stage["udid"])
        requests = directory(Path(stage["shared_group"]) / "MiniAppsBridge/v1/requests")
        names = {path.name for path in requests.glob("*.json")}
        require(isinstance(before_request_ids, set) and before_request_ids <= names
                and len(names - before_request_ids) == 1, "Recovery did not retain exactly one new actual bridge request")
        name = next(iter(names - before_request_ids))
        require(re.fullmatch(UUID_PATTERN + r"\.json", name), "Unsafe actual bridge record filename")
        record_path = regular(requests / name)
        raw = record_path.read_bytes()
        record = json.loads(raw)
        require(canonical_uuid(name[:-5]) == canonical_uuid(record["request"]["id"]), "Actual record filename/identity differs")
        document = json.loads(record["request"]["source"]["metadata"]["otzaria.annotation.v1"])
        database, foreign = original_database_paths(stage, document, attachments["values"][NEGATIVE])
        directory(database.parent); directory(foreign.parent)
        require(not foreign.exists() and not foreign.is_symlink(), "Original migration did not move the same database back to A")
        observed = observe_sqlite(database, record["request"]["id"])
        checks = validate_wire_and_case(stage, record, observed, attachments)
        require(record_path.read_bytes() == raw, "Actual bridge record changed during evidence capture")
        corpus = regular(stage["corpus_database"]["path"], 1024 ** 3)
        require(digest(corpus) == stage["corpus_database"]["sha256"] == stage["expected_corpus_sha256"]
                and witness(stage["corpus_installation"]["path"]) == stage["corpus_installation"],
                "Original corpus or installation changed during recovery")
        with (out / "recovery-wire-record.json").open("xb") as stream:
            stream.write(raw)
        write_once(out / "recovery-sqlite-observation.json", observed)
        write_once(out / "recovery-xcresult-inventory.json", xcresult_inventory(result))
        evidence = {name: witness(out / name, root) for name in (
            "recovery-stage.json", "recovery-wire-record.json", "recovery-sqlite-observation.json",
            "recovery-xcresult-inventory.json", "recovery-attachment-export.json",
            "source-before.json", "native-products-manifest.json", "current-source-product-intake.json")}
        report.update(status=PASS, stage=stage, checks=checks, evidence=evidence, attachments=attachments,
            actual_result_bundle=result.relative_to(root).as_posix(),
            actual_record_path=str(record_path), request_names_before=sorted(before_request_ids), request_names_after=sorted(names),
            actual_foreign_database_absent_after_migration=True, corpus_after_sha256=digest(corpus))
    except Exception as error:
        report["error"] = type(error).__name__ + ": " + str(error)
    finally:
        write_once(out / "recovery-wire-evidence.json", report)
    return report


def validate_collection(root, out, wire, devices, origins, contract):
    """Called after the original zero-skip matrix, owned cleanup and two-app image audits."""
    root, out = directory(root), directory(out)
    require(wire.get("status") == PASS and wire.get("selector") == SELECTOR and wire.get("label") == LABEL
            and wire.get("fixture_producer") is False and wire.get("synthetic_results_written") is False
            and wire.get("app_database_writes") == 0 and wire.get("original_three_case_acceptance") is False,
            "Recovery evidence cannot replace the original MiniApps cohort")
    require(contract.get("execution_case_ids") == [SELECTOR] and contract.get("required_nonzero_cases") == 1
            and contract.get("execution_groups") == [{"label": LABEL, "size": "11", "hid_comparison": False, "case_ids": [SELECTOR]}]
            and contract.get("recovery_only") is True and contract.get("original_miniapps_three_case_acceptance") is False,
            "Recovery collector requires its exact separate one-case iPad contract")
    require(len(devices) == 1 and devices[0].get("label") == LABEL
            and devices[0].get("status") == "EXECUTED_PASS" and devices[0].get("ownedSimulatorCleanup") == "PASS"
            and devices[0].get("requiredSuites") == [SELECTOR] and not devices[0].get("missingOrFailedSuites")
            and type(devices[0].get("executedXCTestCount")) is int and devices[0]["executedXCTestCount"] == 1
            and devices[0].get("xcodebuildExitCode") == 0,
            "Recovery needs one actually executed original XCTest with successful owned cleanup")
    expected_evidence = {"recovery-stage.json", "recovery-wire-record.json", "recovery-sqlite-observation.json",
        "recovery-xcresult-inventory.json", "recovery-attachment-export.json", "source-before.json",
        "native-products-manifest.json", "current-source-product-intake.json"}
    require(set(wire.get("evidence", {})) == expected_evidence, "Recovery custody inventory is incomplete")
    for name in expected_evidence:
        require(witness(out / name, root) == wire["evidence"][name], "Actual recovery evidence changed: " + name)
    stage = read(out / "recovery-stage.json")
    require(stage == wire.get("stage") and stage.get("schema") == "original-miniapps-recovery-stage/1"
            and canonical_uuid(devices[0].get("udid")) == stage.get("udid")
            and wire.get("corpus_after_sha256") == stage.get("expected_corpus_sha256") == stage["corpus_database"]["sha256"]
            and wire.get("actual_foreign_database_absent_after_migration") is True,
            "Actual recovery container/runtime/corpus custody differs")
    captures = root / "build/artifacts/visual-miniapps-recovery"
    attachments = read_case_attachments(captures, stage["udid"])
    require(attachments == wire.get("attachments"), "Actual selected-case attachments changed")
    checks = validate_wire_and_case(stage, read(out / "recovery-wire-record.json"),
                                   read(out / "recovery-sqlite-observation.json"), attachments)
    require(checks == wire.get("checks"), "Recovery evidence predicates differ")
    before, after = wire.get("request_names_before"), wire.get("request_names_after")
    require(isinstance(before, list) and isinstance(after, list) and len(set(before)) == len(before)
            and len(set(after)) == len(after) and set(before) <= set(after) and len(set(after) - set(before)) == 1
            and canonical_uuid(next(iter(set(after) - set(before)))[:-5]) == canonical_uuid(checks["request_id"]),
            "Actual request inventory changed or contains replayed/extra requests")
    result = root / "build/artifacts/result-11-reader.xcresult"
    require(wire.get("actual_result_bundle") == result.relative_to(root).as_posix()
            and xcresult_inventory(result) == read(out / "recovery-xcresult-inventory.json"),
            "Original selected-case xcresult changed after export")
    export = read(out / "recovery-attachment-export.json")
    require(export.get("exit_code") == 0 and export.get("command") == [
        "xcrun", "xcresulttool", "export", "attachments", "--path", str(result), "--output-path", str(captures)],
        "Recovery attachments were not exported from the original selected-case xcresult")
    for stream in ("stdout", "stderr"):
        path = out / ("recovery-attachment-export." + stream + ".log")
        require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path
                and export.get("logs", {}).get(stream) == {"path": path.relative_to(root).as_posix(),
                    "bytes": path.stat().st_size, "sha256": digest(path)},
                "Original recovery export process log changed")
    require(len(origins) == 1 and origins[0].get("label") == LABEL and origins[0].get("status") == "PASS"
            and len(origins[0].get("reports", [])) == 2
            and {row.get("bundle_id") for row in origins[0]["reports"]} == {BUNDLE, PRODUCER}
            and all(row.get("status") == "PASS" for row in origins[0]["reports"]),
            "Both original application image-origin audits are required")
    consumer = next(row for row in origins[0]["reports"] if row["bundle_id"] == BUNDLE)
    require(checks["source_pid"] in consumer.get("complete_observed_ui_pids", [])
            and checks["source_pid"] in consumer.get("referenced_ui_pids", [])
            and not consumer.get("missing_referenced_ui_pids"),
            "Recovery same-process markers lack original observed application image coverage")
    return {"status": "SEPARATE_ORIGINAL_RECOVERY_CASE_AND_RECEIPTS_PASS", "selector": SELECTOR,
            "native_cases_executed": 1, **checks, "original_miniapps_three_case_acceptance": False,
            "full_native116_acceptance": False, "full_release_acceptance": False,
            "physical_device_acceptance": False, "recovery_wire_evidence_sha256": digest(out / "recovery-wire-evidence.json")}
