"""Ownership-planner controls only; fixtures cannot admit a real SDK or app."""
import copy
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import original_expo_pod_inputs as native
import original_editor_shared_runtime as shared


class StaticAssetControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.path = self.root / shared.POD_XCCONFIG
        self.path.parent.mkdir(parents=True)
        libraries = ''.join(' -l"' + pod + '"' for pod in shared.PODS)
        self.raw = ('HEADER_SEARCH_PATHS = $(inherited) ORIGINAL\n'
                    'OTHER_LDFLAGS = $(inherited) -ObjC' + libraries +
                    ' -framework "ExpoAsset" -framework "ExpoModulesCore" -lc++\n'
                    'OTHER_CFLAGS = $(inherited) -DORIGINAL\n'
                    'OTHER_SWIFT_FLAGS = $(inherited) -D COCOAPODS\n'
                    'FRAMEWORK_SEARCH_PATHS = $(inherited) ORIGINAL\n')
        self.path.write_text(self.raw)
        self.proof = {'schema': 'otzaria.original-expo-static-owner/1', 'module': 'ExpoAsset',
                      'owner': 'AnytypeOriginalEditor.framework', 'publicSymbols': [native.ASSET_ENTRY],
                      'ownerBinary': {'sha256': 'f' * 64}, 'nativeBuildAcceptance': False}
        self.source = {'pod_source_contracts': {pod: {} for pod in shared.PODS},
                       native.STATIC_OWNER_FIELD: self.proof}

    def plan(self):
        return shared.plan_pod_link_route(self.root, self.source)

    def test_exact_original_link_and_selective_autolink_inverse(self):
        plan = self.plan()
        after = self.raw.replace(plan['before_line'], plan['after_line'], 1)
        self.assertEqual(after.replace(plan['after_line'], plan['before_line'], 1), self.raw)
        self.assertNotIn('-framework "ExpoAsset"', after)
        self.assertIn('-framework "ExpoModulesCore"', after)
        self.assertIn('-D COCOAPODS -Xfrontend -disable-autolink-framework -Xfrontend ExpoAsset', after)
        self.assertIn('OTHER_CFLAGS = $(inherited) -DORIGINAL\n', after)
        self.assertEqual(plan['swift_autolink_frameworks_disabled'], ['ExpoAsset'])

    def test_absent_original_swift_line_retains_inheritance(self):
        self.raw = self.raw.replace('OTHER_SWIFT_FLAGS = $(inherited) -D COCOAPODS\n', '')
        self.path.write_text(self.raw)
        plan = self.plan()
        after = self.raw.replace(plan['before_line'], plan['after_line'], 1)
        self.assertIn('OTHER_SWIFT_FLAGS = $(inherited) -Xfrontend', after)
        self.assertEqual(after.replace(plan['after_line'], plan['before_line'], 1), self.raw)

    def test_missing_asset_link_is_rejected(self):
        self.path.write_text(self.raw.replace(' -framework "ExpoAsset"', ''))
        with self.assertRaises(RuntimeError): self.plan()

    def test_duplicate_asset_link_is_rejected(self):
        self.path.write_text(self.raw.replace(' -framework "ExpoAsset"', ' -framework "ExpoAsset"' * 2))
        with self.assertRaises(RuntimeError): self.plan()

    def test_ambiguous_swift_line_is_rejected(self):
        self.path.write_text(self.raw + 'OTHER_SWIFT_FLAGS = FOREIGN\n')
        with self.assertRaises(RuntimeError): self.plan()

    def test_other_owner_is_rejected(self):
        self.proof['owner'] = 'Foreign.framework'
        with self.assertRaises(RuntimeError): self.plan()

    def test_missing_actual_metadata_accessor_is_rejected(self):
        self.proof['publicSymbols'] = []
        with self.assertRaises(RuntimeError): self.plan()

    def test_legacy_route_keeps_original_asset_link(self):
        del self.source[native.STATIC_OWNER_FIELD]
        plan = self.plan()
        after = self.raw.replace(plan['before_line'], plan['after_line'], 1)
        self.assertIn('-framework "ExpoAsset"', after)
        self.assertNotIn('-disable-autolink-framework', after)

    def test_real_nm_visibility_grammar_keeps_only_public_asset_abi(self):
        raw = ('00000000000013c8 (__TEXT,__text) external [no dead strip] ' + native.ASSET_ENTRY + '\n'
               '0000000000001440 (__TEXT,__text) weak private external _$s9ExpoAssetPrivate\n'
               '0000000000001320 (__TEXT,__text) external _OtherOriginalModule\n')
        self.assertEqual(native.original_asset_public_symbols(raw), [native.ASSET_ENTRY])

    def test_private_accessor_cannot_substitute_public_abi(self):
        raw = '00000000000013c8 (__TEXT,__text) private external ' + native.ASSET_ENTRY + '\n'
        with self.assertRaises(RuntimeError): native.original_asset_public_symbols(raw)

    def test_single_actual_image_owner_projection(self):
        symbols = {'AnytypeOriginalEditor.framework': {native.ASSET_ENTRY}, 'Maktabah.app': {'_main'}}
        result = native.verify_app_static_owner(self.proof, symbols)
        self.assertFalse(result['duplicateDefinitions'])

    def test_duplicate_definition_in_app_is_rejected(self):
        symbols = {'AnytypeOriginalEditor.framework': {native.ASSET_ENTRY}, 'Maktabah.app': {native.ASSET_ENTRY}}
        with self.assertRaises(RuntimeError): native.verify_app_static_owner(self.proof, symbols)

    def test_other_asset_namespace_in_another_image_is_rejected(self):
        symbols = {'AnytypeOriginalEditor.framework': {native.ASSET_ENTRY}, 'Other.framework': {'_$s9ExpoAssetForeign'}}
        with self.assertRaises(RuntimeError): native.verify_app_static_owner(self.proof, symbols)

    def test_missing_sdk_definition_is_rejected(self):
        symbols = {'AnytypeOriginalEditor.framework': set(), 'Maktabah.app': {native.ASSET_ENTRY}}
        with self.assertRaises(RuntimeError): native.verify_app_static_owner(self.proof, symbols)


if __name__ == '__main__':
    unittest.main(verbosity=2)
