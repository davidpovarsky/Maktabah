#!/usr/bin/env python3
"""Portable fixture controls only: real file/SQLite predicates, no Apple tool or native credit."""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import unittest
import uuid
from unittest.mock import patch

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
EVIDENCE = runpy.run_path(str(CI / "miniapps-recovery-evidence.py"))
CURRENT = runpy.run_path(str(CI / "run-current-miniapps-native.py"))
NATIVE = runpy.run_path(str(CI / "otzaria-miniapps-native.py"))
HANDOFF = runpy.run_path(str(CI / "runtime27_release_handoff.py"))


def put(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(value if isinstance(value, bytes) else (json.dumps(value, ensure_ascii=False) + "\n").encode())


class ExportedProductControls(unittest.TestCase):
    """Synthetic products exercise custody only; none are admitted native binaries."""
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="miniapps-portable-product-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.products = self.root / "build/DerivedData/Build/Products"
        self.out = self.root / "build/artifacts/miniapps-native"
        self.out.mkdir(parents=True)
        for name in ("Source/control.txt", "Vendor/control.txt", "Maktabah-iOSUITests/control.swift",
                     "Maktabah.xcodeproj/project.pbxproj", "Maktabah.xcworkspace/contents.xcworkspacedata"):
            put(self.root / name, b"PORTABLE FIXTURE ONLY, NOT APP SOURCE")
        def git(*args):
            return subprocess.check_output(["git", *args], cwd=self.root, text=True, stderr=subprocess.PIPE).strip()
        self.git = git
        git("init", "--quiet")
        git("add", "Source", "Vendor", "Maktabah-iOSUITests", "Maktabah.xcodeproj", "Maktabah.xcworkspace")
        git("-c", "user.name=Portable control", "-c", "user.email=control@example.invalid", "commit", "--quiet", "-m", "Portable fixture only")
        self.context = {"checkout_sha": git("rev-parse", "HEAD"), "application_source_sha": git("rev-parse", "HEAD"),
            "application_trees": {name: git("rev-parse", "HEAD:" + name)
                for name in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests")}}
        self.app = self.products / "Debug-iphonesimulator/Maktabah.app"
        self.runner = self.products / "Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app"
        for bundle in (self.app, self.runner, self.runner / "PlugIns/Maktabah-iOSUITests.xctest"):
            put(bundle / "Info.plist", plistlib.dumps({"CFBundleExecutable": "control", "OtzariaDefaultDataProfile": "miniTest10"}))
            put(bundle / "control", b"PORTABLE FIXTURE ONLY, NOT A MACH-O")
        self.xctestrun = self.products / "Maktabah-iOS_iphonesimulator27.0-arm64.xctestrun"
        put(self.xctestrun, plistlib.dumps({"__xctestrun_metadata__": {"FormatVersion": 1}, "Maktabah-iOSUITests": {
            "IsUITestBundle": True, "IsXCTRunnerHostedTestBundle": True,
            "TestHostPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app",
            "TestBundlePath": "__TESTHOST__/PlugIns/Maktabah-iOSUITests.xctest",
            "UITargetAppPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah.app"}}))
        self.roots = [self.app, self.runner, self.xctestrun]
        self.build_path = self.root / "build/hq-stage2/result.json"
        self.build = {**copy.deepcopy(self.context), "status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
            "application_trees": {key: value for key, value in self.context["application_trees"].items() if key != "Maktabah-iOSUITests"},
            "simulator_embedded_data_profile": "miniTest10", "built_app_info_sha256": CURRENT["digest"](self.app / "Info.plist"),
            "hanlin_gitlink": "a" * 40, "xcode": "CONTROL ONLY", "swift": "CONTROL ONLY", "sdk_version": "27.0",
            "native_context": {"generated_project_sha256": CURRENT["digest"](self.root / "Maktabah.xcodeproj/project.pbxproj"),
                "workspace_sha256": CURRENT["digest"](self.root / "Maktabah.xcworkspace/contents.xcworkspacedata")}}
        put(self.build_path, self.build)
        self.manifest_path = self.out / "native-products-manifest.json"
        self.archive = self.out / "Maktabah-MiniApps-native-products.tar.gz"
        globals_patch = patch.dict(NATIVE["binaries"].__globals__, {"ROOT": self.root})
        globals_patch.start(); self.addCleanup(globals_patch.stop)
        self.manifest = {"schema_version": 1, "status": "ACTUAL_BUILT_SIMULATOR_PRODUCTS_EXPORTED",
            **{key: self.build[key] for key in ("checkout_sha", "application_source_sha", "application_trees", "hanlin_gitlink", "xcode", "swift", "sdk_version")},
            "build_status": self.build["status"], "build_receipt_sha256": CURRENT["digest"](self.build_path),
            "ui_test_tree": self.context["application_trees"]["Maktabah-iOSUITests"],
            "product_root": "build/DerivedData/Build/Products", "original_xctestrun": [self.xctestrun.name],
            "exported_product_roots": [p.relative_to(self.products).as_posix() for p in self.roots],
            "archive_name": self.archive.name, "native_ui_acceptance": "NOT_RUN_AT_EXPORT"}
        self.refresh_export()
        actual_run_path = runpy.run_path
        def modules(path, *args, **kwargs):
            if Path(path) == self.root / "Scripts/CI/otzaria-miniapps-native.py":
                return NATIVE
            if Path(path) == self.root / "Scripts/CI/runtime27_release_handoff.py":
                return HANDOFF
            return actual_run_path(path, *args, **kwargs)
        loader_patch = patch.object(runpy, "run_path", side_effect=modules)
        loader_patch.start(); self.addCleanup(loader_patch.stop)

    def refresh_export(self):
        # A tiny real tar and real original inventory, containing explicit control-only bytes.
        with tarfile.open(self.archive, "w:gz") as archive:
            for path in self.roots:
                archive.add(path, arcname=path.relative_to(self.products).as_posix())
        self.manifest.update(files=NATIVE["product_entries"](self.products, self.roots),
            binary_identity=NATIVE["binaries"](), archive_bytes=self.archive.stat().st_size,
            archive_sha256=CURRENT["digest"](self.archive))
        put(self.manifest_path, self.manifest)

    def binding(self):
        return {"path": self.manifest_path.relative_to(self.root).as_posix(), "sha256": CURRENT["digest"](self.manifest_path)}

    def admit(self):
        return CURRENT["require_existing_build"](self.root, self.context, exported_product_manifest=self.binding())

    def test_real_three_tree_shape_needs_explicit_original_export_and_separate_ui(self):
        with self.assertRaisesRegex(RuntimeError, "matching immutable"):
            CURRENT["require_existing_build"](self.root, self.context)
        before = self.build_path.read_bytes()
        self.assertEqual(self.admit(), self.build)
        self.assertEqual(self.build_path.read_bytes(), before)
        self.assertEqual(set(self.build["application_trees"]), {"Source", "Vendor", "Maktabah.xcodeproj"})

    def test_missing_export_cannot_be_self_asserted(self):
        self.manifest_path.unlink()
        with self.assertRaisesRegex(RuntimeError, "actual original product export"):
            CURRENT["require_existing_build"](self.root, self.context,
                exported_product_manifest={"path": "build/artifacts/miniapps-native/native-products-manifest.json", "sha256": "0" * 64})

    def test_fabricated_fourth_build_tree_is_refused(self):
        self.build["application_trees"]["Maktabah-iOSUITests"] = self.context["application_trees"]["Maktabah-iOSUITests"]
        put(self.build_path, self.build)
        with self.assertRaisesRegex(RuntimeError, "three build trees"):
            self.admit()

    def test_changed_source_ui_or_toolchain_export_is_refused(self):
        original = copy.deepcopy(self.manifest)
        for key in ("checkout_sha", "application_source_sha", "ui_test_tree", "hanlin_gitlink", "swift", "xcode", "sdk_version", "build_receipt_sha256"):
            with self.subTest(key=key):
                self.manifest = copy.deepcopy(original)
                self.manifest[key] = "changed"
                put(self.manifest_path, self.manifest)
                with self.assertRaisesRegex(RuntimeError, "source/UI/build/toolchain"):
                    self.admit()

    def test_committed_ui_tree_is_reobserved(self):
        put(self.root / "Maktabah-iOSUITests/control.swift", b"CHANGED PORTABLE CONTROL")
        self.git("add", "Maktabah-iOSUITests")
        self.git("-c", "user.name=Portable control", "-c", "user.email=control@example.invalid", "commit", "--quiet", "-m", "Changed portable fixture")
        with self.assertRaisesRegex(RuntimeError, "source/UI/build/toolchain"):
            self.admit()

    def test_changed_actual_product_or_mode_is_refused(self):
        executable = self.app / "control"
        before, mode = executable.read_bytes(), executable.stat().st_mode
        for change in (lambda: executable.write_bytes(before + b"changed"), lambda: executable.chmod(mode ^ 0o100)):
            with self.subTest(change=change):
                change()
                with self.assertRaisesRegex(RuntimeError, "inventory changed"):
                    self.admit()
                executable.write_bytes(before); executable.chmod(mode)

    def test_original_xctestrun_guard_refuses_filtered_or_wrong_host_even_with_new_inventory(self):
        original = plistlib.loads(self.xctestrun.read_bytes())
        for key, value in (("OnlyTestIdentifiers", [NATIVE["RECOVERY_SELECTOR"]]), ("SkipTestIdentifiers", ["any"]),
                           ("UITargetAppPath", "/other/App.app"), ("IsUITestBundle", False)):
            with self.subTest(key=key):
                document = copy.deepcopy(original); document["Maktabah-iOSUITests"][key] = value
                put(self.xctestrun, plistlib.dumps(document)); self.refresh_export()
                with self.assertRaises(ValueError):
                    self.admit()

    def test_unsafe_root_archive_change_and_missing_runner_are_refused(self):
        original = copy.deepcopy(self.manifest)
        self.manifest["exported_product_roots"].append("../outside")
        put(self.manifest_path, self.manifest)
        with self.assertRaisesRegex(RuntimeError, "unsafe original exported"):
            self.admit()
        self.manifest = original; put(self.manifest_path, self.manifest)
        self.archive.write_bytes(self.archive.read_bytes() + b"changed")
        with self.assertRaisesRegex(RuntimeError, "archive changed"):
            self.admit()
        self.refresh_export()
        shutil.rmtree(self.runner)
        with self.assertRaises(RuntimeError):
            self.admit()

    def test_original_chain_exports_once_then_intakes_before_restore_and_execute(self):
        calls = []
        driver = {"ROOT": self.root, "OUT": self.out, "source_context": lambda: self.context,
            "prepare": lambda **kw: calls.append(("prepare", kw)),
            "export_built_products": lambda: calls.append(("export", {})),
            "restore_producer": lambda: calls.append(("restore", {})),
            "execute": lambda **kw: calls.append(("execute", kw)) or 0,
            "collect": lambda **kw: calls.append(("collect", kw)) or 0}
        code, receipt = CURRENT["run_original_functions"](driver, current_source=self.context, recovery=True)
        self.assertEqual(code, 0, receipt)
        self.assertEqual(calls, [("prepare", {"recovery": True}), ("export", {}), ("restore", {}),
                                 ("execute", {"recovery": True}), ("collect", {"recovery": True})])
        intake = json.loads((self.out / "current-source-product-intake.json").read_bytes())
        self.assertEqual(intake["product_exports_by_wrapper"], 1)
        self.assertEqual(intake["native_cases_executed_at_intake"], 0)

    def test_failed_intake_still_collects_and_never_starts_producer(self):
        calls = []
        self.manifest["ui_test_tree"] = "changed"; put(self.manifest_path, self.manifest)
        driver = {"ROOT": self.root, "OUT": self.out, "source_context": lambda: self.context,
            "prepare": lambda **kw: None, "export_built_products": lambda: None,
            "restore_producer": lambda: calls.append("restore"), "execute": lambda **kw: calls.append("execute") or 0,
            "collect": lambda **kw: calls.append(("collect", kw)) or 0}
        code, receipt = CURRENT["run_original_functions"](driver, current_source=self.context, recovery=True)
        self.assertEqual(code, 1)
        self.assertEqual(calls, [("collect", {"recovery": True})])
        self.assertIn("custody differs", receipt["execution_error"])


class RecoveryEvidenceControls(unittest.TestCase):
    """All app/container/wire/xcresult data here are explicit portable fixtures."""
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="miniapps-portable-recovery-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.out = self.root / "build/artifacts/miniapps-native"; self.out.mkdir(parents=True)
        self.container = self.root / "CONTROL-ONLY-source-container"
        (self.container / "Documents").mkdir(parents=True)
        put(self.container / EVIDENCE["METADATA"], plistlib.dumps({"MCMMetadataIdentifier": EVIDENCE["BUNDLE"]}))
        self.group = self.root / "CONTROL-ONLY-shared-group"
        self.requests = self.group / "MiniAppsBridge/v1/requests"; self.requests.mkdir(parents=True)
        self.corpus = self.root / "CONTROL-ONLY-corpus"
        put(self.corpus / "seforim.db", b"PORTABLE CONTROL CORPUS, NOT PRODUCTION DATA")
        put(self.corpus / "seforim-installation.json", {"profileID": "miniTest10", "portable_control_only": True})
        self.udid = str(uuid.uuid4()).upper()
        self.stage = EVIDENCE["observe_stage"](self.container, self.group, self.corpus,
            EVIDENCE["digest"](self.corpus / "seforim.db"), self.udid)
        put(self.out / "recovery-stage.json", self.stage)
        for name in ("source-before.json", "native-products-manifest.json", "current-source-product-intake.json"):
            put(self.out / name, {"portable_control_only": True, "not_native_admission": name})
        token = "MiniApps-Recovery-" + str(uuid.uuid4()).upper()
        self.database = self.container / "Documents" / (token + "-A") / "Annotations.sqlite"
        self.foreign = self.container / "Documents" / (token + "-B") / "Annotations.sqlite"
        self.database.parent.mkdir(); self.foreign.parent.mkdir()
        self.request_id, self.annotation_uuid = str(uuid.uuid4()).upper(), str(uuid.uuid4()).upper()
        original = "Original recovery note שלום " + str(uuid.uuid4()).upper() + " 😀"
        returned = "Recovered MiniApps שלום " + str(uuid.uuid4()).upper()
        offset = len(original.encode("utf-16-le")) // 2 - 2
        self.expected = original[:-1] + returned + original[-1:]
        self.document = {"profile": str(self.database), "annotationID": 7, "annotationUUID": self.annotation_uuid,
            "draftNote": original, "bookID": 2, "contentID": 3, "rangeLocation": 4, "rangeLength": 5,
            "context": "PORTABLE CONTROL SOURCE ANCHOR", "isReaderSelection": False}
        self.record = {"request": {"id": self.request_id, "appID": "nativeapp.textstudio", "operation": "insert",
            "callbacks": {"success": "otzaria://CONTROL-ONLY"}, "inputs": [{"text": original}],
            "source": {"appID": EVIDENCE["BUNDLE"], "kind": "annotation", "documentID": self.annotation_uuid,
                "documentText": original, "selection": {"location": offset, "length": 0, "text": ""},
                "metadata": {"otzaria.annotation.v1": json.dumps(self.document, ensure_ascii=False)}}},
            "result": {"requestID": self.request_id, "status": "success", "operation": "insert", "items": [{"kind": "text", "text": returned}]},
            "acknowledged": True}
        put(self.requests / (self.request_id + ".json"), self.record)
        result_json = json.dumps(self.record["result"], ensure_ascii=False)
        with sqlite3.connect(self.database) as connection:
            connection.executescript("CREATE TABLE annotations(id INTEGER,ckRecordId TEXT,note TEXT,bkId INTEGER,contentId INTEGER,startIndex INTEGER,length INTEGER,context TEXT);"
                "CREATE TABLE miniapps_result_receipts(request_id TEXT,annotation_id INTEGER,annotation_uuid TEXT,result_json TEXT);")
            connection.execute("INSERT INTO annotations VALUES(?,?,?,?,?,?,?,?)", (7, self.annotation_uuid, self.expected, 2, 3, 4, 5, self.document["context"]))
            connection.execute("INSERT INTO miniapps_result_receipts VALUES(?,?,?,?)", (self.request_id, 7, self.annotation_uuid, result_json))
        self.observed = EVIDENCE["observe_sqlite"](self.database, self.request_id)
        self.exports = self.root / "CONTROL-ONLY-export-fixture"; self.exports.mkdir()
        self.export_manifest = [{"testIdentifier": EVIDENCE["SELECTOR"] + "()", "attachments": []}]
        negative = {"requestID": self.request_id, "sourcePID": 1742, "originalDatabase": str(self.database),
            "foreignDatabase": str(self.foreign), "foreignReceiptCount": 0, "foreignAnnotationUnchanged": True, "acknowledged": False}
        receipt = {"requestID": self.request_id, "annotationID": 7, "annotationUUID": self.annotation_uuid,
            "note": self.expected, "receiptCount": 1, "savedResultJSON": result_json,
            **{key: self.document[key] for key in ("bookID", "contentID", "rangeLocation", "rangeLength", "context")}}
        for name, value in ((EVIDENCE["NEGATIVE"], negative), (EVIDENCE["COMMIT"], receipt), (EVIDENCE["REPEAT"], receipt)):
            self.attachment(name, ".json", (json.dumps(value, ensure_ascii=False) + "\n").encode())
        for phase in EVIDENCE["PHASES"]:
            self.attachment(phase, ".png", b"\x89PNG\r\n\x1a\nPORTABLE CONTROL ONLY, NOT A NATIVE SCREENSHOT")
            self.attachment("actual-image-origin-process-" + EVIDENCE["BUNDLE"] + "-1742", ".txt",
                ("OTZARIA_MINIAPPS_IMAGE_PID bundle=" + EVIDENCE["BUNDLE"] + " pid=1742 phase=" + phase).encode())
        put(self.exports / "manifest.json", self.export_manifest)
        self.attachments = EVIDENCE["read_case_attachments"](self.exports, self.udid)
        self.result = self.root / "build/artifacts/result-11-reader.xcresult"
        put(self.result / "Info.plist", plistlib.dumps({"PORTABLE_CONTROL_ONLY": True}))
        self.contract = {"execution_case_ids": [EVIDENCE["SELECTOR"]], "required_nonzero_cases": 1,
            "execution_groups": [{"label": "11-reader", "size": "11", "hid_comparison": False, "case_ids": [EVIDENCE["SELECTOR"]]}],
            "recovery_only": True, "original_miniapps_three_case_acceptance": False}
        self.devices = [{"label": "11-reader", "status": "EXECUTED_PASS", "ownedSimulatorCleanup": "PASS",
            "requiredSuites": [EVIDENCE["SELECTOR"]], "missingOrFailedSuites": [], "executedXCTestCount": 1,
            "xcodebuildExitCode": 0, "udid": self.udid}]
        self.origins = [{"label": "11-reader", "status": "PASS", "reports": [
            {"bundle_id": EVIDENCE["BUNDLE"], "status": "PASS", "complete_observed_ui_pids": [1742],
                "referenced_ui_pids": [1742], "missing_referenced_ui_pids": []},
            {"bundle_id": EVIDENCE["PRODUCER"], "status": "PASS"}]}]

    def attachment(self, name, suffix, raw):
        identity = str(uuid.uuid4()).upper()
        filename = identity + suffix
        put(self.exports / filename, raw)
        self.export_manifest[0]["attachments"].append({"suggestedHumanReadableName": name + "_1_" + identity + suffix,
            "exportedFileName": filename, "deviceId": self.udid})

    def capture(self, *, before=None, export_error=None, export_exit=0, container=None):
        def external(command, **kwargs):
            self.assertEqual(command[:4], ["xcrun", "xcresulttool", "export", "attachments"])
            self.assertEqual(kwargs["timeout"], 180)
            if export_error:
                raise export_error
            if export_exit == 0:
                shutil.copytree(self.exports, Path(command[-1]))
            return subprocess.CompletedProcess(command, export_exit)
        with patch.object(subprocess, "run", side_effect=external):
            return EVIDENCE["capture"](self.root, self.out, self.stage, set() if before is None else before,
                self.container if container is None else container)

    def collect(self, wire):
        return EVIDENCE["validate_collection"](self.root, self.out, wire, self.devices, self.origins, self.contract)

    def test_actual_sqlite_predicates_utf16_and_case_custody_leave_database_bytes_unchanged(self):
        original = self.database.read_bytes()
        wire = self.capture()
        self.assertEqual(wire["status"], EVIDENCE["PASS"], wire)
        accepted = self.collect(wire)
        self.assertEqual(accepted["durable_receipt_count"], 1)
        self.assertFalse(accepted["original_miniapps_three_case_acceptance"])
        self.assertFalse(accepted["full_native116_acceptance"])
        self.assertFalse(accepted["full_release_acceptance"])
        self.assertEqual(self.database.read_bytes(), original)

    def test_foreign_container_identity_and_alias_are_refused(self):
        metadata = self.container / EVIDENCE["METADATA"]
        original = metadata.read_bytes()
        put(metadata, plistlib.dumps({"MCMMetadataIdentifier": "some.other.app"}))
        with self.assertRaisesRegex(RuntimeError, "another app"):
            EVIDENCE["source_container"](self.container)
        put(metadata, original)
        alias = self.root / "alias"; alias.symlink_to(self.container, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, "aliased"):
            EVIDENCE["source_container"](alias)

    def test_missing_ambiguous_or_changed_real_corpus_is_refused(self):
        expected = self.stage["expected_corpus_sha256"]
        put(self.corpus / "duplicate/seforim.db", b"duplicate")
        put(self.corpus / "duplicate/seforim-installation.json", {"effectiveProfileID": "miniTest10"})
        with self.assertRaisesRegex(RuntimeError, "Exactly one"):
            EVIDENCE["observe_stage"](self.container, self.group, self.corpus, expected, self.udid)
        shutil.rmtree(self.corpus / "duplicate")
        (self.corpus / "seforim.db").write_bytes(b"changed")
        with self.assertRaisesRegex(RuntimeError, "corpus differs"):
            EVIDENCE["observe_stage"](self.container, self.group, self.corpus, expected, self.udid)

    def test_forged_wire_owner_result_ack_or_insertion_is_refused(self):
        mutations = [lambda r: r.update(acknowledged=False), lambda r: r["request"].update(appID="other"),
            lambda r: r["request"]["source"].update(appID="other"), lambda r: r["request"]["source"].update(kind="reader"),
            lambda r: r["request"]["source"].update(documentID="other"), lambda r: r["result"].update(requestID=str(uuid.uuid4())),
            lambda r: r["result"].update(status="cancelled"), lambda r: r["request"]["source"]["selection"].update(length=1),
            lambda r: r["request"]["source"]["selection"].update(location=-1)]
        for change in mutations:
            with self.subTest(change=change):
                record = copy.deepcopy(self.record); change(record)
                with self.assertRaises(RuntimeError):
                    EVIDENCE["validate_wire_and_case"](self.stage, record, self.observed, self.attachments)

    def test_wrong_library_proof_must_be_negative_same_process_and_exact_migration_pair(self):
        for key, value in (("acknowledged", True), ("foreignReceiptCount", 1), ("foreignAnnotationUnchanged", False),
                           ("sourcePID", 1743), ("originalDatabase", "/other/Annotations.sqlite"), ("foreignDatabase", str(self.database))):
            with self.subTest(key=key):
                attachments = copy.deepcopy(self.attachments); attachments["values"][EVIDENCE["NEGATIVE"]][key] = value
                with self.assertRaises(RuntimeError):
                    EVIDENCE["validate_wire_and_case"](self.stage, self.record, self.observed, attachments)

    def test_real_duplicate_sqlite_receipt_and_changed_anchor_are_refused(self):
        with sqlite3.connect(self.database) as connection:
            connection.execute("INSERT INTO miniapps_result_receipts SELECT * FROM miniapps_result_receipts")
        observed = EVIDENCE["observe_sqlite"](self.database, self.request_id)
        self.assertEqual(observed["request_count"], 2)
        with self.assertRaisesRegex(RuntimeError, "SQLite receipt observation"):
            EVIDENCE["validate_wire_and_case"](self.stage, self.record, observed, self.attachments)
        observed = copy.deepcopy(self.observed); observed["rows"][0][5] += 1
        with self.assertRaisesRegex(RuntimeError, "source anchors"):
            EVIDENCE["validate_wire_and_case"](self.stage, self.record, observed, self.attachments)

    def test_repeated_foreground_note_json_and_count_cannot_change(self):
        for key, value in (("receiptCount", 2), ("note", "changed"), ("savedResultJSON", "{}"), ("annotationUUID", "other")):
            with self.subTest(key=key):
                attachments = copy.deepcopy(self.attachments); attachments["values"][EVIDENCE["REPEAT"]][key] = value
                with self.assertRaisesRegex(RuntimeError, "repeated foreground"):
                    EVIDENCE["validate_wire_and_case"](self.stage, self.record, self.observed, attachments)

    def test_wrong_case_device_duplicate_and_traversal_attachment_are_refused(self):
        original = copy.deepcopy(self.export_manifest)
        mutations = [lambda m: m[0].update(testIdentifier="Another/testCase()"),
            lambda m: m[0]["attachments"][0].update(deviceId=str(uuid.uuid4())),
            lambda m: m[0]["attachments"].append(copy.deepcopy(m[0]["attachments"][0])),
            lambda m: m[0]["attachments"][0].update(exportedFileName="../outside.json")]
        for change in mutations:
            with self.subTest(change=change):
                manifest = copy.deepcopy(original); change(manifest); put(self.exports / "manifest.json", manifest)
                with self.assertRaises(RuntimeError):
                    EVIDENCE["read_case_attachments"](self.exports, self.udid)

    def test_missing_screenshot_and_changed_phase_process_are_refused(self):
        path = self.exports / self.attachments["screenshots"][EVIDENCE["PHASES"][0]]
        raw = path.read_bytes(); path.write_bytes(b"not a screenshot")
        with self.assertRaisesRegex(RuntimeError, "native recovery screenshot"):
            EVIDENCE["read_case_attachments"](self.exports, self.udid)
        path.write_bytes(raw)
        attachments = copy.deepcopy(self.attachments); attachments["processes"][EVIDENCE["PHASES"][1]] = 1743
        with self.assertRaisesRegex(RuntimeError, "same-process"):
            EVIDENCE["validate_wire_and_case"](self.stage, self.record, self.observed, attachments)

    def test_remaining_foreign_database_blocks_actual_capture(self):
        put(self.foreign, b"PORTABLE CONTROL: DATABASE WAS NOT MOVED")
        wire = self.capture()
        self.assertEqual(wire["status"], "INCOMPLETE")
        self.assertIn("move the same database back", wire["error"])

    def test_extra_actual_wire_request_blocks_capture(self):
        put(self.requests / (str(uuid.uuid4()).upper() + ".json"), self.record)
        wire = self.capture()
        self.assertEqual(wire["status"], "INCOMPLETE")
        self.assertIn("exactly one new", wire["error"])

    def test_lost_existing_request_blocks_capture(self):
        wire = self.capture(before={str(uuid.uuid4()).upper() + ".json"})
        self.assertEqual(wire["status"], "INCOMPLETE")
        self.assertIn("exactly one new", wire["error"])

    def test_actual_container_change_is_not_an_alternate_probe(self):
        other = self.root / "other-container"; shutil.copytree(self.container, other)
        wire = self.capture(container=other)
        self.assertEqual(wire["status"], "INCOMPLETE")
        self.assertIn("source container changed", wire["error"])

    def test_export_failure_retains_actual_exit_and_both_logs(self):
        wire = self.capture(export_exit=65)
        self.assertEqual(wire["status"], "INCOMPLETE")
        receipt = json.loads((self.out / "recovery-attachment-export.json").read_bytes())
        self.assertEqual(receipt["exit_code"], 65)
        self.assertEqual(set(receipt["logs"]), {"stdout", "stderr"})

    def test_export_timeout_retains_actual_timeout_without_acceptance(self):
        wire = self.capture(export_error=subprocess.TimeoutExpired("CONTROL export", 180))
        self.assertEqual(wire["status"], "INCOMPLETE")
        receipt = json.loads((self.out / "recovery-attachment-export.json").read_bytes())
        self.assertIsNone(receipt["exit_code"])
        self.assertIn("TimeoutExpired", receipt["error"])

    def test_collection_refuses_other_cohort_counts_cleanup_runtime_or_images(self):
        wire = self.capture(); self.assertEqual(wire["status"], EVIDENCE["PASS"], wire)
        device = copy.deepcopy(self.devices[0])
        for key, value in (("executedXCTestCount", 0), ("executedXCTestCount", 2), ("status", "FAIL"),
                           ("ownedSimulatorCleanup", "FAIL"), ("udid", str(uuid.uuid4())),
                           ("requiredSuites", NATIVE["SELECTORS"]), ("xcodebuildExitCode", 65)):
            with self.subTest(key=key, value=value):
                self.devices[0] = {**device, key: value}
                with self.assertRaises(RuntimeError):
                    self.collect(wire)
        self.devices[0] = device
        self.origins[0]["reports"][0]["complete_observed_ui_pids"] = [999]
        with self.assertRaisesRegex(RuntimeError, "image coverage"):
            self.collect(wire)

    def test_changed_retained_source_product_sqlite_or_wire_bytes_are_refused(self):
        wire = self.capture(); self.assertEqual(wire["status"], EVIDENCE["PASS"], wire)
        for name in ("source-before.json", "native-products-manifest.json", "current-source-product-intake.json",
                     "recovery-wire-record.json", "recovery-sqlite-observation.json"):
            with self.subTest(name=name):
                path = self.out / name; raw = path.read_bytes(); path.write_bytes(raw + b" ")
                with self.assertRaisesRegex(RuntimeError, "evidence changed"):
                    self.collect(wire)
                path.write_bytes(raw)

    def test_changed_actual_xcresult_and_selected_case_attachment_are_refused(self):
        wire = self.capture(); self.assertEqual(wire["status"], EVIDENCE["PASS"], wire)
        result = self.result / "Info.plist"; raw = result.read_bytes(); result.write_bytes(raw + b" ")
        with self.assertRaisesRegex(RuntimeError, "xcresult changed"):
            self.collect(wire)
        result.write_bytes(raw)
        captures = self.root / "build/artifacts/visual-miniapps-recovery"
        name = wire["attachments"]["screenshots"][EVIDENCE["PHASES"][0]]
        path = captures / name; path.write_bytes(path.read_bytes() + b" changed")
        with self.assertRaisesRegex(RuntimeError, "attachments changed"):
            self.collect(wire)


class RecoveryScopeControls(unittest.TestCase):
    def test_default_original_three_selectors_groups_and_recovery_are_disjoint(self):
        selectors, groups = NATIVE["native_scope"]()
        self.assertEqual(selectors, [NATIVE["SELECTOR"], NATIVE["FILE_SELECTOR"], NATIVE["PICKER_SELECTOR"]])
        self.assertEqual(groups, [{"label": "11-reader", "size": "11", "hid_comparison": False, "case_ids": selectors[:2]},
                                  {"label": "phone", "size": "phone", "hid_comparison": False, "case_ids": selectors[2:]}])
        recovery, groups = NATIVE["native_scope"](True)
        self.assertEqual(recovery, [EVIDENCE["SELECTOR"]])
        self.assertEqual([group["label"] for group in groups], ["11-reader"])
        self.assertTrue(set(recovery).isdisjoint(selectors))

    def test_recovery_provider_refuses_release_baseline_original_cohort_and_phone_before_install(self):
        provider = NATIVE["ActualMiniAppsProducer"](recovery=True)
        provider.validate_selection(False, None, [EVIDENCE["SELECTOR"]])
        for baseline, release, selection in ((True, None, [EVIDENCE["SELECTOR"]]), (False, {}, [EVIDENCE["SELECTOR"]]),
                                            (False, None, NATIVE["SELECTORS"]), (False, None, [])):
            with self.subTest(selection=selection), self.assertRaisesRegex(RuntimeError, "Wrong native case"):
                provider.validate_selection(baseline, release, selection)
        with patch.object(subprocess, "run") as native_command:
            with self.assertRaisesRegex(RuntimeError, "Wrong owned simulator"):
                provider.stage("CONTROL", "/unused", "phone", [EVIDENCE["SELECTOR"]])
            native_command.assert_not_called()

    def test_default_provider_cannot_admit_recovery_or_implicit_truthy_mode(self):
        provider = NATIVE["ActualMiniAppsProducer"]()
        provider.validate_selection(False, None, NATIVE["SELECTORS"])
        with self.assertRaisesRegex(RuntimeError, "Wrong native case"):
            provider.validate_selection(False, None, [EVIDENCE["SELECTOR"]])
        for value in ("true", 1, None):
            with self.subTest(value=value), self.assertRaisesRegex(RuntimeError, "explicit fixed"):
                NATIVE["native_scope"](value)

    def test_default_original_chain_calls_and_failure_collection_are_unchanged(self):
        calls = []
        driver = {name: (lambda name=name: calls.append(name) or 0)
                  for name in ("prepare", "export_built_products", "restore_producer", "execute", "collect")}
        code, result = CURRENT["run_original_functions"](driver)
        self.assertEqual(code, 0, result)
        self.assertEqual(calls, ["prepare", "export_built_products", "restore_producer", "execute", "collect"])
        with self.assertRaisesRegex(RuntimeError, "explicit actual current-source"):
            CURRENT["run_original_functions"](driver, recovery=True)

    def test_recovery_debug_cli_is_explicit_and_does_not_admit_selection_build_release_or_device(self):
        spec = importlib.util.spec_from_file_location("recovery_debug_control", CI / "runtime27-debug-consumer.py")
        debug = importlib.util.module_from_spec(spec); spec.loader.exec_module(debug)
        base = ["miniapps-recovery", "--debug-admission", "Scripts/CI/CONTROL.json"]
        with self.assertRaises(RuntimeError):
            debug.arguments(base)
        args = debug.arguments(base + ["--miniapps-inputs", "Scripts/CI/PRODUCER-CONTROL.json"])
        self.assertEqual(args.operation, "miniapps-recovery")
        for extra in (["--selection", "other"], ["--compiler-capacity-plans", "other"]):
            with self.subTest(extra=extra), self.assertRaises(RuntimeError):
                debug.arguments(base + ["--miniapps-inputs", "Scripts/CI/CONTROL.json", *extra])
        for environment in ({"CONFIGURATION": "Release"}, {"PLATFORM_NAME": "iphoneos"}, {"FAITHFUL_RUNTIME27_RELEASE_MANIFEST": "other"}):
            with self.subTest(environment=environment), self.assertRaises(RuntimeError):
                debug.debug_environment(environment)


if __name__ == "__main__":
    unittest.main(verbosity=2)
