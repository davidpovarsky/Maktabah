#!/usr/bin/env python3
"""Adversarial policy fixtures and real loopback HTTP controls, NOT native UI evidence."""
import base64
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import re
import runpy
import shutil
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import uuid

import runtime_policy as policy
from foreign_host import Host, LANGUAGES, ThreadingHTTPServer

REPO = Path(__file__).resolve().parents[4]
REVISION = "1" * 40
DEVICE = "11111111-2222-4333-8444-555555555555"
UI_GUARD = runpy.run_path(str(REPO / "tools/verify_xcresult_zero_skips.py"))["verify"]
HOSTED_GUARD = runpy.run_path(str(REPO / "Scripts/CI/verify-hosted-native-xctest.py"))["verify"]


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def raw_result(selector, hosted=False):
    """Synthetic verifier input, kept only in this disposable control directory."""
    name, method = selector.split("/")
    target = "Maktabah-iOSNativeTests" if hosted else "Maktabah-iOSUITests"
    summary = {"result": "Passed", "totalTestCount": 1, "passedTests": 1, "failedTests": 0,
               "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
    tree = {"devices": [{"deviceId": DEVICE, "osVersion": "27.0"}], "testNodes": [{
        "name": target, "nodeType": "Unit test bundle" if hosted else "UI test bundle", "children": [{
            "name": name, "nodeType": "Test Suite", "children": [{"name": method + "()",
                "nodeType": "Test Case", "nodeIdentifier": selector + "()", "result": "Passed"}]}]}]}
    module = target.replace("-", "_")
    log = f"Test Case '-[{module}.{name} {method}]' passed (1.0 seconds).\nExecuted 1 test, with 0 failures\n** TEST EXECUTE SUCCEEDED **\n"
    return summary, tree, log


def synthetic_read_action_witnesses(backend, source):
    """Disposable adversarial gate inputs only; never original corpus/native proof."""
    private_key, private_neighbor, private_related = source["workKey"], "policy-only/neighbor", "policy-only/related"
    key, neighbor, related_key = private_key, private_neighbor, private_related
    if backend == "otzaria":
        key, neighbor, related_key = "book:1", "book:3", "book:2"
        source.update(workKey=key, bookID=1, lineIndex=11)

    def raw(work_key, number):
        position = ({"kind": "legacyLine", "integer": number} if backend == "otzaria"
                    else {"kind": "canonicalRef", "string": work_key + " " + str(number)})
        return {"backend": backend, "workKey": work_key, "position": position}

    def root(work_key):
        return {"backend": backend, "workKey": work_key, "position":
                {"kind": "legacyLine", "integer": 0} if backend == "otzaria"
                else {"kind": "canonicalRef", "string": work_key}}

    def identity(value):
        position = value["position"]
        suffix = ("line:" + str(position["integer"]) if position["kind"] == "legacyLine"
                  else "ref:" + position["string"])
        return {"backend": backend, "workKey": value["workKey"],
                "locator": backend + "|" + value["workKey"] + "|" + suffix}

    source_locator, contents_locator, target_locator = raw(key, 11), raw(key, 5), raw(related_key, 21)
    private_contents = raw(private_key, 5)
    source["locator"] = identity(source_locator)["locator"]
    proofs = []
    if backend == "otzaria":
        for supplied, number, canonical in (
                (private_key, 1, private_key), ("book:1", 1, private_key),
                (private_neighbor, 3, private_neighbor), ("book:2", 2, private_related)):
            canonical_root = "otzaria|" + canonical + "|line:0"
            public_key = "book:" + str(number)
            proofs.append({"suppliedWorkKey": supplied, "expectedBookIdArgument": 0,
                "bookID": number, "canonicalWorkKey": canonical, "canonicalRoot": canonical_root,
                "roundTripBookID": number, "roundTripRoot": canonical_root,
                "publicWorkKey": public_key, "publicRoot": "otzaria|" + public_key + "|line:0",
                "numericRoundTripBookID": number, "numericRoundTripRoot": canonical_root})
    reference_input = "1|11" if backend == "otzaria" else source_locator["position"]["string"]
    catalog = [{"locator": root(private_neighbor)}, {"locator": root(private_key)}]
    public_catalog = [{"locator": root(neighbor)}, {"locator": root(key)}]
    text = source["text"]

    def section(locator):
        return {"locator": locator, "segments": [{"locator": locator, "primaryText": text}]}

    def read(locator):
        digest = hashlib.sha256(text.encode()).hexdigest()
        compact = {"locator": identity(locator)["locator"], "mode": "source",
                   "rawSourceSHA256": digest, "text": text, "sourceSHA256": digest,
                   "projectedText": text, "projectedSHA256": digest}
        return {"locator": identity(locator)["locator"], "resolvedLocator": identity(locator)["locator"],
                "text": text, "sourceSHA256": digest, "compact": compact}

    catalog_sha = hashlib.sha256(b"SYNTHETIC CATALOG; NOT PRODUCTION").hexdigest()
    provider_input = identity(source_locator)["locator"]
    raw_witness = {"catalogSHA256": catalog_sha, "catalogWindow": catalog,
        "originalTOC": [{"locator": private_contents, "title": "POLICY FIXTURE", "children": []}],
        "originalNormalizedLocator": source_locator, "originalProviderInput": provider_input,
        "originalRelationships": [{"locator": target_locator, "title": "POLICY FIXTURE"}],
        "identityProofs": proofs, "contentsSection": section(contents_locator),
        "relatedSection": section(target_locator),
        "contentsRequestedLocator": private_contents, "contentsResolvedLocator": private_contents,
        "contentsNavigation": [], "relatedRequestedLocator": target_locator,
        "relatedResolvedLocator": target_locator, "relatedNavigation": []}
    if backend == "otzaria":
        raw_witness["publicIdentityContract"] = "otzaria-original-book-id-v1"
    encoded = json.dumps(raw_witness, ensure_ascii=False, sort_keys=True)
    actions = {"version": 1,
        "catalog": {"offset": 0, "limit": 2, "totalWorkCount": 3, "workKey": key,
                    "entries": [identity(value["locator"]) for value in public_catalog]},
        "contents": {"limit": 3, "entries": [identity(contents_locator)], "read": read(contents_locator)},
        "reference": {"input": reference_input, "normalizedLocator": identity(source_locator)["locator"],
                      "expected": identity(source_locator)},
        "related": {"limit": 3, "sourceLocator": source["locator"], "originalProviderInput": provider_input,
                    "entries": [identity(target_locator)], "read": read(target_locator)},
        "rawWitnessJSON": encoded, "rawWitnessSHA256": hashlib.sha256(encoded.encode()).hexdigest()}
    return {"readActions": actions, "catalogSHA256": catalog_sha, "originalWork": {"locator": root(private_key)},
            "originalSegment": {"locator": source_locator, "primaryText": text}}


# The retained source fixtures predate the rename from Maktabah to Maayanot. Their bytes are
# checked first, as retained; only then are the renamed types and targets given their present names.
RENAMED = re.compile(r"\b(Otzaria)?Maktabah(?=[A-Z])(?!Background(?:Entities|Intents|Shortcuts)\b|UserDataIntents\b)")


def present_names(text):
    return RENAMED.sub(lambda match: (match[1] or "") + "Maayanot", text)


def original_read_share_metadata():
    path = Path(__file__).parent / "fixtures/r3-read-share-source.json"
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != "26a3ae1edfd41e5e869830247b08a9c576f10d03c4c043734d3d1fffcd889fed":
        raise ValueError("Original Read Share metadata fixture changed")
    value = json.loads(raw)
    if value["sourceRevision"] != "66bbcac6da6919ad7977112038ad6f90e4872ced":
        raise ValueError("Wrong original Read Share source")
    for item in value["files"].values():
        data = item["utf8"].encode()
        if len(data) != item["bytes"] or hashlib.sha256(data).hexdigest() != item["sha256"]:
            raise ValueError("Retained original metadata bytes changed")
    return {**value, "files": {present_names(name): {**item, "utf8": present_names(item["utf8"])}
                               for name, item in value["files"].items()}}


def install_original_read_share_metadata(repo):
    """Copy exact original source only into this control's disposable source view."""
    value = original_read_share_metadata()
    for name, item in value["files"].items():
        target = Path(repo) / name; target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(item["utf8"].encode())
    return json.loads(value["files"][policy.MANIFEST]["utf8"])


def bind_synthetic_share_image(admission, contract, info):
    """Synthetic compiled-image boundary; never native installation evidence."""
    raw = plistlib.dumps(info, fmt=plistlib.FMT_BINARY, sort_keys=True)
    image_path = "PlugIns/MaayanotShare.appex/Info.plist"
    image = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}
    admission["shareSurface"] = {"source": copy.deepcopy(contract), "imagePath": image_path,
        "infoBase64": base64.b64encode(raw).decode(), **image}
    for name in ("builtProducts", "installedProducts"):
        admission[name][image_path] = copy.deepcopy(image)


