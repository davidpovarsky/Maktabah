#!/usr/bin/env python3
"""Synthetic metadata and real filesystem/Git controls; no SDK/native credit."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
spec = importlib.util.spec_from_file_location('admission_proposal', HERE / 'prepare_hosted_admissions.py')
GEN = importlib.util.module_from_spec(spec)
spec.loader.exec_module(GEN)
HOSTED = runpy.run_path(str(HERE.parent / 'original_editor_hosted_admission.py'))
COMPOSITION = runpy.run_path(str(HERE.parent / 'original_editor_hanlin_source_composition.py'))
SHARED = runpy.run_path(str(HERE.parent / 'original_editor_shared_runtime.py'))
CURRENT = runpy.run_path(str(HERE.parent / 'original_editor_current_hosted_ownership.py'))


class MetadataFixture:
    """A protocol fixture, never an authenticated or compiled SDK input."""
    def __init__(self, variant):
        self.variant = variant
        roles = HOSTED['transport_roles']({'schema': HOSTED['VARIANTS'][variant]['schema']})
        self.roles = {role: {'id': index + 10, 'name': 'synthetic-' + role + '.bin',
            'size': index + 100, 'digest': 'sha256:' + hashlib.sha256(role.encode()).hexdigest(),
            'state': 'uploaded'} for index, role in enumerate(sorted(roles))}
        self.roles['public_host_contract']['digest'] = 'sha256:' + HOSTED['PUBLIC_CONTRACT']
        self.value = {'roles': self.roles, 'job_id': {'debug-simulator': 201,
            'release-device': 202, 'release-simulator': 203}[variant]}
        self.handoff = {'source_sha': CURRENT['REVIEW']['sdk_source_sha'],
                        'source_tree': CURRENT['REVIEW']['sdk_source_tree'], 'run_id': 204}
        self.current = {**CURRENT, 'SELECTOR': copy.deepcopy(CURRENT['SELECTOR'])}
        self.closure = {'mirror_release_id': 205, 'mirror_tag_name': 'synthetic-private-metadata-only',
            'mirror_target_commitish': 'c' * 40,
            'assets': {str(pin['id']): {'mirror': {**pin, 'id': pin['id'] + 1000,
                                                'name': 'mirrored-' + pin['name']}}
                       for pin in self.roles.values()}}
        self.observation = GEN.encoded({'repository': {'id': 206}, 'synthetic_metadata_control': True})
        self.binding = {'manifest': GEN.MANIFEST, 'sha256': 'd' * 64}
        owner_files = {root + '/SyntheticControl.swift': hashlib.sha256(root.encode()).hexdigest()
                       for root in COMPOSITION['original'].SHARED_ROOTS}
        owner_files['AI_HLY/SyntheticPrivateInput.dat'] = 'e' * 64
        self.owner = {'hanlin_package_files': owner_files,
            'hanlin_source_revision': COMPOSITION['SDK_REVISION'],
            'shared_host_products': list(CURRENT['IMPLEMENTATION_MODULES']), 'shared_swift_ai_sdk_revision': 'f' * 40}
        self.values = {'hanlin_source': {'files': copy.deepcopy(owner_files),
                                       'revision': COMPOSITION['SDK_REVISION']},
            'qualification': {'shared_runtime_ownership': self.owner,
                'preflight': {'xcode': 'Xcode 27.0\nBuild version 27A266a'},
                'swift': 'SYNTHETIC METADATA CONTROL ONLY', 'sdk': '27.0',
                'heart': {'native_qualification': {'native_source_tree': '9' * 40}}}}
        member = 'SourceProvenance/ClangImportContext.json'
        self.small = {member: {'module_maps': ['Clang/Maps/synthetic.modulemap'],
                              'header_search_paths': ['Clang/Packages/synthetic']}}
        self.small_ids = {member: {'bytes': 123, 'sha256': '8' * 64}}
        self.shared = {'PODS': {'SyntheticPod': ('synthetic', '1.0')}}
        self.composition = dict(COMPOSITION)
        subset = COMPOSITION['shared_projection'](owner_files)
        self.composition['source_review'] = {
            'pin': {'path': COMPOSITION['INPUTS'], 'sha256': COMPOSITION['INPUT_SHA256']},
            'review': {'shared_file_count': len(subset),
                       'shared_sha256_map_digest': COMPOSITION['map_identity'](subset)['canonical_sha256']}}
        if variant != 'debug-simulator':
            self.values['production_input'] = {
                'schema': HOSTED['PRODUCTION_SCHEMA'], 'source_sha': self.handoff['source_sha'],
                'control_sha': self.handoff['source_sha'],
                'native_source_tree': '9' * 40, 'run_id': '204', 'run_attempt': 1,
                'status': 'SYNTHETIC_PROTOCOL_CONTROL_NO_QUALIFICATION',
                'toolchain': {'xcode': 'Xcode 27.0\nBuild version 27A266a',
                              'swift': 'SYNTHETIC METADATA CONTROL ONLY', 'sdk_version': '27.0'},
                'distribution_files': {'synthetic.txt': {'bytes': 1, 'sha256': '7' * 64}},
                'hosted_execution_sha256': self.roles['release_execution']['digest'][7:],
                'hosted_receipts': {'execution': {'path': 'build/original-producer/execution.json',
                                                 'bytes': 33, 'sha256': '6' * 64}},
                'original_preserved_sentinel': {'unmodified': ['exact', 'original', 'facts']},
                'shared_runtime': {'kind': 'original-shared-implementations/1',
                    'host_products': list(CURRENT['IMPLEMENTATION_MODULES']), 'host_pod_versions': {'SyntheticPod': '1.0'},
                    'hanlin_revision': COMPOSITION['SDK_REVISION'], 'swift_ai_revision': 'f' * 40,
                    'clang_manifest_sha256': '8' * 64, 'clang_roots': self.small[member]},
            }
            if variant == 'release-device':
                self.values['production_input']['signing_team_id'] = 'NA6HPWARQ2'

    def proposal(self):
        return GEN.proposal_config(self.variant, self.handoff, self.closure, self.value,
            self.observation, self.values, self.small, self.small_ids, self.binding,
            HOSTED, self.shared, self.composition, self.current)


class PreparationControls(unittest.TestCase):
    def test_all_three_constructed_shapes_match_existing_hosted_consumer(self):
        for variant in GEN.FILENAMES:
            with self.subTest(variant=variant):
                fixture = MetadataFixture(variant)
                config = fixture.proposal()
                self.assertEqual(HOSTED['validate_configuration'](config), HOSTED['VARIANTS'][variant])
                self.assertEqual(config['producer_observation']['sha256'], GEN.digest(fixture.observation))
                self.assertEqual(config[CURRENT['FIELD']], CURRENT['SELECTOR'])
                self.assertTrue(CURRENT['selected'](config, fixture.owner))

    def test_foreign_sdk_source_or_tree_cannot_receive_current_selector(self):
        for variant in GEN.FILENAMES:
            for key in ('source_sha', 'source_tree'):
                with self.subTest(variant=variant, key=key):
                    fixture = MetadataFixture(variant)
                    fixture.handoff[key] = '0' * 40
                    before = copy.deepcopy(fixture.values)
                    with self.assertRaisesRegex(RuntimeError, 'exact SDK source'):
                        fixture.proposal()
                    self.assertEqual(fixture.values, before)

    def test_foreign_source_review_selector_cannot_be_emitted(self):
        for variant in GEN.FILENAMES:
            with self.subTest(variant=variant):
                fixture = MetadataFixture(variant)
                fixture.current['SELECTOR']['source_review_sha256'] = '0' * 64
                before = copy.deepcopy(fixture.values)
                with self.assertRaisesRegex(RuntimeError, 'ownership selector'):
                    fixture.proposal()
                self.assertEqual(fixture.values, before)

    def test_debug_xcode_comes_from_actual_preflight_shape(self):
        fixture = MetadataFixture('debug-simulator')
        self.assertNotIn('xcode', fixture.values['qualification'])
        config = fixture.proposal()
        self.assertEqual(config['toolchain']['xcode'], fixture.values['qualification']['preflight']['xcode'])
        self.assertEqual(config['shared_runtime']['clang_roots'],
                         fixture.small['SourceProvenance/ClangImportContext.json'])

    def test_release_producer_facts_and_original_receipt_paths_preserved(self):
        for variant in ('release-device', 'release-simulator'):
            with self.subTest(variant=variant):
                fixture = MetadataFixture(variant)
                before = copy.deepcopy(fixture.values['production_input'])
                config = fixture.proposal()
                self.assertEqual(fixture.values['production_input'], before)
                for key, value in before.items():
                    if key not in {'shared_runtime', 'run_id'}:
                        self.assertEqual(config[key], value, key)
                self.assertEqual(str(config['run_id']), before['run_id'])
                actual = dict(config['shared_runtime'])
                actual.pop('host_source_equivalence')
                self.assertEqual(actual, before['shared_runtime'])
                self.assertEqual(config['hosted_receipts']['execution']['path'],
                                 'build/original-producer/execution.json')

    def test_release_metadata_cannot_borrow_debug_clang_roots(self):
        fixture = MetadataFixture('release-simulator')
        fixture.small = copy.deepcopy(fixture.small)
        fixture.small['SourceProvenance/ClangImportContext.json']['module_maps'].append(
            'Clang/Maps/another-variant.modulemap')
        with self.assertRaisesRegex(RuntimeError, 'production facts and actual small metadata'):
            fixture.proposal()

    def test_complete_owner_snapshot_mismatch_is_rejected(self):
        fixture = MetadataFixture('debug-simulator')
        fixture.values['hanlin_source']['files'].pop('AI_HLY/SyntheticPrivateInput.dat')
        with self.assertRaisesRegex(RuntimeError, 'Complete original SDK source owner'):
            fixture.proposal()

    def test_shared_projection_digest_change_is_rejected(self):
        fixture = MetadataFixture('debug-simulator')
        fixture.composition['source_review']['review']['shared_sha256_map_digest'] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'shared source differs'):
            fixture.proposal()

    def test_all_payload_paths_are_private_and_separate_per_variant(self):
        paths = []
        for variant in GEN.FILENAMES:
            config = MetadataFixture(variant).proposal()
            rows = [row['path'] for row in config['hosted_transport']['assets'].values()]
            self.assertTrue(all(name.startswith(GEN.PRIVATE_ROOT + '/' + variant + '/assets/') for name in rows))
            self.assertTrue(all(not name.startswith(('build/artifacts/', 'build/hq-stage2/',
                'build/rebuilt-zayit/', 'build/privacy/')) for name in rows))
            self.assertNotIn(config['distribution_root'], rows)
            paths.extend(rows)
        self.assertEqual(len(paths), len(set(paths)))

    def test_small_metadata_reader_refuses_aliases_and_changed_bytes(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            raw = b'{"synthetic_metadata_only":true}\n'
            (root / 'input.json').write_bytes(raw)
            expected = {'bytes': len(raw), 'sha256': GEN.digest(raw)}
            self.assertEqual(GEN.bounded_bytes(root, 'input.json', expected), raw)
            (root / 'alias.json').symlink_to(root / 'input.json')
            with self.assertRaisesRegex(RuntimeError, 'Aliased'):
                GEN.bounded_bytes(root, 'alias.json', expected)
            (root / 'input.json').write_bytes(raw + b' ')
            with self.assertRaisesRegex(RuntimeError, 'byte commitment'):
                GEN.bounded_bytes(root, 'input.json', expected)

    def make_git(self, directory, sdk_source):
        root = Path(directory).resolve()
        manifest = root / GEN.MANIFEST
        manifest.parent.mkdir(parents=True)
        manifest.write_bytes(GEN.encoded({'synthetic_source_gate_only': True}))
        notice = root / GEN.NOTICE
        notice.parent.mkdir(parents=True)
        notice.write_bytes(('Original source is at ' + GEN.NOTICE_PREFIX + sdk_source + '.\n').encode())
        subprocess.run(['git', 'init', '-q', str(root)], check=True)
        subprocess.run(['git', '-C', str(root), 'add', 'Scripts', 'Source'], check=True)
        subprocess.run(['git', '-C', str(root), '-c', 'user.name=Metadata controls',
            '-c', 'user.email=control@example.invalid', 'commit', '-qm', 'Synthetic metadata-only fixture'], check=True)
        return root, GEN.digest(manifest.read_bytes())

    def test_notice_must_name_the_actual_sdk_in_committed_final_product(self):
        with tempfile.TemporaryDirectory() as directory:
            root, manifest_sha = self.make_git(directory, 'a' * 40)
            calls = []
            def source_gate(r, path, expected):
                calls.append((r, path, expected))
                return {'application_source_sha': GEN.git(root, 'rev-parse', 'HEAD').decode().strip()}
            # This stand-in isolates the new NOTICE binding. It grants no real
            # final-source acceptance; production invokes the unchanged gate.
            proof, notice = GEN.verify_product_binding(root, manifest_sha, 'a' * 40, {'verify': source_gate})
            self.assertEqual(len(calls), 1)
            self.assertEqual(notice['sdk_source_sha'], 'a' * 40)
            with self.assertRaisesRegex(RuntimeError, 'NOTICE does not name'):
                GEN.verify_product_binding(root, manifest_sha, 'b' * 40, {'verify': source_gate})
            (root / GEN.NOTICE).write_text('uncommitted replacement')
            with self.assertRaisesRegex(RuntimeError, 'differs from committed HEAD'):
                GEN.verify_product_binding(root, manifest_sha, 'a' * 40, {'verify': source_gate})

    def test_failed_live_source_preflight_creates_no_proposal_or_receipt(self):
        with tempfile.TemporaryDirectory() as directory:
            root, manifest_sha = self.make_git(directory, 'a' * 40)
            output = root / 'build/proposal-must-not-exist'
            before_path, before_bytecode = list(sys.path), sys.dont_write_bytecode
            def refuse(_):
                raise RuntimeError('Actual source run is not completed successfully')
            def modules(_, name, expected=None):
                if name.endswith('mirror_qualified_sdk.py'):
                    return {'preflight': refuse}
                if name.endswith('original_editor_hanlin_source_composition.py'):
                    return {'read_source_review': lambda *args: {}, 'INPUTS': 'unused',
                            'INPUT_SHA256': '0' * 64, 'SDK_REVISION': '1' * 40}
                return {}
            with patch.object(GEN, 'module', side_effect=modules):
                with self.assertRaisesRegex(RuntimeError, 'not completed successfully'):
                    GEN.prepare(root, root, root, '0' * 64, manifest_sha, output)
            self.assertFalse(output.exists())
            self.assertEqual(sys.path, before_path)
            self.assertEqual(sys.dont_write_bytecode, before_bytecode)


if __name__ == '__main__':
    unittest.main(verbosity=2)
