#!/usr/bin/env python3
"""Ordinary saved-note UI acceptance using the original matrix and real SQLite."""
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import sqlite3
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build/production-annotation-native-evidence"
ARTIFACTS = ROOT / "build/artifacts"
SELECTION = OUT / "selection.json"
SELECTOR = "ProductionAnnotationEditorAcceptanceTests/testOrdinaryEditorSavesSameAnnotationDiscardsDraftAndRecoversAfterTermination"
BACKFILL_SELECTOR = "ProductionAnnotationEditorAcceptanceTests/testOrdinaryPreparationConvertsSavedNoteOnceAndReopensNativeBodyAfterColdLaunch"
ORIGINAL_SELECTORS = [SELECTOR, BACKFILL_SELECTOR]
FULLSCREEN_SELECTOR = "ProductionAnnotationEditorAcceptanceTests/testOriginalNotebookFullScreenHidesResumesAndRejectsChangedOwner"
SELECTORS = ORIGINAL_SELECTORS + [FULLSCREEN_SELECTOR]
GROUPS = [{"label": "11-reader", "size": "11", "hid_comparison": False, "case_ids": SELECTORS}]
BUNDLE = "com.davidpovarsky.chavrusatext"
PREFIX = "NORMAL_ANNOTATION_STORAGE "
STAGES_BY_SELECTOR = {
    SELECTOR: ["saved-plain-row", "native-clear-kept-same-uuid", "native-body-saved-same-uuid",
               "discard-preserved-canonical-bytes", "cold-open-preserved-same-rich-body"],
    BACKFILL_SELECTOR: ["backfill-saved-plain-row", "backfill-confirmation-cancelled",
                        "backfill-native-body-saved", "backfill-repeat-kept-same-version",
                        "backfill-cold-native-render-kept-body"],
}
STAGES = [stage for stages in STAGES_BY_SELECTOR.values() for stage in stages]
FIELDS = {"stage", "annotation_id", "annotation_uuid", "revision", "payload_sha256", "native_body_bytes",
          "native_body_sha256", "source_sha256", "mutation_id", "sqlite_open_mode", "qualification_mode"}
FULLSCREEN_PREFIX = "FULLSCREEN_OWNER_STORAGE "
FULLSCREEN_FIELDS = FIELDS | {"preview_sha256"}
FULLSCREEN_STAGES_BY_ROUTE = {
    "clean": ["fullscreen-clean-saved-plain", "fullscreen-clean-same-owner-resumed", "fullscreen-clean-discarded"],
    "dirty": ["fullscreen-dirty-saved-plain", "fullscreen-dirty-native-handoff",
              "fullscreen-dirty-same-owner-resumed", "fullscreen-dirty-owner-changed",
              "fullscreen-dirty-aba-refused", "fullscreen-dirty-discarded"],
}
FULLSCREEN_STAGES = [stage for stages in FULLSCREEN_STAGES_BY_ROUTE.values() for stage in stages]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def source_context():
    # This only reuses the existing exact source/SDK admission checks. It does
    # not invoke the qualification factory, callback, account or test selector.
    context = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-original-editor-native.py"))[
        "source_context"](require_current_build=True)
    for key in os.environ:
        require(not (key.endswith("OTZARIA_ORIGINAL_EDITOR_QUALIFICATION")
                     or key.endswith("OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME")),
                "The ordinary UI route cannot inherit a qualification mode")
    return context


def qualified_build_context():
    path = ROOT / "build/hq-stage2/result.json"
    raw = path.read_bytes()
    build = json.loads(raw)
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
            and build.get("checkout_sha") == os.environ["EXPECTED_CHECKOUT_SHA"],
            "An actual same-checkout app and UI runner build is required")
    routes = build.get("original_editor_routes")
    require(isinstance(routes, dict), "The ordinary editor requires qualified SDK routes")
    app = ROOT / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    result = runpy.run_path(str(ROOT / "Scripts/CI/original_editor_sdk_routes.py"))["verify"](
        ROOT, routes["path"], "Debug", "iphonesimulator", app, route_sha256=routes["sha256"], after_ui=True)
    images = runpy.run_path(str(ROOT / "Scripts/CI/mac-prepared-inputs.py"))["code_images"](ROOT)
    sha = hashlib.sha256(raw).hexdigest()
    require(digest(path) == sha, "Original build receipt changed during admission")
    return {"build_receipt_sha256": sha, "qualified_sdk_route": result, "complete_native_images": images}


