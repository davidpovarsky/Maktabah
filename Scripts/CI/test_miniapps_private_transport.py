"""Transport counterexamples; no compiler, code-signing or native UI credit."""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
MODULE = runpy.run_path(str(ROOT / 'Scripts/CI/restore-miniapps-private-producer.py'))
CONFIG = json.loads((ROOT / 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json').read_bytes())
OBSERVATION = json.loads((ROOT / 'docs/hq-integration/miniapps-current-producer-20261129/PRIVATE_MIRROR_OBSERVATION.json').read_bytes())


class PrivateMiniAppsTransport(unittest.TestCase):
    def setUp(self):
        self.packet = copy.deepcopy(OBSERVATION['packet'])
        self.config = copy.deepcopy(CONFIG)
        self.transport = self.config['private_producer_transport']

    def validate(self):
        MODULE['validate_packet'](self.packet, self.config, self.transport)

    def test_actual_published_private_packet_metadata(self):
        self.validate()
        for pin in self.packet['inputs'].values():
            self.assertEqual(MODULE['current_asset']([pin], pin), MODULE['asset_fields'](pin))

    def test_no_origin_source_or_acceptance_promotion(self):
        for key, value in [('producer_origin', 'github-actions'), ('producer_source_sha', MODULE['CONSUMER']),
                           ('consumer_sdk_source_sha', MODULE['PRODUCER']),
                           ('producer_native_acceptance_status', 'PASS'), ('new_native_cases_executed', 3)]:
            with self.subTest(key=key):
                packet = copy.deepcopy(self.packet)
                packet[key] = value
                with self.assertRaises(RuntimeError):
                    MODULE['validate_packet'](packet, self.config, self.transport)

    def test_missing_original_build_evidence(self):
        del self.packet['inputs']['build_log']
        with self.assertRaisesRegex(RuntimeError, 'input role'):
            self.validate()

    def test_archive_filename_escape(self):
        self.packet['inputs']['app_archive']['filename'] = '../HanlinMiniApps-simulator.zip'
        with self.assertRaisesRegex(RuntimeError, 'filename'):
            self.validate()

    def test_original_manifest_substitution(self):
        self.packet['inputs']['producer_manifest']['digest'] = 'sha256:' + '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'pinned producer'):
            self.validate()

    def test_published_or_wrong_draft_rejected(self):
        release = {'id': self.transport['release_id'], 'tag_name': self.transport['release_tag'],
                   'target_commitish': MODULE['SOURCE'], 'draft': True, 'published_at': None}
        MODULE['require_private_release'](release, self.transport)
        for key, value in [('draft', False), ('published_at', '2026-11-29T00:00:00Z'),
                           ('target_commitish', MODULE['PRODUCER'])]:
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                MODULE['require_private_release']({**release, key: value}, self.transport)

    def test_remote_asset_substitution(self):
        pin = self.transport['manifest_asset']
        changed = {**pin, 'digest': 'sha256:' + '0' * 64}
        with self.assertRaisesRegex(RuntimeError, 'immutable pin'):
            MODULE['current_asset']([changed], pin)

    def test_existing_input_is_reused_only_for_exact_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / 'input'
            target.write_bytes(b'original fixture')
            pin = {'id': 1, 'name': target.name, 'size': target.stat().st_size,
                   'digest': 'sha256:' + hashlib.sha256(target.read_bytes()).hexdigest(), 'state': 'uploaded'}
            with patch.object(MODULE['download'].__globals__['subprocess'], 'run') as command:
                self.assertEqual(MODULE['download'](pin, target), target)
                command.assert_not_called()
                target.write_bytes(b'changed fixture!')
                with self.assertRaisesRegex(RuntimeError, 'Existing private'):
                    MODULE['download'](pin, target)
                command.assert_not_called()

    def test_download_digest_failure_retains_no_input(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / 'input'
            pin = {'id': 1, 'name': target.name, 'size': 4,
                   'digest': 'sha256:' + hashlib.sha256(b'good').hexdigest(), 'state': 'uploaded'}

            def wrong_bytes(command, **kwargs):
                kwargs['stdout'].write(b'evil')

            with patch.object(MODULE['download'].__globals__['subprocess'], 'run', side_effect=wrong_bytes):
                with self.assertRaisesRegex(RuntimeError, 'download bytes differ'):
                    MODULE['download'](pin, target)
            self.assertEqual(list(Path(folder).iterdir()), [])


if __name__ == '__main__':
    unittest.main()
