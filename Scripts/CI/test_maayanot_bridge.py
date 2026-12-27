"""Portable controls for the app's immutable Hanlin SDK composition."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

import prepare_maayanot_bridge as bridge


class BridgeProjectionTests(unittest.TestCase):
    def test_single_sdk_definition(self):
        from check_hanlin_graph import fixture, check, CORE, SUPPORT
        repo = bridge.ROOT.parent / "hanlin-ai"
        with tempfile.TemporaryDirectory() as work:
            root = Path(work).resolve()
            base, target = root / "original", root / "overlay"
            fixture(repo, bridge.BASE, base)
            bridge.project(base, target, bridge.overlay(repo))
            check(base, target)
            # An app may discover headers through either spelling of the original package.
            for path in (*base.rglob("*.modulemap"), base / SUPPORT / "HanlinNativeScriptCompatibility.m",
                         base / CORE / "HanlinBridgeOAuthClient.swift", base / "Package.swift"):
                self.assertTrue(path.samefile(target / path.relative_to(base)), path)
            changed = {p.name for p in (target / CORE).glob("*.swift") if not p.is_symlink()}
            self.assertEqual(changed, {"HanlinBridgeHTTPTransport.swift", "HanlinBridgeWire.swift",
                                       "HanlinExternalBridgeClient.swift", "HanlinExternalHostBridge.swift"})
            # Each bridge filename occurs exactly once in the only active source directory.
            self.assertEqual({p.name for p in (target / CORE).iterdir()}, {p.name for p in (base / CORE).iterdir()})
            duplicate = target / "duplicate.modulemap"
            duplicate.write_text("module NativeScriptEmbedder {}")
            with self.assertRaisesRegex(ValueError, "module NativeScriptEmbedder"):
                check(base, target)
            duplicate.unlink()
            extra = root / "extra"
            extra.mkdir()
            (extra / "Package.swift").write_text('        .target(name: "HanlinExternalBridge", dependencies: [])')
            with self.assertRaisesRegex(ValueError, "target HanlinExternalBridge"):
                check(base, target, extra)

    def test_preserves_original_ui_manifest_and_artifacts(self):
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp, 'source')
            target = Path(temp, 'derived')
            implementation = source / bridge.SOURCES
            implementation.mkdir(parents=True)
            for name in bridge.BLOBS:
                (implementation / name).write_bytes(b'original')
            (implementation / 'Unchanged.swift').write_bytes(b'unchanged')
            ui = implementation.parent / 'HanlinExternalBridgeUI'
            ui.mkdir()
            (ui / 'Settings.swift').write_bytes(b'ui')
            (source / 'Package.swift').write_bytes(b'manifest')
            (source / 'Packages/HanlinExpoRuntime').mkdir()
            bridge.project(source, target, {name: b'new' for name in bridge.BLOBS})
            for name in bridge.BLOBS:
                self.assertEqual((target / bridge.SOURCES / name).read_bytes(), b'new')
                self.assertEqual((implementation / name).read_bytes(), b'original')
            for item in [ui / 'Settings.swift', implementation / 'Unchanged.swift',
                         source / 'Package.swift', source / 'Packages/HanlinExpoRuntime']:
                self.assertTrue((target / item.relative_to(source)).samefile(item))

    def test_rejects_unreviewed_delta_and_modified_source(self):
        paths = '\n'.join(str(bridge.SOURCES / name) for name in bridge.BLOBS).encode()
        with patch.object(bridge, 'git', return_value=paths + b'\nnew.swift'):
            with self.assertRaisesRegex(RuntimeError, 'delta'):
                bridge.overlay(None)
        with patch.object(bridge, 'git', side_effect=[paths, b'changed', b'bad']):
            with self.assertRaisesRegex(RuntimeError, 'Unexpected'):
                bridge.overlay(None)

    def test_account_revision_matches_project_and_lock(self):
        project = bridge.ROOT / 'Maktabah.xcodeproj'
        lock = json.loads((project / 'project.xcworkspace/xcshareddata/swiftpm/Package.resolved').read_bytes())
        account, = [pin for pin in lock['pins'] if pin['identity'] == 'itorahaccountkit']
        revision = '920a9883c9b71efe6d5afc109edfbb921946eb99'
        self.assertEqual(account['state'], {'revision': revision})
        source = (project / 'project.pbxproj').read_text()
        requirement = source.split(f'repositoryURL = "{account["location"]}";')[1].split('};')[0]
        self.assertIn('kind = revision;', requirement)
        self.assertIn(f'revision = {revision};', requirement)

    def test_no_implicit_approval_of_partial_install_or_source_edits(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for change in (' M Other.swift', 'M  ' + bridge.WIDGET, '?? unrelated'):
                with patch.object(bridge, 'git', return_value=change.encode() + b'\0'):
                    with self.assertRaisesRegex(RuntimeError, 'Unreviewed'):
                        bridge.verify_preparation(root)
            receipt = root / bridge.RECEIPT
            receipt.parent.mkdir()
            receipt.write_bytes(b'{}')
            with patch.object(bridge, 'git', return_value=b''):
                with self.assertRaisesRegex(RuntimeError, 'installer output'):
                    bridge.verify_preparation(root)

    def test_installer_receipt_still_requires_native_source_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            status = (' M ' + bridge.WIDGET + '\0?? ' + bridge.RECEIPT + '\0').encode()
            helper = root / 'Scripts/SDK/native_artifacts.py'
            helper.parent.mkdir(parents=True)
            helper.write_bytes(b'')
            pins = {}
            for name in bridge.GENERATED:
                path = root / name
                path.parent.mkdir(parents=True)
                path.write_bytes(name.encode())
                pins[name] = hashlib.sha256(path.read_bytes()).hexdigest()
            catalog = object()
            check = Mock()
            validator = {'managed_source_outputs': lambda _: pins, 'load_catalog': lambda _: catalog,
                         'verify_installed_source': check}
            with patch.object(bridge, 'GENERATED', pins), patch.object(bridge.runpy, 'run_path', return_value=validator), \
                    patch.object(bridge, 'git', side_effect=[status, b'', status, b'', status]):
                bridge.verify_preparation(root)
                check.assert_called_once_with(catalog, root, None, True)
                check.side_effect = ValueError('Missing SDK input')
                with self.assertRaisesRegex(ValueError, 'Missing SDK input'):
                    bridge.verify_preparation(root)
                (root / bridge.WIDGET).write_bytes(b'edited')
                with self.assertRaisesRegex(RuntimeError, 'installer output'):
                    bridge.verify_preparation(root)

    def test_project_and_dependency_pins(self):
        project = (bridge.ROOT / 'Maktabah.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count('relativePath = DerivedData/MaayanotBridge/HanlinSDK;'), 1)
        self.assertNotIn('relativePath = Vendor/HanlinSDK;', project)
        self.assertEqual(project.count('iTorahAccountKit in Frameworks'), 2)
        self.assertIn('prepare_maayanot_bridge.py', (bridge.ROOT / 'Podfile').read_text())
        self.assertEqual(bridge.git(bridge.ROOT, 'rev-parse', 'HEAD:Vendor/HanlinSDK').decode().strip(),
                         bridge.BASE)


if __name__ == '__main__':
    unittest.main()
