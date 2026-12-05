#!/usr/bin/env python3
"""Focused source-admission controls; no installer, Swift, resolver or native run.

Each fixture uses real Git/index/filesystem operations and the authenticated
original installer's PURE functions/catalog parser. Only its external execution
boundary is replaced. Tiny native members are explicitly constructed fixtures.
"""
import copy
import importlib.util
import io
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("application_guard", HERE / "hanlin_application_source.py")
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)


def command(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], check=True,
                          stdin=subprocess.DEVNULL, timeout=30,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1"}).stdout


def commit(root, message="fixture"):
    command(root, "-c", "user.name=Source Fixture", "-c", "user.email=fixture@localhost",
            "commit", "--quiet", "-m", message)


def write(root, name, body):
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(body if isinstance(body, bytes) else body.encode())
    return path


class ApplicationSourceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = os.environ.get("HANLIN_APPLICATION_TEST_SOURCE")
        if not source:
            raise RuntimeError("Set HANLIN_APPLICATION_TEST_SOURCE to the existing original Hanlin repository; no fetch occurs")
        cls.actual = json.loads((HERE / "hanlin-application-source.inputs.json").read_bytes())
        cls.original_source = Path(source).resolve(strict=True)
        app.verify_source(cls.original_source, cls.actual)
        revision = cls.actual["revision"]
        names = set(app.source_rows(cls.actual)) | set(cls.actual["manifestInputs"])
        cls.original_bytes = {name: app.git(cls.original_source, "show", revision + ":" + name) for name in names}
        cls.original_default = json.loads(app.git(cls.original_source, "show", revision + ":" + app.GENERATED[1]))
        cls.tools = tempfile.TemporaryDirectory(prefix="maktabah-original-pure-tools-")
        root = Path(cls.tools.name)
        for name in app.BOOTSTRAP:
            write(root, name, cls.original_bytes[name])
        cls.original = app.original_module(root / app.BOOTSTRAP[0], "fixture_original_installer")
        cls.native = cls.original.native_artifact_tools()
        cls.catalog = cls.native.load_catalog(write(root, app.CATALOG, cls.original_bytes[app.CATALOG]))
        artifact_source = os.environ.get("HANLIN_APPLICATION_WIDGET_SOURCE")
        if not artifact_source:
            raise RuntimeError("Set HANLIN_APPLICATION_WIDGET_SOURCE to the existing shared original widget qualification; no fetch occurs")
        artifact_root = Path(artifact_source).resolve(strict=True)
        proof_raw = (artifact_root / "ORIGINAL-WIDGET-ARCHIVE-QUALIFICATION.json").read_bytes()
        expected = cls.actual["profileQualification"]["nativePreparedSourceQualification"]
        if app.digest(proof_raw) != expected["bindingSHA256"]:
            raise AssertionError("Original shared widget qualification identity differs")
        proof = json.loads(proof_raw)
        archive = (artifact_root / proof["archive"]["filename"]).read_bytes()
        if len(archive) != expected["archiveBytes"] or app.digest(archive) != expected["archiveSHA256"]:
            raise AssertionError("Original shared widget archive identity differs")
        if set(proof["preparedSourceFiles"]) != cls.native.PREPARED_WIDGET_FILES:
            raise AssertionError("Original shared widget source inventory differs")
        with zipfile.ZipFile(io.BytesIO(archive)) as packed:
            cls.original_widget_bytes = {
                name: packed.read(row["archiveMember"]) for name, row in proof["preparedSourceFiles"].items()}
        if {name: app.digest(body) for name, body in cls.original_widget_bytes.items()} != expected["filesSHA256"]:
            raise AssertionError("Original shared widget payload hashes differ")

    @classmethod
    def tearDownClass(cls):
        cls.tools.cleanup()

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="maktabah-application-guard-")
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.host = self.base / "host"
        self.host.mkdir()
        command(self.host, "init", "--quiet")
        self.sdk = self.host / app.DESTINATION
        self.sdk.mkdir(parents=True)
        command(self.sdk, "init", "--quiet")
        command(self.sdk, "remote", "add", "origin", app.REPOSITORY)
        for name, body in self.original_bytes.items():
            write(self.sdk, name, body)
        write(self.sdk, ".gitignore", "/.hanlin-sdk/\n/.build/\n/.swiftpm/\n")
        write(self.sdk, "Sources/Fixture/Source.swift", "// original source fixture\n")
        write(self.sdk, "Sources/Fixture/tool.sh", "#!/bin/sh\nexit 0\n")
        (self.sdk / "Sources/Fixture/tool.sh").chmod(0o755)
        for name in self.native.PREPARED_WIDGET_FILES:
            write(self.sdk, name, "Original tracked resource fixture; no native credit\n")
        metadata = copy.deepcopy(self.original_default)
        metadata["applicationSourceCount"] = 8
        write(self.sdk, app.GENERATED[0], "// original fixture DEFAULT; never Swift compiled\n")
        write(self.sdk, app.GENERATED[1], json.dumps(metadata, sort_keys=True))
        command(self.sdk, "add", ".")
        commit(self.sdk)
        self.contract = copy.deepcopy(self.actual)
        self.contract["revision"] = command(self.sdk, "rev-parse", "HEAD").decode().strip()
        self.contract["tree"] = command(self.sdk, "rev-parse", "HEAD^{tree}").decode().strip()
        self.contract["applicationSourceCount"] = 8
        managed_name = "ExpoUI"  # The original support closure owns prepared widget resources.
        artifact = next(item for item in self.catalog["artifacts"] if item["target"] == managed_name)
        self.description = {
            "name": "HanlinSDK",
            "packageKind": {"root": [str(self.sdk)]},
            "products": [{"name": name, "targets": ["AI_Hanlin"]} for name in app.PRODUCTS],
            "targets": [
                {"name": "AI_Hanlin", "type": "regular", "path": "AI_HLY", "settings": []},
                {"name": "Fixture", "type": "regular", "path": "Sources/Fixture", "settings": []},
                {"name": managed_name, "type": "binary", "path": artifact["installPath"]},
                {"name": "RemoteFixture", "type": "binary", "url": "https://example.invalid/fixture.zip", "checksum": "a" * 64},
            ],
        }
        selected = copy.deepcopy(metadata)
        selected.update(selectedProducts=list(app.PRODUCTS), products=list(app.PRODUCTS), targets=4,
                        applicationModule="AI_Hanlin", localPackageEdgesRemaining=0)
        write(self.sdk, app.GENERATED[0], "// qualified fixture profile14; never Swift compiled\n")
        write(self.sdk, app.GENERATED[1], json.dumps(selected, sort_keys=True))
        profile = self.contract["profileQualification"]
        profile.update(status="QUALIFIED_ORIGINAL_GENERATOR",
                       sourceRevision=self.contract["revision"], sourceTree=self.contract["tree"],
                       description=self.description,
                       descriptionSHA256=app.digest(json.dumps(self.description, sort_keys=True, separators=(",", ":")).encode()),
                       originalDescriptionSHA256=app.digest(json.dumps(self.description, indent=2).encode()),
                       targetCount=4, receiptSHA256=app.digest(b"constructed graph fixture"),
                       generatedSHA256={name: app.digest((self.sdk / name).read_bytes()) for name in app.GENERATED},
                       binaryTargets=[item for item in self.description["targets"] if item["type"] == "binary"],
                       managedNativeTargets=[managed_name],
                       sourcePaths=self.original.selected_source_paths(self.sdk, self.description))
        profile["nativePreparedSourceQualification"].update(
            sourceRevision=self.contract["revision"], sourceTree=self.contract["tree"])
        self.receipt = {
            "state": "installed", "packageName": "HanlinSDK", "hostRelativePath": app.DESTINATION,
            "revision": self.contract["revision"], "products": list(app.PRODUCTS),
            "generatedSHA256": profile["generatedSHA256"],
            "sourcePaths": profile["sourcePaths"],
            "sparsePatterns": self.original.source_patterns(profile["sourcePaths"]),
            "binaryTargets": [item["name"] for item in profile["binaryTargets"]],
            "managedNativeTargets": profile["managedNativeTargets"],
        }
        paths = {}
        for record in self.native.selected_records(self.catalog, profile["managedNativeTargets"], True):
            names = [record["installPath"]] if record["kind"] == "xcframework" else record["installPaths"]
            for name in names:
                paths[name] = record["checksum"]
                write(self.sdk, name + "/fixture-member", b"CONSTRUCTED NATIVE FIXTURE; NO NATIVE CREDIT\n")
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt, sort_keys=True))
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps({"paths": paths}, sort_keys=True))
        write(self.host, ".gitignore", "/" + app.DESTINATION + "/\n")
        self.prepare_native_widget_fixture()
        self.commit_contract()
        self.seal_marker()

    def commit_contract(self):
        write(self.host, app.CONTRACT, json.dumps(self.contract, sort_keys=True))
        command(self.host, "add", ".gitignore", app.CONTRACT)
        command(self.host, "update-index", "--add", "--cacheinfo",
                "160000," + self.contract["revision"] + "," + app.DESTINATION)
        commit(self.host)

    def inspect(self):
        raw = (self.host / app.CONTRACT).read_bytes()
        return app.inspect_application(self.host, self.contract, raw,
                                       Path(self.tools.name) / app.BOOTSTRAP[0], self.base / "unused-lock",
                                       self.original, self.native)

    def seal_marker(self):
        with patch.object(app, "invoke_original", return_value=self.receipt):
            result = self.inspect()
        write(self.sdk, app.MARKER, json.dumps(result, indent=2, sort_keys=True))

    def check(self):
        return app.prepare_application(self.host, self.contract["revision"], check=True)

    def rejected_before_original(self, action, pattern):
        with patch.object(app, "invoke_original", side_effect=AssertionError("original execution must not be reached")) as invoke:
            with self.assertRaisesRegex((ValueError, FileNotFoundError), pattern):
                action()
            invoke.assert_not_called()

    def test_real_public_contract_source_closure_without_execution(self):
        actual_host = self.base / "actual-contract-host"
        actual_host.mkdir()
        command(actual_host, "init", "--quiet")
        write(actual_host, app.CONTRACT, json.dumps(self.actual))
        command(actual_host, "add", ".")
        commit(actual_host)
        with patch.object(app, "invoke_original", side_effect=AssertionError("no execution")) as invoke:
            result = app.prepare_application(actual_host, self.actual["revision"],
                                             source=self.original_source, contract_only=True)
            self.assertEqual(result["manifestInputCount"], 22)
            self.assertEqual(result["verifiedSourceFiles"], 34)
            self.assertEqual(result["profileStatus"], self.actual["profileQualification"]["status"])
            self.assertFalse(result["materializationExecuted"])
            invoke.assert_not_called()

    def test_pending_profile_blocks_before_destination_or_execution(self):
        self.contract["profileQualification"]["status"] = "PENDING_ORIGINAL_GENERATOR"
        for key in app.PROFILE_FIELDS:
            self.contract["profileQualification"][key] = None
        self.commit_contract()
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "pending")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_existing_managed_checkout_uses_only_original_check(self):
        with patch.object(app, "invoke_original", return_value=self.receipt) as invoke:
            result = self.check()
            self.assertEqual(result["acceptance"], "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY")
            self.assertFalse(result["originalAppAdmission"])
            invoke.assert_called_once()
            self.assertTrue(invoke.call_args.kwargs["check"])

    def test_real_git_file_is_authenticated_without_conversion(self):
        git_directory = self.base / "sdk-git"
        (self.sdk / ".git").rename(git_directory)
        (self.sdk / ".git").write_text("gitdir: " + str(git_directory) + "\n")
        before = (self.sdk / ".git").read_bytes()
        with patch.object(app, "invoke_original", return_value=self.receipt):
            self.check()
        self.assertEqual((self.sdk / ".git").read_bytes(), before)
        self.assertTrue((self.sdk / ".git").is_file())

    def test_legacy_gitlink_is_preserved_and_refused(self):
        old = "9bcdecfc829d446a773a78b249e894e204b1bcaa"
        command(self.host, "update-index", "--cacheinfo", "160000," + old + "," + app.DESTINATION)
        commit(self.host, "legacy fixture")
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "gitlink")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_staged_gitlink_is_refused_without_rewriting(self):
        command(self.host, "update-index", "--cacheinfo", "160000," + "1" * 40 + "," + app.DESTINATION)
        before = command(self.host, "ls-files", "--stage", "-z")
        self.rejected_before_original(self.check, "gitlink")
        self.assertEqual(command(self.host, "ls-files", "--stage", "-z"), before)

    def test_tracked_gitlink_with_committed_ignore_is_admitted(self):
        self.assertNotEqual(subprocess.run(["git", "-C", str(self.host), "check-ignore", "--quiet",
                                           "--", app.DESTINATION + "/"], capture_output=True).returncode, 0)
        self.assertEqual(app.parent_destination_guard(self.host, self.contract), self.sdk)

    def test_missing_ignore_rule_is_not_added(self):
        write(self.host, ".gitignore", "# preserve original host\n")
        command(self.host, "add", ".gitignore")
        commit(self.host)
        self.rejected_before_original(self.check, "ignore line")
        self.assertEqual((self.host / ".gitignore").read_text(), "# preserve original host\n")

    def test_unmanaged_destination_is_never_relabelled(self):
        (self.sdk / app.MARKER).unlink()
        before = (self.sdk / app.INSTALLATION).read_bytes()
        self.rejected_before_original(self.check, "Unmanaged/interrupted")
        self.assertEqual((self.sdk / app.INSTALLATION).read_bytes(), before)
        self.assertFalse((self.sdk / app.MARKER).exists())

    def test_wrong_origin_and_parent_repository_are_rejected(self):
        command(self.sdk, "remote", "set-url", "origin", "https://example.invalid/wrong.git")
        self.rejected_before_original(self.check, "canonical")
        command(self.sdk, "remote", "set-url", "origin", app.REPOSITORY)
        (self.sdk / ".git").rename(self.base / "hidden-git")
        self.rejected_before_original(self.check, "Unmanaged")

    def test_hidden_source_edit_is_caught_by_actual_blob(self):
        path = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--assume-unchanged", path)
        write(self.sdk, path, "// altered while status suppresses it\n")
        self.assertNotIn(path.encode(), command(self.sdk, "status", "--porcelain"))
        self.rejected_before_original(self.check, "physical source bytes")

    def test_missing_skip_worktree_source_is_caught(self):
        path = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--skip-worktree", path)
        (self.sdk / path).unlink()
        self.rejected_before_original(self.check, "inventory is missing")

    def test_source_executable_mode_is_checked_independently(self):
        path = "Sources/Fixture/tool.sh"
        command(self.sdk, "update-index", "--assume-unchanged", path)
        (self.sdk / path).chmod(0o644)
        self.rejected_before_original(self.check, "mode/type")

    def test_staged_source_blob_cannot_be_hidden_by_matching_worktree(self):
        path = "Sources/Fixture/Source.swift"
        changed = command(self.sdk, "hash-object", "-w", "--stdin")  # empty blob is a distinct actual Git object
        command(self.sdk, "update-index", "--cacheinfo", "100644," + changed.decode().strip() + "," + path)
        self.rejected_before_original(self.check, "index differs")

    def test_self_consistent_generated_receipt_forgery_is_rejected(self):
        write(self.sdk, app.GENERATED[0], "// forged graph paired with forged receipt\n")
        forged = copy.deepcopy(self.receipt)
        forged["generatedSHA256"][app.GENERATED[0]] = app.digest((self.sdk / app.GENERATED[0]).read_bytes())
        write(self.sdk, app.INSTALLATION, json.dumps(forged))
        write(self.sdk, app.MARKER, "{}")
        self.rejected_before_original(self.check, "independently qualified")

    def test_native_empty_set_cannot_disable_original_validation(self):
        for field in ("managedNativeTargets", "binaryTargets"):
            with self.subTest(field=field):
                forged = copy.deepcopy(self.receipt)
                forged[field] = []
                write(self.sdk, app.INSTALLATION, json.dumps(forged))
                self.rejected_before_original(self.check, "qualified source/native")
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt))

    def test_source_paths_cannot_be_shortened_in_receipt(self):
        forged = copy.deepcopy(self.receipt)
        forged["sourcePaths"] = []
        write(self.sdk, app.INSTALLATION, json.dumps(forged))
        self.rejected_before_original(self.check, "qualified source/native")

    def test_forged_native_support_receipt_is_rejected(self):
        forged = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        header = next(row for row in self.catalog["supportArtifacts"]
                      if row["target"] == "HanlinExpoHeaderSupport")
        del forged["paths"][header["installPaths"][0]]
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(forged))
        self.rejected_before_original(self.check, "native/support receipt")

    def test_native_member_change_breaks_retained_inventory(self):
        paths = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())["paths"]
        path = next(iter(paths)) + "/fixture-member"
        write(self.sdk, path, b"changed native fixture")
        with patch.object(app, "invoke_original", return_value=self.receipt):
            with self.assertRaisesRegex(ValueError, "retained full inventory"):
                self.check()

    def test_native_mutation_during_original_check_is_rejected(self):
        paths = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())["paths"]
        path = next(iter(paths)) + "/fixture-member"
        def checked(*args, **kwargs):
            write(self.sdk, path, b"changed during check")
            return self.receipt
        with patch.object(app, "invoke_original", side_effect=checked):
            with self.assertRaisesRegex(ValueError, "changed during original validation"):
                self.check()

    def test_untracked_source_and_escaping_symlink_are_rejected(self):
        path = write(self.sdk, "Sources/Fixture/injected.swift", "// unexpected\n")
        self.rejected_before_original(self.check, "Unexpected untracked")
        path.unlink()
        path.symlink_to(self.host / ".gitignore")
        self.rejected_before_original(self.check, "escapes")

    def test_contract_tampering_is_not_an_application_admission(self):
        raw = (self.host / app.CONTRACT).read_bytes()
        (self.host / app.CONTRACT).write_bytes(raw + b" ")
        self.rejected_before_original(self.check, "committed host input")

    def test_original_failure_propagates_without_rewriting_marker(self):
        marker = (self.sdk / app.MARKER).read_bytes()
        with patch.object(app, "invoke_original", side_effect=subprocess.CalledProcessError(7, ["original", "--check"])):
            with self.assertRaises(subprocess.CalledProcessError):
                self.check()
        self.assertEqual((self.sdk / app.MARKER).read_bytes(), marker)

    def test_partial_original_install_is_retained_without_completion_marker(self):
        source = self.base / "original-source"
        self.sdk.rename(source)
        def failed(installer, root, lock, cache, *, check):
            self.assertFalse(check)
            write(root / app.DESTINATION, app.INSTALLATION, b'{"state":"profile-generated"}\n')
            raise subprocess.CalledProcessError(9, ["original", "install"])
        with patch.object(app, "invoke_original", side_effect=failed):
            with self.assertRaises(subprocess.CalledProcessError):
                app.prepare_application(self.host, self.contract["revision"], source=source, cache=self.base / "cache")
        self.assertEqual((self.sdk / app.INSTALLATION).read_bytes(), b'{"state":"profile-generated"}\n')
        self.assertFalse((self.sdk / app.MARKER).exists())


    def prepare_native_widget_fixture(self):
        # Reuse only the existing checksum-verified original archive's five
        # payloads as temporary fixture data. No installer or native code runs.
        placeholder = self.sdk / self.native.WIDGET_RUNTIME_ROOT / "fixture-member"
        if placeholder.exists():
            placeholder.unlink()
        for name, body in self.original_widget_bytes.items():
            write(self.sdk, name, body)
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"] = self.native.widget_source_hashes(self.sdk)
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        return receipt["preparedSourceSHA256"]

    def test_exact_original_native_prepared_resources_are_admitted(self):
        owned = self.prepare_native_widget_fixture()
        self.assertEqual(set(owned), self.native.PREPARED_WIDGET_FILES)
        with patch.object(app, "invoke_original", return_value=self.receipt) as invoke:
            result = self.inspect()
        self.assertEqual(result["nativeManagedSourceSHA256"], owned)
        self.assertEqual({name: result["inventory"][name]["sha256"] for name in owned}, owned)
        self.assertFalse(result["nativeAcceptance"])
        invoke.assert_called_once()
        self.assertTrue(invoke.call_args.kwargs["check"])

    def test_altered_native_prepared_resource_is_denied_before_original_check(self):
        self.prepare_native_widget_fixture()
        name = sorted(self.native.PREPARED_WIDGET_FILES)[0]
        write(self.sdk, name, "Changed after the original recorded hash\n")
        self.rejected_before_original(self.inspect, "Managed native source output")

    def test_native_prepared_receipt_cannot_admit_an_arbitrary_tracked_source(self):
        self.prepare_native_widget_fixture()
        name = "Sources/Fixture/Source.swift"
        write(self.sdk, name, "// unauthorized source substitute\n")
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"][name] = app.digest((self.sdk / name).read_bytes())
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "Managed native source output")

    def test_native_prepared_resources_require_the_selected_original_support_owner(self):
        self.prepare_native_widget_fixture()
        # This genuine original target owns header support, not widget support.
        target = next(row for row in self.catalog["artifacts"] if row["target"] == "ReactNativeHeaders")
        self.description["targets"][2] = {
            "name": target["target"], "type": "binary", "path": target["installPath"]}
        profile = self.contract["profileQualification"]
        profile["descriptionSHA256"] = app.digest(
            json.dumps(self.description, sort_keys=True, separators=(",", ":")).encode())
        profile["originalDescriptionSHA256"] = app.digest(json.dumps(self.description, indent=2).encode())
        profile["binaryTargets"] = [row for row in self.description["targets"] if row["type"] == "binary"]
        profile["managedNativeTargets"] = [target["target"]]
        self.receipt["binaryTargets"] = [row["name"] for row in profile["binaryTargets"]]
        self.receipt["managedNativeTargets"] = profile["managedNativeTargets"]
        write(self.sdk, app.INSTALLATION, json.dumps(self.receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "no selected original support owner")


    def test_paired_prepared_resource_and_mutable_receipt_edit_is_denied(self):
        self.prepare_native_widget_fixture()
        name = sorted(self.native.PREPARED_WIDGET_FILES)[0]
        write(self.sdk, name, "Paired mutation outside the immutable published artifact\n")
        receipt = json.loads((self.sdk / app.NATIVE_INSTALLATION).read_bytes())
        receipt["preparedSourceSHA256"] = self.native.widget_source_hashes(self.sdk)
        write(self.sdk, app.NATIVE_INSTALLATION, json.dumps(receipt, sort_keys=True))
        self.rejected_before_original(self.inspect, "immutable published")

    def test_skip_worktree_selected_blob_cannot_be_replaced_by_a_directory(self):
        name = "Sources/Fixture/Source.swift"
        command(self.sdk, "update-index", "--skip-worktree", "--", name)
        (self.sdk / name).unlink()
        (self.sdk / name).mkdir()
        self.assertEqual(command(self.sdk, "status", "--porcelain", "--", name), b"")
        self.rejected_before_original(self.inspect, "directory")


    def test_missing_or_wrong_native_archive_qualification_blocks_fresh_installation(self):
        source = self.base / "original-source"
        self.sdk.rename(source)
        original = copy.deepcopy(self.contract["profileQualification"]["nativePreparedSourceQualification"])
        for missing in (True, False):
            with self.subTest(missing=missing):
                qualification = None if missing else {**original, "archiveSHA256": "f" * 64}
                self.contract["profileQualification"]["nativePreparedSourceQualification"] = qualification
                self.commit_contract()
                self.rejected_before_original(
                    lambda: app.prepare_application(self.host, self.contract["revision"],
                        source=source, cache=self.base / "unused-cache"),
                    "qualification")
                self.assertFalse(self.sdk.exists())


    def assert_fresh_install_cache_delegation(self, explicit_cache):
        # The original external installer remains doubled. Real Git, the full
        # source/physical inventory and the independent resource guards run.
        source = self.base / "authenticated-source"
        self.sdk.rename(source)
        shared_cache = self.base / "shared-source-cache"
        command(self.base, "clone", "--quiet", "--no-hardlinks", str(source), str(shared_cache))
        command(shared_cache, "remote", "set-url", "origin", app.REPOSITORY)
        write(shared_cache, "cache-newer-source.txt", "Cache HEAD need not be the selected immutable revision\n")
        command(shared_cache, "add", "cache-newer-source.txt")
        commit(shared_cache, "newer cache head")
        cache_before = {p.relative_to(shared_cache).as_posix(): app.digest(p.read_bytes())
                        for p in shared_cache.rglob("*") if p.is_file()}
        cache_head = command(shared_cache, "rev-parse", "HEAD")
        self.assertNotEqual(cache_head.decode().strip(), self.contract["revision"])
        calls = []
        real_run = subprocess.run

        def observed_run(argv, *args, **kwargs):
            if len(argv) > 1 and argv[0] == sys.executable and Path(argv[1]).name == "install.py":
                calls.append(list(argv))
                lock = json.loads(Path(argv[argv.index("--lock") + 1]).read_bytes())
                self.assertEqual(lock, {"revision": self.contract["revision"], "products": list(app.PRODUCTS)})
                self.assertEqual(argv[argv.index("--host-root") + 1], str(self.host))
                self.assertEqual(argv[argv.index("--destination") + 1], app.DESTINATION)
                if "--check" not in argv:
                    self.assertFalse(self.sdk.exists())
                    def preserve_fresh_marker(directory, names):
                        return [Path(app.MARKER).name] if Path(directory) == source / Path(app.MARKER).parent else []
                    shutil.copytree(source, self.sdk, ignore=preserve_fresh_marker)
                return subprocess.CompletedProcess(argv, 0, json.dumps(self.receipt).encode(), b"")
            return real_run(argv, *args, **kwargs)

        options = {"source_cache": shared_cache} if explicit_cache else {}
        with patch.object(subprocess, "run", side_effect=observed_run):
            result = app.prepare_application(self.host, self.contract["revision"],
                source=source, cache=self.base / "native-cache", **options)
        self.assertEqual(len(calls), 2)
        install, check = calls
        self.assertNotIn("--check", install)
        self.assertIn("--check", check)
        self.assertNotIn("--source-cache", check)
        if explicit_cache:
            self.assertEqual(install[install.index("--source-cache") + 1], str(shared_cache.resolve()))
        else:
            self.assertNotIn("--source-cache", install)
        self.assertEqual(command(shared_cache, "rev-parse", "HEAD"), cache_head)
        self.assertEqual({p.relative_to(shared_cache).as_posix(): app.digest(p.read_bytes())
                          for p in shared_cache.rglob("*") if p.is_file()}, cache_before)
        self.assertEqual(json.loads((self.sdk / app.MARKER).read_bytes()), result)
        self.assertFalse(result["nativeAcceptance"])
        self.assertFalse(result["originalAppAdmission"])

    def test_explicit_source_cache_reaches_original_delegate_and_is_preserved(self):
        self.assert_fresh_install_cache_delegation(True)

    def test_source_repository_alone_does_not_promise_source_cache_use(self):
        self.assert_fresh_install_cache_delegation(False)

    def test_invalid_source_caches_refuse_before_original_execution(self):
        source = self.base / "authenticated-source"
        self.sdk.rename(source)
        foreign = self.base / "foreign-cache"
        command(self.base, "clone", "--quiet", "--no-hardlinks", str(source), str(foreign))
        command(foreign, "remote", "set-url", "origin", "https://example.invalid/foreign.git")
        missing_revision = self.base / "wrong-revision-cache"
        missing_revision.mkdir()
        command(missing_revision, "init", "--quiet")
        command(missing_revision, "remote", "add", "origin", app.REPOSITORY)
        write(missing_revision, "unrelated.txt", "No selected source objects\n")
        command(missing_revision, "add", ".")
        commit(missing_revision)
        for label, candidate in (
                ("missing", self.base / "absent-cache"),
                ("relative", Path("relative-cache")),
                ("foreign-origin", foreign),
                ("missing-selected-revision", missing_revision)):
            with self.subTest(cache=label):
                with patch.object(app, "invoke_original", side_effect=AssertionError("original execution must not be reached")) as invoke:
                    with self.assertRaises((ValueError, FileNotFoundError, subprocess.CalledProcessError)):
                        app.prepare_application(self.host, self.contract["revision"],
                            source=source, cache=self.base / "native-cache", source_cache=candidate)
                    invoke.assert_not_called()
                self.assertFalse(self.sdk.exists())

    def test_source_cache_is_rejected_for_read_only_or_existing_routes(self):
        for options in ({"check": True}, {"contract_only": True}, {}):
            with self.subTest(options=options):
                self.rejected_before_original(
                    lambda: app.prepare_application(self.host, self.contract["revision"],
                        source=self.sdk, cache=self.base / "native-cache",
                        source_cache=self.sdk, **options),
                    "source cache.*new application installation")


class LegacyEntrypointTests(unittest.TestCase):
    def test_legacy_verify_and_initialize_callables_stay_on_original_route(self):
        spec = importlib.util.spec_from_file_location("original_preparer", HERE / "prepare-hanlin-sdk.py")
        legacy = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(legacy)
        with tempfile.TemporaryDirectory() as temporary:
            for verify_only in (False, True):
                with self.subTest(verify_only=verify_only):
                    output = Path(temporary) / ("verify.json" if verify_only else "initialize.json")
                    arguments = ["prepare-hanlin-sdk.py", "--sha", "a" * 40, "--output", str(output)]
                    if verify_only:
                        arguments.append("--verify-only")
                    proof = {"sha": "a" * 40, "git_blobs": {"original": "b" * 40}}
                    with patch.object(sys, "argv", arguments), patch.object(legacy, "verify", return_value=proof) as verify, patch.object(legacy, "initialize", return_value=proof) as initialize:
                        legacy.main()
                    (verify if verify_only else initialize).assert_called_once_with("a" * 40)
                    (initialize if verify_only else verify).assert_not_called()
                    self.assertEqual(json.loads(output.read_bytes()), proof)


    def test_explicit_source_cache_cli_is_only_an_application_install_option(self):
        spec = importlib.util.spec_from_file_location("source_cache_preparer", HERE / "prepare-hanlin-sdk.py")
        preparer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(preparer)
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            output = base / "application.json"
            source = base / "original-source"
            source_cache = base / "source-cache"
            native_cache = base / "native-cache"
            proof = {"mode": "application-v1", "nativeAcceptance": False, "originalAppAdmission": False}
            args = ["prepare-hanlin-sdk.py", "--mode", "application-v1", "--sha", "a" * 40,
                    "--output", str(output), "--source-repository", str(source),
                    "--source-cache", str(source_cache), "--native-cache", str(native_cache)]
            with patch.dict(sys.modules, {"hanlin_application_source": app}), patch.object(app, "prepare_application", return_value=proof) as prepare, patch.object(sys, "argv", args):
                preparer.main()
            prepare.assert_called_once_with(preparer.ROOT, "a" * 40, source=source,
                cache=native_cache, source_cache=source_cache, check=False, contract_only=False)
            self.assertEqual(json.loads(output.read_bytes()), proof)
            for label, extra in (
                    ("legacy-default", []),
                    ("legacy-explicit", ["--mode", "packages-v1"]),
                    ("contract-only", ["--mode", "application-v1", "--contract-only"]),
                    ("verify-only", ["--mode", "application-v1", "--verify-only"])):
                with self.subTest(route=label):
                    refused = base / (label + ".json")
                    argv = ["prepare-hanlin-sdk.py", "--sha", "a" * 40,
                            "--output", str(refused), "--source-cache", str(source_cache), *extra]
                    with patch.object(sys, "argv", argv), patch.object(sys, "stderr", io.StringIO()), patch.object(app, "prepare_application") as prepare, patch.object(preparer, "initialize") as initialize, patch.object(preparer, "verify") as verify:
                        with self.assertRaises(SystemExit) as refusal:
                            preparer.main()
                    self.assertEqual(refusal.exception.code, 2)
                    prepare.assert_not_called()
                    initialize.assert_not_called()
                    verify.assert_not_called()
                    self.assertFalse(refused.exists())



class ApplicationContractSelectionTests(unittest.TestCase):
    """Real host Git/CLI routing; no SDK process or materialization is executed."""

    def host(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-graph-selection-")
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        command(root, "init", "--quiet")
        return root

    def preparer(self):
        spec = importlib.util.spec_from_file_location("graph_contract_preparer", HERE / "prepare-hanlin-sdk.py")
        value = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(value)
        return value

    def test_unbound_graph_contract_cannot_fall_back_or_reach_original(self):
        root = self.host()
        pending = json.dumps({"schema": app.GRAPH_SCHEMA,
            "bindingStatus": "PENDING_ORIGINAL_GRAPH_QUALIFICATION",
            "runtimeAcceptance": False}).encode()
        write(root, app.GRAPH_CONTRACT, pending)
        command(root, "add", ".")
        commit(root)
        for options in ({"check": True}, {"contract_only": True}, {}):
            with self.subTest(options=options), \
                    patch.object(app, "read_contract", side_effect=AssertionError("no legacy fallback")), \
                    patch.object(app, "verify_source", side_effect=AssertionError("no source execution")), \
                    patch.object(app, "invoke_original", side_effect=AssertionError("no original execution")):
                with self.assertRaisesRegex(ValueError, "unbound"):
                    app.prepare_application(root, "a" * 40,
                        application_contract="package-graph-v1", **options)

    def test_committed_graph_contract_bytes_are_mandatory(self):
        root = self.host()
        body = json.dumps({"schema": app.GRAPH_SCHEMA,
            "bindingStatus": "PENDING_ORIGINAL_GRAPH_QUALIFICATION",
            "runtimeAcceptance": False}).encode()
        path = write(root, app.GRAPH_CONTRACT, body)
        command(root, "add", ".")
        commit(root)
        path.write_bytes(body + b"\n")
        with patch.object(app, "invoke_original", side_effect=AssertionError("no execution")):
            with self.assertRaisesRegex(ValueError, "committed host input"):
                app.prepare_application(root, "a" * 40, check=True,
                                        application_contract="package-graph-v1")

    def test_legacy_contract_cannot_be_relabelled_as_a_current_graph(self):
        root = self.host()
        value = json.loads((HERE / "hanlin-application-source.inputs.json").read_bytes())
        value.update(schema=app.GRAPH_SCHEMA, bindingStatus="BOUND_ORIGINAL_GRAPH")
        write(root, app.GRAPH_CONTRACT, json.dumps(value))
        command(root, "add", ".")
        commit(root)
        with patch.object(app, "invoke_original", side_effect=AssertionError("no execution")):
            with self.assertRaisesRegex(ValueError, "twenty-six"):
                app.prepare_application(root, value["revision"], check=True,
                                        application_contract="package-graph-v1")

    def test_conflicting_graph_operations_refuse_before_contract_or_execution(self):
        root = self.host()
        with patch.object(app, "selected_application_contract",
                          side_effect=AssertionError("no downgraded contract-only check")):
            with self.assertRaisesRegex(ValueError, "mutually exclusive"):
                app.prepare_application(root, "a" * 40, check=True, contract_only=True,
                                        application_contract="package-graph-v1")

    def test_default_contract_reader_preserves_actual_original_22_input_contract(self):
        root = self.host()
        body = (HERE / "hanlin-application-source.inputs.json").read_bytes()
        write(root, app.CONTRACT, body)
        command(root, "add", ".")
        commit(root)
        with patch.object(app, "read_graph_contract", side_effect=AssertionError("no graph fallback")):
            value, raw = app.selected_application_contract(root, "source-v1")
        self.assertEqual(raw, body)
        self.assertEqual(value, json.loads(body))
        self.assertEqual(len(value["manifestInputs"]), 22)
        self.assertEqual(value["schema"], app.SCHEMA)

    def test_unknown_api_contract_is_rejected_without_fallback(self):
        root = self.host()
        with patch.object(app, "read_contract", side_effect=AssertionError("no fallback")), \
                patch.object(app, "read_graph_contract", side_effect=AssertionError("no fallback")):
            for selection in (None, "", "source-v2", "packages-v1"):
                with self.subTest(selection=selection):
                    with self.assertRaisesRegex(ValueError, "Unknown explicit"):
                        app.prepare_application(root, "a" * 40, application_contract=selection)

    def test_explicit_selector_is_forwarded_only_in_application_mode(self):
        preparer = self.preparer()
        root = self.host()
        for selection in ("source-v1", "package-graph-v1", "package-graph-sdk15-v1"):
            for option in ("--verify-only", "--contract-only"):
                with self.subTest(selection=selection, option=option):
                    output = root / (selection + option + ".json")
                    arguments = ["prepare-hanlin-sdk.py", "--sha", "a" * 40,
                                 "--output", str(output), "--mode", "application-v1",
                                 "--application-contract", selection, option]
                    proof = {"mode": "application-v1", "nativeAcceptance": False}
                    with patch.dict(sys.modules, {"hanlin_application_source": app}), \
                            patch.object(sys, "argv", arguments), \
                            patch.object(app, "prepare_application", return_value=proof) as prepare:
                        preparer.main()
                    self.assertEqual(prepare.call_args.kwargs, {
                        "source": None, "cache": None, "source_cache": None,
                        "check": option == "--verify-only",
                        "contract_only": option == "--contract-only",
                        "application_contract": selection})
                    self.assertEqual(json.loads(output.read_bytes()), proof)

    def test_application_selector_cannot_be_silently_ignored_in_legacy_mode(self):
        preparer = self.preparer()
        root = self.host()
        for selection in ("source-v1", "package-graph-v1", "package-graph-sdk15-v1"):
            for mode in ([], ["--mode", "packages-v1"]):
                with self.subTest(selection=selection, mode=mode):
                    output = root / ("refused-" + selection + str(len(mode)) + ".json")
                    arguments = ["prepare-hanlin-sdk.py", "--sha", "a" * 40,
                                 "--output", str(output), "--application-contract", selection, *mode]
                    with patch.object(sys, "argv", arguments), \
                            patch.object(sys, "stderr", io.StringIO()), \
                            patch.object(preparer, "initialize") as initialize, \
                            patch.object(preparer, "verify") as verify:
                        with self.assertRaises(SystemExit) as refused:
                            preparer.main()
                    self.assertEqual(refused.exception.code, 2)
                    initialize.assert_not_called()
                    verify.assert_not_called()
                    self.assertFalse(output.exists())

    def test_sdk15_pending_native_publication_blocks_every_admission_mode(self):
        root = self.host()
        body = (HERE / "hanlin-application-sdk15.inputs.json").read_bytes()
        value = json.loads(body)
        self.assertEqual(value["bindingStatus"], "PENDING_ORIGINAL_PUBLISHED_NATIVE_COHORT")
        write(root, app.SDK15_GRAPH_CONTRACT, body)
        command(root, "add", ".")
        commit(root)
        for options in ({"check": True}, {"contract_only": True}, {}):
            with self.subTest(options=options), \
                    patch.object(app, "read_contract", side_effect=AssertionError("no old source fallback")), \
                    patch.object(app, "verify_source", side_effect=AssertionError("publication still pending")), \
                    patch.object(app, "invoke_original", side_effect=AssertionError("no install before binding")):
                with self.assertRaisesRegex(ValueError, "unbound"):
                    app.prepare_application(root, value["revision"],
                        application_contract="package-graph-sdk15-v1", **options)

    def test_sdk15_committed_bytes_and_exclusive_operations_remain_mandatory(self):
        root = self.host()
        body = (HERE / "hanlin-application-sdk15.inputs.json").read_bytes()
        path = write(root, app.SDK15_GRAPH_CONTRACT, body)
        command(root, "add", ".")
        commit(root)
        path.write_bytes(body + b"\n")
        with self.assertRaisesRegex(ValueError, "committed host input"):
            app.selected_application_contract(root, "package-graph-sdk15-v1")
        with patch.object(app, "selected_application_contract",
                          side_effect=AssertionError("no downgraded contract-only check")):
            with self.assertRaisesRegex(ValueError, "mutually exclusive"):
                app.prepare_application(root, "a" * 40, check=True, contract_only=True,
                    application_contract="package-graph-sdk15-v1")

    def test_sdk15_does_not_relabel_old_fourteen_product_contract(self):
        root = self.host()
        body = (HERE / "hanlin-application-package-graph.inputs.json").read_bytes()
        write(root, app.SDK15_GRAPH_CONTRACT, body)
        command(root, "add", ".")
        commit(root)
        with self.assertRaisesRegex(ValueError, "source or acceptance scope"):
            app.selected_application_contract(root, "package-graph-sdk15-v1")

    def test_sdk15_genuine_metadata_preserves_strict_graph_and_original_source(self):
        # Constructed binding flag only: metadata admission is exercised here.
        # The shipped candidate remains pending and no native install is claimed.
        root = self.host()
        value = json.loads((HERE / "hanlin-application-sdk15.inputs.json").read_bytes())
        value["bindingStatus"] = "BOUND_ORIGINAL_GRAPH"
        write(root, app.SDK15_GRAPH_CONTRACT, json.dumps(value))
        command(root, "add", ".")
        commit(root)
        with patch.object(app, "invoke_original", side_effect=AssertionError("metadata only")):
            qualified, _ = app.selected_application_contract(root, "package-graph-sdk15-v1")
            proof = app.verify_source(Path(os.environ["HANLIN_SDK15_TEST_SOURCE"]), qualified)
        self.assertEqual(proof["revision"], value["revision"])
        self.assertEqual(qualified["products"], list(app.SDK15_PRODUCTS))
        self.assertEqual(len(qualified["products"]), 15)
        self.assertIn("HanlinScriptExtensions", qualified["products"])
        graph = qualified["profileQualification"]["packageGraphQualification"]["graph"]
        self.assertEqual(len(graph["targetOwners"]), 87)
        self.assertEqual(len(graph["binaryTargets"]), 23)
        self.assertEqual(len(graph["filesystemPackages"]), 4)
        self.assertEqual(qualified["applicationSourceCount"], 643)
        self.assertEqual(qualified["profileQualification"]["targetCount"], 82)
        self.assertFalse(qualified["runtimeAcceptance"])



class PackageGraphSourceTests(unittest.TestCase):
    """Genuine qualified graph; tiny real-Git presence files, never an installed SDK.

    The fixture is assembled only from the separately qualified original graph
    and returned descriptions. It is an explicit external test input, not a
    fabricated graph or a production native/prepared-support qualification.
    """

    @classmethod
    def setUpClass(cls):
        fixture_path = os.environ.get("HANLIN_APPLICATION_PACKAGE_GRAPH_FIXTURE")
        installer_path = os.environ.get("HANLIN_APPLICATION_GRAPH_INSTALLER")
        if not fixture_path or not installer_path:
            raise unittest.SkipTest("Genuine external graph fixture or original installer not supplied; graph controls NOT_RUN")
        cls.fixture = app.json_value(Path(fixture_path).read_bytes())
        if cls.fixture.get("scope") != "QUALIFIED_ORIGINAL_GRAPH_WITH_SOURCE_PRESENCE_FIXTURES":
            raise AssertionError("Explicit original graph/source-fixture scope is required")
        cls.contract = cls.fixture["contract"]
        cls.profile = cls.fixture["profile"]
        installer = Path(installer_path)
        if app.digest(installer.read_bytes()) != cls.contract["bootstrap"][app.BOOTSTRAP[0]]["sha256"]:
            raise AssertionError("Original installer fixture identity differs")
        cls.original = app.original_module(installer, "qualified_original_graph_tools")
        graph = cls.profile["packageGraphQualification"]["graph"]
        if app.canonical_json_sha256(graph) != cls.fixture["originalGraphSHA256"]:
            raise AssertionError("Genuine original graph input differs")

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="hanlin-qualified-graph-")
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.sdk = self.base / "source-presence-fixture"
        self.sdk.mkdir()
        self.contract = copy.deepcopy(type(self).contract)
        self.profile = copy.deepcopy(type(self).profile)
        graph = self.profile["packageGraphQualification"]["graph"]
        manifests = self.fixture["retainedManifestText"]
        for name in graph["sourcePaths"]:
            path = self.sdk / name
            if name in manifests:
                body = manifests[name].encode("utf-8")
                self.assertEqual(app.digest(body), self.contract["manifestInputs"][name])
                write(self.sdk, name, body)
            elif name.endswith(".py"):
                write(self.sdk, name, "# Explicit source-presence fixture; never executed.\n")
            else:
                path.mkdir(parents=True, exist_ok=True)
                write(path, "fixture-source.swift", "// Explicit tiny presence fixture; never compiled.\n")

    def graph(self, profile=None):
        return (profile or self.profile)["packageGraphQualification"]["graph"]

    def refresh_graph_digest(self, profile):
        qualification = profile["packageGraphQualification"]
        qualification["graphSHA256"] = app.canonical_json_sha256(qualification["graph"])

    def inspect(self):
        return app.inspect_package_graph(self.sdk, self.contract, self.profile, self.original)

    def test_complete_original_graph_check_does_not_evaluate_swift(self):
        with patch.object(self.original, "selected_package_graph", side_effect=AssertionError("no selector")), \
                patch.object(self.original, "selected_source_paths", side_effect=AssertionError("no selector")), \
                patch.object(self.original, "package_description", side_effect=AssertionError("no Swift")), \
                patch.object(self.original, "run", side_effect=AssertionError("no process")), \
                patch.object(subprocess, "run", side_effect=AssertionError("no subprocess")):
            graph, patterns = self.inspect()
        self.assertEqual(graph, self.graph())
        self.assertEqual(patterns, self.profile["packageGraphQualification"]["sourcePatterns"])
        self.assertEqual(len(graph["filesystemPackages"]), 4)
        self.assertEqual(len(graph["targetOwners"]), 87)
        self.assertEqual(len(graph["binaryTargets"]), 23)

    def test_retained_binary_omission_and_manifest_tamper_are_refused(self):
        for name in ("Libffi", "NodeMobile"):
            with self.subTest(binary=name):
                profile = copy.deepcopy(self.profile)
                graph = self.graph(profile)
                graph["binaryTargets"] = [row for row in graph["binaryTargets"] if row["name"] != name]
                profile["binaryTargets"] = graph["binaryTargets"]
                self.refresh_graph_digest(profile)
                with self.assertRaisesRegex(ValueError, "binary/managed closure"):
                    app.qualified_package_graph(self.contract, profile)
        manifest = "Vendor/NodeMobile/Package.swift"
        with (self.sdk / manifest).open("ab") as stream:
            stream.write(b"\n// changed retained package fixture\n")
        with self.assertRaisesRegex(ValueError, "Retained package manifest differs"):
            self.inspect()

    def test_canonical_package_owner_and_physical_alias_are_refused(self):
        profile = copy.deepcopy(self.profile)
        self.graph(profile)["targetOwners"]["Libffi"]["packagePath"] = "."
        self.refresh_graph_digest(profile)
        with self.assertRaisesRegex(ValueError, "module owner differs"):
            app.qualified_package_graph(self.contract, profile)
        profile = copy.deepcopy(self.profile)
        description = profile["description"]
        description["targets"][-1]["name"] = description["targets"][0]["name"]
        profile["descriptionSHA256"] = app.canonical_json_sha256(description)
        profile["packageGraphQualification"]["rootDescriptionSHA256"] = profile["descriptionSHA256"]
        with self.assertRaisesRegex(ValueError, "Duplicate original target"):
            app.qualified_package_graph(self.contract, profile)
        original = self.sdk / "Vendor/NodeMobile"
        outside = self.base / "foreign-package-fixture"
        original.rename(outside)
        original.symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "canonical SDK source ownership"):
            self.inspect()

    def test_retained_source_drift_cannot_hide_behind_git_status_or_graph(self):
        graph, _ = self.inspect()
        command(self.sdk, "init", "--quiet")
        command(self.sdk, "remote", "add", "origin", app.REPOSITORY)
        command(self.sdk, "add", ".")
        commit(self.sdk)
        fixture_git = {
            "revision": command(self.sdk, "rev-parse", "HEAD").decode().strip(),
            "tree": command(self.sdk, "rev-parse", "HEAD^{tree}").decode().strip(),
        }
        head = app.head_index(self.sdk, fixture_git)
        inventory_profile = {"sourcePaths": graph["sourcePaths"], "generatedSHA256": {}}
        before, _ = app.installed_inventory(self.sdk, head, inventory_profile,
                                           self.original.BOOTSTRAP_PATTERNS, {}, {})
        target = graph["targetOwners"]["HanlinExpoNativeAPICore"]["targetPath"] + "/fixture-source.swift"
        self.assertIn(target, before)
        preserved_graph = copy.deepcopy(graph)
        command(self.sdk, "update-index", "--assume-unchanged", target)
        write(self.sdk, target, "// Changed retained source after first observation.\n")
        self.assertEqual(command(self.sdk, "status", "--porcelain", "--untracked-files=all"), b"")
        self.assertEqual(self.graph(), preserved_graph)
        with self.assertRaisesRegex(ValueError, "physical source bytes differ"):
            app.installed_inventory(self.sdk, head, inventory_profile,
                                    self.original.BOOTSTRAP_PATTERNS, {}, {})


