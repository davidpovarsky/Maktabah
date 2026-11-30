"""Real Git/source controls; prior qualification is an explicit test double.

The original v40/v32 source predicates execute unchanged. No app, SDK, corpus,
hosted job or actual integration profile is qualified by these controls.
"""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SELF = 'Scripts/CI/prepare-reader-full-v40-profile.py'
PROFILE = 'Scripts/CI/reader-full-v40-ui-observation.inputs.json'
TEMPLATE = subprocess.check_output([
    'git', '-C', str(ROOT), 'show',
    'ad3c776ee6e70a16a6e38eff91a6228008dff5db:' + PROFILE])
EXTENSION = ("Scripts/CI/current_full_v40_hosted.py",
    "Scripts/CI/retain-current-full-v40-evidence.py",
    ".github/workflows/otzaria-current-full-v40-native.yml",
    "Scripts/CI/retain-current-miniapps-evidence.py",
    "Scripts/CI/runtime27_interruption.py",
    "Scripts/CI/library-v40-focused-native.py",
    "Scripts/CI/library_v40_hosted_source.py",
    "Scripts/CI/verify-owner-release-approval.py",
    "Scripts/CI/original-editor-hosted-sdk-routes-20261129.json",
    "Scripts/CI/original-editor-hosted-debug-20261129.inputs.json",
    "Scripts/CI/original-editor-hosted-release-iphoneos-20261129.inputs.json",
    "Scripts/CI/original-editor-hosted-release-iphonesimulator-20261129.inputs.json",
    "Scripts/CI/original_editor_sdk_routes.py",
    "Scripts/CI/original_editor_hosted_routes.py",
    "Scripts/CI/original_editor_hosted_admission.py",
    "Scripts/CI/restore-original-editor-hosted-distribution.py",
    "docs/hq-integration/wave2-20261127/reader/natural-inspector-targets/TORAH_INSPECTOR_CORE_CANONICAL_BLOBS.json",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/Models.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/ProviderProtocols.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahInspectorCoordinator.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahInspectorRepository.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahReaderScrollStateMachine.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahRelatedDocumentsAccessError.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahSourceTransfer.swift",
    "Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahToolSelectorStateMachine.swift",
    "Scripts/CI/final_integration_source.py",
    "Scripts/CI/final-integration-source.inputs.json",
    "Scripts/CI/run-current-miniapps-native.py",
    "Scripts/CI/prepare-reader-full-v40-profile.py",)


