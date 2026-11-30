#!/usr/bin/env python3
"""Focused exact-profile controls; synthetic metadata/images grant no SDK credit."""
import argparse
import ast
import copy
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import patch

BASE = '27c6dbcdbc1591037039c45cc921065dec17a58a'
HELPER = 'Scripts/CI/original_editor_current_hosted_ownership.py'
GENERATOR = 'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py'
OLD_REVIEW = 'Scripts/CI/current-hosted-sdk-ownership-review.json'
NEW_REVIEW = 'Scripts/CI/current-hosted-sdk-ownership-review-65bc46aa.json'
ROOT = OUT = current = shared = canonical = generator = scope = None
SOURCE_REFUSAL_SUBCASES = 0


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(*args):
    return subprocess.check_output(['git', '-C', str(ROOT), *args],
        stderr=subprocess.PIPE, timeout=20, env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


def retarget(fixture, review):
    """Change only an explicitly synthetic fixture to the selected exact protocol."""
    fixture.identity['source_sha'] = review['sdk_source_sha']
    fixture.config.update(source_sha=review['sdk_source_sha'], source_tree=review['sdk_source_tree'])
    fixture.config[current.FIELD] = current.selector_for_source(review['sdk_source_sha'], review['sdk_source_tree'])
    fixture.before = {'head_sha': review['sdk_source_sha'], 'source_inputs': copy.deepcopy(review['required_source_inputs'])}
    fixture.owner['producer'] = copy.deepcopy(fixture.identity)
    fixture.admitted.update(fixture.identity)
    fixture.admitted[current.FIELD] = current.validate_source(fixture.config, fixture.before, fixture.owner)
    fixture.admitted['shared_runtime'][current.FIELD] = current.distribution_proof(
        fixture.config, fixture.owner, fixture.admitted, fixture.distribution)
    return fixture


class ProfileSelectionControls(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix='source-profile-control-')
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()

    def fixture(self, name='ownership', review=None):
        return retarget(canonical.Fixture(self.root / name), review or current.REVIEW_65BC)

    def metadata(self, variant):
        fixture = generator.MetadataFixture(variant)
        fixture.handoff.update(source_sha=current.REVIEW_65BC['sdk_source_sha'],
                               source_tree=current.REVIEW_65BC['sdk_source_tree'])
        if variant != 'debug-simulator':
            fixture.values['production_input'].update(source_sha=fixture.handoff['source_sha'],
                                                      control_sha=fixture.handoff['source_sha'])
        return fixture

    def test_01_exact_two_profiles_preserve_original_policy_and_source_records(self):
        self.assertEqual((ROOT / OLD_REVIEW).read_bytes(), git('show', BASE + ':' + OLD_REVIEW))
        self.assertEqual(sha((ROOT / OLD_REVIEW).read_bytes()), current.REVIEW_SHA256)
        self.assertEqual(sha((ROOT / NEW_REVIEW).read_bytes()), current.REVIEW_65BC_SHA256)
        old, new = current.REVIEW, current.REVIEW_65BC
        changed = {key for key in set(old) | set(new) if old.get(key) != new.get(key)}
        self.assertEqual(changed, {'sdk_source_sha', 'sdk_source_tree', 'required_source_inputs'})
        self.assertEqual(len(old['required_source_inputs']), 13)
        self.assertEqual(len(new['required_source_inputs']), 26)
        self.assertTrue(set(old['required_source_inputs']).issubset(new['required_source_inputs']))
        changed_inputs = {key for key, value in old['required_source_inputs'].items()
                          if value != new['required_source_inputs'][key]}
        self.assertEqual(changed_inputs, {'Tools/OriginalEditor/HostedSDK/CONTROL_ADAPTATION.json',
                                         'Tools/OriginalEditor/hosted_sdk_job.py'})
        self.assertFalse(new['sdk_acceptance_granted'])
        self.assertFalse(new['host_acceptance_granted'])
        self.assertFalse(new['native_acceptance_granted'])

    def test_02_selectors_require_exact_pair_and_return_independent_values(self):
        for digest, review in current.SOURCE_REVIEWS:
            with self.subTest(source=review['sdk_source_sha']):
                selector = current.selector_for_source(review['sdk_source_sha'], review['sdk_source_tree'])
                self.assertEqual(selector, {'schema': current.SELECTOR['schema'], 'source_review_sha256': digest})
                selector['source_review_sha256'] = '0' * 64
                self.assertEqual(current.selector_for_source(review['sdk_source_sha'], review['sdk_source_tree'])['source_review_sha256'], digest)
                other = current.REVIEW if review is current.REVIEW_65BC else current.REVIEW_65BC
                with self.assertRaises(RuntimeError):
                    current.selector_for_source(review['sdk_source_sha'], other['sdk_source_tree'])
                with self.assertRaises(RuntimeError):
                    current.selector_for_source('a' * 40, review['sdk_source_tree'])
        self.assertEqual(current.SELECTOR['source_review_sha256'], current.REVIEW_SHA256)

    def test_03_cross_profile_and_unknown_selectors_cannot_borrow_source_identity(self):
        f = self.fixture()
        mutations = [
            lambda c: c.update(**{current.FIELD: copy.deepcopy(current.SELECTOR)}),
            lambda c: c.update(source_sha=current.REVIEW['sdk_source_sha']),
            lambda c: c.update(source_tree=current.REVIEW['sdk_source_tree']),
            lambda c: c[current.FIELD].update(source_review_sha256='0' * 64),
            lambda c: c[current.FIELD].update(extra='unreviewed'),
            lambda c: c.update(producer_kind='local-mac'),
            lambda c: c.update(repository='foreign/repository'),
            lambda c: c.update(hosted_input_schema='unreviewed'),
            lambda c: c.update(run_attempt=True), lambda c: c.update(run_attempt=2),
        ]
        for index, mutation in enumerate(mutations):
            config = copy.deepcopy(f.config); mutation(config)
            with self.subTest(mutation=index), self.assertRaises(RuntimeError):
                current.selected(config, f.owner)

    def test_04_both_sources_require_explicit_selector_and_keep_historical_default(self):
        for index, (_, review) in enumerate(current.SOURCE_REVIEWS):
            f = self.fixture(str(index), review)
            f.config.pop(current.FIELD)
            with self.assertRaisesRegex(RuntimeError, 'explicit reviewed selector'):
                current.selected(f.config, f.owner)
            f.admitted['shared_runtime'].pop(current.FIELD)
            with self.assertRaisesRegex(RuntimeError, 'historical ownership route'):
                current.app_contract(f.admitted)
        self.assertFalse(current.selected({'source_sha': 'a' * 40}, {}))
        with self.assertRaises(RuntimeError):
            current.selected({'source_sha': 'a' * 40}, {current.PROFILE_FIELD: {}})

    def test_05_every_new_required_input_is_checked_byte_blob_hash_and_presence(self):
        global SOURCE_REFUSAL_SUBCASES
        f = self.fixture()
        self.assertEqual(len(f.before['source_inputs']), 26)
        for name in current.REVIEW_65BC['required_source_inputs']:
            for field in ('bytes', 'git_blob', 'sha256', 'absent'):
                before = copy.deepcopy(f.before)
                if field == 'absent':
                    before['source_inputs'].pop(name)
                else:
                    before['source_inputs'][name][field] = 0 if field == 'bytes' else '0' * len(before['source_inputs'][name][field])
                with self.subTest(path=name, field=field), self.assertRaisesRegex(RuntimeError, 'source input differs'):
                    current.validate_source(f.config, before, f.owner)
                SOURCE_REFUSAL_SUBCASES += 1
        before = copy.deepcopy(f.before); before['head_sha'] = current.REVIEW['sdk_source_sha']
        with self.assertRaisesRegex(RuntimeError, 'source observation differs'):
            current.validate_source(f.config, before, f.owner)

    def test_06_source_distribution_and_app_proofs_cannot_cross_review_digests(self):
        f = self.fixture()
        self.assertEqual(f.admitted[current.FIELD]['source_review_sha256'], current.REVIEW_65BC_SHA256)
        self.assertEqual(current.app_contract(f.admitted)['source_review_sha256'], current.REVIEW_65BC_SHA256)
        for location in ('source', 'distribution'):
            admitted = copy.deepcopy(f.admitted)
            target = admitted[current.FIELD] if location == 'source' else admitted['shared_runtime'][current.FIELD]
            target['source_review_sha256'] = current.REVIEW_SHA256
            with self.subTest(location=location), self.assertRaises(RuntimeError):
                current.app_contract(admitted)
            if location == 'source':
                with self.assertRaisesRegex(RuntimeError, 'admitted source binding'):
                    current.distribution_proof(f.config, f.owner, admitted, f.distribution)

    def test_07_new_profile_keeps_twelve_links_thirteen_modules_and_fourteen_namespaces(self):
        f = self.fixture()
        qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                         'shared_runtime_ownership': f.owner}
        with patch.object(shared, 'read_clang_imports', return_value=f.config['shared_runtime']['clang_roots']):
            f.admitted['shared_runtime'] = shared.validate_provider(f.root, f.config, qualification, f.admitted)
        self.assertEqual(f.admitted['shared_runtime']['host_products'], current.DIRECT_LINK_PRODUCTS)
        self.assertEqual(len(f.admitted['shared_runtime']['host_products']), 12)
        self.assertEqual(f.admitted['shared_runtime']['implementation_modules'], current.IMPLEMENTATION_MODULES)
        before = f.app_verify()
        count = len(f.calls)
        after = f.app_verify(after_ui=True)
        self.assertEqual(len(f.calls), count)
        self.assertEqual(after[current.FIELD], before[current.FIELD])
        self.assertEqual(set(before[current.FIELD]['module_definition_counts']), set(current.IMPLEMENTATION_MODULES) | {'Logging'})
        self.assertFalse(before[current.FIELD]['app_acceptance_granted'])
        f.symbols['Synthetic.app'].add(canonical.definition('Logging'))
        with self.assertRaisesRegex(RuntimeError, 'wrong or duplicate'):
            f.app_verify()

    def test_08_after_ui_proof_cannot_move_between_reviewed_sources_with_equal_images(self):
        f = self.fixture(review=current.REVIEW)
        before = f.app_verify()
        images = {path.relative_to(f.app).as_posix(): sha(path.read_bytes())
                  for path in f.app.rglob('*') if path.is_file()}
        count = len(f.calls)
        retarget(f, current.REVIEW_65BC)
        self.assertEqual(images, {path.relative_to(f.app).as_posix(): sha(path.read_bytes())
                                  for path in f.app.rglob('*') if path.is_file()})
        # The unchanged outer closure also binds producer identity and refuses
        # before the inner review-specific reuse predicate is reached.
        with self.assertRaisesRegex(RuntimeError, 'Previously verified app/provider image closure changed'):
            f.app_verify(after_ui=True)
        self.assertEqual(len(f.calls), count)
        with self.assertRaisesRegex(RuntimeError, 'another admission or profile'):
            current.validate_reuse(current.app_contract(f.admitted), before, f.app)

    def import_copy(self, name, *, mutate=None, alias=False, missing=False, oversize=False, repin=False):
        directory = self.root / name; directory.mkdir()
        for path in (HELPER, OLD_REVIEW, NEW_REVIEW):
            shutil.copyfile(ROOT / path, directory / Path(path).name)
        path = directory / Path(NEW_REVIEW).name
        if mutate:
            value = json.loads(path.read_bytes()); mutate(value)
            path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')
        if repin:
            source = directory / Path(HELPER).name
            marker = "REVIEW_65BC_SHA256 = '" + current.REVIEW_65BC_SHA256 + "'"
            self.assertEqual(source.read_text().count(marker), 1)
            source.write_text(source.read_text().replace(marker, "REVIEW_65BC_SHA256 = '" + sha(path.read_bytes()) + "'"))
        if alias:
            target = directory / 'outside-copy.json'; path.rename(target); path.symlink_to(target)
        if missing: path.unlink()
        if oversize: path.write_bytes(b' ' * 65537)
        return lambda: runpy.run_path(str(directory / Path(HELPER).name))

    def test_09_new_review_file_requires_exact_regular_bounded_bytes(self):
        for name, kwargs in [('missing', {'missing': True}), ('alias', {'alias': True}),
                             ('oversized', {'oversize': True}),
                             ('changed', {'mutate': lambda p: p.update(sdk_source_sha='a' * 40)})]:
            invoke = self.import_copy(name, **kwargs)
            with self.subTest(case=name), self.assertRaises(RuntimeError): invoke()

    def test_10_even_rehashed_source_fixture_cannot_change_original_ownership_policy(self):
        mutations = [lambda p: p.update(required_debug_control_step='skip original step'),
            lambda p: p.update(dependency_module_owners={'Logging': 'Logger'}),
            lambda p: p.update(sdk_implementation_modules=list(current.DIRECT_LINK_PRODUCTS)),
            lambda p: p.update(sdk_acceptance_granted=True),
            lambda p: p['required_source_inputs']['Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json'].update(sha256='0' * 64)]
        for index, mutation in enumerate(mutations):
            invoke = self.import_copy(str(index), mutate=mutation, repin=True)
            with self.subTest(case=index), self.assertRaisesRegex(RuntimeError, 'original ownership or Logging policy'):
                invoke()

    def test_11_all_three_generator_variants_choose_only_exact_new_profile_without_rewriting_facts(self):
        for variant in generator.GEN.FILENAMES:
            fixture = self.metadata(variant)
            before = copy.deepcopy(fixture.values)
            config = fixture.proposal()
            with self.subTest(variant=variant):
                self.assertEqual(generator.HOSTED['validate_configuration'](config), generator.HOSTED['VARIANTS'][variant])
                self.assertEqual(config[current.FIELD]['source_review_sha256'], current.REVIEW_65BC_SHA256)
                self.assertEqual(config['shared_runtime']['host_products'], current.IMPLEMENTATION_MODULES)
                self.assertEqual(fixture.values, before)
                config[current.FIELD]['source_review_sha256'] = '0' * 64
                self.assertEqual(fixture.proposal()[current.FIELD]['source_review_sha256'], current.REVIEW_65BC_SHA256)
                fixture.handoff['source_tree'] = current.REVIEW['sdk_source_tree']
                with self.assertRaises(RuntimeError): fixture.proposal()
                self.assertEqual(fixture.values, before)

    def test_12_all_unaffected_validation_bodies_and_original_consumer_files_stay_exact(self):
        original = git('show', BASE + ':' + HELPER).decode()
        candidate = (ROOT / HELPER).read_text()
        def functions(text):
            return {node.name: ast.get_source_segment(text, node) for node in ast.parse(text).body
                    if isinstance(node, ast.FunctionDef)}
        before, after = functions(original), functions(candidate)
        changed = {'selected', 'source_binding', 'validate_source', 'distribution_proof', 'app_contract'}
        self.assertEqual({name for name in before if before[name] != after[name]}, changed)
        for name in set(before) - changed:
            self.assertEqual(before[name], after[name], name)
        for path in ['Scripts/CI/original_editor_shared_runtime.py', 'Scripts/CI/original_editor_hosted_admission.py',
                     'Scripts/CI/hq-original-editor-app-target.rb', 'Scripts/CI/hq-original-editor-ruby-context.rb',
                     'Scripts/CI/original_editor_shared_product_ownership.rb']:
            self.assertEqual((ROOT / path).read_bytes(), git('show', BASE + ':' + path), path)
        raw = (ROOT / GENERATOR).read_bytes()
        new = b"current_ownership.FIELD: current_ownership.selector_for_source(handoff['source_sha'], handoff['source_tree']),"
        old = b"current_ownership.FIELD: copy.deepcopy(current_ownership.SELECTOR),"
        self.assertEqual(raw.count(new), 1)
        self.assertEqual(raw.replace(new, old), git('show', BASE + ':' + GENERATOR))


