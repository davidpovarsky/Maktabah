#!/usr/bin/env python3
"""Portable positive/negative gate controls, NEVER native acceptance evidence.

Every JSON, log, simulator, workflow and provider value below is synthetic and
exists only in a TemporaryDirectory. No Apple tools, provider APIs, credentials,
GitHub writes or actual native files are used. A passing control proves only
that the release verifier accepts/rejects these deliberately constructed inputs.
"""
import copy
from datetime import datetime, timedelta, timezone
import importlib.util
import io
import os
import re
import runpy
import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import study_layout_gate as gate

SCOPE = "TEST_ONLY_SYNTHETIC_CONTROL_DATA_NOT_NATIVE_EVIDENCE"
START = "2026-11-30T00:00:00+00:00"
END = "2026-11-30T02:00:00+00:00"
HEAD = "a" * 40


def write(root, name, value):
    p = root / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n", encoding="utf-8")


def member(path, data=None):
    if data is None:
        return {"path": path, "kind": "directory", "mode": 0o755}
    return {"path": path, "kind": "file", "mode": 0o644, "bytes": len(data), "sha256": gate.sha(data)}


def observation(root, prefix="", generation=5):
    items = []
    for label, (method, expected) in gate.RPCS.items():
        params = expected if expected is not None else {"nonce": str(uuid.uuid4())}
        request = gate.canonical(params)
        payload = ({"contract": "chavrusa.actions.search-fidelity.v1", "searchFidelitySchema": 1,
                    "nonce": params["nonce"], "resourcesStable": True, "test_only": SCOPE}
                   if expected is None else {"test_only": SCOPE, "original_label": label})
        raw = gate.canonical(payload)
        response = gate.canonical({"protocolVersion": "1.0", "requestID": str(uuid.uuid4()), "status": "success",
            "resultJson": raw.decode(), "backendID": "sefariaEmbedded", "sessionGeneration": generation})
        root.mkdir(parents=True, exist_ok=True)
        for suffix, data in (("request", request), ("response", response), ("result", raw)):
            (root / (prefix + label + "-" + suffix + ".json")).write_bytes(data)
        items.append({"label": label, "method": method, "status": "success", "sessionGeneration": generation,
            "requestSHA256": gate.sha(request), "responseSHA256": gate.sha(response), "responseBytes": len(response),
            "resultSHA256": gate.sha(raw), "resultBytes": len(raw)})
    value = {"test_only": SCOPE, "status": "PASS", "backend": "sefariaEmbedded", "originalNativeRuntime": True,
        "studyGraphUsed": False, "sourceRef": "Genesis 1", "targetRef": "Rashi on Genesis 1",
        "pairedTargetRef": "Ramban on Genesis 1:1:1", "pairedAnchorRef": "Genesis 1:1", "sessionEpoch": generation,
        "sourceNonemptySegments": 2, "targetNonemptySegments": 2, "secondTargetNonemptySegments": 1,
        "secondWorkAnchoredOriginalTargets": ["TEST_ONLY_ORIGINAL_SECOND_TARGET"], "originalRelationshipCount": 2,
        "pairedOriginalRelationshipCount": 1, "artifacts": items, "directory": "/TEST_ONLY/" + str(uuid.uuid4())}
    write(root, prefix + "RESULT.json", value)


