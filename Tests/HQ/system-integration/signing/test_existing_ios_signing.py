"""Profile selection controls; synthetic metadata is not signed-product proof."""
import copy
import contextlib
from functools import partial
import hashlib
import importlib.util
import io
import json
import plistlib
import sys
import tempfile
import unittest
from datetime import datetime
from pathlib import Path
from unittest import mock


ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import existing_ios_signing as signing

TEAM = "NA6HPWARQ2"
BUNDLE = "com.itorah.maayanot"
CONTAINER = "iCloud." + BUNDLE
GROUPS = ["group." + BUNDLE, "group.com.itorah.shared"]
CERT = b"synthetic-public-certificate-for-policy-controls-only"
IDENTITY = {"sha1": hashlib.sha1(CERT).hexdigest().upper()}
DECLARED = {"com.apple.security.application-groups": GROUPS}


def profile(uuid="11111111-1111-1111-1111-111111111111", year=2099):
    return {"UUID": uuid, "Name": "App Store fixture", "TeamIdentifier": [TEAM],
            "ExpirationDate": datetime(year, 1, 1), "DeveloperCertificates": [CERT],
            "Entitlements": {"application-identifier": TEAM + "." + BUNDLE,
                "com.apple.developer.team-identifier": TEAM, "get-task-allow": False,
                "com.apple.security.application-groups": GROUPS,
                "com.apple.developer.icloud-container-identifiers": [CONTAINER],
                "com.apple.developer.icloud-services": ["CloudKit", "CloudDocuments"],
                "com.apple.developer.ubiquity-container-identifiers": [CONTAINER],
                "com.apple.developer.ubiquity-kvstore-identifier": TEAM + "." + BUNDLE,
                "aps-environment": "production"}}


def choose(rows):
    return signing.choose_profile([Path(p) for p in rows], DECLARED, IDENTITY, TEAM, BUNDLE,
                                  CONTAINER, decoder=lambda p: rows[str(p)])


class ExistingSigningTests(unittest.TestCase):
    def test_valid_profile_uses_existing_certificate_and_original_services(self):
        selected, refused = choose({"existing": (profile(), "a" * 64)})
        self.assertEqual(selected["certificateSHA1"], IDENTITY["sha1"])
        self.assertEqual(selected["groups"], sorted(GROUPS))
        self.assertEqual(refused, [])

    def test_latest_expiry_and_duplicate_installed_copy_are_deterministic(self):
        older = profile("22222222-2222-2222-2222-222222222222", 2098)
        rows = {"z-modern": (profile(), "a" * 64), "a-legacy": (profile(), "a" * 64),
                "older": (older, "b" * 64)}
        selected, refused = choose(rows)
        self.assertEqual(selected["sourcePath"], "a-legacy")
        self.assertEqual(selected["expirationDate"], "2099-01-01T00:00:00+00:00")
        self.assertEqual(refused, [])

    def test_wrong_team_certificate_expiry_type_and_groups_cannot_be_reused(self):
        variants = []
        for mutate in [lambda p: p.update(TeamIdentifier=["OTHER"]),
                       lambda p: p.update(DeveloperCertificates=[b"other"]),
                       lambda p: p.update(ExpirationDate=datetime(2000, 1, 1)),
                       lambda p: p.update(ProvisionedDevices=["a-device"]),
                       lambda p: p["Entitlements"].update({"get-task-allow": True}),
                       lambda p: p["Entitlements"].update({"com.apple.security.application-groups": GROUPS[:1]})]:
            p = profile(); mutate(p); variants.append(p)
        for p in variants:
            with self.subTest(profile=p):
                selected, refused = choose({"invalid": (p, "a" * 64)})
                self.assertIsNone(selected)
                self.assertEqual(len(refused), 1)

    def test_original_cloudkit_kvstore_and_production_push_predicates_remain(self):
        for key, value in [("aps-environment", "development"),
                           ("com.apple.developer.icloud-services", ["CloudDocuments"]),
                           ("com.apple.developer.ubiquity-kvstore-identifier", "OTHER.*"),
                           ("com.apple.developer.icloud-container-identifiers", []),
                           ("com.apple.developer.ubiquity-container-identifiers", [])]:
            with self.subTest(key=key):
                bad = profile(); bad["Entitlements"][key] = value
                selected, refused = choose({"invalid": (bad, "b" * 64), "valid": (profile(), "a" * 64)})
                self.assertEqual(selected["sourcePath"], "valid")
                self.assertIn("App Store profile", refused[0]["reason"])

    def test_original_authorized_profile_wildcards_remain_supported(self):
        p = profile()
        p["Entitlements"]["com.apple.developer.icloud-services"] = ["*"]
        p["Entitlements"]["com.apple.developer.ubiquity-kvstore-identifier"] = TEAM + ".*"
        self.assertIsNotNone(choose({"wildcard-services": (p, "a" * 64)})[0])

    def test_conflicting_same_uuid_refuses_instead_of_arbitrary_selection(self):
        with self.assertRaisesRegex(signing.SigningError, "same UUID"):
            choose({"one": (profile(), "a" * 64), "two": (profile(), "b" * 64)})

    def test_missing_inspection_tool_is_fatal_not_profile_absence(self):
        def unavailable(path):
            raise FileNotFoundError("CMS decoder missing")
        with self.assertRaises(FileNotFoundError):
            signing.choose_profile([Path("profile")], DECLARED, IDENTITY, TEAM, BUNDLE,
                                   CONTAINER, decoder=unavailable)

    def test_identity_selection_requires_one_valid_exact_team(self):
        fp = "A" * 40
        text = f'  1) {fp} "Apple Distribution: Owner ({TEAM})"\n  1 valid identities found'
        self.assertEqual(signing.identity_fingerprint(text, TEAM), fp)
        for bad in ["0 valid identities found", text.replace(TEAM, "OTHER"),
                    text + f'\n  2) {"B" * 40} "Apple Distribution: Owner ({TEAM})"']:
            with self.subTest(text=bad):
                with self.assertRaises(signing.SigningError):
                    signing.identity_fingerprint(bad, TEAM)