def prepare():
    require(not (OUT / "source-before.json").exists()
            and not (ARTIFACTS / "faithful-ipad-matrix.json").exists(),
            "Retain the prior attempt before preparing a new ordinary UI journey")
    context = source_context()
    contract = json.loads((ROOT / "docs/hq-integration/runtime27/R27_CASES.json").read_text())
    existing = {row["case_id"] for row in contract["cases"] + contract.get("supplemental_cases", [])}
    require(not existing.intersection(SELECTORS), "Dedicated ordinary cases must not change Native116/Release114")
    for selector, oracle in [
        (SELECTOR, "Ordinary UI, original native blocks, same saved UUID/revision and opaque SQLite body, clear/discard and actual cold process recovery"),
        (BACKFILL_SELECTOR, "Actual UI-created saved plain note, original Settings preparation and explicit confirmation/cancel, native conversion, idempotent scan and cold original body rendering"),
        (FULLSCREEN_SELECTOR, "Actual original Notebook clean and dirty-saved full-screen callbacks, same private draft after hide/resume, real native profile switch and ABA refusal, explicit discard, unchanged original plain rows and no rich version"),
    ]:
        contract.setdefault("supplemental_cases", []).append({
            "case_id": selector, "device": "ipad11", "status": "NOT_RUN", "oracle": oracle})
    source = context["application_source_sha"]
    contract.update(source_test_commit=source, app_source=source, application_source_sha=source,
                    execution_case_ids=SELECTORS, execution_groups=GROUPS, required_nonzero_cases=len(SELECTORS),
                    native_cases_executed=0, expected_per_device={"ipad11": len(SELECTORS), "ipad13": 0, "iphone": 0},
                    diagnostic_only=True, hid_comparison=False,
                    scope="Separate ordinary local editor, explicit native Backfill and original full-screen owner acceptance; no qualification mode, cross-app sync or physical-device credit")
    runpy.run_path(str(ROOT / "Scripts/CI/runtime27.py"))["execution_groups"](contract)
    declarations = runpy.run_path(str(ROOT / "Scripts/CI/verify-faithful-xctest.py"))["validate_selections"](
        SELECTORS, ROOT / "Maktabah-iOSUITests")
    require(declarations["status"] == "DECLARATIONS_MATCH", "Ordinary XCTest declaration is missing")
    write(OUT / "declarations.json", declarations)
    write(SELECTION, contract)
    write(OUT / "source-before.json", context)
    write(OUT / "qualified-build-before.json", qualified_build_context())


def owned_container(udid):
    require(str(uuid.UUID(udid)).upper() == udid, "Invalid original owned Simulator identity")
    raw = subprocess.check_output(["xcrun", "simctl", "get_app_container", udid, BUNDLE, "data"],
                                  text=True, timeout=45).strip()
    path = Path(raw)
    expected = Path.home() / "Library/Developer/CoreSimulator/Devices" / udid / "data/Containers/Data/Application"
    require(path.is_absolute() and path.is_dir() and path.resolve(strict=True) == path
            and path.parent == expected.resolve(strict=True), "The data container is not owned by this Simulator")
    return path


def original_debug_database(container):
    preferences = container / "Library/Preferences" / (BUNDLE + ".plist")
    require(not preferences.is_symlink(), "Aliased original app preferences")
    values = plistlib.loads(preferences.read_bytes()) if preferences.exists() else {}
    # AppConfig.folder(for:) uses this default only without a stored bookmark.
    # A selected external/iCloud folder must never be silently replaced here.
    require("annotations_FolderPath" not in values, "The original annotation folder has a bookmark")
    require(values.get("use_icloud_for_annotations", False) is False,
            "The owned fresh case must use the original local annotation folder")
    path = container / "Library/Application Support/Maktabah-Debug/Annotations.sqlite"
    require(path.resolve() == path, "Aliased original annotation database path")
    return path


