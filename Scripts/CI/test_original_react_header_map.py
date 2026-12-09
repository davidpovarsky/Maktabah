#!/usr/bin/env python3
"""Focused authority and path controls for the original CocoaPods header map."""
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import tempfile
import unittest

API = runpy.run_path(str(Path(__file__).with_name("original_expo_pod_inputs.py")))
PRODUCER = API["REACT_HEADER_PRODUCER"]
MAP = '''module yoga {
  header "yoga/Yoga.h"
  export *
}
module RCTDeprecation {
  header "RCTDeprecation/RCTDeprecation.h"
  export *
}
module ReactNativeHeaders_react {
  header "react/flags.h"
  export *
}
'''


class HeaderMapAuthorityTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name) / "hanlin"
        self.framework = self.root / "Artifacts/ReactNativeHeaders.xcframework"
        self.framework.mkdir(parents=True)
        self.revision = "a" * 40
        self.producer = b"original manufacturer fixture, never production acceptance"
        self.source_hash = hashlib.sha256(self.producer).hexdigest()
        self.catalog = {
            "artifacts": [{"target": "ReactNativeHeaders",
                           "installPath": "Artifacts/ReactNativeHeaders.xcframework"}],
            "inputSHA256": {PRODUCER: self.source_hash},
        }
        self.native = {
            "pinned_files": lambda root, names, revision:
                (self.revision, {PRODUCER: self.producer})
        }
        libraries = []
        slices = {}
        for identifier, variant in [
            ("ios-arm64", None), ("ios-arm64_x86_64-simulator", "simulator")
        ]:
            headers = self.framework / identifier / "Headers"
            for name in ["yoga/Yoga.h", "RCTDeprecation/RCTDeprecation.h", "react/flags.h"]:
                path = headers / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("/* Original header fixture. */\n")
            item = {
                "LibraryIdentifier": identifier, "LibraryPath": "libHeaders.a",
                "HeadersPath": "Headers", "SupportedPlatform": "ios",
                "SupportedArchitectures": ["arm64"],
            }
            if variant:
                item["SupportedPlatformVariant"] = variant
            libraries.append(item)
            (self.framework / identifier / "libHeaders.a").write_bytes(b"fixture archive")
            slices[identifier] = {
                "headersPath": "Headers", "content": MAP,
                "sha256": hashlib.sha256(MAP.encode()).hexdigest(),
            }
        self.info = {"AvailableLibraries": libraries}
        self.saved = {"schemaVersion": 1, "artifactSHA256": "b" * 64, "slices": slices}
        self.manifest = {"name": "ReactNativeHeaders", "sha256": "b" * 64}
        self.flush()

    def flush(self):
        (self.framework / "Info.plist").write_bytes(plistlib.dumps(self.info))
        (self.framework / API["REACT_HEADER_MAP"]).write_text(json.dumps(self.saved))
        (self.framework / ".artifact-manifest.json").write_text(json.dumps(self.manifest))

    def recover(self):
        return API["original_react_header_map"](
            self.native, self.catalog, self.root, self.revision
        )

    def refused(self, message):
        with self.assertRaisesRegex(RuntimeError, message):
            self.recover()

    def test_exact_original_bytes_and_framework_unchanged(self):
        before = API["tree_inventory"](self.framework)
        raw, proof = self.recover()
        self.assertEqual(raw, MAP.encode())
        self.assertEqual(proof["normalizedInventory"], before)
        self.assertEqual(API["tree_inventory"](self.framework), before)
        self.assertFalse(proof["qualifiedFrameworkModified"])
        self.assertEqual(len(proof["slices"]), 2)
        self.assertEqual(len(proof["headersInventory"]), 3)

    def test_missing_catalog_owner(self):
        self.catalog["artifacts"] = []
        self.refused("unique.*catalog")

    def test_duplicate_catalog_owner(self):
        self.catalog["artifacts"] *= 2
        self.refused("unique.*catalog")

    def test_catalog_producer_hash_changed(self):
        self.catalog["inputSHA256"][PRODUCER] = "0" * 64
        self.refused("producer differs")

    def test_another_producer_revision(self):
        self.native["pinned_files"] = lambda *args: ("c" * 40, {PRODUCER: self.producer})
        self.refused("producer inventory")

    def test_extra_producer_file(self):
        self.native["pinned_files"] = lambda *args: (
            self.revision, {PRODUCER: self.producer, "extra": b"x"}
        )
        self.refused("producer inventory")

    def test_foreign_artifact_identity(self):
        self.manifest["sha256"] = "c" * 64
        self.flush()
        self.refused("another native artifact")

    def test_foreign_artifact_name(self):
        self.manifest["name"] = "React"
        self.flush()
        self.refused("another native artifact")

    def test_unknown_authority_schema(self):
        self.saved["schemaVersion"] = 2
        self.flush()
        self.refused("another native artifact")

    def test_authority_symlink(self):
        path = self.framework / API["REACT_HEADER_MAP"]
        saved = path.read_bytes()
        path.unlink()
        other = self.root / "unsealed.json"
        other.write_bytes(saved)
        path.symlink_to(other)
        self.refused("regular sealed files")

    def test_missing_authority(self):
        (self.framework / API["REACT_HEADER_MAP"]).unlink()
        self.refused("regular sealed files")

    def test_missing_original_map_slice(self):
        self.saved["slices"].pop("ios-arm64")
        self.flush()
        self.refused("slice ownership")

    def test_extra_original_map_slice(self):
        self.saved["slices"]["foreign"] = self.saved["slices"]["ios-arm64"]
        self.flush()
        self.refused("slice ownership")

    def test_wrong_platform(self):
        self.info["AvailableLibraries"][0]["SupportedPlatform"] = "macos"
        self.flush()
        self.refused("both genuine iOS slices")

    def test_no_arm64(self):
        self.info["AvailableLibraries"][0]["SupportedArchitectures"] = ["x86_64"]
        self.flush()
        self.refused("both genuine iOS slices")

    def test_unsafe_slice_header_path(self):
        self.info["AvailableLibraries"][0]["HeadersPath"] = "../Headers"
        self.flush()
        self.refused("Unsafe.*slice path")

    def test_sidecar_header_path_disagrees(self):
        self.saved["slices"]["ios-arm64"]["headersPath"] = "OtherHeaders"
        self.flush()
        self.refused("source path changed")

    def test_map_bytes_changed(self):
        self.saved["slices"]["ios-arm64"]["content"] += "\n"
        self.flush()
        self.refused("content changed")

    def test_namespace_removed_even_with_recomputed_hash(self):
        value = self.saved["slices"]["ios-arm64"]
        value["content"] = MAP.replace("ReactNativeHeaders_react", "ForeignNamespace")
        value["sha256"] = hashlib.sha256(value["content"].encode()).hexdigest()
        self.flush()
        self.refused("namespace ownership")

    def test_duplicate_namespace(self):
        value = self.saved["slices"]["ios-arm64"]
        value["content"] = MAP + "\nmodule yoga {\n  export *\n}\n"
        value["sha256"] = hashlib.sha256(value["content"].encode()).hexdigest()
        self.flush()
        self.refused("namespace ownership")

    def test_header_traversal(self):
        value = self.saved["slices"]["ios-arm64"]
        value["content"] = MAP.replace("yoga/Yoga.h", "../unowned.h")
        value["sha256"] = hashlib.sha256(value["content"].encode()).hexdigest()
        self.flush()
        self.refused("Unsafe.*header reference")

    def test_missing_header(self):
        (self.framework / "ios-arm64/Headers/yoga/Yoga.h").unlink()
        self.refused("missing or foreign header")

    def test_header_symlink_outside_slice(self):
        path = self.framework / "ios-arm64/Headers/yoga/Yoga.h"
        path.unlink()
        other = self.root / "foreign.h"
        other.write_text("foreign")
        path.symlink_to(other)
        self.refused("missing or foreign header")

    def test_different_maps_across_slices(self):
        value = self.saved["slices"]["ios-arm64"]
        value["content"] = MAP + "\n"
        value["sha256"] = hashlib.sha256(value["content"].encode()).hexdigest()
        self.flush()
        self.refused("not identical")

    def test_different_headers_across_slices(self):
        (self.framework / "ios-arm64/Headers/yoga/Yoga.h").write_text("changed")
        self.refused("not identical")

    def test_unreviewed_discoverable_sdk_map(self):
        (self.framework / "ios-arm64/Headers/module.modulemap").write_text(MAP)
        self.refused("normalized SwiftPM")

    def test_framework_symlink(self):
        original = self.framework.with_name("Actual.xcframework")
        self.framework.rename(original)
        self.framework.symlink_to(original, target_is_directory=True)
        self.refused("escaped.*owner")


if __name__ == "__main__":
    unittest.main()