def synthetic_share_info(repo, contract):
    info = plistlib.loads((Path(repo) / policy.SHARE_INFO).read_bytes())
    info["CFBundleIdentifier"] = contract["bundleIdentifier"]
    info["NSExtension"]["NSExtensionPrincipalClass"] = "MaayanotShare." + contract["principalClass"]
    return info


class PhasePolicyControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="system-policy-control-")
        self.addCleanup(self.temporary.cleanup)
        self.repo = Path(self.temporary.name) / "source"
        self.build = Path(self.temporary.name) / "build"
        self.output = self.build / policy.OUTPUT
        inputs = set(policy.RUNTIME_SOURCES) | {policy.MANIFEST, policy.SELECTION}
        manifest = json.loads((REPO / policy.MANIFEST).read_bytes())
        legacy = None
        if manifest.get("releasePhase") == "R6":
            # Keep exercising the exact preceding contract after the product
            # adds R6; the historical R5 manifest is unchanged. The selection
            # retains the original cases plus six R2 and nine cumulative Read Share journeys.
            raw = (Path(__file__).parent / "fixtures/r5-policy-source.json").read_bytes()
            self.assertEqual(hashlib.sha256(raw).hexdigest(),
                "420fb030cb620669b1ca1c6c87b30366b3e57ddbf2e194746edad8649de2fd7d")
            legacy = json.loads(raw)
            self.assertEqual(legacy["source"], "45622786c57526d9707d80385bcb8a325f70c369")
            legacy = json.loads(present_names(json.dumps(legacy, ensure_ascii=False)))
            manifest = legacy["manifest"]
        if manifest.get("engineSources"):
            inputs.add(manifest["engineSources"])
        inputs.update(item["catalog"] for item in policy.required_catalogs(REPO).values())
        share = policy.share_surface_contract(REPO, manifest)
        if share is not None:
            inputs.update(share["sourceBindings"])
        for relative in inputs:
            path = self.repo / relative; path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / relative, path)
        if legacy is not None:
            write(self.repo / policy.MANIFEST, manifest)
            (self.repo / manifest["engineSources"]).write_text(legacy["engineSources"], encoding="utf-8")
        self.result = self.fixture()

    def retain(self, name, value):
        path = self.output / name
        if isinstance(value, bytes):
            path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(value)
        else:
            write(path, value)
        return policy.record(path, self.build)

    def replace_retained(self, record, value):
        path = self.build / record["path"]
        if isinstance(value, bytes): path.write_bytes(value)
        else: write(path, value)
        record.update(policy.record(path, self.build))

    def fixture(self):
        selection = policy.plan(self.repo)
        admission = {"sourceRevision": REVISION, "simulatorUDID": DEVICE,
            "originalBuildStatus": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "profile": "production",
            "runtimeSources": policy.source_bindings(self.repo), "builtProducts": {"policy-only": "not-a-product"},
            "installedProducts": {"policy-only": "not-a-product"}, "extensionTargets": selection["targets"],
            "corpus": {"databaseSHA256": policy.V40_SHA, "bytes": 4_355_063_808, "bookCount": 8259}}
        share = selection.get("shareSurface")
        if share is not None:
            bind_synthetic_share_image(admission, share, synthetic_share_info(self.repo, share))
        catalogs = {}
        for index, (name, contract) in enumerate(policy.required_catalogs(self.repo).items()):
            catalogs[name] = {"source": contract,
                "compiled": self.retain(f"catalog-{index}.plist", plistlib.dumps(contract["values"]))}
        language = {"identifier": "he", "locale": "he_IL", "direction": "rightToLeft",
                    "actualGlobalLanguages": ["he", "en"], "resourceEvidence": catalogs, "labels": {}}
        if share is not None:
            language["labels"][share["label"]] = catalogs[policy.BUNDLE + ".Share:InfoPlist"]["source"]["values"]["CFBundleDisplayName"]
        result = {"version": 2, "status": "SYSTEM_SURFACES_EXECUTED_PASS", "sourceRevision": REVISION,
            "plan": selection, "simulatorUDID": DEVICE, "osVersion": "27.0",
            "nativeUIAcceptance": True, "fullReleaseAcceptance": False,
            "admission": self.retain("admission.json", admission), "language": self.retain("language.json", language),
            "originalLanguagePreferencesRestored": True, "originalInputs": [], "cases": [],
            "fixtureScope": "Synthetic adversarial verifier input only; NEVER an execution receipt"}
        sources, read_actions = {}, {}
        for backend in policy.BACKENDS:
            text = "שָׁלוֹם שָׁלוֹם — e\u0301"
            sources[backend] = {"backend": backend, "workKey": "policy-only/source", "text": text, "projectedText": text,
                "sourceSHA256": hashlib.sha256(text.encode()).hexdigest(),
                "projectedSHA256": hashlib.sha256(text.encode()).hexdigest()}
            witnesses = synthetic_read_action_witnesses(backend, sources[backend])
            read_actions[backend] = witnesses["readActions"]
            original = {"status": "ORIGINAL_OWNER_INPUT_EXPORTED", "sourceRevision": REVISION,
                "backend": backend, "profile": "production", "preferredLanguages": ["he"], "source": sources[backend], **witnesses}
            summary, tree, log = raw_result(policy.NATIVE_CASE, hosted=True)
            result["originalInputs"].append({"backend": backend,
                "input": self.retain(backend + "/input.json", original),
                "hostedVerification": self.retain(backend + "/hosted.json",
                    HOSTED_GUARD(summary, tree, log, [policy.NATIVE_CASE], expected_device=DEVICE)),
                "hostedRaw": {"summary": self.retain(backend + "/summary.json", summary),
                    "tests": self.retain(backend + "/tests.json", tree),
                    "log": self.retain(backend + "/native.log", log.encode())}})
        for index, case in enumerate(selection["cases"]):
            summary, tree, log = raw_result(case["selector"])
            incoming = {"sourceRevision": REVISION, "simulatorUDID": DEVICE, "phase": selection["phase"],
                "source": sources[case["backend"]], "readActions": read_actions[case["backend"]],
                "language": {"identifier": "he", "labels": copy.deepcopy(language["labels"])}}
            process = {"version": 1, "actualApplicationPath": "/policy/CoreSimulator/Devices/" + DEVICE
                + "/data/Containers/Bundle/Application/policy/Maayanot.app", "error": None,
                "samples": [{"monotonicSeconds": 1, "processes": []}]}
            result["cases"].append({"id": case["id"], "status": "EXECUTED_PASS", "xcodebuildExit": 0,
                "runtimeInput": self.retain(f"case-{index}/input.json", incoming),
                "summary": self.retain(f"case-{index}/summary.json", summary),
                "tests": self.retain(f"case-{index}/tests.json", tree),
                "log": self.retain(f"case-{index}/native.log", log.encode()),
                "attachments": [self.retain(f"case-{index}/fixture.txt", b"POLICY FIXTURE ONLY")],
                "processObservation": self.retain(f"case-{index}/process.json", process)})
        return result


    def replace_original_actions_and_consumers(self, record, original):
        """Synthetic control setup only: join every consumer to an altered oracle."""
        self.replace_retained(record, original)
        for case in self.result["cases"]:
            incoming = json.loads(policy.read_record(self.build, case["runtimeInput"]))
            if incoming["source"]["backend"] == original["backend"]:
                incoming["readActions"] = copy.deepcopy(original["readActions"])
                self.replace_retained(case["runtimeInput"], incoming)

    def verify(self):
        write(self.output / "RESULT.json", self.result)
        return policy.verify_result(self.build, self.repo, REVISION, UI_GUARD, HOSTED_GUARD)

    def test_phase_selection_preserves_earlier_cases_and_all_engines(self):
        manifest = json.loads((self.repo / policy.MANIFEST).read_bytes())
        save_paths = [*policy.share_surface_contract(self.repo, manifest)["sourceBindings"], manifest["engineSources"]]
        saved_bytes = {name: (self.repo / name).read_bytes() for name in save_paths}
        for phase, count in [("R2", 12), ("R3", 24), ("R4", 30), ("R5", 44)]:
            if phase in ("R3", "R4"):
                document = install_original_read_share_metadata(self.repo)
                if phase == "R4":
                    # Synthetic phase composition, retaining both actual target rows.
                    document["targets"].append(next(row for row in manifest["targets"]
                                                     if row["name"] == "MaayanotSpotlightPreview"))
            else:
                for name, value in saved_bytes.items(): (self.repo / name).write_bytes(value)
                document = copy.deepcopy(manifest)
                document["targets"] = [r for r in document["targets"] if r["name"] in policy.PHASE_TARGETS[phase]]
            write(self.repo / policy.MANIFEST, document)
            actual = policy.plan(self.repo)
            self.assertEqual((actual["phase"], len(actual["cases"])), (phase, count))
            self.assertTrue(all(int(r["phase"][1:]) <= int(phase[1:]) for r in actual["cases"]))
            budget = policy.orchestration_budget(self.repo)
            expected = {"R2": 24_840, "R3": 41_040, "R4": 49_140, "R5": 67_800}
            self.assertEqual(budget["additionalSeconds"], expected[phase])
            self.assertEqual(budget["caseCount"], count)

    def test_original_read_and_save_metadata_disambiguate_identical_target_sets(self):
        save = policy.plan(self.repo)
        self.assertEqual((save["phase"], save["shareSurface"]["role"], save["shareSurface"]["label"]),
                         ("R5", "Save", "saveTitle"))
        save_manifest = json.loads((self.repo / policy.MANIFEST).read_bytes())
        read_manifest = install_original_read_share_metadata(self.repo)
        read = policy.plan(self.repo)
        self.assertEqual((read["phase"], len(read["cases"]), read["shareSurface"]["role"], read["shareSurface"]["label"]),
                         ("R3", 24, "Read", "readTitle"))
        # Explicit synthetic composition of the original Read target with the
        # already original Spotlight row; no R4 native result is manufactured.
        read_manifest["targets"].append(next(row for row in save_manifest["targets"]
                                             if row["name"] == "MaayanotSpotlightPreview"))
        write(self.repo / policy.MANIFEST, read_manifest)
        preview = policy.plan(self.repo)
        self.assertEqual(set(preview["targets"]), set(save["targets"]))
        self.assertEqual((preview["phase"], len(preview["cases"])), ("R4", 30))

    def test_read_source_rejects_mixed_principal_membership_catalog_and_activation(self):
        changes = (
            lambda manifest, info: info["NSExtension"].update(NSExtensionPrincipalClass="$(PRODUCT_MODULE_NAME).OtherController"),
            lambda manifest, info: info["NSExtension"].update(NSExtensionPrincipalClass="$(PRODUCT_MODULE_NAME).MaayanotSaveShareViewController"),
            lambda manifest, info: next(row for row in manifest["targets"] if row["name"] == "MaayanotShare")["sources"].remove(
                policy.SHARE_ROLES["MaayanotShareViewController"]["sources"][0]),
            lambda manifest, info: next(row for row in manifest["targets"] if row["name"] == "MaayanotShare")["sources"].append(
                policy.SHARE_ROLES["MaayanotSaveShareViewController"]["sources"][2]),
            lambda manifest, info: next(row for row in manifest["targets"] if row["name"] == "MaayanotShare")["resources"].append(
                policy.SHARE_RESOURCE_ROOT + "Save/InfoPlist.xcstrings"),
            lambda manifest, info: info["NSExtension"].update(NSExtensionPointIdentifier="com.apple.ui-services"),
            lambda manifest, info: info["NSExtension"]["NSExtensionAttributes"].update(NSExtensionActivationRule="TRUEPREDICATE"),
            lambda manifest, info: info["NSExtension"]["NSExtensionAttributes"]["NSExtensionActivationRule"].update(
                NSExtensionActivationSupportsWebURLWithMaxCount=True),
            lambda manifest, info: next(row for row in manifest["targets"] if row["name"] == "MaayanotShare").update(profileKey="ACTION"),
        )
        for change in changes:
            with self.subTest(change=change):
                manifest = install_original_read_share_metadata(self.repo)
                info = plistlib.loads((self.repo / policy.SHARE_INFO).read_bytes())
                change(manifest, info)
                write(self.repo / policy.MANIFEST, manifest)
                (self.repo / policy.SHARE_INFO).write_bytes(plistlib.dumps(info))
                with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_compiled_share_role_is_bound_to_source_and_exact_installed_image(self):
        for role in ("Save", "Read"):
            if role == "Read": install_original_read_share_metadata(self.repo)
            selected = policy.plan(self.repo); contract = selected["shareSurface"]
            actual = synthetic_share_info(self.repo, contract)
            original = {"builtProducts": {}, "installedProducts": {}}
            bind_synthetic_share_image(original, contract, actual)
            policy.verify_share_surface_admission(original, selected)
            changes = (
                lambda info: info.update(CFBundleIdentifier=policy.BUNDLE + ".Action"),
                lambda info: info["NSExtension"].update(NSExtensionPrincipalClass="ForeignModule." + contract["principalClass"]),
                lambda info: info["NSExtension"].update(NSExtensionPrincipalClass="MaayanotShare." +
                    ("MaayanotShareViewController" if role == "Save" else "MaayanotSaveShareViewController")),
                lambda info: info["NSExtension"].update(NSExtensionPointIdentifier="com.apple.ui-services"),
                lambda info: info["NSExtension"]["NSExtensionAttributes"].update(NSExtensionJavaScriptPreprocessingFile="Other"),
                lambda info: info["NSExtension"]["NSExtensionAttributes"]["NSExtensionActivationRule"].update(
                    NSExtensionActivationSupportsWebURLWithMaxCount=True),
            )
            for change in changes:
                with self.subTest(role=role, change=change):
                    info = copy.deepcopy(actual); change(info)
                    admission = {"builtProducts": {}, "installedProducts": {}}
                    # Keep the synthetic image digest internally correct so the
                    # actual principal/capability check, not a stale hash, refuses.
                    bind_synthetic_share_image(admission, contract, info)
                    with self.assertRaises(ValueError): policy.verify_share_surface_admission(admission, selected)

    def test_final_gate_requires_the_installed_share_proof(self):
        record = self.result["admission"]
        original = json.loads(policy.read_record(self.build, record))
        changes = (
            lambda value: value.pop("shareSurface"),
            lambda value: value["shareSurface"].update(infoBase64="not base64"),
            lambda value: value["shareSurface"].update(sha256="0" * 64),
            lambda value: value["shareSurface"].update(imagePath="Other.appex/Info.plist"),
            lambda value: value["shareSurface"]["source"].update(role="Read"),
            lambda value: value["builtProducts"].pop(value["shareSurface"]["imagePath"]),
            lambda value: value["installedProducts"].pop(value["shareSurface"]["imagePath"]),
        )
        for change in changes:
            value = copy.deepcopy(original); change(value); self.replace_retained(record, value)
            with self.assertRaises(ValueError): self.verify()

    def test_share_role_label_is_bound_in_language_and_each_runtime_input(self):
        label = self.result["plan"]["shareSurface"]["label"]
        record = self.result["language"]
        original = json.loads(policy.read_record(self.build, record))
        value = copy.deepcopy(original); value["labels"][label] = "wrong principal title"
        self.replace_retained(record, value)
        with self.assertRaisesRegex(ValueError, "display-name label"): self.verify()
        self.replace_retained(record, original)
        record = self.result["cases"][0]["runtimeInput"]
        value = json.loads(policy.read_record(self.build, record)); value["language"]["labels"][label] = "substituted title"
        self.replace_retained(record, value)
        with self.assertRaisesRegex(ValueError, "different original input"): self.verify()

    def test_source_principal_inputs_are_bound_without_production_fixture_dependency(self):
        selected = policy.plan(self.repo)
        inputs = set(policy.runtime_sources(self.repo))
        self.assertTrue(set(selected["shareSurface"]["sourceBindings"]) <= inputs)
        self.assertFalse(any("/fixtures/" in name for name in inputs))
        path = self.repo / policy.SHARE_ROLES["MaayanotSaveShareViewController"]["sources"][0]
        path.write_bytes(path.read_bytes() + b"\n// synthetic stale source control\n")
        with self.assertRaisesRegex(ValueError, "stale source"): self.verify()

    def test_main_only_remains_original_without_additional_evidence(self):
        (self.repo / policy.MANIFEST).unlink()
        self.assertIsNone(policy.plan(self.repo))
        self.assertEqual(policy.orchestration_budget(self.repo)["additionalSeconds"], 0)
        self.assertEqual(self.verify(), {"status": "NOT_APPLICABLE_MAIN_ONLY", "additional_ui_executed": 0})

    def test_optional_recording_cannot_be_required_from_main_evidence(self):
        case = self.result["cases"][0]
        video = self.retain("case-0/optional.mp4", b"POLICY FIXTURE, NOT A RECORDING")
        case["attachments"].append(video)
        with self.assertRaisesRegex(ValueError, "separate original captures"):
            self.verify()
        case["attachments"].remove(video)
        case["optionalRecordings"] = {"artifact": "runtime27-release-production-captures", "files": [video]}
        (self.build / video["path"]).unlink()
        self.assertEqual(self.verify()["status"], "SYSTEM_SURFACES_EXECUTED_PASS")

    def test_complete_synthetic_contract_only_qualifies_policy(self):
        self.assertEqual(self.verify()["additional_ui_executed"], 44)


    def test_read_share_selection_requires_authored_three_engine_rows(self):
        original = json.loads((self.repo / policy.SELECTION).read_bytes())
        authored = (REPO / "Maktabah-iOSUITests/SystemIntegrationShareAcceptanceTests.swift").read_text()
        self.assertEqual(len(policy.READ_SHARE_CASES), 3)
        for selector, allowance in policy.READ_SHARE_CASES:
            self.assertIn("func " + selector.split("/", 1)[1] + "()", authored)
            index = next(i for i, row in enumerate(original["cases"]) if row["selector"] == selector)
            self.assertEqual(original["cases"][index], {"phase": "R3", "selector": selector,
                "allowanceSeconds": allowance, "backends": list(policy.BACKENDS)})
            for change in ("missing", "duplicate", "selector", "phase", "backend", "backend-order", "allowance"):
                with self.subTest(selector=selector, change=change):
                    value = copy.deepcopy(original)
                    if change == "missing": value["cases"].pop(index)
                    elif change == "duplicate": value["cases"].append(copy.deepcopy(value["cases"][index]))
                    elif change == "selector": value["cases"][index]["selector"] += "Altered"
                    elif change == "phase": value["cases"][index]["phase"] = "R5"
                    elif change == "backend": value["cases"][index]["backends"].pop()
                    elif change == "backend-order": value["cases"][index]["backends"].reverse()
                    else: value["cases"][index]["allowanceSeconds"] -= 1
                    write(self.repo / policy.SELECTION, value)
                    with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_every_cumulative_read_share_execution_is_required(self):
        original = copy.deepcopy(self.result)
        selectors = {selector for selector, _ in policy.READ_SHARE_CASES}
        identifiers = [case["id"] for case in original["plan"]["cases"] if case["selector"] in selectors]
        self.assertEqual(len(identifiers), 9)
        for identifier in identifiers:
            with self.subTest(identifier=identifier):
                self.result = copy.deepcopy(original)
                self.result["cases"] = [case for case in self.result["cases"] if case["id"] != identifier]
                with self.assertRaisesRegex(ValueError, "absent or duplicated"): self.verify()

    def test_read_share_compact_oracle_is_required_and_source_bound(self):
        # The positive input and all mutated records are synthetic policy controls.
        # Rebind every consumer to the same altered native record: a later generic
        # input mismatch must not conceal a missing compact-oracle admission check.
        self.assertEqual(self.verify()["phase"], "R5")
        for observation in self.result["originalInputs"]:
            record = observation["input"]
            original = json.loads(policy.read_record(self.build, record))
            for journey in ("contents", "related"):
                for change in ("missing", "null", "mode", "locator", "raw-source", "text", "projection",
                               "empty-text", "empty-projection", "unbounded-text"):
                    with self.subTest(backend=observation["backend"], journey=journey, change=change):
                        value = copy.deepcopy(original)
                        read = value["readActions"][journey]["read"]
                        compact = read["compact"]
                        if change == "missing": read.pop("compact")
                        elif change == "null": read["compact"] = None
                        elif change == "mode": compact["mode"] = "translation"
                        elif change == "locator": compact["locator"] = "other|work|ref:outside"
                        elif change == "raw-source": compact["rawSourceSHA256"] = "0" * 64
                        elif change == "text": compact["text"] += " changed"
                        elif change == "projection": compact["projectedText"] += " changed"
                        elif change == "empty-text": compact["text"] = ""
                        elif change == "empty-projection": compact["projectedText"] = ""
                        else:
                            compact["text"] = "X" * 65_537
                            compact["sourceSHA256"] = hashlib.sha256(compact["text"].encode()).hexdigest()
                        self.replace_original_actions_and_consumers(record, value)
                        try:
                            with self.assertRaisesRegex(ValueError, "compact"): self.verify()
                        finally:
                            self.replace_original_actions_and_consumers(record, original)

    def test_compact_oracle_requires_the_exact_unique_focused_original_segment(self):
        record = self.result["originalInputs"][0]["input"]
        original = json.loads(policy.read_record(self.build, record))
        self.assertEqual(original["backend"], "otzaria")
        for journey in ("contents", "related"):
            for change in ("different-existing-segment", "duplicate-focused-segment"):
                with self.subTest(journey=journey, change=change):
                    value = copy.deepcopy(original)
                    actions = value["readActions"]
                    raw = json.loads(actions["rawWitnessJSON"])
                    section = raw[journey + "Section"]
                    extra = copy.deepcopy(section["segments"][0])
                    if change == "different-existing-segment":
                        extra["locator"]["position"]["integer"] += 1
                        compact = actions[journey]["read"]["compact"]
                        compact["locator"] = "otzaria|" + extra["locator"]["workKey"] + "|line:" + str(
                            extra["locator"]["position"]["integer"])
                        # Same genuine control bytes/hash in a different actual
                        # section segment must not substitute for the focused one.
                    section["segments"].append(extra)
                    encoded = json.dumps(raw, ensure_ascii=False, sort_keys=True)
                    actions.update(rawWitnessJSON=encoded, rawWitnessSHA256=hashlib.sha256(encoded.encode()).hexdigest())
                    self.replace_original_actions_and_consumers(record, value)
                    expected = ("ambiguous duplicate segments" if change == "duplicate-focused-segment"
                                else "compact")
                    try:
                        with self.assertRaisesRegex(ValueError, expected): self.verify()
                    finally:
                        self.replace_original_actions_and_consumers(record, original)

    def test_r2_omission_does_not_allow_invalid_present_compact_or_share_omission(self):
        record = self.result["originalInputs"][0]["input"]
        original = json.loads(policy.read_record(self.build, record))
        for journey in ("contents", "related"):
            original["readActions"][journey]["read"].pop("compact")
        self.assertEqual(policy.validate_read_action_inputs(original), original["readActions"])
        with self.assertRaisesRegex(ValueError, "compact"):
            policy.validate_read_action_inputs(original, require_compact=True)
        # Optional for a preceding R2 source does not permit malformed fields
        # that a newer exporter explicitly supplies.
        original["readActions"]["contents"]["read"]["compact"] = {"mode": "translation"}
        with self.assertRaisesRegex(ValueError, "compact"):
            policy.validate_read_action_inputs(original)

    def test_read_action_selection_requires_both_exact_three_engine_rows(self):
        original = json.loads((self.repo / policy.SELECTION).read_bytes())
        for selector in policy.READ_ACTION_SELECTORS:
            index = next(i for i, row in enumerate(original["cases"]) if row["selector"] == selector)
            for change in ("missing", "duplicate", "phase", "backend", "allowance"):
                with self.subTest(selector=selector, change=change):
                    value = copy.deepcopy(original)
                    if change == "missing": value["cases"].pop(index)
                    elif change == "duplicate": value["cases"].append(copy.deepcopy(value["cases"][index]))
                    elif change == "phase": value["cases"][index]["phase"] = "R3"
                    elif change == "backend": value["cases"][index]["backends"].pop()
                    else: value["cases"][index]["allowanceSeconds"] = 239
                    write(self.repo / policy.SELECTION, value)
                    with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_each_new_read_action_execution_is_required(self):
        original = copy.deepcopy(self.result)
        new_ids = [case["id"] for case in original["plan"]["cases"]
                   if case["selector"] in policy.READ_ACTION_SELECTORS]
        self.assertEqual(len(new_ids), 6)
        for identifier in new_ids:
            with self.subTest(identifier=identifier):
                self.result = copy.deepcopy(original)
                self.result["cases"] = [case for case in self.result["cases"] if case["id"] != identifier]
                with self.assertRaisesRegex(ValueError, "absent or duplicated"): self.verify()

    def test_original_read_action_witnesses_are_mandatory_and_not_relabelled(self):
        record = self.result["originalInputs"][0]["input"]
        original = json.loads(policy.read_record(self.build, record))
        changes = [
            lambda v: v.pop("readActions"),
            lambda v: v.update(readActions=None),
            lambda v: v["readActions"].update(version=0),
            lambda v: v["readActions"].update(rawWitnessSHA256="0" * 64),
            lambda v: v["readActions"]["catalog"].update(entries=[]),
            lambda v: v["readActions"]["catalog"].update(offset=-1),
            lambda v: v["readActions"]["contents"].update(entries=[]),
            lambda v: v["readActions"]["reference"]["expected"].update(workKey="relabeled"),
            lambda v: v["readActions"]["related"].update(entries=[]),
            lambda v: v["readActions"]["related"]["entries"][0].update(backend="sefaria"),
            lambda v: v["readActions"]["related"]["read"].update(text="substituted"),
            lambda v: v["readActions"]["contents"]["read"].update(locator="different"),
        ]
        for change in changes:
            with self.subTest(change=change):
                value = copy.deepcopy(original); change(value); self.replace_retained(record, value)
                with self.assertRaises(ValueError): self.verify()

    def test_raw_original_records_and_numeric_identity_proofs_cannot_be_substituted(self):
        record = self.result["originalInputs"][0]["input"]
        original = json.loads(policy.read_record(self.build, record))
        changes = [
            lambda v: v.update(catalogSHA256="0" * 64),
            lambda v: v.update(catalogWindow=[]),
            lambda v: v.update(originalTOC=[]),
            lambda v: v.update(originalRelationships=[]),
            lambda v: v.update(identityProofs=[]),
            lambda v: v["identityProofs"][0].update(expectedBookIdArgument=1),
            lambda v: v["identityProofs"][0].update(roundTripBookID=99),
            lambda v: v["identityProofs"][0].update(roundTripRoot="otzaria|foreign|line:0"),
            lambda v: v["identityProofs"][0].update(bookID=99, roundTripBookID=99),
            lambda v: v["relatedSection"].update(segments=[]),
        ]
        for change in changes:
            with self.subTest(change=change):
                value = copy.deepcopy(original)
                raw = json.loads(value["readActions"]["rawWitnessJSON"]); change(raw)
                encoded = json.dumps(raw, ensure_ascii=False, sort_keys=True)
                value["readActions"].update(rawWitnessJSON=encoded,
                    rawWitnessSHA256=hashlib.sha256(encoded.encode()).hexdigest())
                self.replace_original_actions_and_consumers(record, value)
                with self.assertRaises(ValueError): self.verify()

    def test_public_identity_proof_is_required_when_all_consumers_agree(self):
        record = next(row["input"] for row in self.result["originalInputs"] if row["backend"] == "otzaria")
        original = json.loads(policy.read_record(self.build, record))
        changes = [
            lambda raw: raw.pop("publicIdentityContract"),
            lambda raw: raw["identityProofs"][0].update(numericRoundTripBookID=99),
            lambda raw: raw["identityProofs"][0].update(
                numericRoundTripRoot=raw["identityProofs"][0]["publicRoot"]),
            lambda raw: raw["identityProofs"].append(copy.deepcopy(raw["identityProofs"][0])),
            lambda raw: raw["contentsRequestedLocator"].update(workKey="book:999"),
            lambda raw: raw["contentsNavigation"].append(
                {"locator": copy.deepcopy(raw["contentsResolvedLocator"]), "title": "invented"}),
        ]
        for change in changes:
            with self.subTest(change=change):
                value = copy.deepcopy(original)
                raw = json.loads(value["readActions"]["rawWitnessJSON"])
                change(raw)
                encoded = json.dumps(raw, ensure_ascii=False, sort_keys=True)
                value["readActions"].update(rawWitnessJSON=encoded,
                    rawWitnessSHA256=hashlib.sha256(encoded.encode()).hexdigest())
                self.replace_original_actions_and_consumers(record, value)
                with self.assertRaises(ValueError) as caught:
                    self.verify()
                self.assertNotIn("different original input", str(caught.exception))

    def test_runtime_input_must_carry_exact_original_read_action_witness(self):
        record = self.result["cases"][0]["runtimeInput"]
        original = json.loads(policy.read_record(self.build, record))
        def alter_compact(value, field):
            compact = value["readActions"]["contents"]["read"]["compact"]
            compact[field] += " substituted"
            digest_key = "sourceSHA256" if field == "text" else "projectedSHA256"
            compact[digest_key] = hashlib.sha256(compact[field].encode()).hexdigest()
        for change in (lambda v: v.pop("readActions"),
                       lambda v: v["readActions"]["reference"].update(input="substitute"),
                       lambda v: v["readActions"]["catalog"].update(offset=1),
                       lambda v: alter_compact(v, "text"),
                       lambda v: alter_compact(v, "projectedText")):
            value = copy.deepcopy(original); change(value); self.replace_retained(record, value)
            with self.assertRaisesRegex(ValueError, "different original input"): self.verify()

    def test_missing_duplicate_or_later_phase_case_is_rejected(self):
        original = copy.deepcopy(self.result)
        for edit in [lambda r: r["cases"].pop(), lambda r: r["cases"].append(copy.deepcopy(r["cases"][0])),
                     lambda r: r["plan"].update(phase="R2"),
                     lambda r: r.update(failedCases=[{"status": "FAIL"}])]:
            with self.subTest(edit=edit):
                self.result = copy.deepcopy(original); edit(self.result)
                with self.assertRaises(ValueError): self.verify()

    def test_unavailable_backend_cannot_be_hidden_by_other_backends(self):
        self.result["originalInputs"].pop()
        with self.assertRaises(ValueError): self.verify()

    def test_wrong_source_product_or_corpus_is_rejected(self):
        record = self.result["admission"]
        original = json.loads(policy.read_record(self.build, record))
        changes = [("sourceRevision", "2" * 40), ("installedProducts", {}), ("profile", "miniTest10"),
                   ("runtimeSources", {}), ("corpus", {"databaseSHA256": policy.V40_SHA, "bookCount": 10}),
                   ("extensionTargets", ["MaayanotSystemIntents"])]
        for key, value in changes:
            with self.subTest(key=key):
                self.replace_retained(record, {**original, key: value})
                with self.assertRaises(ValueError): self.verify()

    def test_compiled_language_must_match_original_catalog_values(self):
        record = self.result["language"]
        original = json.loads(policy.read_record(self.build, record))
        for edit in [lambda v: v.update(actualGlobalLanguages=["en"]),
                     lambda v: v.update(direction="leftToRight"),
                     lambda v: v.update(resourceEvidence={})]:
            value = copy.deepcopy(original); edit(value); self.replace_retained(record, value)
            with self.assertRaises(ValueError): self.verify()
        self.replace_retained(record, original)
        name = next(iter(original["resourceEvidence"]))
        evidence = original["resourceEvidence"][name]["compiled"]
        wrong = plistlib.loads(policy.read_record(self.build, evidence))
        wrong[next(iter(wrong))] = "Wrong compiled translation"
        self.replace_retained(evidence, plistlib.dumps(wrong)); self.replace_retained(record, original)
        with self.assertRaises(ValueError): self.verify()

    def test_raw_ui_fail_skip_wrong_device_and_unit_bundle_rejected(self):
        case = self.result["cases"][0]
        for field, key, value in [("summary", "result", "Failed"), ("summary", "skippedTests", 1),
                                  ("tests", "devices", [{"deviceId": "other", "osVersion": "27.0"}]),
                                  ("tests", "testNodes", [{"name": "Maktabah-iOSNativeTests", "nodeType": "Unit test bundle"}])]:
            record = case[field]; original = policy.read_record(self.build, record)
            self.replace_retained(record, {**json.loads(original), key: value})
            with self.assertRaises(ValueError): self.verify()
            self.replace_retained(record, original)

    def test_hosted_log_or_ui_log_cannot_be_replaced_with_build_success(self):
        for record in [self.result["originalInputs"][0]["hostedRaw"]["log"], self.result["cases"][0]["log"]]:
            original = policy.read_record(self.build, record)
            self.replace_retained(record, b"** TEST BUILD SUCCEEDED **\n")
            with self.assertRaises(ValueError): self.verify()
            self.replace_retained(record, original)

    def test_missing_process_capture_or_unrestored_preferences_rejected(self):
        self.result["originalLanguagePreferencesRestored"] = False
        with self.assertRaises(ValueError): self.verify()
        self.result["originalLanguagePreferencesRestored"] = True
        del self.result["cases"][0]["processObservation"]
        with self.assertRaises(ValueError): self.verify()

    def test_source_byte_change_cannot_hide_behind_prepared_input(self):
        record = self.result["cases"][0]["runtimeInput"]
        value = json.loads(policy.read_record(self.build, record))
        value["source"]["text"] += " changed"
        self.replace_retained(record, value)
        with self.assertRaises(ValueError): self.verify()

    def test_record_path_escape_and_changed_bytes_rejected(self):
        record = self.result["cases"][0]["log"]
        for path in ["../outside", "/absolute", "a\\b"]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                policy.read_record(self.build, {**record, "path": path})
        (self.build / record["path"]).write_bytes(b"changed")
        with self.assertRaises(ValueError): self.verify()