class OriginalInvocationStreamTests(unittest.TestCase):
    """Real disposable Python children; no Hanlin installer, Git or native run."""

    def invoke_child(self, body, *, broken_stdout=False):
        with tempfile.TemporaryDirectory(prefix="hanlin-invocation-streams-") as temporary:
            root = Path(temporary)
            child = root / "disposable-child.py"
            child.write_text(body, encoding="utf-8")
            out_bytes, err_bytes = io.BytesIO(), io.BytesIO()
            out_text = io.TextIOWrapper(out_bytes, encoding="utf-8")
            err_text = io.TextIOWrapper(err_bytes, encoding="utf-8")
            actual_run = subprocess.run
            seen_failures = []

            def observed_run(*args, **kwargs):
                # Observe the genuine raised object; the actual child still runs.
                try:
                    return actual_run(*args, **kwargs)
                except subprocess.CalledProcessError as failure:
                    seen_failures.append(failure)
                    raise

            class BrokenBinarySink:
                def write(self, data):
                    raise OSError("fixture stdout sink unavailable")
                def flush(self):
                    raise AssertionError("write already failed")

            class BrokenTextSink:
                buffer = BrokenBinarySink()

            with patch.object(app.subprocess, "run", side_effect=observed_run), \
                    patch.object(app.sys, "stdout", BrokenTextSink() if broken_stdout else out_text), \
                    patch.object(app.sys, "stderr", err_text):
                try:
                    value = app.invoke_original(
                        child, root, root / "lock.json", root / "native-cache", check=False)
                    failure = None
                except subprocess.CalledProcessError as caught:
                    value, failure = None, caught
            out_text.flush()
            err_text.flush()
            observed = {
                "value": value, "failure": failure, "seen_failures": seen_failures,
                "stdout": out_bytes.getvalue(), "stderr": err_bytes.getvalue(),
                "expected_argv": [sys.executable, str(child), "--host-root", str(root),
                    "--lock", str(root / "lock.json"), "--destination", app.DESTINATION,
                    "--cache", str(root / "native-cache")],
            }
            out_text.close()
            err_text.close()
            return observed

    def test_failed_original_streams_survive_and_exception_is_preserved(self):
        stdout = b"original stdout\r\n\xff\x00tail"
        stderr = b"original cause\r\n\xfe\x00detail\n"
        body = ("import sys\n"
                f"sys.stdout.buffer.write({stdout!r}); sys.stdout.buffer.flush()\n"
                f"sys.stderr.buffer.write({stderr!r}); sys.stderr.buffer.flush()\n"
                "raise SystemExit(23)\n")
        observed = self.invoke_child(body)
        failure = observed["failure"]
        self.assertIs(failure, observed["seen_failures"][0])
        self.assertEqual(failure.returncode, 23)
        self.assertEqual(failure.cmd, observed["expected_argv"])
        self.assertEqual(failure.stdout, stdout)
        self.assertEqual(failure.stderr, stderr)
        self.assertEqual(observed["stdout"], stdout)
        self.assertEqual(observed["stderr"], stderr)

    def test_success_json_and_quiet_forwarding_remain_unchanged(self):
        expected = {"fixture": True, "nativeAcceptance": False}
        body = ("import sys\n"
                f"sys.stdout.buffer.write({json.dumps(expected).encode()!r})\n"
                "sys.stderr.buffer.write(b'fixture success note\\n')\n")
        observed = self.invoke_child(body)
        self.assertIsNone(observed["failure"])
        self.assertEqual(observed["seen_failures"], [])
        self.assertEqual(observed["value"], expected)
        self.assertEqual(observed["stdout"], b"")
        self.assertEqual(observed["stderr"], b"")

    def test_forwarding_error_preserves_original_failure_and_other_stream(self):
        body = ("import sys\n"
                "sys.stdout.buffer.write(b'original stdout')\n"
                "sys.stderr.buffer.write(b'original failure detail')\n"
                "raise SystemExit(29)\n")
        observed = self.invoke_child(body, broken_stdout=True)
        failure = observed["failure"]
        self.assertIs(failure, observed["seen_failures"][0])
        self.assertEqual(failure.returncode, 29)
        self.assertEqual(failure.stdout, b"original stdout")
        self.assertEqual(failure.stderr, b"original failure detail")
        self.assertEqual(observed["stderr"], b"original failure detail")
        self.assertTrue(any("Could not forward original installer stdout" in note
                            and "fixture stdout sink unavailable" in note
                            for note in getattr(failure, "__notes__", ())))


if __name__ == "__main__":
    unittest.main(verbosity=2)