class Fixture:
    def __init__(self, root):
        self.root = root
        self.source = {"checkout_sha": HEAD, "trees": {p: (str(i + 1) * 40) for i, p in enumerate(gate.SOURCE_PATHS)},
                       "drivers": {p: "b" * 64 for p in gate.DRIVERS}}
        self.run = {"id": 801, "run_attempt": 1, "head_sha": HEAD, "event": "workflow_dispatch", "path": gate.WORKFLOW,
                    "status": "completed", "conclusion": "success", "created_at": START, "updated_at": END,
                    "repository": {"full_name": gate.REPOSITORY}, "head_repository": {"full_name": gate.REPOSITORY}}
        self.job = {"id": 802, "name": "Release build and prototype", "run_id": 801, "run_attempt": 1, "head_sha": HEAD,
                    "status": "completed", "conclusion": "success", "started_at": START,
                    "completed_at": "2026-11-30T00:10:00+00:00"}
        self.metadata = {"id": 803, "name": "runtime27-release-build-handoff", "expired": False,
            "size_in_bytes": 100, "digest": "sha256:" + "c" * 64, "created_at": "2026-11-30T00:05:00+00:00",
            "workflow_run": {"id": 801, "head_sha": HEAD, "repository_id": 1280062128, "head_repository_id": 1280062128}}
        self.raw = {"id": 804, "name": gate.RAW_ARTIFACT, "expired": False, "size_in_bytes": 100,
            "digest": "sha256:" + "d" * 64, "created_at": "2026-11-30T01:40:00+00:00",
            "workflow_run": {"id": 801, "head_sha": HEAD}}
        self.runtime = {"identifier": "com.apple.CoreSimulator.SimRuntime.iOS-27-0", "version": "27.0", "build": "TEST_ONLY"}
        self.devices = {}
        for family in ("iPad", "iPhone"):
            udid = str(uuid.uuid4())
            self.devices[family] = {"family": family, "udid": udid, "runtime": self.runtime,
                "device": {"udid": udid, "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType." + family + "-TEST-ONLY"},
                "device_type": {"name": ("iPad Pro 13-inch" if family == "iPad" else "iPhone") + " TEST ONLY",
                                "identifier": "com.apple.CoreSimulator.SimDeviceType." + family + "-TEST-ONLY"}}
        self.make_source()
        self.seal_source_asset()
        self.make_build()
        self.imported = {"artifact": self.metadata}
        self.result = {"schema": gate.SCHEMA, "test_only": SCOPE, "status": "STUDY_LAYOUT_ACCEPTANCE_PASS",
            "source": self.source, "producer": {"repository": gate.REPOSITORY, "workflow": gate.WORKFLOW,
                "run_id": 801, "run_attempt": 1, "checkout_sha": HEAD},
            "started_at": "2026-11-30T00:20:00+00:00", "completed_at": "2026-11-30T01:30:00+00:00",
            "products_before": self.products, "products_after": self.products,
            "oracle": self.package["oracle"], "raw_artifact": {k: self.raw[k] for k in ("name", "id", "digest")},
            "executions": {}}
        observation(root / "observer", generation=5)  # Same numeric epoch is deliberately valid.
        for role, cases, family in (("observer", (gate.OBSERVER,), "iPad"), ("ipad", gate.PAD, "iPad"), ("iphone", gate.PHONE, "iPhone")):
            self.make_execution(role, cases, family)
        for role in ("ipad", "iphone"):
            write(root, role + "/fixture.json", {"test_only": SCOPE, "passed": True, "profileID": "miniTest10",
                  "shaMatched": True, "bookCount": 10, "expectedSHA256": "e" * 64, "actualSHA256": "e" * 64, "quickCheck": "ok"})
        self.make_interactions()
        self.reindex()

    def make_source(self):
        source = self.root / "source"
        observation(source, "embedded-original-")
        write(source, "otzaria.json", {"test_only": SCOPE, "provider": "otzaria"})
        write(source, "legacy.json", {"test_only": SCOPE, "provider": "sefaria"})
        def evidence(name):
            row = gate.record(source, name)
            return {"relativePath": row["path"], "bytes": row["bytes"], "sha256": row["sha256"]}
        def scenario(backend, evidence_rows):
            prefix = backend + "|TEST_ONLY_WORK|ref:"
            return {"backend": backend, "workKey": "TEST_ONLY_WORK", "sectionLocator": prefix + "TEST_ONLY_SECTION",
                "groupID": backend + "|TEST_ONLY_COMMENTARY", "groupTitle": "TEST ONLY commentary",
                "first": {"sourceLocator": prefix + "TEST_ONLY_FIRST", "sourceExcerpt": "TEST ONLY source beginning",
                          "targetExcerpt": "TEST ONLY commentary beginning"},
                "later": {"sourceLocator": prefix + "TEST_ONLY_LATER"},
                "extendedCoverage": {"test_only": SCOPE}, "evidence": evidence_rows}
        oracle = {"schemaVersion": 1, "kind": "ACTUAL_PROVIDER_SOURCE_NOT_UI", "test_only": SCOPE, "cases": [
            scenario("otzaria", [evidence("otzaria.json")]), scenario("sefaria", [evidence("legacy.json")]),
            scenario("sefariaEmbedded", [evidence(p.name) for p in sorted(source.glob("embedded-original-*"))])]}
        write(source, "study-layout-oracle.json", oracle)
        self.package = {"schema": gate.INPUT_SCHEMA, "kind": "ACTUAL_PROVIDER_SOURCE_NOT_UI", "test_only": SCOPE,
            "source_trees": {p: self.source["trees"][p] for p in ("Source", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")},
            "oracle": gate.record(source, "study-layout-oracle.json"),
            "embedded_payloads": gate.verify_observation(source, "embedded-original-RESULT.json", "embedded-original-")["payloads"]}
        self.reindex_package()

    def reindex_package(self):
        self.package["oracle"] = gate.record(self.root / "source", "study-layout-oracle.json")
        self.package["files"] = gate.inventory(self.root / "source", exclude=("STUDY_INPUTS.json",))
        write(self.root / "source", "STUDY_INPUTS.json", self.package)

    def seal_source_asset(self):
        # A tiny actual ZIP over synthetic test-only input files, never uploaded.
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for path in sorted((self.root / "source").iterdir()):
                archive.writestr(path.name, path.read_bytes())
        data = stream.getvalue()
        descriptor = {"repository": gate.REPOSITORY, "release_id": 901, "asset_id": 902,
                      "bytes": len(data), "sha256": gate.sha(data)}
        release = {"id": 901, "draft": True, "published_at": None, "test_only": SCOPE}
        asset = {"id": 902, "name": "TEST_ONLY_STUDY_INPUTS.zip", "state": "uploaded",
                 "size": len(data), "digest": "sha256:" + gate.sha(data)}
        write(self.root, "source-asset.json", {"descriptor": descriptor, "release": release, "asset": asset})
        self.source_asset = {"release": copy.deepcopy(release), "assets": [copy.deepcopy(asset)],
            "archive": {"bytes": len(data), "sha256": gate.sha(data)},
            "files": gate.inventory(self.root / "source", exclude=())}

    def make_build(self):
        products = "build/DerivedData/Build/Products"
        app = products + "/Debug-iphonesimulator/Maayanot.app"
        ui = products + "/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app"
        native = products + "/Debug-iphonesimulator/Maktabah-iOSNativeTests.xctest"
        prototype = "build/SafariPrototypeReference/DerivedData/Build/Products/Debug-iphonesimulator/SafariPrototypeReference.app"
        files = [member(products), member(app), member(app + "/Maayanot", b"TEST_ONLY_APP"), member(ui),
                 member(ui + "/Maktabah-iOSUITests-Runner", b"TEST_ONLY_UI"), member(native),
                 member(native + "/Maktabah-iOSNativeTests", b"TEST_ONLY_OBSERVER"), member(prototype)]
        self.test_runs = {}
        for name, target in (("ui", "Maktabah-iOSUITests"), ("observer", "Maktabah-iOSNativeTests")):
            target_data = {"IsUITestBundle": name == "ui"}
            if name == "ui":
                target_data.update(TestHostPath="__TESTROOT__/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app",
                    TestBundlePath="__TESTHOST__/PlugIns/Maktabah-iOSUITests.xctest", UITargetAppPath="__TESTROOT__/Debug-iphonesimulator/Maayanot.app")
            else:
                target_data.update(TestHostPath="__TESTROOT__/Debug-iphonesimulator/Maayanot.app",
                    TestBundlePath="__TESTROOT__/Debug-iphonesimulator/Maktabah-iOSNativeTests.xctest")
            raw = plistlib.dumps({"__xctestrun_metadata__": {"FormatVersion": 1}, target: target_data})
            (self.root / "build").mkdir(exist_ok=True)
            (self.root / "build" / (name + ".xctestrun")).write_bytes(raw)
            path = products + "/" + ("Maktabah-iOS" if name == "ui" else "Maktabah-iOSNativeTests") + "_iphonesimulator27.0-arm64.xctestrun"
            files.append(member(path, raw))
            self.test_runs[name] = {"path": path, "bytes": len(raw), "sha256": gate.sha(raw)}
        self.products = sorted(files, key=lambda r: r["path"])
        before = [r for r in self.products if r["path"] == self.test_runs["ui"]["path"] or any(
            r["path"] == prefix or r["path"].startswith(prefix + "/") for prefix in (app, ui))]
        write(self.root, "build/original-build.json", {"test_only": SCOPE, "status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
              "checkout_sha": HEAD, "application_trees": {p: self.source["trees"][p] for p in ("Source", "Vendor", "Maktabah.xcodeproj")}})
        write(self.root, "build/observer-build.json", {"test_only": SCOPE, "status": "ORIGINAL_HOSTED_OBSERVER_BUILD_PASS",
            "exit_code": 0, "source": self.source, "original_app_and_ui_before": before, "original_app_and_ui_after": before,
            "original_project_restored": True, "test_runs": self.test_runs})
        context = {"repository": gate.REPOSITORY, "workflow": gate.WORKFLOW, "checkout_sha": HEAD, "run_id": 801,
            "run_attempt": 1, "trees": {p: self.source["trees"][p] for p in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests")},
            "release_manifest_sha256": self.source["drivers"]["Scripts/CI/runtime27-release-manifest.json"],
            "inputs_sha256": self.source["drivers"]["Scripts/CI/hq-stage2-focused-apple.inputs.json"],
            "workflow_sha256": self.source["drivers"][gate.WORKFLOW], "runtime": self.runtime}
        import runtime27_release_handoff as original
        members = list(self.products)
        for short, origin in (("original-build.json", "build/hq-stage2/result.json"),
                              ("observer-build.json", "build/hq-stage2/study-observer-build.json")):
            members.append(member(origin, (self.root / "build" / short).read_bytes()))
        handoff = {"protocol": original.PROTOCOL, "kind": "build", "stage_status": original.KINDS["build"][2],
            "full_release_acceptance": False, "context": context, "archive": {"name": "build.tar.gz", "bytes": 100, "sha256": "f" * 64},
            "members": sorted(members, key=lambda r: r["path"]), "products": self.products}
        write(self.root, "build/original-handoff.json", handoff)
        self.proof = {"status": "AUTHENTICATED_SAME_RUN_HANDOFF", "consumer": "native", "full_release_acceptance": False,
            "archive_sha256": "f" * 64, "receipt_sha256": gate.digest(self.root / "build/original-handoff.json"),
            "producer_job": self.job, "artifact_metadata": self.metadata,
            "workflow": {k: self.run[k] for k in ("id", "head_sha", "run_attempt", "event", "path")}}
        write(self.root, "build/handoff-import.json", self.proof)

    def use_private_handoff(self):
        import runtime27_release_private_handoff as private
        handoff = gate.read(self.root, "build/original-handoff.json")
        release = {"id": 810, "draft": True, "published_at": None,
                   "tag_name": private.tag_for(handoff["context"], "build"), "target_commitish": HEAD}
        receipt = {"id": 811, "name": "build.json", "state": "uploaded",
                   "size": (self.root / "build/original-handoff.json").stat().st_size,
                   "digest": "sha256:" + self.proof["receipt_sha256"]}
        part = {"id": 812, "name": "build.tar.gz.part0001", "state": "uploaded", "size": 100,
                "digest": "sha256:" + "1" * 64}
        index = {"schema": private.SCHEMA, "producer_kind": "github-actions", "artifact_kind": "private-release-asset",
            "protocol": handoff["protocol"], "kind": "build", "context": handoff["context"],
            "producer_job": private.producer_identity(self.job), "release_id": 810, "draft": True, "published_at": None,
            "receipt": receipt, "archive": handoff["archive"], "parts": [{"sequence": 1, "offset": 0, "asset": part}],
            "full_release_acceptance": False}
        write(self.root, "build/private-index.json", index)
        index_asset = {"id": 813, "name": "build.private-index.json", "state": "uploaded",
                       "size": (self.root / "build/private-index.json").stat().st_size,
                       "digest": "sha256:" + gate.digest(self.root / "build/private-index.json")}
        self.proof = {key: value for key, value in self.proof.items() if key != "artifact_metadata"}
        self.proof.update(status="AUTHENTICATED_PRIVATE_SAME_RUN_HANDOFF", artifact_kind="private-release-asset",
                          release=release, index_asset=index_asset)
        write(self.root, "build/handoff-import.json", self.proof)
        self.imported = {"release": copy.deepcopy(release), "assets": [{**copy.deepcopy(asset),
            "created_at": "2026-11-30T00:05:00+00:00", "updated_at": "2026-11-30T00:06:00+00:00"}
            for asset in (receipt, part, index_asset)]}
        self.reindex()

    def make_execution(self, role, cases, family):
        device = self.devices[family]
        target = "Maktabah-iOSNativeTests" if role == "observer" else "Maktabah-iOSUITests"
        suites = {}
        for case in cases:
            suite, method = case.split("/")
            suites.setdefault(suite, []).append({"nodeType": "Test Case", "name": method + "()", "result": "Passed",
                "testIdentifier": target + "/" + case + "()"})
        tree = {"testNodes": [{"nodeType": "Unit test bundle" if role == "observer" else "UI test bundle",
            "name": target + ".xctest", "result": "Passed", "children": [
                {"nodeType": "Test Suite", "name": name, "result": "Passed", "children": children}
                for name, children in suites.items()]}], "devices": [{"deviceId": device["udid"], "osVersion": "27.0"}]}
        write(self.root, role + "/tests.json", tree)
        write(self.root, role + "/summary.json", {"result": "Passed", "totalTestCount": len(cases), "passedTests": len(cases),
              "failedTests": 0, "skippedTests": 0, "expectedFailures": 0, "testFailures": []})
        log = "\n".join("Test Case '-[" + target + "." + case.replace("/", " ") + "]' passed" for case in cases)
        log += "\nExecuted " + str(len(cases)) + " tests\n** TEST EXECUTE SUCCEEDED **\n"
        (self.root / role / "execution.log").write_text(log, encoding="utf-8")
        self.result["executions"][role] = {"exit_code": 0, "selectors": list(cases), "device": device,
            "xctestrun_sha256": self.test_runs["observer" if role == "observer" else "ui"]["sha256"]}
        directory = self.root / role / ("result-attachments" if role == "observer" else "oracle-attachments")
        directory.mkdir(parents=True)
        raw = (self.root / "observer/RESULT.json" if role == "observer" else self.root / "source/study-layout-oracle.json").read_bytes()
        prefix = "embedded-original-oracle-result" if role == "observer" else "study-layout-actual-source-oracle"
        manifest = []
        for case in cases:
            name = str(uuid.uuid4()) + ".json"
            (directory / name).write_bytes(raw)
            manifest.append({"testIdentifier": case + "()", "testIdentifierURL": "test://com.apple.xcode/Maktabah/" + target + "/" + case,
                "attachments": [{"configurationName": "TEST_ONLY", "deviceId": device["udid"], "deviceName": family + " TEST ONLY",
                    "exportedFileName": name, "isAssociatedWithFailure": False, "suggestedHumanReadableName": prefix + "_0_" + name,
                    "timestamp": "2026-11-30T01:00:00+00:00"}]})
        write(directory, "manifest.json", manifest)

    def make_interactions(self):
        """Synthetic portable controls only; these values are never native inputs."""
        udid = self.devices["iPad"]["udid"]
        folder = self.root / "ipad/transports"
        original = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-hid.py"))
        write(folder, "hid-tools.json", {"test_only": SCOPE, "version": original["VERSION"],
            "asset_sha256": original["ASSETS"], "registry": "NOT_USED_DIRECT_DOMAIN_SOCKET", "ui_acceptance": "NOT_RUN"})
        for name, transport in (("url", "simctl-system-openurl"), ("hid", "idb-real-HID")):
            write(folder, name + "-ready.json", {"udid": udid, "transport": transport})
        write(folder, "RESULT.json", {"test_only": SCOPE, "status": "ORIGINAL_OWNED_INTERACTIONS_COMPLETED", "udid": udid,
            "started_at": "2026-11-30T00:30:00+00:00", "completed_at": "2026-11-30T01:20:00+00:00",
            "xcodebuild_exit_code": 0, "cleanup": {"url": "STOPPED", "hid": "STOPPED"},
            "drivers": {p: self.source["drivers"][p] for p in gate.INTERACTION_DRIVERS}})
        self.interaction_manifests = {}
        self.interaction_paths = {}

        def attach(directory, case, prefix, value):
            name = str(uuid.uuid4()) + ".json"
            destination = self.root / "ipad" / directory
            write(destination, name, value)
            self.interaction_paths[(directory, case)] = destination / name
            self.interaction_manifests.setdefault(directory, []).append({"testIdentifier": case + "()",
                "testIdentifierURL": "test://com.apple.xcode/Maktabah/Maktabah-iOSUITests/" + case,
                "attachments": [{"configurationName": "TEST_ONLY", "deviceId": udid, "deviceName": "TEST ONLY iPad",
                    "exportedFileName": name, "isAssociatedWithFailure": False,
                    "suggestedHumanReadableName": prefix + "_0_" + name, "timestamp": "2026-11-30T01:00:00+00:00"}]})

        scenarios = {row["backend"]: row for row in gate.read(self.root / "source", self.package["oracle"]["path"])["cases"]}

        def state(backend, duplicate=False):
            scenario = scenarios[backend]
            return {"id": str(uuid.uuid4()), "backend": backend, "workKey": scenario["workKey"],
                "mode": "parallel" if duplicate else "page", "selectedGroupIDs": [] if duplicate else [scenario["groupID"]],
                "leftGroupID": "", "rightGroupID": scenario["groupID"],
                "activeSourceLocator": scenario["later" if duplicate else "first"]["sourceLocator"],
                "collapsedSourceIDs": [], "syncEnabled": True}

        events = []
        for case, backend in gate.TAB_CASES.items():
            scenario = scenarios[backend]
            first, second = state(backend), state(backend, duplicate=True)
            ack = {"udid": udid, "transport": "simctl-system-openurl", "delivered": True,
                   "nonce": str(uuid.uuid4()), "time": gate.timestamp("2026-11-30T00:50:00+00:00").timestamp()}
            events.append(ack)
            attach("url-attachments", case, "study-same-book-original-url-transport", ack)
            proof = {"test_only": SCOPE, "schema": "otzaria.study-same-book-native/1", "backend": backend,
                "workKey": scenario["workKey"], "sectionLocator": scenario["sectionLocator"],
                "oracleSHA256": self.package["oracle"]["sha256"], "beforeDocumentIDs": [first["id"]],
                "afterDocumentIDs": [first["id"], second["id"]], "original": first, "duplicate": second,
                "restoredOriginal": copy.deepcopy(first), "restoredDuplicate": copy.deepcopy(second),
                "originalWasManuallyDetached": True, "duplicateInheritedDetachment": False,
                "originalDetachVisibleOnReturn": False, "transport": {"nonce": ack["nonce"], "beforePID": "1234", "afterPID": "1234"}}
            attach("same-book-proofs", case, "study-same-book-isolation-proof", proof)
        (folder / "url-events.jsonl").write_text("".join(json.dumps(row) + "\n" for row in events), encoding="utf-8")
        events = []
        for case, backend in gate.SPEECH_CASES.items():
            scenario = scenarios[backend]
            before = state(backend)
            expected = {"layout-menu": ["ספר", "מפרשים מתחת לטקסט", "צורת הדף", "מקביל"],
                        "integrated-content": ["מפרשים", "הסתרת המפרשים", gate.spoken_phrase(scenario["first"]["sourceExcerpt"]),
                                               gate.spoken_phrase(scenario["first"]["targetExcerpt"])],
                        "commentary-menu": [scenario["groupTitle"], "ניקוי הבחירה"],
                        "page-controls": ["רוחב אזור הפירוש", "חזרה לסנכרון עם המקור"]}
            stages = [{"name": name, "expected": phrases, "speech": [
                {"direction": "forward", "utterance": "TEST ONLY " + "; ".join(phrases)},
                {"direction": "forward", "utterance": "TEST ONLY traversed output"}]} for name, phrases in expected.items()]
            proof = {"test_only": SCOPE, "schema": "otzaria.study-voiceover-native/1", "backend": backend,
                "workKey": scenario["workKey"], "oracleSHA256": self.package["oracle"]["sha256"],
                "stages": stages, "keyboardUsage": 41, "keyboardBefore": before, "keyboardAfter": copy.deepcopy(before),
                "beforePID": "1234", "afterPID": "1234", "resumeRemoved": True,
                "scope": "ACTUAL_STUDY_SPEECH_AND_ORIGINAL_HID_ESCAPE_RETURN_NOT_FULL_KEYBOARD_TRAVERSAL"}
            attach("speech-proofs", case, "study-native-voiceover-keyboard-proof", proof)
            ack = {"request_id": str(uuid.uuid4()), "udid": udid, "transport": "idb-real-HID", "delivered": True,
                   "nonce": str(uuid.uuid4()), "key": 41, "time": gate.timestamp("2026-11-30T01:00:00+00:00").timestamp()}
            events.append(ack)
            attach("hid-attachments", case, "r27-hid-transport-only-41", ack)
        (folder / "hid-events.jsonl").write_text("".join(json.dumps(row) + "\n" for row in events), encoding="utf-8")
        for name, rows in self.interaction_manifests.items():
            write(self.root / "ipad" / name, "manifest.json", rows)

    def reindex(self):
        self.result["files"] = gate.inventory(self.root)
        write(self.root, "RESULT.json", self.result)

    def verify(self):
        return gate.verify_evidence(self.root, self.source, self.run, raw_artifact=self.raw,
                                    producer_jobs=[self.job], imported_assets=self.imported, source_asset=self.source_asset)


class GateControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="TEST_ONLY_STUDY_GATE_")
        self.addCleanup(self.temp.cleanup)
        self.fixture = Fixture(Path(self.temp.name))

    def reject(self, expected):
        self.fixture.reindex()
        with self.assertRaisesRegex((ValueError, KeyError), expected):
            self.fixture.verify()

    def test_complete_synthetic_contract_accepts_only_separate22plus1_scope(self):
        result = self.fixture.verify()
        self.assertEqual((result["required_ui_passed"], result["separate_original_observer_passed"]), (22, 1))
        self.assertFalse(result["original_release114_replaced"])
        self.assertEqual((result["same_book_provider_cases_passed"], result["actual_study_speech_provider_cases_passed"]), (3, 3))
        self.assertEqual(result["keyboard_scope"], "ORIGINAL_HID_ESCAPE_RETURN_NOT_FULL_KEYBOARD_TRAVERSAL")

    def interaction(self, directory, case=None):
        selected = gate.TAB_CASES if directory == "same-book-proofs" else gate.SPEECH_CASES
        path = self.fixture.interaction_paths[(directory, case or next(iter(selected)))]
        return path, json.loads(path.read_bytes())

    def test_original_sixteen_bodies_and_new_required_selectors_are_coherent(self):
        raw = (ROOT / "Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(gate.sha(raw[:109715]), "786de9137c29b9ad1ae50192df15138605d311b8cc9b445b8a55c4a3f12ee283")
        methods = re.findall(rb"func (test\w+)\(", raw)
        self.assertEqual(len(methods), 22)
        self.assertEqual(len(set(methods)), 22)
        self.assertEqual({m.decode() for m in methods}, {c.split("/")[1] for c in gate.PAD + gate.PHONE})
        self.assertEqual((len(gate.PAD), len(gate.PHONE), len(gate.TAB_CASES), len(gate.SPEECH_CASES)), (19, 3, 3, 3))
        self.assertEqual(set(gate.PAD[-6:]), set(gate.TAB_CASES) | set(gate.SPEECH_CASES))
        self.assertIn(gate.FEATURE_JOB, (ROOT / gate.WORKFLOW).read_text(encoding="utf-8"))
        self.assertTrue(set(gate.INTERACTION_DRIVERS) <= set(gate.DRIVERS))

    def test_old_sixteen_case_receipt_cannot_satisfy_twenty_two(self):
        self.fixture.result["executions"]["ipad"]["selectors"] = list(gate.PAD[:13])
        self.reject("Missing/failed/altered native selector set")

    def test_each_new_case_requires_one_actual_passing_outcome(self):
        path = self.fixture.root / "ipad/execution.log"
        original = path.read_text(encoding="utf-8")
        for case in tuple(gate.TAB_CASES) + tuple(gate.SPEECH_CASES):
            line = "Test Case '-[Maktabah-iOSUITests." + case.replace("/", " ") + "]' passed"
            self.assertIn(line, original)
            for outcome in ("missing", "failed", "skipped"):
                with self.subTest(selector=case, outcome=outcome):
                    replacement = "" if outcome == "missing" else line.removesuffix("passed") + outcome
                    path.write_text(original.replace(line, replacement), encoding="utf-8")
                    self.reject("missing/duplicate/foreign executions|Nonpassing raw XCTest outcome")
        path.write_text(original, encoding="utf-8")

    def test_same_book_document_uuid_reuse_rejected(self):
        path, value = self.interaction("same-book-proofs")
        value["duplicate"]["id"] = value["original"]["id"]
        write(path.parent, path.name, value)
        self.reject("Same-book tabs reused one document UUID")

    def test_same_book_cold_restore_anchor_drift_rejected(self):
        path, value = self.interaction("same-book-proofs")
        value["restoredDuplicate"]["activeSourceLocator"] = value["original"]["activeSourceLocator"]
        write(path.parent, path.name, value)
        self.reject("Same-book cold restore changed actual tab preferences")

    def test_same_book_pane_detachment_leak_rejected(self):
        path, value = self.interaction("same-book-proofs")
        value["duplicateInheritedDetachment"] = True
        write(path.parent, path.name, value)
        self.reject("Actual first-tab detachment and duplicate independence are missing")

    def test_missing_native_speech_attachment_rejected(self):
        folder = self.fixture.root / "ipad/speech-proofs"
        value = gate.read(folder, "manifest.json"); value[0]["attachments"] = []
        write(folder, "manifest.json", value)
        self.reject("Missing/duplicate exact native oracle")

    def test_voiceover_current_only_cannot_replace_traversal(self):
        path, value = self.interaction("speech-proofs")
        value["stages"][0]["speech"] = value["stages"][0]["speech"][:1]
        value["stages"][0]["speech"][0]["direction"] = "current"
        write(path.parent, path.name, value)
        self.reject("Actual VoiceOver navigation outputs are missing")

    def test_expected_accessibility_labels_cannot_replace_actual_speech(self):
        path, value = self.interaction("speech-proofs")
        for output in value["stages"][0]["speech"]:
            output["utterance"] = "TEST ONLY unrelated literal output"
        write(path.parent, path.name, value)
        self.reject("Actual VoiceOver did not speak required Study content/control")

    def test_hardware_escape_cannot_be_replaced_with_another_key(self):
        folder = self.fixture.root / "ipad/transports"
        path = folder / "hid-events.jsonl"
        values = [json.loads(line) for line in path.read_bytes().splitlines()]
        values[0]["key"] = 42
        path.write_text("".join(json.dumps(v) + "\n" for v in values), encoding="utf-8")
        self.reject("Study keyboard scope is original HID Escape only")

    def test_foreign_per_case_hid_acknowledgment_rejected(self):
        path, value = self.interaction("hid-attachments")
        value["nonce"] = str(uuid.uuid4())
        write(path.parent, path.name, value)
        self.reject("Original transport events differ from the actual per-case acknowledgments")

    def test_original_interaction_driver_substitution_rejected(self):
        folder = self.fixture.root / "ipad/transports"
        value = gate.read(folder, "RESULT.json")
        value["drivers"][gate.INTERACTION_DRIVERS[0]] = "9" * 64
        write(folder, "RESULT.json", value)
        self.reject("Interaction services are not bound to the exact original drivers")

    def test_unverified_owned_service_cleanup_rejected(self):
        folder = self.fixture.root / "ipad/transports"
        value = gate.read(folder, "RESULT.json"); value["cleanup"]["hid"] = "UNVERIFIED_TEST_ONLY"
        write(folder, "RESULT.json", value)
        self.reject("Original owned interaction service cleanup is unverified")

    def test_real_portable_child_redacts_test_tokens_before_log_and_keeps_exit_status(self):
        # Exercise the actual new log pump with the original redactor methods.
        # No service constructor/start, Apple command or credential is used.
        producer = runpy.run_path(str(ROOT / "Scripts/CI/study-layout-native.py"))
        url_class = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-url-delivery.py"))["NativeURLDelivery"]
        hid_class = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-hid.py"))["HIDComparison"]
        url, hid = object.__new__(url_class), object.__new__(hid_class)
        url.token, hid.token = "TEST_ONLY_URL_SECRET_CONTROL", "TEST_ONLY_HID_SECRET_CONTROL"
        environment = {k: v for k, v in os.environ.items() if k in {"SystemRoot", "SYSTEMROOT", "SYSTEMDRIVE", "PATH"}}
        environment.update(TEST_ONLY_URL=url.token, TEST_ONLY_HID=hid.token)
        path = self.fixture.root / "test-only-child.log"
        command = [sys.executable, "-c", "import os,sys; print(os.environ['TEST_ONLY_URL']); "
                   "print(os.environ['TEST_ONLY_HID'].lower(), file=sys.stderr); print('TEST_ONLY_SAFE_OUTPUT'); sys.exit(7)"]
        code = producer["run_redacted_interaction_command"](command, path, environment,
            [url.redact_evidence, hid.redact_evidence], timeout=30)
        retained = path.read_text(encoding="utf-8")
        self.assertEqual(code, 7)
        self.assertIn("<redacted-url-token>", retained)
        self.assertIn("<redacted-hid-token>", retained)
        self.assertIn("TEST_ONLY_SAFE_OUTPUT", retained)
        self.assertNotIn(url.token.casefold(), retained.casefold())
        self.assertNotIn(hid.token.casefold(), retained.casefold())

    def test_actual_owned_child_timeout_preserves_initiating_error_through_cleanup_fault(self):
        producer = runpy.run_path(str(ROOT / "Scripts/CI/study-layout-native.py"))
        function = producer["run_redacted_interaction_command"]
        original_module = function.__globals__["module"]
        interruption = original_module("runtime27_interruption.py")
        key = "stop_owned_subprocess" if sys.platform == "win32" else "stop_owned_process_group"
        original_stop = interruption[key]
        stops, processes = [], []
        original_popen = subprocess.Popen

        def stop(process, **kwargs):
            stops.append(process.pid)
            if len(stops) == 1:
                raise OSError("TEST_ONLY_INJECTED_CLEANUP_FAULT")
            return original_stop(process, **kwargs)

        def module(name):
            return {**interruption, key: stop} if name == "runtime27_interruption.py" else original_module(name)

        def launch(*args, **kwargs):
            process = original_popen(*args, **kwargs); processes.append(process); return process

        def close_owned():
            for process in processes:
                if process.poll() is None:
                    process.kill(); process.wait(timeout=10)
        self.addCleanup(close_owned)
        with mock.patch.dict(function.__globals__, module=module), mock.patch.object(subprocess, "Popen", side_effect=launch):
            with self.assertRaises(subprocess.TimeoutExpired) as caught:
                function([sys.executable, "-c", "import time; print('TEST_ONLY_CHILD', flush=True); time.sleep(60)"],
                    self.fixture.root / "test-only-timeout.log", os.environ.copy(), [], timeout=0.25)
        self.assertEqual(len(processes), 1)
        self.assertIsNotNone(processes[0].poll())
        self.assertGreaterEqual(len(stops), 2)
        self.assertIn("process_OSError", caught.exception.study_log_cleanup_errors)

    def test_service_interruption_closes_owned_test_children_and_preserves_original_exception(self):
        producer = runpy.run_path(str(ROOT / "Scripts/CI/study-layout-native.py"))
        function = producer["run_original_interactions"]
        root = self.fixture.root / "TEST_ONLY_LIFECYCLE"
        services = []
        interrupt = KeyboardInterrupt("TEST_ONLY_ORIGINAL_INTERRUPTION")
        udid = self.fixture.devices["iPad"]["udid"]

        class TestOnlyService:
            def __init__(self, name):
                self.name = name; self.ready = root / (name + "-ready.json")
                self.processes = []; self.process = None; services.append(self)

            def start(self):
                self.process = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                self.processes.append(self.process)
                transport = "simctl-system-openurl" if self.name == "url" else "idb-real-HID"
                write(root, self.ready.name, {"udid": udid, "transport": transport})
                return ({"TEST_RUNNER_R27_URL_TOKEN": "TEST_ONLY_URL", "TEST_RUNNER_R27_URL_UDID": udid}
                        if self.name == "url" else {"TEST_RUNNER_R27_HID_TOKEN": "TEST_ONLY_HID"})

            def redact_evidence(self, value):
                return value

            def stop(self):
                if self.process is not None and self.process.poll() is None:
                    self.process.terminate(); self.process.wait(timeout=10)
                if self.name == "hid":
                    raise OSError("TEST_ONLY_CLEANUP_RECEIPT_FAILURE")

        def module(name):
            if name == "runtime27-hid.py":
                return {"prepare": lambda path: {"test_only": SCOPE}, "HIDComparison": lambda *args: TestOnlyService("hid")}
            self.assertEqual(name, "runtime27-url-delivery.py")
            return {"NativeURLDelivery": lambda *args: TestOnlyService("url")}

        def interrupted(*args, **kwargs):
            raise interrupt

        def close_owned():
            for service in services:
                if service.process is not None and service.process.poll() is None:
                    service.process.kill(); service.process.wait(timeout=10)
        self.addCleanup(close_owned)
        with mock.patch.dict(function.__globals__, module=module, CORE=root / "core", RAW=root / "raw",
                             container=lambda value: root, run_redacted_interaction_command=interrupted):
            with self.assertRaises(KeyboardInterrupt) as caught:
                function(self.fixture.devices["iPad"], ["TEST_ONLY_NOT_EXECUTED"], root / "never-created.log", {}, 30)
        self.assertIs(caught.exception, interrupt)
        self.assertEqual(len(services), 2)
        self.assertTrue(all(service.process.poll() is not None for service in services))
        receipt = gate.read(root / "core/ipad/transports", "RESULT.json")
        self.assertEqual(receipt["status"], "FAIL")
        self.assertEqual(receipt["error_type"], "KeyboardInterrupt")
        self.assertEqual(receipt["cleanup"], {"url": "STOPPED", "hid": "UNVERIFIED_OSError"})
        self.assertIsNone(receipt["xcodebuild_exit_code"])
        self.assertTrue(caught.exception.study_owned_interaction_failure)

    def test_missing_native_observer_rejected(self):
        del self.fixture.result["executions"]["observer"]
        self.reject("Missing/duplicate Study execution")

    def test_copied_source_observation_cannot_replace_fresh_native(self):
        for p in (self.fixture.root / "source").glob("embedded-original-*"):
            (self.fixture.root / "observer" / p.name.removeprefix("embedded-original-")).write_bytes(p.read_bytes())
        self.reject("replays the source-package")

    def test_foreign_backend_rpc_envelope_rejected(self):
        p = self.fixture.root / "observer/02-source-response.json"
        value = json.loads(p.read_bytes()); value["backendID"] = "sefaria"; write(p.parent, p.name, value)
        observed = gate.read(self.fixture.root, "observer/RESULT.json")
        row = observed["artifacts"][1]; row["responseSHA256"] = gate.digest(p); row["responseBytes"] = p.stat().st_size
        write(self.fixture.root, "observer/RESULT.json", observed)
        self.reject("Foreign/failed/substituted original RPC")

    def test_old_observer_without_navigation_and_second_work_rejected(self):
        observed = gate.read(self.fixture.root, "observer/RESULT.json")
        observed["artifacts"] = [row for row in observed["artifacts"]
            if row["label"] not in {"08-catalog", "09-source-toc", "10-second-target"}]
        write(self.fixture.root, "observer/RESULT.json", observed)
        self.reject("Missing/duplicate/reordered original RPC")

    def test_missing_source_provider_rejected(self):
        source = self.fixture.root / "source"
        oracle = gate.read(source, "study-layout-oracle.json"); oracle["cases"].pop()
        write(source, "study-layout-oracle.json", oracle); self.fixture.reindex_package()
        self.fixture.seal_source_asset()
        self.fixture.result["oracle"] = self.fixture.package["oracle"]
        self.reject("All three genuine providers")

    def test_phone_on_ipad_rejected(self):
        self.fixture.result["executions"]["iphone"]["device"] = self.fixture.devices["iPad"]
        self.reject("Wrong/missing actual device family")

    def test_wrong_ipad_size_rejected(self):
        self.fixture.devices["iPad"]["device_type"]["name"] = "iPad Pro 11-inch TEST ONLY"
        self.reject("requires the actual 13-inch device")

    def test_missing_oracle_attachment_for_one_case_rejected(self):
        p = self.fixture.root / "ipad/oracle-attachments/manifest.json"
        rows = json.loads(p.read_bytes()); rows[3]["attachments"] = []; write(p.parent, p.name, rows)
        self.reject("Missing/duplicate exact native oracle")

    def test_wrong_case_attachment_bytes_rejected(self):
        folder = self.fixture.root / "ipad/oracle-attachments"
        rows = gate.read(folder, "manifest.json")
        (folder / rows[3]["attachments"][0]["exportedFileName"]).write_text('{"test_only":"OTHER"}')
        self.reject("native Study case used another")

    def test_oracle_attachment_newline_change_remains_byte_exact(self):
        folder = self.fixture.root / "ipad/oracle-attachments"
        rows = gate.read(folder, "manifest.json")
        p = folder / rows[0]["attachments"][0]["exportedFileName"]
        p.write_bytes(p.read_bytes().replace(b"\n", b"\r\n"))
        self.reject("native Study case used another")

    def test_cross_case_attachment_reuse_rejected(self):
        folder = self.fixture.root / "ipad/oracle-attachments"
        rows = gate.read(folder, "manifest.json"); rows[1]["attachments"] = rows[0]["attachments"]
        write(folder, "manifest.json", rows)
        self.reject("Reused/wrong-device/failure attachment")

    def test_raw_duplicate_observer_execution_rejected(self):
        p = self.fixture.root / "observer/execution.log"
        raw = p.read_text(); p.write_text(raw.splitlines()[0] + "\n" + raw)
        self.reject("missing/duplicate/foreign executions")

    def test_raw_duplicate_ui_execution_rejected(self):
        p = self.fixture.root / "ipad/execution.log"
        raw = p.read_text(); p.write_text(raw.splitlines()[0] + "\n" + raw)
        self.reject("missing/duplicate/foreign executions")

    def test_skipped_case_rejected(self):
        value = gate.read(self.fixture.root, "iphone/summary.json"); value["skippedTests"] = 1
        write(self.fixture.root, "iphone/summary.json", value)
        self.reject("failed/skipped tests")

    def test_failed_native_observer_rejected(self):
        value = gate.read(self.fixture.root, "observer/summary.json"); value["failedTests"] = 1
        write(self.fixture.root, "observer/summary.json", value)
        self.reject("observer did not pass exactly once")

    def test_changed_original_ui_testrun_rejected(self):
        p = self.fixture.root / "build/ui.xctestrun"; p.write_bytes(p.read_bytes() + b"\n")
        self.reject("test-run file is not an admitted product")

    def test_equal_substituted_product_arrays_rejected(self):
        handoff = gate.read(self.fixture.root, "build/original-handoff.json")
        handoff["products"] = handoff["products"][:-1]
        write(self.fixture.root, "build/original-handoff.json", handoff)
        self.fixture.proof["receipt_sha256"] = gate.digest(self.fixture.root / "build/original-handoff.json")
        write(self.fixture.root, "build/handoff-import.json", self.fixture.proof)
        self.fixture.result["products_before"] = self.fixture.result["products_after"] = handoff["products"]
        self.reject("product inventory differs")

    def test_foreign_successful_build_job_rejected(self):
        self.fixture.job["head_sha"] = "9" * 40
        self.reject("Producer job source/attempt mismatch")

    def test_missing_authenticated_import_rejected(self):
        self.fixture.proof["status"] = "SELF_DECLARED"; write(self.fixture.root, "build/handoff-import.json", self.fixture.proof)
        self.reject("Missing original authenticated import")

    def test_private_original_handoff_accepts_complete_authenticated_closure(self):
        self.fixture.use_private_handoff()
        self.assertEqual(self.fixture.verify()["required_ui_passed"], 22)

    def test_private_index_replacement_rejected(self):
        self.fixture.use_private_handoff()
        value = gate.read(self.fixture.root, "build/private-index.json"); value["producer_job"]["id"] = 999
        write(self.fixture.root, "build/private-index.json", value)
        self.reject("Original private index bytes differ")

    def test_private_source_release_substitution_rejected(self):
        self.fixture.use_private_handoff()
        self.fixture.imported["release"]["target_commitish"] = "9" * 40
        self.reject("draft is published, replaced, or bound")

    def test_private_receipt_asset_replacement_rejected(self):
        self.fixture.use_private_handoff()
        self.fixture.imported["assets"][0]["digest"] = "sha256:" + "9" * 64
        self.reject("Private asset was missing, duplicated or replaced")

    def test_private_missing_part_rejected(self):
        self.fixture.use_private_handoff()
        self.fixture.imported["assets"].pop(1)
        self.reject("Private original handoff closure changed")

    def test_private_part_uploaded_after_producer_rejected(self):
        self.fixture.use_private_handoff()
        self.fixture.imported["assets"][1]["updated_at"] = "2026-11-30T00:15:00+00:00"
        self.reject("outside its successful original producer job")

    def test_unverified_original_source_asset_rejected(self):
        self.fixture.source_asset = None
        self.reject("Missing independently authenticated original source asset")

    def test_source_archive_bytes_changed_rejected(self):
        self.fixture.source_asset["archive"]["sha256"] = "9" * 64
        self.reject("Downloaded original source archive differs")

    def test_source_archive_files_substitution_rejected(self):
        self.fixture.source_asset["files"][0]["sha256"] = "9" * 64
        self.reject("Native source files differ")

    def test_source_release_publication_rejected(self):
        self.fixture.source_asset["release"].update(draft=False, published_at=START)
        self.reject("exact private draft release")

    def test_source_asset_replacement_rejected(self):
        self.fixture.source_asset["assets"][0]["digest"] = "sha256:" + "9" * 64
        self.reject("Actual source asset does not match")

    def test_foreign_raw_artifact_rejected(self):
        self.fixture.raw["workflow_run"]["id"] = 999
        self.reject("Artifact belongs to another source/run")

    def test_source_tree_drift_rejected(self):
        self.fixture.result["source"] = copy.deepcopy(self.fixture.source)
        self.fixture.result["source"]["trees"]["Source"] = "9" * 40
        self.reject("source/test/driver binding differs")

    def test_stale_actual_workflow_metadata_rejected(self):
        with self.assertRaisesRegex(ValueError, "Stale/future"):
            gate.verify_run(self.fixture.run, HEAD, now=datetime.fromisoformat(END) + timedelta(hours=25))

    def test_failed_workflow_metadata_rejected(self):
        self.fixture.run["conclusion"] = "failure"
        with self.assertRaisesRegex(ValueError, "not completed successfully"):
            gate.verify_run(self.fixture.run, HEAD, now=datetime.fromisoformat(END))

    def source_repository(self):
        directory = self.fixture.root / "TEST_ONLY_GIT_SOURCE"
        directory.mkdir()
        def git(*args):
            return subprocess.run(["git", *args], cwd=directory, check=True, capture_output=True)
        git("init", "--quiet")
        (directory / ".gitattributes").write_bytes(b"*.py text eol=lf\n")
        (directory / "control.py").write_bytes(b"# TEST_ONLY_SYNTHETIC_CONTROL_DATA\nvalue = 1\n")
        git("add", ".gitattributes", "control.py")
        git("-c", "user.name=Study Gate Disposable Control", "-c", "user.email=test-only@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Test-only source boundary")
        return directory

    def test_real_git_source_allows_only_checkout_line_ending_difference(self):
        directory = self.source_repository()
        p = directory / "control.py"; p.write_bytes(p.read_bytes().replace(b"\n", b"\r\n"))
        self.assertTrue(gate.unchanged_source_file(directory, "control.py"))

    def test_real_git_source_rejects_content_change_with_crlf(self):
        directory = self.source_repository()
        p = directory / "control.py"; p.write_bytes(p.read_bytes().replace(b"value = 1", b"value = 2").replace(b"\n", b"\r\n"))
        self.assertFalse(gate.unchanged_source_file(directory, "control.py"))

    def test_zip_traversal_rejected_before_extraction(self):
        archive = self.fixture.root / "invalid.zip"
        with zipfile.ZipFile(archive, "x") as z: z.writestr("../outside.json", "{}")
        with self.assertRaisesRegex(ValueError, "Unsafe retained path"):
            gate.extract_archive(archive, self.fixture.root / "unpacked")
        self.assertFalse((self.fixture.root / "unpacked").exists())

    def test_zip_duplicate_casefold_names_rejected(self):
        archive = self.fixture.root / "invalid.zip"
        with zipfile.ZipFile(archive, "x") as z:
            z.writestr("Evidence.json", "{}"); z.writestr("evidence.json", "{}")
        with self.assertRaisesRegex(ValueError, "Duplicate/colliding"):
            gate.extract_archive(archive, self.fixture.root / "unpacked")


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(GateControls)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    print(json.dumps({"scope": SCOPE, "status": "PASS" if result.wasSuccessful() else "FAIL",
        "controls_executed": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
        "native_cases_executed": 0, "release_or_testflight_acceptance": False}, sort_keys=True))
    raise SystemExit(0 if result.wasSuccessful() else 1)
