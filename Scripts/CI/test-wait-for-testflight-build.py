#!/usr/bin/env python3
"""Response-fixture tests only: no Apple access, signing, upload, or device run."""
from __future__ import annotations

import copy
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
import urllib.error
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("testflight_waiter", HERE / "wait-for-testflight-build.py")
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)

BUNDLE = "example.test.app"
VERSION = "1.0.0"
NUMBER = "123"
APP = "app-1"
BUILD = "build-1"
GROUP = "group-1"


def relationship(kind, resource_id):
    return {"data": {"type": kind, "id": resource_id}}


def app():
    return {"type": "apps", "id": APP, "attributes": {"bundleId": BUNDLE, "name": "Fixture"}}


def build():
    return {
        "type": "builds", "id": BUILD,
        "attributes": {"version": NUMBER, "processingState": "VALID", "expired": False,
                       "uploadedDate": "2026-12-01T00:00:00Z"},
        "relationships": {"app": relationship("apps", APP),
                          "preReleaseVersion": relationship("preReleaseVersions", "pr-1"),
                          "buildBetaDetail": relationship("buildBetaDetails", "detail-1")},
    }


def prerelease():
    return {"type": "preReleaseVersions", "id": "pr-1",
            "attributes": {"version": VERSION, "platform": "IOS"}}


def group():
    return {
        "type": "betaGroups", "id": GROUP,
        "attributes": {"name": "Fixture internal", "isInternalGroup": True,
                       "hasAccessToAllBuilds": False},
        "relationships": {"app": relationship("apps", APP)},
    }


def beta_detail():
    return {
        "type": "buildBetaDetails", "id": "detail-1",
        "attributes": {"internalBuildState": "IN_BETA_TESTING"},
        "relationships": {"build": relationship("builds", BUILD)},
    }


class FixtureClient:
    def __init__(self):
        self.apps = [{"data": [app()]}]
        self.builds = [{"data": [build()], "included": [prerelease(), app()]}]
        self.group = group()
        self.detail = beta_detail()
        self.members = [{"data": [{"type": "builds", "id": BUILD}]}]
        self.calls = []

    def get(self, path):
        self.calls.append(path)
        parsed = urlsplit(path)
        page = int(parse_qs(parsed.query).get("cursor", ["0"])[0])
        if parsed.path == "/v1/apps":
            value = self.apps[page]
        elif parsed.path == "/v1/apps/" + APP:
            value = {"data": self.apps[0]["data"][0]}
        elif parsed.path == "/v1/builds":
            value = self.builds[page]
        elif parsed.path == "/v1/betaGroups/" + GROUP:
            value = {"data": self.group}
        elif parsed.path == "/v1/builds/" + BUILD + "/buildBetaDetail":
            value = {"data": self.detail}
        elif parsed.path == "/v1/betaGroups/" + GROUP + "/relationships/builds":
            value = self.members[page]
        else:
            raise AssertionError("Unexpected API fixture endpoint: " + path)
        return copy.deepcopy(value)