def verify_full_screen_owner_observations(connection, observations):
    """Observe only: the actual native test creates both notes through its UI.

    This verifier never changes SQLite, the workspace, provider or saved body.
    It is additional to the unchanged original two rich-body journey checks.
    """
    require(type(observations) is list and len(observations) == len(FULLSCREEN_STAGES)
            and all(type(row) is dict and set(row) == FULLSCREEN_FIELDS for row in observations),
            "Incomplete original full-screen owner observation schema")
    require([row["stage"] for row in observations] == FULLSCREEN_STAGES,
            "Full-screen owner stages are missing, repeated or reordered")
    schema = connection.execute("""
        SELECT name FROM sqlite_master WHERE type = 'table'
        AND name IN ('otzaria_annotation_exchange_heads', 'otzaria_annotation_exchange_versions')
        """).fetchall()
    require({row[0] for row in schema} in (set(), {
        "otzaria_annotation_exchange_heads", "otzaria_annotation_exchange_versions"}),
        "A partial original exchange schema cannot prove a plain-row journey")
    verified = []
    for route, stages in FULLSCREEN_STAGES_BY_ROUTE.items():
        journey = [row for row in observations if row["stage"] in stages]
        before = journey[0]
        require(type(before["annotation_id"]) is int and before["annotation_id"] > 0
                and type(before["annotation_uuid"]) is str
                and str(uuid.UUID(before["annotation_uuid"])).upper() == before["annotation_uuid"]
                and type(before["revision"]) is int and before["revision"] == 0
                and type(before["native_body_bytes"]) is int and before["native_body_bytes"] == 0
                and type(before["preview_sha256"]) is str
                and re.fullmatch(r"[a-f0-9]{64}", before["preview_sha256"])
                and before["qualification_mode"] is False
                and before["sqlite_open_mode"] == "read-only"
                and all(before[key] == "" for key in ["payload_sha256", "native_body_sha256",
                                                     "source_sha256", "mutation_id"]),
                "Full-screen journey did not begin with an actual saved plain row")
        comparable = lambda row: {key: value for key, value in row.items() if key != "stage"}
        require(all(comparable(row) == comparable(before)
                    and all(type(row[key]) is type(before[key]) for key in FULLSCREEN_FIELDS)
                    for row in journey),
                "Full-screen hide, handoff, owner change or discard changed saved storage")
        rows = connection.execute("SELECT id, ckRecordId, COALESCE(note, '') FROM annotations WHERE id = ?",
                                  (before["annotation_id"],)).fetchall()
        require(len(rows) == 1, "Exactly one original full-screen plain row must remain")
        identity, record_id, preview = rows[0]
        require(identity == before["annotation_id"] and type(record_id) is str
                and str(uuid.UUID(record_id)).upper() == before["annotation_uuid"]
                and type(preview) is str
                and hashlib.sha256(preview.encode("utf-8")).hexdigest() == before["preview_sha256"],
                "Original full-screen row identity or plain text changed")
        if schema:
            for table in ["otzaria_annotation_exchange_heads", "otzaria_annotation_exchange_versions"]:
                require(connection.execute(
                    "SELECT count(*) FROM " + table + " WHERE namespace = ? AND lower(annotation_uuid) = lower(?)",
                    ("otzaria.local.annotation", record_id)).fetchone() == (0,),
                    "A no-save full-screen journey unexpectedly created an original rich version")
        verified.append({"route": route, "annotation_id": identity,
                         "annotation_uuid": before["annotation_uuid"], "revision": 0,
                         "preview_sha256": before["preview_sha256"], "rich_versions": 0})
    require(len({row["annotation_id"] for row in verified}) == 2
            and len({row["annotation_uuid"] for row in verified}) == 2,
            "The two native full-screen callbacks must use distinct UI-created saved notes")
    return verified


