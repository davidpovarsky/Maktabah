"""Profile selection controls; synthetic metadata is not signed-product proof."""
import copy
import hashlib
import importlib.util
import sys
import unittest
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import existing_ios_signing as signing

TEAM = "NA6HPWARQ2"
BUNDLE = "com.davidpovarsky.chavrusatext"
CONTAINER = "iCloud." + BUNDLE
GROUPS = ["group." + BUNDLE, "group.com.davidpovarsky.itorah", "group.com.itorah.shared"]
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
                       lambda p: p["Entitlements"].update({"com.apple.security.application-groups": GROUPS[:2]})]:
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


if __name__ == "__main__":
    unittest.main(verbosity=2)
