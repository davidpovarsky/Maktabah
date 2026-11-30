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
RUNNER = runpy.run_path(str(HERE.parent / 'original_sdk_runner_route.py'))
RUNNER_FIXTURES = runpy.run_path(str(HERE.parent / 'test-original-editor-hosted-admission.py'))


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
        self.handoff = {'source_sha': 'a' * 40, 'source_tree': 'b' * 40, 'run_id': 204}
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
            'shared_host_products': list(SHARED['CURRENT_PRODUCTS']), 'shared_swift_ai_sdk_revision': 'f' * 40}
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
        self.shared = {'CURRENT_PRODUCTS': list(SHARED['CURRENT_PRODUCTS']), 'PODS': {'SyntheticPod': ('synthetic', '1.0')}}
        self.composition = dict(COMPOSITION)
        subset = COMPOSITION['shared_projection'](owner_files)
        self.composition['source_review'] = {
            'pin': {'path': COMPOSITION['INPUTS'], 'sha256': COMPOSITION['INPUT_SHA256']},
            'review': {'shared_file_count': len(subset),
                       'shared_sha256_map_digest': COMPOSITION['map_identity'](subset)['canonical_sha256']}}
        if variant != 'debug-simulator':
            self.values['production_input'] = {
                'schema': HOSTED['PRODUCTION_SCHEMA'], 'source_sha': 'a' * 40, 'control_sha': 'a' * 40,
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
                    'host_products': list(SHARED['CURRENT_PRODUCTS']), 'host_pod_versions': {'SyntheticPod': '1.0'},
                    'hanlin_revision': COMPOSITION['SDK_REVISION'], 'swift_ai_revision': 'f' * 40,
                    'clang_manifest_sha256': '8' * 64, 'clang_roots': self.small[member]},
            }
            if variant == 'release-device':
                self.values['production_input']['signing_team_id'] = 'NA6HPWARQ2'

    def proposal(self):
        return GEN.proposal_config(self.variant, self.handoff, self.closure, self.value,
            self.observation, self.values, self.small, self.small_ids, self.binding,
            HOSTED, self.shared, self.composition)


class PreparationControls(unittest.TestCase):
    def test_all_three_constructed_shapes_match_existing_hosted_consumer(self):
        for variant in GEN.FILENAMES:
            with self.subTest(variant=variant):
                fixture = MetadataFixture(variant)
                config = fixture.proposal()
                self.assertEqual(HOSTED['validate_configuration'](config), HOSTED['VARIANTS'][variant])
                self.assertEqual(config['producer_observation']['sha256'], GEN.digest(fixture.observation))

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
        notice.write_text('Original source is at ' + GEN.NOTICE_PREFIX + sdk_source + '.\n')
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


class DedicatedMetadataFixture(MetadataFixture):
    """Original protocol fixture plus synthetic, never-registered runner identities."""
    def __init__(self, variant):
        super().__init__(variant)
        self.reviewed = RUNNER_FIXTURES['synthetic_runner_descriptor']()
        self.jobs, self.routes = [], {}
        for name, scope in HOSTED['VARIANTS'].items():
            job = {'id': {'debug-simulator': 201, 'release-device': 202,
                          'release-simulator': 203}[name],
                'name': scope['job_name'], 'run_id': self.handoff['run_id'],
                'run_attempt': 1, 'head_sha': self.handoff['source_sha'],
                'head_branch': HOSTED['BRANCH'], 'status': 'completed', 'conclusion': 'success'}
            self.routes[name] = RUNNER_FIXTURES['synthetic_runner_route'](self.reviewed, job)
            self.jobs.append(job)
        repository = {'full_name': HOSTED['REPOSITORY'],
                      'id': self.reviewed['value']['repository_id']}
        self.live = {'run': {'repository': repository}, 'jobs': self.jobs}
        observation = {'repository': copy.deepcopy(repository),
            'job': copy.deepcopy(next(row for row in self.jobs
                                      if row['name'] == HOSTED['VARIANTS'][variant]['job_name'])),
            'synthetic_metadata_control': True}
        self.values['packet'] = {'runner_route': copy.deepcopy(self.routes[variant])}
        self.values['source_before'] = {'source_inputs': {
            self.reviewed['path']: {key: self.reviewed[key] for key in ('bytes', 'sha256')}}}
        self.values['source_after'] = copy.deepcopy(self.values['source_before'])
        if variant != 'debug-simulator':
            observation['debug_job'] = copy.deepcopy(self.jobs[0])
            self.values['production_input']['runner_route'] = copy.deepcopy(self.routes[variant])
            self.values['release_execution'] = {'runner_route': copy.deepcopy(self.routes[variant])}
            self.values['debug_packet'] = {'runner_route': copy.deepcopy(self.routes['debug-simulator'])}
            self.values['debug_producer_context'] = {
                'runner_route': copy.deepcopy(self.routes['debug-simulator'])}
        self.observation = GEN.encoded(observation)

    def bind(self, *, reviewed=True):
        return GEN.bind_runner_observation(self.variant, self.observation, self.values,
            self.live, self.reviewed if reviewed else None, HOSTED, RUNNER)

    def prepared(self):
        raw, route = self.bind()
        config = GEN.proposal_config(self.variant, self.handoff, self.closure, self.value,
            raw, self.values, self.small, self.small_ids, self.binding,
            HOSTED, self.shared, self.composition, runner_route=route)
        return raw, config