def main():
    global ROOT, OUT, current, shared, canonical, generator, scope
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--fixture-followup', action='store_true',
                        help='Run only the six cases affected by the retained attempt-one fixture setup error')
    parser.add_argument('--reuse-followup', action='store_true',
                        help='Run only the retained attempt-two negative reuse case')
    args = parser.parse_args()
    if args.fixture_followup and args.reuse_followup:
        raise RuntimeError('Choose one explicit follow-up scope')
    ROOT = args.source_root.resolve(strict=True)
    OUT = args.output.absolute()
    if OUT.exists() or OUT.resolve() != OUT:
        raise RuntimeError('Use a fresh canonical output path')
    OUT.mkdir(parents=True)
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(ROOT / 'Scripts/CI'))
    current = __import__('original_editor_current_hosted_ownership')
    shared = __import__('original_editor_shared_runtime')
    canonical = load('profile_original_fixture', ROOT / 'Scripts/CI/test_original_editor_current_hosted_ownership.py')
    generator = load('profile_generator_fixture', ROOT / 'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py')

    class AdditionalSourceOriginalGateControls(canonical.CurrentHostedRouteControls):
        def setUp(self):
            super().setUp()
            f = self.fixture
            def replace(value):
                if isinstance(value, dict): return {key: replace(item) for key, item in value.items()}
                if isinstance(value, list): return [replace(item) for item in value]
                return current.REVIEW_65BC['sdk_source_sha'] if value == current.REVIEW['sdk_source_sha'] else value
            for name in ('config', 'before', 'original', 'qualification', 'packet', 'observed'):
                setattr(f, name, replace(getattr(f, name)))
            f.config['source_tree'] = current.REVIEW_65BC['sdk_source_tree']
            f.config[current.FIELD] = current.selector_for_source(f.config['source_sha'], f.config['source_tree'])
            f.packet['source_tree'] = current.REVIEW_65BC['sdk_source_tree']
            f.before['source_inputs'].update(copy.deepcopy(current.REVIEW_65BC['required_source_inputs']))

    # Only the affected original generator cases and its existing inverse are
    # repeated. The canonical 129-control suite is not loaded or executed.
    scope = load('profile_existing_scope', ROOT / 'Scripts/CI/test_shared_host_product_scope.py')
    scope.ARGS = SimpleNamespace(source_root=ROOT, output=OUT, actual_observation=None)
    scope.RUNTIME, scope.GENERATOR_TESTS, scope.CURRENT = shared, generator, current
    scope.COMPOSITION, scope.CURRENT_TESTS = generator.COMPOSITION, canonical
    selected_generator = ['test_all_three_constructed_shapes_match_existing_hosted_consumer',
        'test_current_selector_cannot_be_emitted_for_a_future_source_or_tree',
        'test_selector_is_a_copy_and_original_release_input_has_no_added_host_fields',
        'test_release_producer_facts_and_original_receipt_paths_preserved']
    suite = unittest.TestSuite([
        unittest.defaultTestLoader.loadTestsFromTestCase(ProfileSelectionControls),
        unittest.defaultTestLoader.loadTestsFromTestCase(AdditionalSourceOriginalGateControls),
        *[generator.PreparationControls(name) for name in selected_generator],
        scope.ProductScopeControls('test_full_original_runtime_and_generator_inverses'),
    ])
    if args.fixture_followup:
        names = [name for name in unittest.defaultTestLoader.getTestCaseNames(ProfileSelectionControls)
                 if name.startswith(tuple('test_' + str(index).zfill(2) + '_' for index in range(3, 9)))]
        assert len(names) == 6
        suite = unittest.TestSuite(ProfileSelectionControls(name) for name in names)
    if args.reuse_followup:
        suite = unittest.TestSuite([ProfileSelectionControls(
            'test_08_after_ui_proof_cannot_move_between_reviewed_sources_with_equal_images')])
    stream = io.StringIO(); started = time.time()
    result = unittest.TextTestRunner(stream=stream, verbosity=2).run(suite)
    (OUT / 'CONTROL_LOG.txt').write_text(stream.getvalue())
    paths = [HELPER, GENERATOR, OLD_REVIEW, NEW_REVIEW, 'Scripts/CI/test_current_hosted_source_profiles.py',
             'Scripts/CI/test_shared_host_product_scope.py', 'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py',
             'Scripts/CI/test_original_editor_current_hosted_ownership.py',
             'Scripts/CI/original_editor_shared_runtime.py', 'Scripts/CI/original_editor_hosted_admission.py']
    receipt = {'schema': 'otzaria.exact-current-source-profile-controls/1',
        'status': 'PASS' if result.wasSuccessful() else 'FAIL', 'tests': result.testsRun,
        'failures': len(result.failures), 'errors': len(result.errors), 'skipped': len(result.skipped),
        'duration_seconds': round(time.time() - started, 3), 'base': BASE,
        'scope': 'EXPLICIT_TWO_SOURCE_PROFILES_SYNTHETIC_IMAGES_AND_METADATA_NO_NATIVE_CREDIT',
        'source_sha256': {path: sha((ROOT / path).read_bytes()) for path in paths},
        'selection': ('ONE_REUSE_CASE_ONLY' if args.reuse_followup else
                      'SIX_AFFECTED_FIXTURE_CASES_ONLY' if args.fixture_followup else 'ALL_21_FOCUSED_CASES'),
        'exact_source_record_refusal_subcases': SOURCE_REFUSAL_SUBCASES,
        'planned_source_record_refusal_subcases': 0 if args.reuse_followup else 26 * 4,
        'unchanged_original_producer_gate_cases_applied_to_65bc': 0 if args.fixture_followup or args.reuse_followup else 4,
        'selected_existing_generator_cases': [] if args.fixture_followup or args.reuse_followup else selected_generator,
        'canonical_129_controls_reexecuted': False,
        'sdk_acceptance_granted': False, 'native_acceptance_granted': False,
        'network_operations': 0, 'native_commands': 0, 'sdk_builds': 0, 'app_builds': 0,
        'control_log_sha256': sha(stream.getvalue().encode())}
    (OUT / 'RESULT.json').write_text(json.dumps(receipt, indent=2, sort_keys=True) + '\n')
    print(stream.getvalue())
    print(json.dumps(receipt, sort_keys=True))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