class ResponseIdentity(unittest.TestCase):
    def setUp(self):
        self.api = FixtureClient()

    def query(self, **kwargs):
        return MOD.query(self.api, BUNDLE, VERSION, NUMBER, **kwargs)

    def test_exact_unexpired_processing_only_build(self):
        result = self.query()
        self.assertEqual(result["appId"], APP)
        self.assertEqual(result["buildId"], BUILD)
        self.assertEqual(result["bundleId"], BUNDLE)
        self.assertEqual(result["version"], VERSION)
        self.assertEqual(result["buildNumber"], NUMBER)
        self.assertEqual(result["processingState"], "VALID")
        self.assertIs(result["expired"], False)
        self.assertFalse(any("betaGroup" in path for path in self.api.calls))

    def test_explicit_app_id_avoids_collection_lookup_and_retains_group_gates(self):
        result = self.query(app_id=APP, internal_group_id=GROUP,
                            require_group_build_relationship=True)
        self.assertEqual(result["appId"], APP)
        self.assertEqual(result["verificationState"], "VERIFIED")
        self.assertEqual(urlsplit(self.api.calls[0]).path, "/v1/apps/" + APP)
        self.assertFalse(any(urlsplit(path).path == "/v1/apps" for path in self.api.calls))
        self.assertTrue(any("relationships/builds" in path for path in self.api.calls))

    def test_explicit_app_wrong_id_or_bundle_is_rejected_before_build_lookup(self):
        for mutate in (lambda row: row.update(id="wrong-app"),
                       lambda row: row["attributes"].update(bundleId="wrong.bundle")):
            with self.subTest(mutation=mutate):
                self.api = FixtureClient()
                mutate(self.api.apps[0]["data"][0])
                with self.assertRaises(RuntimeError):
                    self.query(app_id=APP)
                self.assertEqual(len(self.api.calls), 1)

    def test_explicit_app_malformed_resource_is_rejected(self):
        for mutate in (lambda row: row.update(type="other"),
                       lambda row: row.pop("attributes")):
            with self.subTest(mutation=mutate):
                self.api = FixtureClient()
                mutate(self.api.apps[0]["data"][0])
                with self.assertRaises(RuntimeError):
                    self.query(app_id=APP)

    def test_explicit_empty_app_id_is_rejected_without_api_access(self):
        for value in ("", " "):
            with self.subTest(value=value), self.assertRaises(RuntimeError):
                self.query(app_id=value)
        self.assertEqual(self.api.calls, [])

    def test_explicit_app_id_does_not_bypass_group_membership(self):
        self.api.members = [{"data": []}]
        result = self.query(app_id=APP, internal_group_id=GROUP,
                            require_group_build_relationship=True)
        self.assertNotEqual(result["verificationState"], "VERIFIED")

    def test_wrong_app_bundle_is_rejected(self):
        self.api.apps[0]["data"][0]["attributes"]["bundleId"] = "wrong.bundle"
        with self.assertRaises(RuntimeError):
            self.query()

    def test_wrong_build_identity_is_rejected(self):
        mutations = [
            lambda row: row["attributes"].update(version="999"),
            lambda row: row["relationships"].update(app=relationship("apps", "wrong-app")),
            lambda row: row["relationships"].pop("app"),
            lambda row: row.update(type="other"),
            lambda row: row.update(id=""),
        ]
        for mutate in mutations:
            with self.subTest(mutation=mutate):
                self.api = FixtureClient()
                mutate(self.api.builds[0]["data"][0])
                with self.assertRaises(RuntimeError):
                    self.query()

    def test_other_marketing_version_and_platform_are_not_selected(self):
        for field, value in (("version", "2.0.0"), ("platform", "MAC_OS")):
            with self.subTest(field=field):
                self.api = FixtureClient()
                self.api.builds[0]["included"][0]["attributes"][field] = value
                self.assertIsNone(self.query())

    def test_missing_prerelease_is_rejected(self):
        self.api.builds[0]["included"] = []
        with self.assertRaises(RuntimeError):
            self.query()

    def test_later_page_is_searched(self):
        self.api.builds.insert(0, {"data": [], "links": {
            "next": "https://api.appstoreconnect.apple.com/v1/builds?cursor=1"}})
        self.assertEqual(self.query()["buildId"], BUILD)

    def test_duplicate_matching_builds_are_rejected_across_pages(self):
        second = copy.deepcopy(self.api.builds[0])
        second["data"][0]["id"] = "second-build"
        self.api.builds[0]["links"] = {"next": "/v1/builds?cursor=1"}
        self.api.builds.append(second)
        with self.assertRaises(RuntimeError):
            self.query()

    def test_second_app_page_is_not_ignored(self):
        second = app()
        second["id"] = "second-app"
        self.api.apps[0]["links"] = {"next": "/v1/apps?cursor=1"}
        self.api.apps.append({"data": [second]})
        with self.assertRaises(RuntimeError):
            self.query()

    def test_external_and_cyclic_pagination_are_rejected(self):
        for target in ("https://outside.invalid/v1/builds", "//outside.invalid/v1/builds",
                       "https://api.appstoreconnect.apple.com@outside.invalid/v1/builds",
                       "/v1/builds?cursor=0"):
            with self.subTest(target=target):
                self.api = FixtureClient()
                self.api.builds[0]["links"] = {"next": target}
                with self.assertRaises(RuntimeError):
                    self.query()
                self.assertFalse(any("outside.invalid" in path for path in self.api.calls))

    def test_malformed_response_is_rejected(self):
        for response in ({}, {"data": {}}, {"data": [None]}, {"data": [build()], "included": {}}):
            with self.subTest(response=response):
                self.api = FixtureClient()
                self.api.builds = [response]
                with self.assertRaises(RuntimeError):
                    self.query()


