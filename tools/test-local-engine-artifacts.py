#!/usr/bin/env python3
"""Conservative local-artifact boundary controls, never app/native acceptance.

The current source audit uses actual Git objects and physical source files.
Tamper controls use isolated physical copies and a read-only Git-directory
pointer. Small archive/framework fixtures exercise refusal boundaries; the
architecture command in those fixtures is explicitly replaced.
"""
import copy
import hashlib
import io
import json
from pathlib import Path
import plistlib
import runpy
import shutil
import tarfile
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
MODULE = runpy.run_path(str(ROOT / "Scripts/CI/local_engine_artifacts.py"))
NS = MODULE["verify_source"].__globals__


def record(raw):
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


class OriginalSourceControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.review = MODULE["load_review"](ROOT)
        cls.config = json.loads((ROOT / "Scripts/CI/hq-stage2-focused-apple.inputs.json").read_bytes())

    def test_actual_source_matches_exact_original_engine_producer(self):
        result = MODULE["verify_source"](ROOT, self.config, self.review)
        self.assertEqual(result["original_engine_producer"], MODULE["BASELINE"])
        self.assertEqual(result["physical_inputs_verified"], 39)
        self.assertEqual(result["otzaria_preserved_entries"], 43)
        self.assertEqual(result["zayit_preserved_entries"], 18)
        self.assertFalse(result["app_acceptance"])

    def test_unreviewed_producer_or_rebuild_selection_is_rejected(self):
        for field, value in (("engine_producer_sha", "1" * 40), ("rebuild_zayit_framework", True),
                             ("rebuild_zayit_framework", "false"), ("engine_trees", {})):
            cfg = copy.deepcopy(self.config)
            cfg[field] = value
            with self.subTest(field=field, value=value), self.assertRaisesRegex(RuntimeError, "baseline"):
                MODULE["verify_source"](ROOT, cfg, self.review)

    def test_changed_compiled_source_lock_and_builder_are_rejected(self):
        with tempfile.TemporaryDirectory(prefix="otz-engine-source-control-") as folder:
            target = Path(folder)
            gitdir = MODULE["text"](ROOT, "rev-parse", "--absolute-git-dir")
            (target / ".git").write_text("gitdir: " + gitdir + "\n")
            inputs = {}
            for row in self.review["engines"].values():
                inputs.update(row["compiled_source_objects"])
            verifier = self.review["original_framework_verifier"]
            inputs[verifier["path"]] = verifier["identity"]
            for path in inputs:
                destination = target / path
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(ROOT / path, destination)
            for path in ("Vendor/ZayitSearchPort/Rust/src/ffi.rs",
                         "Vendor/ZayitSearchPort/Rust/Cargo.lock",
                         "Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh"):
                file = target / path
                original = file.read_bytes()
                file.write_bytes(original + b"\nchanged physical compiler input\n")
                try:
                    with self.subTest(path=path), self.assertRaisesRegex(RuntimeError, "Physical compiled"):
                        MODULE["verify_source"](target, self.config, self.review)
                finally:
                    file.write_bytes(original)

    def test_old_zayit_route_still_rejects_original_packaging_delta(self):
        hq = runpy.run_path(str(ROOT / "Scripts/CI/hq-stage2-focused-apple.py"))
        with self.assertRaisesRegex(RuntimeError, "matching rebuilt framework"):
            hq["zayit_build_plan"](self.config)