class OrdinaryEvidence:
    def __init__(self):
        self.udid = None
        self.database = None
        self.captured = False
        self.state = {"status": "NOT_REACHED", "qualification_mode": False, "body_injected": False,
                      "sqlite_writes": 0, "account_repository_collected": False, "observations": [],
                      "full_screen_owner_observations": []}

    def persist(self):
        write(OUT / "ordinary-storage-observations.json", self.state)

    def validate_selection(self, baseline, release_manifest, selection):
        require(not baseline and release_manifest is None and selection == SELECTORS,
                "The callback belongs only to the dedicated ordinary case")

    def stage(self, udid, container, label, selection):
        require(self.udid is None and label == "11-reader" and selection == SELECTORS,
                "Unexpected original matrix scope")
        actual = owned_container(udid)
        require(actual == Path(container).resolve(strict=True), "The original matrix container differs")
        self.udid, self.database = udid, original_debug_database(actual)
        self.state.update(status="ORIGINAL_LOCAL_FOLDER_OBSERVED", udid=udid,
                          database_path=str(self.database), annotation_bookmark_absent=True,
                          use_icloud_for_annotations=False)
        self.persist()
        # Only XCTest receives the read-only observation path. The application
        # does not receive a path override, qualification flag or native body.
        return {"TEST_RUNNER_OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE": str(self.database)}

    def redact_evidence(self, line):
        if FULLSCREEN_PREFIX in line:
            require(line.count(FULLSCREEN_PREFIX) == 1 and PREFIX not in line,
                    "Ambiguous original full-screen storage observation")
            payload = line.split(FULLSCREEN_PREFIX, 1)[1].strip()
            require(len(payload.encode()) <= 8192, "Oversized original full-screen observation")
            value = json.loads(payload)
            require(type(value) is dict and set(value) == FULLSCREEN_FIELDS
                    and value.get("stage") in FULLSCREEN_STAGES
                    and value.get("qualification_mode") is False
                    and value.get("sqlite_open_mode") == "read-only",
                    "Unexpected original full-screen observation schema")
            observed = self.state["full_screen_owner_observations"]
            require(len(observed) < len(FULLSCREEN_STAGES)
                    and value["stage"] not in {row["stage"] for row in observed},
                    "Unexpected duplicate original full-screen observation")
            observed.append(value)
            self.persist()
        if PREFIX in line:
            require(line.count(PREFIX) == 1, "Ambiguous ordinary storage observation")
            payload = line.split(PREFIX, 1)[1].strip()
            require(len(payload.encode()) <= 8192, "Oversized ordinary storage observation")
            value = json.loads(payload)
            require(type(value) is dict and set(value) == FIELDS
                    and value.get("stage") in STAGES
                    and value.get("qualification_mode") is False
                    and value.get("sqlite_open_mode") == "read-only", "Unexpected ordinary observation schema")
            require(len(self.state["observations"]) < len(STAGES)
                    and value["stage"] not in {row["stage"] for row in self.state["observations"]},
                    "Unexpected duplicate storage observation")
            self.state["observations"].append(value)
            self.persist()
        return line

    def capture(self, udid, label):
        require(udid == self.udid and label == "11-reader", "Wrong owned ordinary evidence request")
        if self.captured:
            return
        self.captured = True
        try:
            database = original_debug_database(owned_container(udid))
            require(database.is_file(), "Original annotation database is absent")
            self.state.update(observed_database_path=str(database),
                              container_relocated=database != self.database)
            observations = self.state["observations"]
            if len(observations) != len(STAGES) or {row["stage"] for row in observations} != set(STAGES):
                self.state["status"] = "INCOMPLETE_TEST_OBSERVATIONS"
                return
            verified = []
            with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True, timeout=5)) as connection:
                require(connection.execute("PRAGMA quick_check").fetchall() == [("ok",)],
                        "Original annotation database failed its actual SQLite check")
                for selector, stages in STAGES_BY_SELECTOR.items():
                    journey = [row for row in observations if row["stage"] in stages]
                    require([row["stage"] for row in journey] == stages,
                            "An ordinary journey has missing, repeated or reordered observations")
                    before, intermediate, saved, retained, cold = journey
                    require(type(before["annotation_id"]) is int and before["annotation_id"] > 0
                            and all(row["annotation_id"] == before["annotation_id"]
                                    and row["annotation_uuid"] == before["annotation_uuid"] for row in journey),
                            "An ordinary journey changed its original row or UUID")
                    require(before["native_body_bytes"] == 0 and before["payload_sha256"] == ""
                            and saved["revision"] == before["revision"] + 1
                            and saved["native_body_bytes"] > 16,
                            "An ordinary journey did not commit one complete native body")
                    comparable = lambda row: {key: value for key, value in row.items() if key != "stage"}
                    if selector == SELECTOR:
                        # The actual existing UI test clears plain input, saves
                        # that empty note, then restores it before native editing.
                        # No rich ledger revision may be fabricated by clearing.
                        require(intermediate["revision"] == before["revision"]
                                and intermediate["native_body_bytes"] == 0
                                and intermediate["payload_sha256"] == ""
                                and intermediate["mutation_id"] == ""
                                and intermediate["source_sha256"] == "",
                                "Clearing ordinary plain text unexpectedly created a rich version")
                    else:
                        require(comparable(intermediate) == comparable(before),
                                "Cancelling the actual conversion confirmation changed saved storage")
                    require(all(comparable(row) == comparable(saved) for row in (retained, cold)),
                            "Discard, repeat conversion or cold reopen changed canonical storage")
                    rows = connection.execute("""
                        SELECT a.id, a.ckRecordId, h.revision, v.payload_digest, v.payload_base64, v.mutation_id, v.source_digest
                        FROM annotations a JOIN otzaria_annotation_exchange_heads h
                          ON h.namespace = 'otzaria.local.annotation' AND lower(h.annotation_uuid) = lower(a.ckRecordId)
                        JOIN otzaria_annotation_exchange_versions v
                          ON v.namespace = h.namespace AND v.annotation_uuid = h.annotation_uuid AND v.revision = h.revision
                        WHERE a.id = ?
                        """, (saved["annotation_id"],)).fetchall()
                    require(len(rows) == 1, "Exactly one real saved canonical version is required per journey")
                    identity, record_id, revision, sha, encoded, mutation, source = rows[0]
                    import base64
                    raw = base64.b64decode(encoded, validate=True)
                    require(base64.b64encode(raw).decode("ascii") == encoded
                            and hashlib.sha256(raw).hexdigest() == sha == saved["payload_sha256"],
                            "Current canonical envelope differs from the actual saved observation")
                    envelope = json.loads(raw)
                    rich = envelope["richBody"]
                    body = base64.b64decode(rich["bytesBase64"], validate=True)
                    require(envelope.get("namespace") == "otzaria.local.annotation"
                            and envelope.get("schemaVersion") == 1
                            and envelope.get("deletionState") == "active"
                            and str(uuid.UUID(envelope["annotationUUID"])).upper() == saved["annotation_uuid"]
                            and rich["format"] == "anytype.native-protobuf-archive" and rich["formatVersion"] == 1
                            and base64.b64encode(body).decode("ascii") == rich["bytesBase64"]
                            and len(body) == saved["native_body_bytes"]
                            and hashlib.sha256(body).hexdigest() == saved["native_body_sha256"]
                            and str(uuid.UUID(record_id)).upper() == saved["annotation_uuid"]
                            and revision == saved["revision"] and mutation == saved["mutation_id"]
                            and source == saved["source_sha256"],
                            "Original read-only SQLite body verification differs")
                    verified.append({"case_id": selector, "annotation_id": identity,
                                     "annotation_uuid": saved["annotation_uuid"], "revision": revision,
                                     "payload_sha256": sha, "native_body_sha256": hashlib.sha256(body).hexdigest()})
                full_screen = verify_full_screen_owner_observations(
                    connection, self.state["full_screen_owner_observations"])
            require(len({row["annotation_id"] for row in verified}) == len(ORIGINAL_SELECTORS)
                    and len({row["annotation_uuid"] for row in verified}) == len(ORIGINAL_SELECTORS),
                    "The two actual UI-created saved notes must remain distinct")
            require(len({row["annotation_id"] for row in verified + full_screen}) == 4
                    and len({row["annotation_uuid"] for row in verified + full_screen}) == 4,
                    "Original rich and full-screen plain journeys cannot reuse another saved note")
            self.state.update(status="ACTUAL_CANONICAL_SQLITE_OBSERVED", quick_check="ok",
                              final_annotations=verified,
                              full_screen_owner_annotations=full_screen,
                              full_screen_owner_case_id=FULLSCREEN_SELECTOR,
                              final_annotation_id=verified[0]["annotation_id"],
                              final_payload_sha256=verified[0]["payload_sha256"],
                              final_native_body_sha256=verified[0]["native_body_sha256"],
                              original_sdk_account_material_read=False)
        except BaseException as error:
            self.state.update(status="COLLECTION_FAILED", error=type(error).__name__ + ": " + str(error))
            raise
        finally:
            self.persist()

    def cleanup(self, udid):
        if self.udid is not None:
            self.capture(udid, "11-reader")
        self.persist()