class ExitReceipts(unittest.TestCase):
    def run_main(self, api=None, group_id=None, client_error=None):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "receipt.json"
            output.write_text('{"processingState":"VALID","stale":true}')
            argv = ["waiter", "--key-path", "/unused/fixture/key", "--key-id", "fixture",
                    "--issuer-id", "fixture", "--bundle-id", BUNDLE, "--version", VERSION,
                    "--build-number", NUMBER, "--output", str(output),
                    "--timeout-seconds", "0", "--interval-seconds", "0"]
            if group_id is not None:
                argv += ["--internal-group-id", group_id]
            with patch.object(MOD.sys, "argv", argv), patch.object(
                MOD, "Client", return_value=api or FixtureClient(), side_effect=client_error
            ), patch.object(MOD.time, "sleep"), patch("sys.stdout", new_callable=io.StringIO):
                code = MOD.main()
            return code, json.loads(output.read_text())

    def test_processing_success_is_not_device_or_group_acceptance(self):
        code, receipt = self.run_main()
        self.assertEqual(code, 0)
        self.assertEqual(receipt["verificationScope"], "PROCESSING_ONLY")
        self.assertIs(receipt["physicalDeviceAcceptance"], False)
        self.assertNotIn("internalGroup", receipt)
        self.assertNotIn("stale", receipt)

    def test_expired_or_missing_expiration_flag_never_passes(self):
        for expired in (True, None, "false", 0):
            with self.subTest(expired=expired):
                api = FixtureClient()
                api.builds[0]["data"][0]["attributes"]["expired"] = expired
                code, receipt = self.run_main(api)
                self.assertEqual(code, 1)
                self.assertNotEqual(receipt["processingState"], "VALID")

    def test_apple_failed_and_invalid_remain_failures(self):
        for state in ("FAILED", "INVALID"):
            with self.subTest(state=state):
                api = FixtureClient()
                api.builds[0]["data"][0]["attributes"]["processingState"] = state
                code, receipt = self.run_main(api)
                self.assertEqual(code, 1)
                self.assertEqual(receipt["processingState"], state)

    def test_waiting_timeout_replaces_stale_receipt(self):
        api = FixtureClient()
        api.builds[0]["data"] = []
        code, receipt = self.run_main(api)
        self.assertEqual(code, 2)
        self.assertEqual(receipt["processingState"], "PROCESSING_TIMEOUT")
        self.assertNotIn("stale", receipt)

    def test_setup_failure_gets_terminal_receipt(self):
        code, receipt = self.run_main(client_error=OSError("synthetic setup error"))
        self.assertEqual(code, 1)
        self.assertEqual(receipt["processingState"], "SETUP_FAILURE")
        self.assertNotIn("stale", receipt)

    def test_bad_response_gets_terminal_receipt(self):
        api = FixtureClient()
        api.builds = [{"data": None}]
        code, receipt = self.run_main(api)
        self.assertEqual(code, 1)
        self.assertEqual(receipt["processingState"], "VERIFICATION_FAILURE")

    def test_explicit_internal_group_and_build_membership(self):
        code, receipt = self.run_main(group_id=GROUP)
        self.assertEqual(code, 0)
        self.assertEqual(receipt["verificationScope"], "INTERNAL_GROUP")
        self.assertEqual(receipt["internalGroup"]["id"], GROUP)
        self.assertEqual(receipt["internalGroup"]["access"], "EXPLICIT_BUILD")
        self.assertEqual(receipt["internalBuildState"], "IN_BETA_TESTING")
        self.assertIs(receipt["physicalDeviceAcceptance"], False)

    def test_all_builds_group_is_recorded_without_assuming_explicit_membership(self):
        api = FixtureClient()
        api.group["attributes"]["hasAccessToAllBuilds"] = True
        api.members = [{"data": []}]
        code, receipt = self.run_main(api, group_id=GROUP)
        self.assertEqual(code, 0)
        self.assertEqual(receipt["internalGroup"]["access"], "ALL_BUILDS")

    def test_required_membership_checks_the_all_builds_group_list(self):
        api = FixtureClient()
        api.group["attributes"]["hasAccessToAllBuilds"] = True
        result = MOD.query(api, BUNDLE, VERSION, NUMBER, internal_group_id=GROUP,
                           require_group_build_relationship=True)
        self.assertEqual(result["verificationState"], "VERIFIED")
        self.assertIs(result["internalGroup"]["buildListed"], True)

    def test_required_membership_waits_for_the_all_builds_group_list(self):
        api = FixtureClient()
        api.group["attributes"]["hasAccessToAllBuilds"] = True
        api.members = [{"data": []}]
        result = MOD.query(api, BUNDLE, VERSION, NUMBER, internal_group_id=GROUP,
                           require_group_build_relationship=True)
        self.assertEqual(result["verificationState"], "WAITING_FOR_INTERNAL_GROUP")
        self.assertIs(result["internalGroup"]["buildListed"], False)

    def test_wrong_group_app_or_external_group_never_passes(self):
        mutations = [
            lambda row: row.update(id="another-group"),
            lambda row: row["attributes"].update(isInternalGroup=False),
            lambda row: row["relationships"].update(app=relationship("apps", "other-app")),
        ]
        for mutate in mutations:
            with self.subTest(mutation=mutate):
                api = FixtureClient()
                mutate(api.group)
                code, receipt = self.run_main(api, group_id=GROUP)
                self.assertEqual(code, 1)
                self.assertNotEqual(receipt["processingState"], "VALID")

    def test_ready_for_testing_does_not_mean_assigned_and_in_testing(self):
        for state in ("READY_FOR_BETA_TESTING", "MISSING_EXPORT_COMPLIANCE",
                      "IN_EXPORT_COMPLIANCE_REVIEW", "PROCESSING"):
            with self.subTest(state=state):
                api = FixtureClient()
                api.detail["attributes"]["internalBuildState"] = state
                code, receipt = self.run_main(api, group_id=GROUP)
                self.assertEqual(code, 2)
                self.assertEqual(receipt["processingState"], "PROCESSING_TIMEOUT")
                self.assertEqual(receipt["lastObservedProcessingState"], "VALID")

    def test_missing_membership_does_not_pass(self):
        api = FixtureClient()
        api.members = [{"data": []}]
        code, receipt = self.run_main(api, group_id=GROUP)
        self.assertEqual(code, 2)
        self.assertNotEqual(receipt["processingState"], "VALID")

    def test_membership_pagination_is_checked(self):
        api = FixtureClient()
        api.members.insert(0, {"data": [], "links": {
            "next": "/v1/betaGroups/" + GROUP + "/relationships/builds?cursor=1"}})
        code, receipt = self.run_main(api, group_id=GROUP)
        self.assertEqual(code, 0)
        self.assertEqual(receipt["internalGroup"]["access"], "EXPLICIT_BUILD")

    def test_permanent_http_error_replaces_stale_success(self):
        api = FixtureClient()
        api.get = lambda path: (_ for _ in ()).throw(
            urllib.error.HTTPError(path, 403, "fixture", {}, io.BytesIO(b"must not be copied")))
        code, receipt = self.run_main(api)
        self.assertEqual(code, 1)
        self.assertEqual(receipt["processingState"], "API_FAILURE")
        self.assertEqual(receipt["httpStatus"], 403)
        self.assertNotIn("must not be copied", json.dumps(receipt))

    def test_transient_http_and_network_errors_timeout_without_success(self):
        for error in (urllib.error.HTTPError("/fixture", 429, "fixture", {}, None),
                      urllib.error.HTTPError("/fixture", 503, "fixture", {}, None),
                      urllib.error.URLError("synthetic network failure")):
            with self.subTest(error=type(error).__name__):
                api = FixtureClient()
                api.get = lambda path: (_ for _ in ()).throw(error)
                code, receipt = self.run_main(api)
                self.assertEqual(code, 2)
                self.assertEqual(receipt["processingState"], "PROCESSING_TIMEOUT")

    def test_apple_null_reverse_link_uses_exact_forward_detail_identity(self):
        api = FixtureClient()
        api.detail["relationships"]["build"]["data"] = None
        code, receipt = self.run_main(api, group_id=GROUP)
        self.assertEqual(code, 0)
        self.assertEqual(receipt["buildBetaDetailId"], "detail-1")

    def test_null_reverse_does_not_allow_wrong_or_missing_forward_identity(self):
        for mutation in ("wrong_detail", "missing_forward"):
            with self.subTest(mutation=mutation):
                api = FixtureClient()
                api.detail["relationships"]["build"]["data"] = None
                if mutation == "wrong_detail":
                    api.detail["id"] = "wrong-detail"
                else:
                    api.builds[0]["data"][0]["relationships"].pop("buildBetaDetail")
                code, receipt = self.run_main(api, group_id=GROUP)
                self.assertEqual(code, 1)
                self.assertNotEqual(receipt["processingState"], "VALID")

    def test_wrong_detail_build_never_passes(self):
        api = FixtureClient()
        api.detail["relationships"]["build"] = relationship("builds", "other-build")
        code, receipt = self.run_main(api, group_id=GROUP)
        self.assertEqual(code, 1)
        self.assertNotEqual(receipt["processingState"], "VALID")


if __name__ == "__main__":
    unittest.main(verbosity=2)