class DedicatedRunnerPreparationControls(unittest.TestCase):
    def commit_descriptor(self, directory, raw):
        root = Path(directory).resolve()
        path = root / GEN.REVIEWED_RUNNER_DESCRIPTOR
        path.parent.mkdir(parents=True)
        path.write_bytes(raw)
        subprocess.run(['git', 'init', '-q', str(root)], check=True)
        subprocess.run(['git', '-C', str(root), 'add', 'Scripts'], check=True)
        subprocess.run(['git', '-C', str(root), '-c', 'user.name=Metadata controls',
            '-c', 'user.email=control@example.invalid', 'commit', '-qm',
            'Synthetic descriptor approval control only'], check=True)
        return root, path

    def test_descriptor_requires_explicit_digest_and_exact_committed_canonical_bytes(self):
        descriptor = RUNNER_FIXTURES['synthetic_runner_descriptor']()
        raw = GEN.encoded(descriptor['value'])
        with tempfile.TemporaryDirectory() as directory:
            root, path = self.commit_descriptor(directory, raw)
            self.assertIsNone(GEN.reviewed_runner_descriptor(root, None, RUNNER))
            self.assertEqual(GEN.reviewed_runner_descriptor(root, GEN.digest(raw), RUNNER), descriptor)
            with self.assertRaisesRegex(RuntimeError, 'reviewed digest'):
                GEN.reviewed_runner_descriptor(root, '0' * 64, RUNNER)
            with self.assertRaisesRegex(RuntimeError, 'explicit reviewed'):
                GEN.reviewed_runner_descriptor(root, '', RUNNER)
            path.write_bytes(raw + b' ')
            with self.assertRaisesRegex(RuntimeError, 'differs from committed HEAD'):
                GEN.reviewed_runner_descriptor(root, GEN.digest(raw + b' '), RUNNER)
        with tempfile.TemporaryDirectory() as directory:
            root, _ = self.commit_descriptor(directory, raw + b' ')
            with self.assertRaisesRegex(RuntimeError, 'canonical JSON'):
                GEN.reviewed_runner_descriptor(root, GEN.digest(raw + b' '), RUNNER)

    def test_default_hosted_wrapper_is_byte_preserved_and_dedicated_metadata_refused(self):
        original = b'{ "synthetic_metadata_control" : true }\n'
        actual, route = GEN.bind_runner_observation('debug-simulator', original,
            {}, {}, None, HOSTED, RUNNER)
        self.assertEqual(actual, original)
        self.assertIsNone(route)
        for variant in HOSTED['VARIANTS']:
            with self.subTest(variant=variant), self.assertRaisesRegex(RuntimeError, 'runner route'):
                DedicatedMetadataFixture(variant).bind(reviewed=False)

    def test_all_three_proposals_retain_one_reviewed_descriptor_and_source_facts(self):
        references = []
        for variant in HOSTED['VARIANTS']:
            with self.subTest(variant=variant):
                fixture = DedicatedMetadataFixture(variant)
                before = copy.deepcopy(fixture.values)
                old_observation = fixture.observation
                raw, config = fixture.prepared()
                self.assertEqual(HOSTED['validate_configuration'](config), HOSTED['VARIANTS'][variant])
                self.assertEqual(config['runner_route'], fixture.routes[variant])
                references.append(config['runner_route']['descriptor'])
                observed = json.loads(raw)
                self.assertEqual(observed.pop('runner_route'), config['runner_route'])
                self.assertEqual(observed, json.loads(old_observation))
                self.assertEqual(fixture.observation, old_observation)
                self.assertEqual(fixture.values, before)
                self.assertEqual(config['producer_observation']['sha256'], GEN.digest(raw))
                self.assertEqual(set(config['hosted_transport']['assets']), set(fixture.roles))
        self.assertTrue(all(reference == references[0] for reference in references))

    def test_existing_route_wrapper_preserves_its_exact_transport_bytes(self):
        fixture = DedicatedMetadataFixture('debug-simulator')
        observed = json.loads(fixture.observation)
        observed['runner_route'] = fixture.routes[fixture.variant]
        fixture.observation = ('  ' + json.dumps(observed) + '\n').encode()
        raw, route = fixture.bind()
        self.assertEqual(raw, fixture.observation)
        self.assertEqual(route, fixture.routes[fixture.variant])
        observed['runner_route']['runner_name'] = 'SYNTHETIC-ALTERED-RETAINED-OBSERVATION'
        fixture.observation = GEN.encoded(observed)
        with self.assertRaisesRegex(RuntimeError, 'runner route'):
            fixture.bind()

    def test_actual_job_registration_group_and_retained_identity_must_agree(self):
        for changed in ('runner_id', 'missing_group', 'retained_runner', 'repository'):
            with self.subTest(changed=changed):
                fixture = DedicatedMetadataFixture('debug-simulator')
                if changed == 'runner_id':
                    fixture.jobs[0]['runner_id'] += 1000
                elif changed == 'missing_group':
                    fixture.jobs[0].pop('runner_group_id')
                elif changed == 'repository':
                    fixture.live['run']['repository']['id'] += 1000
                else:
                    observed = json.loads(fixture.observation)
                    observed['job']['runner_name'] = 'SYNTHETIC-ALTERED-JOB'
                    fixture.observation = GEN.encoded(observed)
                with self.assertRaises(RuntimeError):
                    fixture.bind()

    def test_producer_descriptor_cannot_replace_independent_approval_or_source_binding(self):
        for changed in ('producer_policy', 'compiled_source', 'missing_route'):
            with self.subTest(changed=changed):
                fixture = DedicatedMetadataFixture('debug-simulator')
                if changed == 'producer_policy':
                    fixture.values['packet']['runner_route']['descriptor']['value']['repository_id'] += 1
                elif changed == 'compiled_source':
                    fixture.values['source_before']['source_inputs'][fixture.reviewed['path']]['sha256'] = '0' * 64
                else:
                    fixture.values['packet'].pop('runner_route')
                with self.assertRaises(RuntimeError):
                    fixture.bind()

    def test_release_cannot_switch_debug_registration_or_overwrite_production_route(self):
        for changed in ('actual_debug', 'debug_descriptor', 'production_route', 'execution_route'):
            with self.subTest(changed=changed):
                fixture = DedicatedMetadataFixture('release-device')
                if changed == 'actual_debug':
                    fixture.jobs[0]['runner_id'] += 1000
                elif changed == 'debug_descriptor':
                    fixture.values['debug_producer_context']['runner_route']['descriptor']['sha256'] = '0' * 64
                elif changed == 'production_route':
                    fixture.values['production_input']['runner_route']['runner_name'] = 'SYNTHETIC-ALTERED'
                else:
                    fixture.values['release_execution'].pop('runner_route')
                before = copy.deepcopy(fixture.values)
                with self.assertRaises(RuntimeError):
                    fixture.prepared()
                self.assertEqual(fixture.values, before)


if __name__ == '__main__':
    unittest.main(verbosity=2)