def matrix():
    require(source_context() == json.loads((OUT / "source-before.json").read_text()), "Source changed before UI")
    require(not os.environ.get("FAITHFUL_RUNTIME27_RELEASE_MANIFEST")
            and not os.environ.get("FAITHFUL_DIAGNOSTIC_CASES"), "Do not mix ordinary and standard selections")
    os.environ["VALIDATING_BASELINE"] = "false"
    os.environ["FAITHFUL_RUNTIME27_MANIFEST"] = str(SELECTION)
    callback = OrdinaryEvidence()
    try:
        return runpy.run_path(str(ROOT / "Scripts/CI/run-faithful-ipad-matrix.py"))["main"](live_provider=callback)
    finally:
        callback.persist()


def execute():
    require(source_context() == json.loads((OUT / "source-before.json").read_text()), "Source changed before run")
    require(qualified_build_context() == json.loads((OUT / "qualified-build-before.json").read_text()),
            "Qualified native inputs changed before ordinary UI")
    driver = runpy.run_path(str(ROOT / "Scripts/CI/runtime27.py"))
    controller = driver["runtime27_interruption"].InterruptController().install()
    try:
        return driver["run_logged"]([sys.executable, "Scripts/CI/production-annotation-native.py", "matrix"],
                                    "production-annotation-native-matrix.log", 4200, interrupt_controller=controller)
    finally:
        controller.restore()


