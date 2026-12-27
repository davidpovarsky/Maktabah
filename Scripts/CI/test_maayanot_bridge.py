"""Portable controls for the app's immutable Hanlin SDK composition."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_maayanot_bridge as bridge


class BridgeProjectionTests(unittest.TestCase):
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
        revision = '93b94d5e8bfc8f7f72095384255ea3820eef64f6'
        self.assertEqual(account['state'], {'revision': revision})
        source = (project / 'project.pbxproj').read_text()
        requirement = source.split(f'repositoryURL = "{account["location"]}";')[1].split('};')[0]
        self.assertIn('kind = revision;', requirement)
        self.assertIn(f'revision = {revision};', requirement)

    def test_project_and_dependency_pins(self):
        project = (bridge.ROOT / 'Maktabah.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count('relativePath = DerivedData/MaayanotBridge/HanlinSDK;'), 1)
        self.assertEqual(project.count('iTorahAccountKit in Frameworks'), 2)
        self.assertIn('prepare_maayanot_bridge.py', (bridge.ROOT / 'Podfile').read_text())
        self.assertEqual(bridge.git(bridge.ROOT, 'rev-parse', 'HEAD:Vendor/HanlinSDK').decode().strip(),
                         bridge.BASE)


if __name__ == '__main__':
    unittest.main()