class ArtifactBoundaryControls(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="otz-engine-artifact-control-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.framework = "Fixture.xcframework"
        self.contents = {"Info.plist": b"archive fixture only", "ios-arm64/libfixture.a": b"fixture"}
        self.row = {"framework": self.framework, "framework_files":
                    {name: record(raw) for name, raw in self.contents.items()}}

    def archive(self, *, extra=None, omitted=None, duplicate=False):
        path = self.root / "fixture.tar"
        with tarfile.open(path, "w") as packed:
            for name, raw in self.contents.items():
                if name == omitted:
                    continue
                member = tarfile.TarInfo(self.framework + "/" + name)
                member.size = len(raw)
                packed.addfile(member, io.BytesIO(raw))
                if duplicate and name == "Info.plist":
                    packed.addfile(member, io.BytesIO(raw))
            if extra:
                packed.addfile(*extra)
        self.row["archive"] = record(path.read_bytes())
        return path

    def test_exact_archive_member_inventory_only(self):
        path = self.archive()
        self.assertEqual(MODULE["inspect_archive"](path, self.row), self.row["archive"])

    def test_substituted_archive_is_rejected_before_member_use(self):
        path = self.archive()
        raw = path.read_bytes()
        path.write_bytes(b"x" + raw[1:])
        with self.assertRaisesRegex(RuntimeError, "stale or substituted"):
            MODULE["inspect_archive"](path, self.row)

    def test_missing_framework_member_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "inventory differs"):
            MODULE["inspect_archive"](self.archive(omitted="Info.plist"), self.row)

    def test_duplicate_member_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "duplicate"):
            MODULE["inspect_archive"](self.archive(duplicate=True), self.row)

    def test_parent_escape_or_unreviewed_member_is_rejected(self):
        for name in ("../escape", "/absolute", self.framework + "/unreviewed.a"):
            member = tarfile.TarInfo(name)
            member.size = 1
            with self.subTest(name=name), self.assertRaises(RuntimeError):
                MODULE["inspect_archive"](self.archive(extra=(member, io.BytesIO(b"x"))), self.row)

    def test_symbolic_and_hard_link_members_are_rejected(self):
        for kind in (tarfile.SYMTYPE, tarfile.LNKTYPE):
            member = tarfile.TarInfo(self.framework + "/alias")
            member.type = kind
            member.linkname = self.framework + "/Info.plist"
            with self.subTest(kind=kind), self.assertRaisesRegex(RuntimeError, "aliased"):
                MODULE["inspect_archive"](self.archive(extra=(member, None)), self.row)

    def framework_fixture(self):
        row = {"destination": "Vendor/Fixture", "framework": self.framework,
               "header": "fixture.h", "library": "libfixture.a"}
        base = self.root / row["destination"] / self.framework
        entries = []
        for name, arches, variant in (("ios-arm64", ["arm64"], None),
                                      ("ios-arm64_x86_64-simulator", ["arm64", "x86_64"], "simulator")):
            folder = base / name
            (folder / "Headers").mkdir(parents=True)
            (folder / row["library"]).write_bytes(b"explicit nonnative binary fixture")
            (folder / "Headers" / row["header"]).write_bytes(b"fixture header")
            entry = {"LibraryIdentifier": name, "LibraryPath": row["library"],
                     "SupportedArchitectures": arches, "SupportedPlatform": "ios", "HeadersPath": "Headers"}
            if variant:
                entry["SupportedPlatformVariant"] = variant
            entries.append(entry)
        info = {"CFBundlePackageType": "XFWK", "XCFrameworkFormatVersion": "1.0", "AvailableLibraries": entries}
        (base / "Info.plist").write_bytes(plistlib.dumps(info))
        row["framework_files"] = {p.relative_to(base).as_posix(): record(p.read_bytes())
                                  for p in base.rglob("*") if p.is_file()}
        return row, base

    @staticmethod
    def fixture_architecture(path):
        return {"arm64", "x86_64"} if "simulator" in str(path) else {"arm64"}

    def test_exact_installed_inventory_and_architecture_fixture(self):
        row, _ = self.framework_fixture()
        with mock.patch.dict(NS, architecture=self.fixture_architecture):
            observed = MODULE["inspect_framework"](self.root, row)
        self.assertEqual(len(observed["framework_files"]), 5)
        self.assertEqual(len(observed["architectures"]), 2)

    def test_stale_installed_binary_is_rejected_before_architecture(self):
        row, base = self.framework_fixture()
        (base / "ios-arm64" / row["library"]).write_bytes(b"old release binary")
        with mock.patch.dict(NS, architecture=mock.Mock(side_effect=AssertionError("must not inspect"))):
            with self.assertRaisesRegex(RuntimeError, "stale or substituted"):
                MODULE["inspect_framework"](self.root, row)

    def test_installed_symbolic_alias_is_rejected(self):
        row, base = self.framework_fixture()
        path = base / "ios-arm64" / row["library"]
        raw = path.read_bytes()
        path.unlink()
        other = self.root / "other.a"
        other.write_bytes(raw)
        path.symlink_to(other)
        with self.assertRaisesRegex(RuntimeError, "symbolic link"):
            MODULE["inspect_framework"](self.root, row)

    def test_wrong_actual_architecture_is_rejected(self):
        row, _ = self.framework_fixture()
        with mock.patch.dict(NS, architecture=lambda _: {"x86_64"}):
            with self.assertRaisesRegex(RuntimeError, "binary architecture"):
                MODULE["inspect_framework"](self.root, row)

    def test_stale_platform_declaration_is_rejected(self):
        row, base = self.framework_fixture()
        path = base / "Info.plist"
        info = plistlib.loads(path.read_bytes())
        info["AvailableLibraries"][0]["SupportedPlatform"] = "macos"
        path.write_bytes(plistlib.dumps(info))
        row["framework_files"]["Info.plist"] = record(path.read_bytes())
        with mock.patch.dict(NS, architecture=self.fixture_architecture):
            with self.assertRaisesRegex(RuntimeError, "platform"):
                MODULE["inspect_framework"](self.root, row)


if __name__ == "__main__":
    unittest.main(verbosity=2)
