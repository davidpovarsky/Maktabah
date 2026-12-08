"""Negative controls for complete native ownership and archive composition."""
import importlib.util
from pathlib import Path
import plistlib
import tarfile
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location("original_expo_pod_inputs",
    ROOT / "Scripts/CI/original_expo_pod_inputs.py")
native = importlib.util.module_from_spec(spec)
spec.loader.exec_module(native)


class OriginalExpoPodInputsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def framework(self, name):
        root = self.root / name
        (root / "Resources").mkdir(parents=True)
        (root / "Modules").mkdir()
        (root / "Binary").write_bytes(b"native binary control")
        (root / "Resources/Info.plist").write_bytes(b"original metadata")
        (root / "Modules/module.modulemap").write_bytes(b"original module declaration")
        (root / "Info.plist").symlink_to("Resources/Info.plist")
        return root

    def test_complete_equality_includes_metadata_modules_and_internal_links(self):
        root = self.framework("Original.framework")
        before = native.tree_inventory(root)
        self.assertEqual(before["Info.plist"], {"symlink": "Resources/Info.plist"})
        self.assertIn("Resources/Info.plist", before)
        self.assertIn("Modules/module.modulemap", before)
        (root / "Modules/module.modulemap").write_bytes(b"another module owner")
        self.assertNotEqual(native.tree_inventory(root), before)

    def test_same_binary_does_not_hide_missing_resource_or_extra_implementation(self):
        root = self.framework("Original.framework")
        before = native.tree_inventory(root)
        (root / "Modules/module.modulemap").unlink()
        self.assertNotEqual(native.tree_inventory(root), before)
        (root / "Modules/module.modulemap").write_bytes(b"original module declaration")
        (root / "OtherImplementation.dylib").write_bytes(b"unexpected owner")
        self.assertNotEqual(native.tree_inventory(root), before)

    def test_framework_link_cannot_escape_complete_owned_inventory(self):
        root = self.framework("Original.framework")
        outside = self.root / "Outside"
        outside.write_bytes(b"unowned data")
        (root / "Escape").symlink_to("../Outside")
        with self.assertRaisesRegex(RuntimeError, "Escaping framework link"):
            native.tree_inventory(root)

    def test_archive_preserves_complete_source_tree_and_refuses_overwrite(self):
        root = self.framework("Original.framework")
        before = native.tree_inventory(root)
        archive = self.root / "product.tar.gz"
        native.archive_trees(archive, [(root, "Products/Original.framework")])
        destination = self.root / "Unpacked"
        destination.mkdir()
        with tarfile.open(archive) as stream:
            stream.extractall(destination, filter="data")
        self.assertEqual(native.tree_inventory(destination / "Products/Original.framework"), before)
        self.assertEqual(native.tree_inventory(root), before)
        with self.assertRaisesRegex(RuntimeError, "Refusing to replace"):
            native.archive_trees(archive, [(root, "Products/Original.framework")])

    def test_platform_selection_preserves_device_and_universal_simulator(self):
        root = self.root / "Original.xcframework"
        root.mkdir()
        device = {"LibraryIdentifier": "ios-arm64", "LibraryPath": "Original.framework",
                  "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"]}
        simulator = {**device, "LibraryIdentifier": "ios-arm64_x86_64-simulator",
                     "SupportedPlatformVariant": "simulator", "SupportedArchitectures": ["arm64", "x86_64"]}
        (root / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": [device, simulator]}))
        self.assertEqual(native.selected_framework(root, "iphoneos"), root / "ios-arm64/Original.framework")
        self.assertEqual(native.selected_framework(root, "iphonesimulator"),
                         root / "ios-arm64_x86_64-simulator/Original.framework")
        (root / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": [device, device]}))
        with self.assertRaisesRegex(RuntimeError, "ambiguous"):
            native.selected_framework(root, "iphoneos")

    def test_non_native_slice_cannot_supply_required_arm64_product(self):
        root = self.root / "Original.xcframework"
        root.mkdir()
        (root / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": [{
            "LibraryIdentifier": "ios-x86_64-simulator", "LibraryPath": "Original.framework",
            "SupportedPlatform": "ios", "SupportedPlatformVariant": "simulator",
            "SupportedArchitectures": ["x86_64"]}]}))
        with self.assertRaisesRegex(RuntimeError, "arm64"):
            native.selected_framework(root, "iphonesimulator")


if __name__ == "__main__":
    unittest.main()