def load(path):
    spec = importlib.util.spec_from_file_location('v40_profile_fixture_' + path.parent.parent.parent.name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SOURCE = load(ROOT / SELF)


class ProfileProposal(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='v40-profile-proposal-controls-')
        self.addCleanup(temporary.cleanup)
        self.parent = Path(temporary.name).resolve()
        self.root = self.parent / 'checkout'
        self.root.mkdir()
        self.output = self.parent / 'proposal'
        self.config = json.loads(TEMPLATE)
        names = list(dict.fromkeys(self.config['execution_input_paths'] + list(EXTENSION) + [PROFILE]))
        for name in names:
            self.put(name, ('Explicit synthetic unexecuted source input: ' + name + '\n').encode())
        for name in SOURCE.ORIGINAL_GATES:
            self.put(name, (ROOT / name).read_bytes())
        self.put(SELF, (ROOT / SELF).read_bytes())
        self.put(PROFILE, TEMPLATE)
        self.put(SOURCE.CONTROLLER, ('# Synthetic required-input contract; no native implementation\n'
                                    'REQUIRED_PROFILE_INPUTS = ' + repr(EXTENSION) + '\n').encode())
        self.put('Vendor/control.txt', b'Synthetic product tree; no framework\n')
        self.put('Maktabah.xcodeproj/project.pbxproj', b'Synthetic project; no target\n')
        self.git('init', '-q')
        self.commit('Synthetic product source, not native-qualified')
        self.product = self.head()
        self.put('docs/fixture-metadata.txt', b'Source-only descendant metadata\n')
        self.commit('Synthetic execution descendant with identical product trees')
        self.execution = self.head()
        self.mod = load(self.root / SELF)
        self.original_qualification = self.mod.qualified_source
        self.qualification = patch.object(self.mod, 'qualified_source', side_effect=self.prior_qualification).start()
        self.addCleanup(patch.stopall)
        patch.dict(os.environ, {'ORIGINAL_EDITOR_HOSTED_ROUTES': self.mod.ROUTES,
                                'ORIGINAL_EDITOR_HOSTED_ADMISSION': self.mod.DEBUG}, clear=True).start()

    def put(self, name, raw):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.root), *args], stderr=subprocess.PIPE)

    def commit(self, message):
        self.git('add', '.')
        self.git('-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                 'commit', '-qm', message)

    def head(self):
        return self.git('rev-parse', 'HEAD').decode().strip()

    def prior_qualification(self, root, expected, application, trees, records):
        self.assertEqual((root, expected, application), (self.root, self.execution, self.product))
        return {'fixture': 'EXPLICIT_PRIOR_FULL_SOURCE_AND_SDK_QUALIFICATION_DOUBLE',
                'native_or_sdk_acceptance': False}

    def propose(self, **changes):
        values = dict(root=self.root, application=self.product, expected=self.execution, output=self.output)
        values.update(changes)
        return self.mod.propose(**values)

    def test_real_original_frozen_source_validation_preserves_actual_profile(self):
        report = self.propose()
        value = json.loads(Path(report['proposal']['path']).read_bytes())
        changed = {key for key in value if value[key] != self.config[key]}
        self.assertEqual(changed, {'application_source_sha', 'application_trees', 'input_sha256',
                                  'source_status', 'execution_input_paths'})
        self.assertEqual(value['execution_input_paths'][:67], self.config['execution_input_paths'])
        self.assertEqual(value['execution_input_paths'], list(dict.fromkeys(self.config['execution_input_paths'] + list(EXTENSION))))
        self.assertNotIn(PROFILE, value['input_sha256'])
        proof = report['original_source_validation']
        self.assertEqual(proof['checkout_sha'], self.execution)
        self.assertEqual(proof['application_source_sha'], self.product)
        self.assertEqual(proof['inputs_file_sha256'], report['proposal']['sha256'])
        self.assertEqual(set(proof['execution_inputs']), set(value['input_sha256']))
        self.assertEqual((self.root / PROFILE).read_bytes(), TEMPLATE)
        self.assertEqual(self.git('status', '--porcelain'), b'')
        self.assertFalse(report['native_acceptance'])
        self.assertFalse(report['actual_profile_modified'])
        self.assertNotIn('EXPECTED_CHECKOUT_SHA', os.environ)

    def test_actual_original_validator_refuses_changed_proposal_pin(self):
        report = self.propose()
        path = Path(report['proposal']['path'])
        value = json.loads(path.read_bytes())
        value['input_sha256'][value['execution_input_paths'][0]] = '0' * 64
        path.write_bytes(self.mod.encoded(value))
        with self.assertRaisesRegex(ValueError, 'Execution byte pin changed'):
            self.mod.validate_original_proposal(self.root, path, self.execution)
        self.assertEqual((self.root / PROFILE).read_bytes(), TEMPLATE)

    def test_other_checkout_and_nonancestor_product_refuse_before_output(self):
        with self.assertRaisesRegex(ValueError, 'Wrong execution checkout'):
            self.propose(expected='f' * 40)
        tree = self.git('rev-parse', 'HEAD^{tree}').decode().strip()
        unrelated = self.git('-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                             'commit-tree', tree, '-m', 'Unrelated equal-tree source').decode().strip()
        with self.assertRaisesRegex(ValueError, 'ancestor'):
            self.propose(application=unrelated)
        self.assertFalse(self.output.exists())

    def test_descendant_product_tree_drift_refuses(self):
        self.put('Source/fixture-product-drift.txt', b'Different source product\n')
        self.commit('Changed product source')
        self.execution = self.head()
        with self.assertRaisesRegex(ValueError, 'source trees differ'):
            self.propose()
        self.assertFalse(self.output.exists())

    def test_dirty_or_semantically_changed_profile_refuses(self):
        self.put('untracked.txt', b'Untracked execution input\n')
        with self.assertRaisesRegex(ValueError, 'clean'):
            self.propose()
        (self.root / 'untracked.txt').unlink()
        changed = copy.deepcopy(self.config)
        changed['required_reader_opens'] = 1
        self.put(PROFILE, self.mod.encoded(changed))
        self.commit('Deliberately changed native obligation')
        self.execution = self.head()
        with self.assertRaisesRegex(ValueError, 'exact original unfinalized'):
            self.propose()
        self.assertFalse(self.output.exists())

    def test_unreviewed_and_self_referencing_extensions_refuse(self):
        for replacement in (EXTENSION[:-1] + ('Scripts/CI/arbitrary.py',), EXTENSION[:-1] + (PROFILE,)):
            with self.subTest(replacement=replacement[-1]):
                self.put(self.mod.CONTROLLER, ('REQUIRED_PROFILE_INPUTS = ' + repr(replacement) + '\n').encode())
                self.commit('Deliberately unreviewed extension')
                self.execution = self.head()
                with self.assertRaisesRegex(ValueError, 'extension'):
                    self.propose()
        self.assertFalse(self.output.exists())

    def test_committed_missing_or_aliased_input_refuses(self):
        path = self.root / '.github/workflows/otzaria-reader-groups-full-v32.yml'
        original = path.read_bytes()
        path.unlink()
        self.commit('Deliberately absent required input')
        self.execution = self.head()
        with self.assertRaisesRegex(ValueError, 'Missing or aliased'):
            self.propose()
        outside = self.parent / 'outside.yml'
        outside.write_bytes(original)
        path.symlink_to(outside)
        self.commit('Deliberately aliased required input')
        self.execution = self.head()
        with self.assertRaisesRegex(ValueError, 'Missing or aliased'):
            self.propose()
        self.assertEqual(outside.read_bytes(), original)
        self.assertFalse(self.output.exists())

    def test_original_predicate_source_cannot_be_substituted(self):
        name = 'Scripts/CI/reader-full-v32-ui-observation.py'
        self.put(name, (self.root / name).read_bytes() + b'\n# Deliberate source substitution\n')
        self.commit('Changed original predicate source')
        self.execution = self.head()
        with self.assertRaisesRegex(ValueError, 'original source predicate changed'):
            self.propose()
        self.assertFalse(self.output.exists())

    def test_existing_alias_or_in_checkout_output_refuses(self):
        outside = self.parent / 'untouched'
        self.output.symlink_to(outside)
        with self.assertRaisesRegex(ValueError, 'fresh unaliased'):
            self.propose()
        self.assertFalse(outside.exists())
        self.output.unlink()
        self.output.mkdir()
        with self.assertRaisesRegex(ValueError, 'fresh unaliased'):
            self.propose()
        with self.assertRaisesRegex(ValueError, 'outside the checkout'):
            self.propose(output=self.root / 'proposal')
        self.assertEqual(list(self.output.iterdir()), [])

    def test_conflicting_expected_checkout_environment_is_not_overridden(self):
        with patch.dict(os.environ, {'EXPECTED_CHECKOUT_SHA': 'f' * 40}), \
                self.assertRaisesRegex(ValueError, 'selector conflicts'):
            self.propose()
        result = json.loads((self.output / 'RESULT.json').read_bytes())
        self.assertEqual(result['status'], 'FAILED_NO_PROFILE_ACCEPTANCE')
        self.assertEqual((self.root / PROFILE).read_bytes(), TEMPLATE)

    def test_source_change_during_prior_qualification_refuses(self):
        def changed(*arguments):
            self.put('Scripts/CI/runtime27_interruption.py', b'Deliberate concurrent change\n')
            return {'fixture': 'NO_QUALIFICATION'}
        self.qualification.side_effect = changed
        with self.assertRaisesRegex(ValueError, 'clean'):
            self.propose()
        self.assertFalse(self.output.exists())

    def test_production_verifier_wiring_and_wrong_product_route_refusals(self):
        binding = {'manifest': self.mod.MANIFEST,
                   'sha256': hashlib.sha256((self.root / self.mod.MANIFEST).read_bytes()).hexdigest()}
        self.put(self.mod.BUILD_INPUTS, self.mod.encoded({'final_product_source': binding}))
        self.commit('Synthetic binding for qualification-call control')
        self.execution = self.head()
        names = list(dict.fromkeys(self.config['execution_input_paths'] + list(EXTENSION)))
        records = {name: self.mod.input_record(self.root, self.execution, name)[1] for name in names}
        trees = {name: self.git('rev-parse', self.execution + ':' + name).decode().strip() for name in self.mod.TREES}
        source = {'application_source_sha': self.product, 'application_trees': trees,
                  'manifest_sha256': binding['sha256'], 'build_input_sha256': records[self.mod.BUILD_INPUTS]['sha256']}
        routes = {}
        for name, configuration, platform, filename in (
            ('debug-simulator', 'Debug', 'iphonesimulator', self.mod.DEBUG),
            ('release-device', 'Release', 'iphoneos', 'Scripts/CI/original-editor-hosted-release-iphoneos-20261129.inputs.json'),
            ('release-simulator', 'Release', 'iphonesimulator', 'Scripts/CI/original-editor-hosted-release-iphonesimulator-20261129.inputs.json')):
            routes[name] = {'configuration': configuration, 'platform': platform, 'admission_path': filename,
                            'admission_sha256': records[filename]['sha256'],
                            'configuration_input': {'app_source_binding': copy.deepcopy(binding)}}
        catalog = {'manifest_path': self.mod.ROUTES, 'manifest_sha256': records[self.mod.ROUTES]['sha256'],
                   'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
                   'sdk_source_sha': 'a' * 40, 'native_source_tree': 'b' * 40, 'routes': routes}
        calls = []
        def original_source(*args):
            calls.append(('verify', args))
            return source
        def original_routes(*args):
            calls.append(('load', args))
            return catalog
        def modules(path):
            self.assertIn(Path(path).name, ('final_integration_source.py', 'original_editor_sdk_routes.py'))
            return {'verify': original_source} if Path(path).name == 'final_integration_source.py' else {'load': original_routes}
        with patch.object(self.mod.runpy, 'run_path', side_effect=modules):
            result = self.original_qualification(self.root, self.execution, self.product, trees, records)
            self.assertEqual(calls, [('verify', (self.root, self.root / self.mod.MANIFEST, binding['sha256'])),
                                     ('load', (self.root,))])
            self.assertEqual(set(result['sdk_routes']['routes']), set(routes))
            source['application_source_sha'] = 'f' * 40
            with self.assertRaisesRegex(ValueError, 'genuine full final-source'):
                self.original_qualification(self.root, self.execution, self.product, trees, records)
            source['application_source_sha'] = self.product
            removed = routes.pop('release-device')
            with self.assertRaisesRegex(ValueError, 'three-variant'):
                self.original_qualification(self.root, self.execution, self.product, trees, records)
            routes['release-device'] = removed
            removed['configuration_input']['app_source_binding']['sha256'] = 'c' * 64
            with self.assertRaisesRegex(ValueError, 'product binding'):
                self.original_qualification(self.root, self.execution, self.product, trees, records)
            with patch.dict(os.environ, {'ORIGINAL_EDITOR_HOSTED_ROUTES': 'Scripts/CI/foreign.json'}), \
                    self.assertRaisesRegex(ValueError, 'exact current hosted'):
                self.original_qualification(self.root, self.execution, self.product, trees, records)


if __name__ == '__main__':
    unittest.main(verbosity=2)
