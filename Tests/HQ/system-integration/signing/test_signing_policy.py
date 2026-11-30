"""Policy and file-ownership controls; fixtures are metadata, never signed apps."""
from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
import plistlib
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import system_signing_policy as policy

spec = importlib.util.spec_from_file_location("extension_signing_adapter", ROOT / "Scripts/CI/system-extension-signing.py")
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)

TEAM = "NA6HPWARQ2"
BUNDLE = "com.davidpovarsky.chavrusatext"
CERTIFICATE_FIXTURE = b"synthetic public certificate bytes; not a CMS or usable identity"
CERTIFICATE_SHA1 = hashlib.sha1(CERTIFICATE_FIXTURE).hexdigest().upper()
NOW = datetime(2026, 11, 30, tzinfo=timezone.utc)
GROUPS = ["group.com.davidpovarsky.chavrusatext", "group.com.davidpovarsky.itorah", "group.com.itorah.shared"]
ROLES = [("MaktabahSystemIntents", "SystemIntents", "INTENTS", "extensionkit-extension"),
         ("MaktabahAction", "Action", "ACTION", "app-extension"),
         ("MaktabahSpotlightPreview", "SpotlightPreview", "SPOTLIGHT_PREVIEW", "app-extension"),
         ("MaktabahShare", "Share", "SHARE", "app-extension")]


def phase(root: Path, count: int) -> dict:
    targets = root / "Source/ChavrusaText/SystemIntegration/Targets"
    targets.mkdir(parents=True)
    entitlements = targets / "SystemExtension.entitlements"
    entitlements.write_bytes(plistlib.dumps({"com.apple.security.application-groups": GROUPS}))
    rows = [{"name": name, "bundleIdentifier": BUNDLE + "." + suffix, "profileKey": key, "kind": kind,
             "entitlements": str(entitlements.relative_to(root))}
            for name, suffix, key, kind in ROLES[:count]]
    (targets / "targets.json").write_text(json.dumps({"schemaVersion": 1, "targets": rows}))
    return policy.make_plan(root, BUNDLE)


def profile(target: dict, index: int = 1) -> dict:
    return {"UUID": f"{index:08x}-1111-2222-3333-444444444444", "Name": "Synthetic App Store metadata",
            "TeamIdentifier": [TEAM], "ExpirationDate": NOW + timedelta(days=90),
            "DeveloperCertificates": [CERTIFICATE_FIXTURE],
            "Entitlements": {"application-identifier": TEAM + "." + target["bundleIdentifier"],
                             "com.apple.developer.team-identifier": TEAM, "get-task-allow": False,
                             "com.apple.security.application-groups": GROUPS,
                             "keychain-access-groups": [TEAM + ".*"]}}


def record(plan: dict) -> dict:
    profiles = [{**policy.validate_profile(profile(target, i), target, TEAM, CERTIFICATE_SHA1, NOW),
                 "bundleIdentifier": target["bundleIdentifier"]} for i, target in enumerate(plan["targets"], 1)]
    return {"schemaVersion": 1, "status": "READY", "planSHA256": policy.plan_digest(plan),
            "team": TEAM, "certificateSHA1": CERTIFICATE_SHA1, "profiles": profiles}


class SigningPolicyTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name).resolve()
        self.plan = phase(self.root, 3)
        self.target = self.plan["targets"][0]
        self.profile = profile(self.target)
        self.record = record(self.plan)

    def tearDown(self):
        self.temporary.cleanup()

    def assertRejected(self, candidate, message):
        with self.assertRaisesRegex(policy.SigningError, message):
            policy.validate_profile(candidate, self.target, TEAM, CERTIFICATE_SHA1, NOW)

    def test_phase_plan_covers_only_the_targets_present(self):
        for count in range(5):
            with self.subTest(target_count=count), tempfile.TemporaryDirectory() as folder:
                root = Path(folder).resolve()
                plan = phase(root, count)
                self.assertEqual([x["name"] for x in plan["targets"]], [x[0] for x in ROLES[:count]])
                prepared = record(plan)
                self.assertEqual(len(policy.signing_arguments(plan, prepared)), count)
                if count < 4:
                    self.assertNotIn("MAKTABAH_SHARE_PROFILE_SPECIFIER", " ".join(policy.signing_arguments(plan, prepared)))

    def test_absent_manifest_preserves_main_only_export_options(self):
        with tempfile.TemporaryDirectory() as folder:
            plan = policy.make_plan(Path(folder), BUNDLE)
            options = {"signingStyle": "automatic", "signingCertificate": "Apple Distribution"}
            self.assertIs(policy.update_export_options(options, plan, {}, "", ""), options)

    def test_plan_rejects_mutated_source_entitlements(self):
        path = self.root / self.target["entitlements"]
        path.write_bytes(plistlib.dumps({"com.apple.security.application-groups": GROUPS[:2]}))
        with self.assertRaisesRegex(policy.SigningError, "changed"):
            policy.validate_plan(self.plan)

    def test_plan_rejects_duplicate_target_and_variable_injection(self):
        path = self.root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
        source = json.loads(path.read_bytes())
        source["targets"].append(copy.deepcopy(source["targets"][0]))
        path.write_text(json.dumps(source))
        with self.assertRaisesRegex(policy.SigningError, "Duplicate"):
            policy.make_plan(self.root, BUNDLE)
        source["targets"].pop()
        source["targets"][0]["profileKey"] = "INTENTS\nCODE_SIGN_STYLE=Automatic"
        path.write_text(json.dumps(source))
        with self.assertRaisesRegex(policy.SigningError, "Unsafe profile"):
            policy.make_plan(self.root, BUNDLE)

    def test_plan_rejects_entitlement_path_escape(self):
        path = self.root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
        source = json.loads(path.read_bytes())
        source["targets"][0]["entitlements"] = "../foreign.entitlements"
        path.write_text(json.dumps(source))
        with self.assertRaisesRegex(policy.SigningError, "Unsafe manifest"):
            policy.make_plan(self.root, BUNDLE)

    def test_app_store_metadata_accepts_the_exact_existing_identity(self):
        verified = policy.validate_profile(self.profile, self.target, TEAM, CERTIFICATE_SHA1, NOW)
        self.assertEqual(verified["groups"], sorted(GROUPS))
        self.assertEqual(verified["certificateSHA1"], CERTIFICATE_SHA1)

    def test_wrong_team_bundle_and_certificate_are_independent_failures(self):
        for kind in ("team", "bundle", "certificate"):
            with self.subTest(kind=kind):
                candidate = copy.deepcopy(self.profile)
                if kind == "team":
                    candidate["TeamIdentifier"] = ["OTHERTEAM1"]
                elif kind == "bundle":
                    candidate["Entitlements"]["application-identifier"] = TEAM + "." + BUNDLE
                else:
                    candidate["DeveloperCertificates"] = [b"another public certificate"]
                self.assertRejected(candidate, "mismatch|existing signing certificate")

    def test_development_ad_hoc_enterprise_and_expired_are_rejected(self):
        for kind in ("development", "ad-hoc", "enterprise", "expired"):
            with self.subTest(kind=kind):
                candidate = copy.deepcopy(self.profile)
                if kind == "development":
                    candidate["Entitlements"]["get-task-allow"] = True
                elif kind == "ad-hoc":
                    candidate["ProvisionedDevices"] = ["synthetic-device"]
                elif kind == "enterprise":
                    candidate["ProvisionsAllDevices"] = True
                else:
                    candidate["ExpirationDate"] = NOW - timedelta(seconds=1)
                self.assertRejected(candidate, "App Store distribution|expired")

    def test_enabled_capability_is_not_group_association(self):
        for groups in ([], GROUPS[:2]):
            with self.subTest(groups=groups):
                candidate = copy.deepcopy(self.profile)
                candidate["Entitlements"]["com.apple.security.application-groups"] = groups
                self.assertRejected(candidate, "App Group association prerequisite")

    def test_uuid_and_malformed_groups_cannot_enter_shell_arguments(self):
        candidate = copy.deepcopy(self.profile)
        candidate["UUID"] = "------------------------------------"
        self.assertRejected(candidate, "UUID")
        candidate = copy.deepcopy(self.profile)
        candidate["Entitlements"]["com.apple.security.application-groups"] = [{}]
        self.assertRejected(candidate, "Malformed profile App Groups")
        forged = copy.deepcopy(self.record)
        forged["profiles"][0]["uuid"] = "x\nCODE_SIGN_STYLE=Automatic"
        with self.assertRaisesRegex(policy.SigningError, "Unsafe recorded"):
            policy.signing_arguments(self.plan, forged)

    def test_another_phase_or_incomplete_record_cannot_drive_export(self):
        for kind in ("plan", "missing", "duplicate", "identity", "preparing"):
            with self.subTest(kind=kind):
                candidate = copy.deepcopy(self.record)
                if kind == "plan": candidate["planSHA256"] = "different"
                elif kind == "missing": candidate["profiles"].pop()
                elif kind == "duplicate": candidate["profiles"].append(candidate["profiles"][0])
                elif kind == "identity": candidate["profiles"][0]["certificateSHA1"] = "0" * 40
                else: candidate["status"] = "PREPARING"
                with self.assertRaises(policy.SigningError):
                    policy.signing_arguments(self.plan, candidate)

    def test_export_preserves_main_mapping_and_pins_every_current_extension(self):
        options = {"method": "app-store-connect", "destination": "export", "signingStyle": "manual",
                   "signingCertificate": "Apple Distribution", "provisioningProfiles": {BUNDLE: "original-main"},
                   "manageAppVersionAndBuildNumber": False}
        result = policy.update_export_options(options, self.plan, self.record, "original-main", CERTIFICATE_SHA1)
        self.assertEqual(result["provisioningProfiles"][BUNDLE], "original-main")
        self.assertEqual(set(result["provisioningProfiles"]), {BUNDLE, *(x["bundleIdentifier"] for x in self.plan["targets"])})
        self.assertEqual(result["signingCertificate"], CERTIFICATE_SHA1)
        self.assertFalse(result["manageAppVersionAndBuildNumber"])
        for key in ("method", "destination", "signingStyle"):
            self.assertEqual(result[key], options[key])
        self.assertEqual(options["provisioningProfiles"], {BUNDLE: "original-main"})

    def test_export_rejects_automatic_or_extra_phase_mapping(self):
        options = {"signingStyle": "automatic", "provisioningProfiles": {BUNDLE: "main"}}
        with self.assertRaisesRegex(policy.SigningError, "manual"):
            policy.update_export_options(options, self.plan, self.record, "main", CERTIFICATE_SHA1)
        options["signingStyle"] = "manual"
        options["provisioningProfiles"][BUNDLE + ".Share"] = "not-yet-shipping"
        with self.assertRaisesRegex(policy.SigningError, "another phase"):
            policy.update_export_options(options, self.plan, self.record, "main", CERTIFICATE_SHA1)

    def test_actual_settings_parser_rejects_a_correct_sibling_block(self):
        selected = self.record["profiles"][0]
        settings = {"PRODUCT_BUNDLE_IDENTIFIER": self.target["bundleIdentifier"], "DEVELOPMENT_TEAM": TEAM,
                    "CODE_SIGN_STYLE": "Manual", "CODE_SIGN_ENTITLEMENTS": self.target["entitlements"],
                    "PROVISIONING_PROFILE_SPECIFIER": selected["uuid"], "CODE_SIGN_IDENTITY": CERTIFICATE_SHA1}
        def output(name, values):
            return "Build settings for action build and target " + name + ":\n" + "".join("    " + k + " = " + v + "\n" for k, v in values.items())
        policy.validate_build_settings(output(self.target["name"], settings), self.target, selected, TEAM, CERTIFICATE_SHA1)
        for name, values in (("Sibling", settings), (self.target["name"], {**settings, "CODE_SIGN_STYLE": "Automatic"}),
                             (self.target["name"], {**settings, "CODE_SIGN_IDENTITY": "Apple Distribution"}),
                             (self.target["name"], {**settings, "PROVISIONING_PROFILE_SPECIFIER": "main-profile"})):
            with self.subTest(name=name, values=values), self.assertRaises(policy.SigningError):
                policy.validate_build_settings(output(name, values), self.target, selected, TEAM, CERTIFICATE_SHA1)

    def test_signed_entitlements_require_exact_groups_and_profile_authority(self):
        signed = copy.deepcopy(self.profile["Entitlements"])
        signed["keychain-access-groups"] = [TEAM + "." + self.target["bundleIdentifier"]]
        policy.validate_signed_entitlements(signed, self.profile, self.target, TEAM)
        for kind in ("extra-group", "missing-group", "unapproved", "foreign-keychain"):
            with self.subTest(kind=kind):
                candidate = copy.deepcopy(signed)
                if kind == "extra-group": candidate["com.apple.security.application-groups"].append("group.foreign")
                elif kind == "missing-group": candidate["com.apple.security.application-groups"].pop()
                elif kind == "unapproved": candidate["aps-environment"] = "production"
                else: candidate["keychain-access-groups"] = ["FOREIGN.other"]
                with self.assertRaises(policy.SigningError):
                    policy.validate_signed_entitlements(candidate, self.profile, self.target, TEAM)

    def test_cleanup_preserves_preexisting_and_changed_files(self):
        directory = self.root / "profiles"
        directory.mkdir()
        cleanup = {"schemaVersion": 1, "profiles": []}
        path = self.root / "cleanup.json"
        data = b"owned synthetic profile bytes"
        uuid = self.profile["UUID"]
        preexisting = directory / (uuid + ".mobileprovision")
        preexisting.write_bytes(data)
        adapter.install_profile(data, uuid, cleanup, path, directory)
        self.assertEqual(cleanup["profiles"], [])
        owned = adapter.install_profile(data, "00000002-1111-2222-3333-444444444444", cleanup, path, directory)
        adapter.cleanup_profiles(path, directory)
        self.assertTrue(preexisting.exists())
        self.assertFalse(owned.exists())
        changed = adapter.install_profile(data, "00000003-1111-2222-3333-444444444444", cleanup, path, directory)
        changed.write_bytes(b"another run's newer profile")
        with self.assertRaisesRegex(policy.SigningError, "changed"):
            adapter.cleanup_profiles(path, directory)
        self.assertTrue(changed.exists())

    def test_cleanup_rejects_symlink_or_unowned_paths(self):
        directory = self.root / "profiles"
        directory.mkdir()
        foreign = self.root / "foreign.mobileprovision"
        foreign.write_bytes(b"keep")
        path = self.root / "cleanup.json"
        adapter.write_json(path, {"schemaVersion": 1, "profiles": [{"path": str(foreign), "sha256": policy.digest(b"keep")}]})
        with self.assertRaisesRegex(policy.SigningError, "unowned"):
            adapter.cleanup_profiles(path, directory)
        link = directory / (self.profile["UUID"] + ".mobileprovision")
        link.symlink_to(foreign)
        adapter.write_json(path, {"schemaVersion": 1, "profiles": [{"path": str(link), "sha256": policy.digest(b"keep")}]})
        with self.assertRaisesRegex(policy.SigningError, "symlinked"):
            adapter.cleanup_profiles(path, directory)
        self.assertEqual(foreign.read_bytes(), b"keep")

    def test_cli_plan_and_export_use_the_same_source_bound_manifest(self):
        plan_path, schemes = self.root / "plan.json", self.root / "schemes.txt"
        tool = ROOT / "Scripts/CI/system-extension-signing.py"
        result = subprocess.run([sys.executable, str(tool), "plan", "--source-root", str(self.root), "--bundle-id", BUNDLE,
                                 "--output", str(plan_path), "--schemes", str(schemes)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "3")
        self.assertEqual(schemes.read_text().splitlines(), [x[0] for x in ROLES[:3]])
        prepared = self.root / "prepared.json"
        adapter.write_json(prepared, self.record)
        options = self.root / "ExportOptions.plist"
        options.write_bytes(plistlib.dumps({"signingStyle": "manual", "provisioningProfiles": {BUNDLE: "main"}}))
        result = subprocess.run([sys.executable, str(tool), "export-options", "--plan", str(plan_path), "--record", str(prepared),
                                 "--options", str(options), "--main-profile", "main", "--team-id", TEAM,
                                 "--certificate-sha1", CERTIFICATE_SHA1], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(plistlib.loads(options.read_bytes())["provisioningProfiles"]), 4)


if __name__ == "__main__":
    unittest.main(verbosity=2)
