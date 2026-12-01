"""Portable controls only. All invented IDs/files are confined to TemporaryDirectory.

No fixture output is native, authenticated runner, backup or SDK evidence.
The two source directories must be the retained exact authentic inputs.
"""
import copy
import contextlib
import datetime as dt
import io
import json
import os
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest import mock

import debug_registration_review as debug
import python_shared_paths as paths
from source_inputs import (ReviewError, SafeArgumentParser, bind_original, encoded, json_value, read_file, sha)


STATIC = Path(os.environ["OTZ_SDK_RECOVERY_STATIC_INPUTS"])
ORIGINAL = Path(os.environ["OTZ_SDK_RECOVERY_ORIGINAL_INPUTS"])


def fixture_metadata(path):
    return {"xattrs": {}, "aclSHA256": sha(b"synthetic-no-acl"), "aclBytes": 0, "aclEntries": 0}


def fixture_context():
    return {"schema": "otzaria.python31210-installer-context/1", "effectiveUser": "fixture",
            "effectiveHome": "/Users/fixture", "effectiveShell": "/bin/zsh",
            "opensslCAFile": paths.VERSION + "/etc/openssl/cert.pem",
            "observedAt": "2026-12-01T22:00:00+00:00", "sourceObservationSHA256": "f" * 64}


class SourceAndRegistrationControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw, cls.contract = bind_original(ORIGINAL)
        cls.reference = debug.descriptor_reference(cls.raw["dedicated-runner-route.json"], cls.contract)
        cls.api = json_value(cls.raw["RUNNERS-20261201T221731.json"])
        cls.baseline = debug.public_inventory(cls.api)

    def test_authentic_source_review_never_grants_live_permission(self):
        result = debug.source_review(STATIC, ORIGINAL)
        self.assertEqual(result["historicalConsumedRunnerID"], 22)
        self.assertEqual(set(result["protectedRegistrations"]), {21, 23, 24})
        self.assertIsNone(result["futureReplacementID"])
        for key in ("registrationPermitted", "tokenRequestPermitted", "listenerPermitted",
                    "sdkAcceptance", "descriptorWritten", "originalOwnerOrRegistrarExecuted",
                    "authenticatedChannelVerifiedByThisTool"):
            self.assertIs(result[key], False)
        self.assertNotIn("--replace", result["proposedConfigArgumentsWithoutToken"])
        self.assertIn("original qualified retention/retirement", " ".join(result["requiredLiveGates"]))

    def test_tampered_original_code_is_not_imported_or_executed(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            marker = root / "SHOULD_NOT_EXIST"
            for name, value in self.raw.items():
                (root / name).write_bytes(value)
            (root / "listener_owner.py").write_text(f"open({str(marker)!r}, 'w').write('bad')\n")
            with self.assertRaises(ReviewError):
                bind_original(root)
            self.assertFalse(marker.exists())

    def test_complete_inventory_rejects_partial_duplicate_and_unknown_fields(self):
        partial = copy.deepcopy(self.api)
        partial["runners"].pop()
        duplicate = copy.deepcopy(self.api)
        duplicate["runners"][1]["id"] = duplicate["runners"][0]["id"]
        unknown = copy.deepcopy(self.api)
        unknown["authenticated"] = True
        for value in (partial, duplicate, unknown):
            with self.subTest(value=value), self.assertRaises(ReviewError):
                debug.public_inventory(value)

    def test_protected_identity_cannot_change_but_live_status_may_change(self):
        value = copy.deepcopy(self.api)
        value["runners"][0]["status"] = "online"
        value["runners"][0]["busy"] = True
        current = debug.public_inventory(value)
        debug.pre_registration_review(self.baseline, current, self.reference["value"])
        current[23]["name"] += "-changed"
        with self.assertRaises(ReviewError):
            debug.pre_registration_review(self.baseline, current, self.reference["value"])

    def test_new_name_or_role_collision_is_not_a_registration_admission(self):
        current = copy.deepcopy(self.baseline)
        current[99] = {"id": 99, "name": "otzaria-original-sdk-debug-20261130",
                       "os": "macOS", "labels": ["otzaria-original-sdk-debug-20261130"]}
        with self.assertRaises(ReviewError):
            debug.pre_registration_review(self.baseline, current, self.reference["value"])

    def test_freshness_body_binding_and_future_observation(self):
        raw = encoded(self.api)
        now = dt.datetime(2026, 12, 1, 23, 0, tzinfo=dt.timezone.utc)
        observation = {"schema": "otzaria.sdk-runner-inventory-observation/1",
                       "repository": "davidpovarsky/anytype-swift", "repositoryID": 1289863025,
                       "observedAt": now.isoformat(), "method": "GET",
                       "path": "repos/davidpovarsky/anytype-swift/actions/runners?per_page=100",
                       "bodyBytes": len(raw), "bodySHA256": sha(raw),
                       "authenticatedChannelRecordSHA256": "f" * 64}
        debug.observe_supplied_inventory(raw, encoded(observation), now)
        for age in (-1, 301):
            changed = {**observation, "observedAt": (now - dt.timedelta(seconds=age)).isoformat()}
            with self.assertRaises(ReviewError):
                debug.observe_supplied_inventory(raw, encoded(changed), now)
        with self.assertRaises(ReviewError):
            debug.observe_supplied_inventory(raw + b" ", encoded(observation), now)

    def test_successor_uses_real_supplied_id_and_preserves_every_other_field(self):
        # 99 exists only in this in-memory synthetic fixture, never a descriptor file.
        value = copy.deepcopy(self.reference["value"])
        value["registrations"][debug.ROLE]["runner_id"] = 99
        new = debug.descriptor_reference(encoded(value), self.contract)
        current = copy.deepcopy(self.baseline)
        registration = value["registrations"][debug.ROLE]
        current[99] = {"id": 99, "name": registration["runner_name"], "os": "macOS",
                       "labels": sorted(registration["labels"])}
        settings = {"agentId": 99, "agentName": registration["runner_name"],
                    "gitHubUrl": "https://github.com/davidpovarsky/anytype-swift",
                    "workFolder": debug.WORK, "ephemeral": True, "disableUpdate": True}
        result = debug.successor_review(self.reference, new, self.baseline, current, settings)
        self.assertTrue(result["onlyDebugRegistrationIDChanged"])
        for key, replacement in (("agentId", 100), ("workFolder", "/tmp/new-work"),
                                 ("disableUpdate", False), ("ephemeral", False)):
            with self.subTest(key=key), self.assertRaises(ReviewError):
                debug.successor_review(self.reference, new, self.baseline, current, {**settings, key: replacement})
        altered = copy.deepcopy(new)
        altered["value"]["registrations"][debug.RELEASE_ROLES[0]]["runner_id"] = 100
        with self.assertRaises(ReviewError):
            debug.successor_review(self.reference, altered, self.baseline, current, settings)
        with self.assertRaises(ReviewError):
            debug.successor_review(self.reference, new, self.baseline, current, {**settings, "token": "synthetic"})

    def test_original_descriptor_validator_rejects_placeholder_or_bool_id(self):
        for identifier in (None, 0, True, "99"):
            value = copy.deepcopy(self.reference["value"])
            value["registrations"][debug.ROLE]["runner_id"] = identifier
            with self.subTest(identifier=identifier), self.assertRaises(RuntimeError):
                debug.descriptor_reference(encoded(value), self.contract)

    def test_inventory_unix_entries_match_authentic_package_payload(self):
        manifest = json_value(read_file(STATIC / "inspection-v1/PAYLOAD_AND_SCRIPT_MANIFEST.json"))
        entries = manifest["Python_Command_Line_Tools.pkg/Payload"]["entries"]
        actual = {row["installedPath"] for row in entries if "symlinkTarget" in row}
        self.assertEqual(actual, {"/usr/local/bin/" + name for name in paths.UNIX_LINKS})
        for row in entries:
            if "symlinkTarget" in row:
                self.assertEqual(row["symlinkTarget"], "../../.." + paths.VERSION + "/bin/" + Path(row["installedPath"]).name)


class PrivateInventoryControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def put(self, logical, data=b"fixture"):
        path = self.root / logical.lstrip("/")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def scanner(self, **limits):
        return paths.Scanner(self.root, fixture_metadata, paths.Budget(**limits))

    def test_exact_links_profiles_nested_versions_and_absent_facts(self):
        self.put(paths.TOOLCACHE + "/3.12.9/arm64/content")
        self.put(paths.TOOLCACHE + "/nested/3.12.8/arm64/content")
        self.put(paths.TOOLCACHE + "/3.11.9/arm64/untouched")
        profile = self.put("/Users/fixture/.zprofile", b"SECRET-SYNTHETIC-PROFILE")
        result = paths.inventory(self.scanner(), fixture_context())
        rows = {r["path"]: r for r in result["entries"]}
        self.assertTrue(result["syntheticFixture"])
        self.assertNotIn("SECRET-SYNTHETIC-PROFILE", encoded(result).decode())
        self.assertEqual(rows["/" + str(profile.relative_to(self.root))]["sha256"], sha(profile.read_bytes()))
        self.assertEqual(len(paths.UNIX_LINKS), 12)
        for name in paths.UNIX_LINKS + paths.CONDITIONAL_LINKS + ("python",):
            self.assertIn("/usr/local/bin/" + name, rows)
        for name in paths.PROFILES:
            for suffix in ("", ".pysave"):
                self.assertIn("/Users/fixture/" + name + suffix, rows)
        self.assertIn(paths.TOOLCACHE + "/nested/3.12.8", result["toolcacheMatches"])
        self.assertNotIn(paths.TOOLCACHE + "/3.11.9/arm64/untouched", rows)
        self.assertEqual(rows[paths.TOOLCACHE + "/3.12.10/arm64.complete"]["kind"], "absent")

    def test_matched_version_symlink_or_profile_symlink_blocks_scope(self):
        target = self.put("/other/arm64/file").parent.parent
        alias = self.root / paths.TOOLCACHE.lstrip("/") / "3.12.alias"
        alias.parent.mkdir(parents=True)
        alias.symlink_to(target)
        with self.assertRaises(ReviewError):
            paths.inventory(self.scanner(), fixture_context())
        alias.unlink()  # Only this test-owned symlink, never a host fixture.
        profile = self.root / "Users/fixture/.zprofile"
        profile.parent.mkdir(parents=True)
        profile.symlink_to(target / "arm64/file")
        with self.assertRaises(ReviewError):
            paths.inventory(self.scanner(), fixture_context())

    def test_alias_ancestor_and_hardlinked_sensitive_input_are_refused(self):
        target = self.put("/real/input")
        (self.root / "alias").symlink_to(target.parent)
        with self.assertRaises(ReviewError):
            self.scanner().add("/alias/input")
        os.link(target, self.root / "hardlink")
        with self.assertRaises(ReviewError):
            read_file(target)
        with self.assertRaises(ReviewError):
            self.scanner().add("/real/input")

    def test_permission_denial_and_changed_content_never_become_absence(self):
        target = self.put("/file")
        with mock.patch.object(paths.Scanner, "physical_parents", side_effect=PermissionError(1, "synthetic EPERM")):
            with self.assertRaises(PermissionError):
                self.scanner().add("/file")
        def mutate(path):
            path.write_bytes(b"changed")
            return fixture_metadata(path)
        with self.assertRaises(ReviewError):
            paths.Scanner(self.root, mutate).add("/file")
        self.assertEqual(target.read_bytes(), b"changed")

    def test_bounds_and_absence_revalidation_fail_closed(self):
        self.put("/large", b"x" * 33)
        with self.assertRaises(ReviewError):
            self.scanner(byte_limit=32).add("/large")
        scanner = self.scanner()
        scanner.add("/missing")
        self.put("/missing")
        with self.assertRaises(ReviewError):
            scanner.settle()

    def test_private_output_is_exclusive_and_never_writes_source(self):
        parent = self.root / "private"
        parent.mkdir(mode=0o700)
        out = paths.private_directory(parent / "new", fixture_metadata)
        paths.save_private(out / "record", b"private fixture")
        with self.assertRaises(FileExistsError):
            paths.save_private(out / "record", b"replacement")
        self.assertEqual((out / "record").read_bytes(), b"private fixture")
        self.assertEqual((out / "record").stat().st_mode & 0o777, 0o600)
        with self.assertRaises(FileExistsError):
            paths.private_directory(out, fixture_metadata)
        shared = self.root / "shared"
        shared.mkdir(mode=0o755)
        with self.assertRaises(ReviewError):
            paths.private_directory(shared / "bad", fixture_metadata)
        self.assertFalse((shared / "bad").exists())

    def test_private_restore_parent_replacement_during_metadata_is_rejected(self):
        parent = self.root / "private-parent"
        parent.mkdir(mode=0o700)
        destination = parent / "restore-probe"
        preserved = self.root / "preserved-test-parent"
        def replace_named_parent(path):
            if path == destination:
                parent.rename(preserved)
                parent.mkdir(mode=0o700)
                destination.mkdir(mode=0o700)
            return fixture_metadata(path)
        with self.assertRaisesRegex(ReviewError, "PRIVATE_NAMED_PARENT_CHANGED"):
            paths.private_directory(destination, replace_named_parent)
        self.assertNotEqual(destination.stat().st_ino, (preserved / "restore-probe").stat().st_ino)
        self.assertEqual(list(destination.iterdir()), [])
        self.assertEqual(list((preserved / "restore-probe").iterdir()), [])

    def test_archive_member_escape_substitution_missing_and_duplicate_are_rejected(self):
        rows = [{"path": "/scope/file", "kind": "file"}]
        def archive(names):
            target = self.root / "fixture.tar"
            with tarfile.open(target, "w") as out:
                for name in names:
                    member = tarfile.TarInfo(name)
                    member.size = 1
                    out.addfile(member, io.BytesIO(b"x"))
            return target
        paths.validate_archive(archive(["scope/file"]), rows)
        for names in (["../escape"], ["/absolute"], ["other/file"], [], ["scope/file", "scope/file"]):
            with self.subTest(names=names), self.assertRaises(ReviewError):
                paths.validate_archive(archive(names), rows)

    def test_no_native_backup_or_original_process_calls_from_portable_fixture(self):
        result = paths.inventory(self.scanner(), fixture_context())
        with mock.patch.object(paths.subprocess, "run") as command:
            with self.assertRaises(ReviewError):
                paths.private_backup(result, self.root, fixture_metadata,
                                     {"entries": 100000, "byte_limit": 1024**3, "seconds": 60})
            command.assert_not_called()

    def test_external_ca_or_unknown_context_cannot_expand_backup_scope(self):
        value = fixture_context()
        value["opensslCAFile"] = "/etc/ssl/cert.pem"
        with self.assertRaises(ReviewError):
            paths.validate_context(value)
        value = fixture_context()
        value["installerCustodyVerified"] = True
        with self.assertRaises(ReviewError):
            paths.validate_context(value)

    def test_unknown_cli_arguments_never_echo_sensitive_values(self):
        output = io.StringIO()
        parser = SafeArgumentParser()
        with contextlib.redirect_stderr(output), self.assertRaises(SystemExit) as result:
            parser.parse_args(["--token", "SYNTHETIC-SECRET-NEVER-ECHO"])
        self.assertEqual(result.exception.code, 2)
        self.assertNotIn("SYNTHETIC-SECRET-NEVER-ECHO", output.getvalue())
        self.assertIn("no operation performed", output.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)
