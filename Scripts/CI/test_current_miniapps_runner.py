#!/usr/bin/env python3
"""Portable refusal/error-retention controls; these execute no native app tests."""
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import tempfile
import unittest

API = runpy.run_path(str(Path(__file__).with_name('run-current-miniapps-native.py')))


class ExistingBuildControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.context = {'checkout_sha': 'a' * 40, 'application_source_sha': 'b' * 40,
                        'application_trees': {'Source': 'c' * 40, 'Vendor': 'd' * 40,
                                              'Maktabah.xcodeproj': 'e' * 40,
                                              'Maktabah-iOSUITests': 'f' * 40}}
        self.info = self.root / 'build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Info.plist'
        self.put(self.info, plistlib.dumps({'OtzariaDefaultDataProfile': 'miniTest10'}))
        self.project = self.root / 'Maktabah.xcodeproj/project.pbxproj'
        self.workspace = self.root / 'Maktabah.xcworkspace/contents.xcworkspacedata'
        self.put(self.project, b'CONTROL ONLY generated project')
        self.put(self.workspace, b'CONTROL ONLY generated workspace')
        self.build = {**copy.deepcopy(self.context), 'status': 'SIMULATOR_BUILD_FOR_REAL_UI_PASS',
                      'simulator_embedded_data_profile': 'miniTest10',
                      'built_app_info_sha256': API['digest'](self.info),
                      'native_context': {'generated_project_sha256': API['digest'](self.project),
                                         'workspace_sha256': API['digest'](self.workspace)}}
        self.build_path = self.root / 'build/hq-stage2/result.json'
        self.save()

    def put(self, path, data):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def save(self):
        self.put(self.build_path, json.dumps(self.build).encode())

    def test_other_source_or_failed_build_cannot_be_borrowed(self):
        self.assertEqual(API['require_existing_build'](self.root, self.context), self.build)
        original = copy.deepcopy(self.build)
        for key, value in [('checkout_sha', '1' * 40), ('application_source_sha', '2' * 40),
                           ('application_trees', {'Source': '3' * 40}), ('status', 'FAILED')]:
            with self.subTest(key=key):
                self.build = copy.deepcopy(original)
                self.build[key] = value
                self.save()
                with self.assertRaisesRegex(RuntimeError, 'matching immutable'):
                    API['require_existing_build'](self.root, self.context)

    def test_post_build_profile_change_is_refused_even_if_relabelled(self):
        self.put(self.info, plistlib.dumps({'OtzariaDefaultDataProfile': 'production'}))
        with self.assertRaisesRegex(RuntimeError, 'unchanged miniTest10'):
            API['require_existing_build'](self.root, self.context)
        self.build['built_app_info_sha256'] = API['digest'](self.info)
        self.save()
        with self.assertRaisesRegex(RuntimeError, 'unchanged miniTest10'):
            API['require_existing_build'](self.root, self.context)

    def test_changed_generated_project_or_workspace_is_refused(self):
        for path in (self.project, self.workspace):
            with self.subTest(path=path.name):
                original = path.read_bytes()
                path.write_bytes(original + b' changed after compile')
                with self.assertRaisesRegex(RuntimeError, 'changed after compilation'):
                    API['require_existing_build'](self.root, self.context)
                path.write_bytes(original)

    def test_prior_suite_evidence_is_refused_and_preserved(self):
        evidence = self.root / 'build/artifacts/runtime27/result.json'
        self.put(evidence, b'original failed or passed suite evidence')
        original = evidence.read_bytes()
        with self.assertRaisesRegex(RuntimeError, 'Prior suite artifacts'):
            API['require_fresh_artifacts'](self.root)
        self.assertEqual(evidence.read_bytes(), original)

    def test_aliased_native_output_cannot_escape_owned_root(self):
        artifacts = self.root / 'build/artifacts'
        artifacts.mkdir(parents=True)
        outside = self.root / 'outside'
        outside.mkdir()
        (artifacts / 'miniapps-current-runner').symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, 'aliased'):
            API['require_fresh_artifacts'](self.root)
        self.assertEqual(list(outside.iterdir()), [])

    def test_original_build_audits_survive_later_helper_rechecks(self):
        names = ('actual-source-inputs.json', 'hanlin-sdk-inputs-after.json', 'hanlin-sdk-after.log')
        for name in names:
            self.put(self.root / 'build/hq-stage2' / name, ('original ' + name).encode())
        output = self.root / 'build/artifacts/miniapps-current-runner'
        API['preserve_original_build_audits'](self.root, output)
        for name in names:
            original = ('original ' + name).encode()
            source = self.root / 'build/hq-stage2' / name
            self.assertEqual(source.read_bytes(), original)
            source.write_bytes(b'new post-build audit')
            self.assertEqual((output / 'original-build-audits' / name).read_bytes(), original)
        with self.assertRaises(FileExistsError):
            API['preserve_original_build_audits'](self.root, output)


class FailureRetentionControls(unittest.TestCase):
    def driver(self, execute, collect):
        return {'prepare': lambda: None, 'export_built_products': lambda: None,
                'restore_producer': lambda: None, 'execute': execute, 'collect': collect}

    def test_successful_collection_cannot_hide_execution_failure(self):
        code, result = API['run_original_functions'](self.driver(lambda: 65, lambda: 0))
        self.assertEqual((code, result['execution_exit_code'], result['collection_exit_code']), (65, 65, 0))

    def test_collection_failure_cannot_be_marked_as_success(self):
        code, result = API['run_original_functions'](self.driver(lambda: 0, lambda: 1))
        self.assertEqual((code, result['execution_exit_code'], result['collection_exit_code']), (1, 0, 1))

    def test_interruption_still_collects_and_both_errors_survive(self):
        calls = []
        def interrupted():
            raise KeyboardInterrupt('original interruption')
        def collection():
            calls.append('collected')
            raise RuntimeError('original collection failure')
        code, result = API['run_original_functions'](self.driver(interrupted, collection))
        self.assertEqual(code, 130)
        self.assertEqual(calls, ['collected'])
        self.assertIn('original interruption', result['execution_error'])
        self.assertIn('original collection failure', result['collection_error'])


if __name__ == '__main__':
    unittest.main(verbosity=2)