class MainProfileAssociatedDomainTests(unittest.TestCase):
    """Observed public metadata; synthetic cert/decoder, original policy and clock input.

    The original validator and selector execute. Apple CMS/identity operations are
    not exercised, and no control grants native or signed-product acceptance.
    """

    def setUp(self):
        path = Path(__file__).with_name("main-profile-associated-domains-20261202.json")
        # The capture predates the com.itorah identifiers and stays unchanged on disk.
        self.fixture = json.loads(path.read_text()
                                  .replace("group.com.davidpovarsky.itorah", "group.com.itorah.shared")
                                  .replace("com.davidpovarsky.chavrusatext", BUNDLE))
        self.declared = copy.deepcopy(self.fixture["declaredEntitlements"])
        self.observed_at = datetime.fromisoformat(self.fixture["observedAt"])
        self.complete = self.fixture["expectedCompleteSelection"]
        self.incomplete = self.fixture["observedOriginalSelection"]
        self.profiles = {}
        for row in self.fixture["profiles"]:
            p = {key: copy.deepcopy(row[key]) for key in
                 ("UUID", "Name", "TeamIdentifier", "Entitlements")}
            p["ExpirationDate"] = datetime.fromisoformat(row["ExpirationDate"])
            # The real profile certificate/CMS bytes were never retained.
            p["DeveloperCertificates"] = [CERT]
            self.profiles[p["UUID"]] = p
        self.original_policy = signing.validate_profile

    def choose_metadata(self, rows, declared=None):
        def decoder(path):
            # A synthetic decoder receipt is used only to exercise selection.
            return rows[str(path)], hashlib.sha256(("synthetic metadata:" + str(path)).encode()).hexdigest()
        with mock.patch.object(signing, "validate_profile",
                               partial(self.original_policy, now=self.observed_at)):
            return signing.choose_profile([Path(p) for p in rows],
                                          self.declared if declared is None else declared,
                                          IDENTITY, TEAM, BUNDLE, CONTAINER, decoder=decoder)

    def test_observed_equal_expiry_inventory_selects_complete_profile(self):
        self.assertEqual(self.profiles[self.complete]["ExpirationDate"],
                         self.profiles[self.incomplete]["ExpirationDate"])
        self.assertGreater(self.incomplete, self.complete)
        selected, refused = self.choose_metadata(self.profiles)
        self.assertEqual(selected["uuid"], self.complete)
        self.assertEqual([row["path"] for row in refused], [self.incomplete])
        self.assertIn("associated-domains", refused[0]["reason"])

    def test_all_source_domains_allow_exact_wildcard_and_superset_grants(self):
        key = "com.apple.developer.associated-domains"
        declared = copy.deepcopy(self.declared)
        declared[key] = ["applinks:davidpovarsky.github.io", "webcredentials:accounts.example.org"]
        grants = [declared[key], "*", ["*"], ["applinks:*.github.io", "webcredentials:*.example.org"],
                  declared[key] + ["applinks:additional.example.org"]]
        for allowed in grants:
            with self.subTest(allowed=allowed):
                p = copy.deepcopy(self.profiles[self.complete])
                p["Entitlements"][key] = allowed
                selected, refused = self.choose_metadata({"authorized": p}, declared)
                self.assertIsNotNone(selected)
                self.assertEqual(refused, [])
        for allowed in (self.declared[key][0], "applinks:*.github.io"):
            with self.subTest(scalar=allowed):
                p = copy.deepcopy(self.profiles[self.complete])
                p["Entitlements"][key] = allowed
                selected, refused = self.choose_metadata({"authorized-scalar": p})
                self.assertIsNotNone(selected)
                self.assertEqual(refused, [])

    def test_missing_partial_foreign_and_case_changed_grants_refuse(self):
        key = "com.apple.developer.associated-domains"
        declared = copy.deepcopy(self.declared)
        declared[key] = ["applinks:davidpovarsky.github.io", "webcredentials:accounts.example.org"]
        grants = [None, [], declared[key][:1], ["applinks:other.github.io", declared[key][1]],
                  ["webcredentials:davidpovarsky.github.io", declared[key][1]],
                  ["applinks:DavidPovarsky.github.io", declared[key][1]]]
        for allowed in grants:
            with self.subTest(allowed=allowed):
                p = copy.deepcopy(self.profiles[self.complete])
                if allowed is None:
                    p["Entitlements"].pop(key, None)
                else:
                    p["Entitlements"][key] = allowed
                selected, refused = self.choose_metadata({"incomplete": p}, declared)
                self.assertIsNone(selected)
                self.assertEqual(len(refused), 1)
                self.assertIn("associated-domains", refused[0]["reason"])

    def test_malformed_source_or_profile_domain_arrays_refuse(self):
        key = "com.apple.developer.associated-domains"
        variants = {"source": (None, "*", 7, ["*", 7], [""]),
                    "profile": (None, "", 7, ["*", 7], [""])}
        for location, malformed_values in variants.items():
            for malformed in malformed_values:
                with self.subTest(location=location, value=malformed):
                    declared = copy.deepcopy(self.declared)
                    p = copy.deepcopy(self.profiles[self.complete])
                    (declared if location == "source" else p["Entitlements"])[key] = malformed
                    selected, refused = self.choose_metadata({"malformed": p}, declared)
                    self.assertIsNone(selected)
                    self.assertEqual(len(refused), 1)
                    self.assertIn("associated-domains", refused[0]["reason"])

    def test_absent_or_empty_source_declaration_keeps_original_behavior(self):
        key = "com.apple.developer.associated-domains"
        for empty in (False, True):
            with self.subTest(empty=empty):
                declared = copy.deepcopy(self.declared)
                if empty:
                    declared[key] = []
                else:
                    declared.pop(key)
                selected, refused = self.choose_metadata({"existing": self.profiles[self.incomplete]}, declared)
                self.assertIsNotNone(selected)
                self.assertEqual(refused, [])

    def test_changed_source_domain_qualifies_an_unpinned_profile_uuid(self):
        key = "com.apple.developer.associated-domains"
        declared = copy.deepcopy(self.declared)
        declared[key] = ["applinks:changed.example.org"]
        p = copy.deepcopy(self.profiles[self.incomplete])
        p["UUID"] = "dddddddd-dddd-dddd-dddd-dddddddddddd"
        p["Entitlements"][key] = declared[key]
        selected, refused = self.choose_metadata({"new-contract": p}, declared)
        self.assertEqual(selected["uuid"], p["UUID"])
        self.assertEqual(refused, [])

    def test_explicit_profile_cli_uses_the_same_qualification(self):
        real_choose = signing.choose_profile
        for uuid, expected_code in ((self.incomplete, signing.NO_COMPATIBLE_PROFILE), (self.complete, 0)):
            with self.subTest(uuid=uuid), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                explicit = root / "api-created.mobileprovision"
                entitlements = root / "source.entitlements"
                entitlements.write_bytes(plistlib.dumps(self.declared))
                output = root / "result.json"
                selected_paths = []

                def choose_explicit(paths, declared, identity, team, bundle, container):
                    selected_paths.append(paths)
                    return real_choose(paths, declared, identity, team, bundle, container,
                                       decoder=lambda path: (self.profiles[uuid], "f" * 64))

                argv = ["existing_ios_signing.py", "--keychain", "synthetic-keychain",
                        "--team-id", TEAM, "--bundle-id", BUNDLE, "--container-id", CONTAINER,
                        "--certificate-serial", "01", "--entitlements", str(entitlements),
                        "--profile", str(explicit), "--out", str(output)]
                with mock.patch.object(sys, "argv", argv), \
                        mock.patch.object(signing, "inspect_identity", return_value=IDENTITY), \
                        mock.patch.object(signing, "validate_profile", partial(self.original_policy, now=self.observed_at)), \
                        mock.patch.object(signing, "choose_profile", side_effect=choose_explicit), \
                        contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(signing.main(), expected_code)
                self.assertEqual(selected_paths, [[explicit]])
                receipt = json.loads(output.read_text())
                self.assertEqual(receipt["status"], "READY" if expected_code == 0 else "NO_COMPATIBLE_PROFILE")
                self.assertFalse(receipt["signedAppAcceptance"])
                self.assertFalse(receipt["profileCreatedByThisHelper"])
                if expected_code == 0:
                    self.assertFalse(receipt["reusedInstalledProfile"])
                    self.assertEqual(receipt["profile"]["uuid"], self.complete)
                else:
                    self.assertNotIn("profile", receipt)
                    self.assertIn("associated-domains", receipt["profileRefusals"][0]["reason"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