class ForeignDocumentControls(unittest.TestCase):
    def test_real_loopback_unicode_oversized_and_hebrew_document(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), Host); server.fixture_language = "he"
        thread = threading.Thread(target=server.serve_forever, daemon=True); thread.start()
        try:
            origin = "http://127.0.0.1:" + str(server.server_address[1])
            for kind in ["normal", "oversized"]:
                token = str(uuid.uuid4())
                with urllib.request.urlopen(origin + "/case/" + token + ".json?kind=" + kind, timeout=5) as response:
                    document = json.load(response)
                with urllib.request.urlopen(document["url"], timeout=5) as response:
                    page = response.read().decode()
                self.assertIn('lang="he" dir="rtl"', page)
                self.assertIn(LANGUAGES["he"]["select"], page)
                self.assertIn("e\u0301", document["note"])
                self.assertIn("👩🏽‍💻", document["note"])
                self.assertIn(token, document["note"])
                self.assertLess(len(document["note"].encode()), 256 * 1024)
                if kind == "oversized": self.assertGreater(len(document["note"].encode()), 65_536)
            with self.assertRaises(urllib.error.HTTPError):
                urllib.request.urlopen(origin + "/case/not-a-token", timeout=5)
        finally:
            server.shutdown(); server.server_close(); thread.join(timeout=5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