def collect():
    report = {"status": "FAILED", "scope": "ORDINARY_LOCAL_ANNOTATION_EDITOR",
              "required_case_ids": SELECTORS, "qualification_mode": False,
              "cross_app_sync_accepted": False, "physical_ipad_accepted": False,
              "full_native116_accepted": False, "full_release114_accepted": False}
    try:
        context = source_context()
        require(context == json.loads((OUT / "source-before.json").read_text()), "Source changed during UI")
        qualified = qualified_build_context()
        require(qualified == json.loads((OUT / "qualified-build-before.json").read_text()),
                "Qualified SDK, native images or original build receipt changed during UI")
        write(OUT / "qualified-build-after.json", qualified)
        storage = json.loads((OUT / "ordinary-storage-observations.json").read_text())
        require(storage["status"] == "ACTUAL_CANONICAL_SQLITE_OBSERVED", "Canonical SQLite observations incomplete")
        report.update(context, qualified_sdk_route=qualified["qualified_sdk_route"],
                      complete_native_image_count=len(qualified["complete_native_images"]),
                      ordinary_storage_receipt_sha256=digest(OUT / "ordinary-storage-observations.json"))
        runpy.run_path(str(ROOT / "Scripts/CI/runtime27.py"))["collect_cases"](
            report, json.loads(SELECTION.read_text()))
        devices = json.loads((ARTIFACTS / "faithful-ipad-matrix.json").read_text()).get("devices", [])
        require(len(devices) == 1 and devices[0].get("label") == "11-reader"
                and devices[0].get("status") == "EXECUTED_PASS"
                and devices[0].get("ownedSimulatorCleanup") == "PASS"
                and report.get("executed_ui_pass") == len(SELECTORS)
                and all(report.get(key, 0) == 0 for key in ["executed_ui_fail", "executed_ui_skip", "ui_not_run"]),
                "All original and full-screen owner native cases must actually execute and pass without skips")
        report["status"] = "ORDINARY_LOCAL_EDITOR_UI_AND_CANONICAL_STORAGE_PASS"
        return 0
    except Exception as error:
        report["error"] = type(error).__name__ + ": " + str(error)
        return 1
    finally:
        write(OUT / "result.json", report)


if __name__ == "__main__":
    os.chdir(ROOT)
    OUT.mkdir(parents=True, exist_ok=True)
    (ARTIFACTS / "runtime27").mkdir(parents=True, exist_ok=True)
    operations = {"prepare": prepare, "run": execute, "matrix": matrix, "collect": collect}
    require(len(sys.argv) == 2 and sys.argv[1] in operations, "Expected prepare, run, matrix or collect")
    raise SystemExit(operations[sys.argv[1]]() or 0)
