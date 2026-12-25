"""Focused route controls: real Git/filesystem, explicit prior-qualification doubles.

No native, network, source-manifest qualification or SDK qualification is earned
by these controls. The existing route receipt validator and original projection
admission guard execute against synthetic, explicitly named temporary fixtures.
"""
import ast
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
BASE = 'efb765baf793dfc3f81b8fc14e19a3623c3c3838'
DRIVER = 'Scripts/CI/library-v40-focused-native.py'
HELPER = 'Scripts/CI/library_v40_hosted_source.py'


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + '\n').encode()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


MOD = load('v40_current_hosted_controls', ROOT / HELPER)


class CurrentV40Route(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='v40-current-source-control-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        names = set(MOD.SOURCE_INPUTS) - {MOD.ROUTES, MOD.ADMISSION}
        names.update((DRIVER, 'Scripts/CI/original_editor_mac_projection.py',
                      'Scripts/CI/runtime27-original-editor.inputs.json',
                      'Scripts/CI/final_integration_source.py'))
        for name in names:
            self.put(name, (ROOT / name).read_bytes())
        self.put('.gitignore', b'/build/\n')
        self.put('Maktabah.xcodeproj/project.pbxproj', b'Explicit projection control project; no app target\n')
        manifest = encoded({'fixture': 'NO_FINAL_SOURCE_OR_NATIVE_QUALIFICATION'})
        self.put(MOD.MANIFEST, manifest)
        self.binding = {'manifest': MOD.MANIFEST, 'sha256': sha(manifest)}
        self.put(MOD.BUILD_INPUTS, encoded({'final_product_source': self.binding}))
        self.config = {'source_sha': 'a' * 40, 'app_source_binding': self.binding,
                       'fixture': 'EXPLICIT_PREVIOUS_SDK_QUALIFICATION_DOUBLE'}
        self.put(MOD.ADMISSION, encoded(self.config))
        self.put(MOD.ROUTES, encoded({'fixture': 'EXPLICIT_THREE_VARIANT_CATALOG_DOUBLE'}))
        self.git('init', '-q')
        self.git('add', '.')
        self.git('-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                 'commit', '-qm', 'Synthetic v40 source-route boundary; no native qualification')
        self.head = self.git('rev-parse', 'HEAD').decode().strip()
        self.environment = {'ORIGINAL_EDITOR_HOSTED_ROUTES': MOD.ROUTES,
                            'ORIGINAL_EDITOR_HOSTED_ADMISSION': MOD.ADMISSION}
        self.addCleanup(patch.stopall)
        patch.dict(os.environ, self.environment, clear=True).start()
        self.api = runpy.run_path(str(self.root / 'Scripts/CI/original_editor_sdk_routes.py'))
        self.admitted = {'schema': 3, 'admission_path': MOD.ADMISSION,
                         'admission_sha256': self.digest(MOD.ADMISSION),
                         'source_sha': self.config['source_sha'], 'producer_kind': 'github-actions',
                         'artifact_kind': 'private-release-asset'}
        self.admitted_path = 'build/hq-stage2/original-editor/distribution-admission.json'
        self.put(self.admitted_path, encoded(self.admitted))
        self.catalog = {'manifest_path': MOD.ROUTES, 'manifest_sha256': self.digest(MOD.ROUTES),
                        'sdk_source_sha': self.config['source_sha'], 'native_source_tree': 'b' * 40,
                        'signing_team_id': 'CONTROLONLY', 'routes': {}}
        self.generated = {'schema': 'otzaria.original-editor.admitted-build-routes/1',
                          **{k: v for k, v in self.catalog.items() if k != 'routes'}, 'routes': {}}
        for name, pair in self.api['VARIANTS'].items():
            configuration, platform = pair
            row = {'configuration': configuration, 'platform': platform,
                   'admission_path': MOD.ADMISSION if name == 'debug-simulator' else 'Scripts/CI/' + name + '.json',
                   'admission_sha256': self.digest(MOD.ADMISSION) if name == 'debug-simulator' else 'c' * 64}
            self.catalog['routes'][name] = dict(row)
            self.generated['routes'][name] = {**row, 'path': self.admitted_path,
                                               'sha256': self.digest(self.admitted_path)}
        self.routes_path = 'build/hq-stage2/original-editor-routes.json'
        self.put(self.routes_path, encoded(self.generated))
        self.proof = {'manifest_sha256': self.binding['sha256'],
                      'build_input_sha256': self.digest(MOD.BUILD_INPUTS),
                      'application_source_sha': self.head}
        self.build = {'status': 'SIMULATOR_BUILD_FOR_REAL_UI_PASS', 'checkout_sha': self.head,
                      'application_source_sha': self.head,
                      'canonical_project_sha256': self.digest('Maktabah.xcodeproj/project.pbxproj'),
                      'original_editor_distribution': copy.deepcopy(self.admitted),
                      'original_editor_routes': {'path': self.routes_path,
                                                'sha256': self.digest(self.routes_path),
                                                'manifest_sha256': self.digest(MOD.ROUTES)}}

    def put(self, name, raw):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)

    def digest(self, name):
        return sha((self.root / name).read_bytes())

    def git(self, *arguments):
        return subprocess.check_output(['git', '-C', str(self.root), *arguments], stderr=subprocess.PIPE)

    def selected(self, *, build=None, source=None):
        calls = []
        actual = self.api['admitted_route']
        def receipt_validator(*args):
            calls.append(args)
            return actual(*args)
        def only_route(path):
            self.assertEqual(Path(path), self.root / 'Scripts/CI/original_editor_sdk_routes.py')
            return {**self.api, 'admitted_route': receipt_validator}
        with patch.dict(actual.__globals__, {'load': lambda root: self.catalog}), \
                patch.object(MOD.runpy, 'run_path', side_effect=only_route):
            value = MOD.selected_admission(self.root, build or self.build, source or self.proof)
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][-2:], ('Debug', 'iphonesimulator'))
        return value

    def test_exact_committed_route_uses_actual_generated_debug_receipt(self):
        path, proof = self.selected()
        self.assertEqual(path, self.root / MOD.ADMISSION)
        self.assertEqual(proof['admission']['sha256'], self.digest(MOD.ADMISSION))
        self.assertEqual(proof['final_product_source'], self.binding)
        self.assertEqual(set(proof['source_inputs']), set(MOD.SOURCE_INPUTS))
        self.assertFalse(proof['sdk_acceptance_inferred'])
        self.assertFalse(proof['native_acceptance_inferred'])

    def test_wrong_or_partial_selectors_cannot_choose_an_arbitrary_json(self):
        for key, value in [('ORIGINAL_EDITOR_HOSTED_ROUTES', ''),
                           ('ORIGINAL_EDITOR_HOSTED_ROUTES', 'Scripts/CI/other.json'),
                           ('ORIGINAL_EDITOR_HOSTED_ADMISSION', ''),
                           ('ORIGINAL_EDITOR_HOSTED_ADMISSION', '/tmp/other.json'),
                           ('ORIGINAL_EDITOR_HOSTED_ADMISSION', MOD.ROUTES)]:
            with self.subTest(selector=key, value=value), patch.dict(os.environ, {key: value}), \
                    self.assertRaisesRegex(RuntimeError, 'both exact hosted'):
                MOD.source_inputs(self.root)

    def test_every_selected_source_is_committed_and_unaliased(self):
        for name in MOD.SOURCE_INPUTS:
            path = self.root / name
            raw = path.read_bytes()
            path.write_bytes(raw + b'\n')
            with self.subTest(changed=name), self.assertRaisesRegex(RuntimeError, 'committed source'):
                MOD.source_inputs(self.root)
            path.write_bytes(raw)
        path = self.root / MOD.ADMISSION
        raw = path.read_bytes()
        target = self.root / 'other-config.json'
        target.write_bytes(raw)
        path.unlink()
        path.symlink_to(target)
        with self.assertRaisesRegex(RuntimeError, 'aliased'):
            MOD.source_inputs(self.root)

    def test_full_final_source_proof_and_committed_manifest_are_mandatory(self):
        for key in ('manifest_sha256', 'build_input_sha256'):
            source = {**self.proof, key: 'd' * 64}
            with self.subTest(proof=key), self.assertRaisesRegex(RuntimeError, 'full final-source proof'):
                self.selected(source=source)
        path = self.root / MOD.MANIFEST
        path.write_bytes(encoded({'fixture': 'changed manifest'}))
        with self.assertRaisesRegex(RuntimeError, 'committed source'):
            self.selected()

    def test_sdk_binding_cannot_point_to_a_different_final_manifest(self):
        config = copy.deepcopy(self.config)
        config['app_source_binding']['sha256'] = 'e' * 64
        self.put(MOD.ADMISSION, encoded(config))
        self.git('add', MOD.ADMISSION)
        self.git('-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                 'commit', '-qm', 'Explicit source-binding refusal fixture')
        with self.assertRaisesRegex(RuntimeError, 'full final-source proof'):
            self.selected()

    def test_other_checkout_failed_build_or_product_cannot_be_borrowed(self):
        for key, value in [('status', 'FAIL'), ('checkout_sha', 'f' * 40),
                           ('application_source_sha', 'f' * 40)]:
            with self.subTest(build=key), self.assertRaisesRegex(RuntimeError, 'same-checkout final product'):
                self.selected(build={**self.build, key: value})

    def test_changed_generated_routes_and_variant_are_refused_by_original_validator(self):
        original = encoded(self.generated)
        for key, value in [('manifest_path', 'Scripts/CI/other.json'),
                           ('sdk_source_sha', 'f' * 40), ('native_source_tree', 'f' * 40)]:
            self.put(self.routes_path, encoded({**self.generated, key: value}))
            build = copy.deepcopy(self.build)
            build['original_editor_routes']['sha256'] = self.digest(self.routes_path)
            with self.subTest(route=key), self.assertRaisesRegex(RuntimeError, 'SDK admission routes differ'):
                self.selected(build=build)
        for key, value in [('configuration', 'Release'), ('platform', 'iphoneos'),
                           ('admission_path', 'Scripts/CI/other.json'), ('admission_sha256', 'f' * 64)]:
            generated = copy.deepcopy(self.generated)
            generated['routes']['debug-simulator'][key] = value
            self.put(self.routes_path, encoded(generated))
            build = copy.deepcopy(self.build)
            build['original_editor_routes']['sha256'] = self.digest(self.routes_path)
            with self.subTest(debug=key), self.assertRaisesRegex(RuntimeError, 'another SDK variant'):
                self.selected(build=build)
        self.put(self.routes_path, original)

    def test_original_generated_route_and_admission_digest_checks_remain(self):
        for name in (self.routes_path, self.admitted_path):
            path = self.root / name
            raw = path.read_bytes()
            path.write_bytes(raw + b'\n')
            with self.subTest(receipt=name), self.assertRaisesRegex(RuntimeError, 'changed'):
                self.selected()
            path.write_bytes(raw)

    def test_build_sdk_identity_must_match_the_selected_actual_admission(self):
        for key, value in [('admission_path', 'Scripts/CI/other.json'),
                           ('admission_sha256', 'f' * 64), ('source_sha', 'f' * 40),
                           ('producer_kind', 'local-mac'), ('artifact_kind', 'actions-artifact')]:
            build = copy.deepcopy(self.build)
            build['original_editor_distribution'][key] = value
            with self.subTest(identity=key), self.assertRaisesRegex(RuntimeError, 'actual Debug app build'):
                self.selected(build=build)

    def test_legitimate_build_added_runtime_proof_is_left_to_original_sdk_verifier(self):
        build = copy.deepcopy(self.build)
        build['original_editor_distribution']['consumer_runtime_absence'] = {'fixture': 'later original build proof'}
        self.assertEqual(self.selected(build=build)[0], self.root / MOD.ADMISSION)

    def test_before_after_source_context_binds_new_inputs_and_refuses_change(self):
        driver = runpy.run_path(str(self.root / DRIVER))
        function = driver['source_context']
        with patch.dict(function.__globals__, {'ROOT': self.root, 'SOURCE_FILES': []}):
            before = function(self.head, final_product_source=True)
            self.assertTrue(set(MOD.SOURCE_INPUTS) <= set(before))
            self.assertEqual(before, function(self.head, final_product_source=True))
            path = self.root / MOD.ADMISSION
            path.write_bytes(path.read_bytes() + b'\n')
            with self.assertRaisesRegex(RuntimeError, 'Tracked source differs'):
                function(self.head, final_product_source=True)

    def test_original_projection_reproduces_legacy_digest_mismatch_before_later_checks(self):
        original = runpy.run_path(str(self.root / 'Scripts/CI/original_editor_mac_projection.py'))
        self.put('build/hq-stage2/result.json', encoded(self.build))
        with self.assertRaisesRegex(RuntimeError, 'canonical project and exact SDK admission'):
            original['verify'](self.root, self.proof,
                               self.root / 'Scripts/CI/runtime27-original-editor.inputs.json',
                               require_current_build=True)
        selected, _ = self.selected()
        # The actual unchanged verifier passes this admission boundary, then
        # correctly demands the next original project proof, absent by design.
        with self.assertRaises(FileNotFoundError) as caught:
            original['verify'](self.root, self.proof, selected, require_current_build=True)
        self.assertIn('app-target-configuration.json', str(caught.exception))

    def test_driver_opt_in_keeps_full_source_projection_and_after_ui_calls(self):
        driver = runpy.run_path(str(self.root / DRIVER))
        self.put('build/hq-stage2/result.json', encoded(self.build))
        function = driver['qualified_build_context']
        app = self.root / 'build/DerivedData/Build/Products/Debug-iphonesimulator/Maayanot.app'
        calls = []
        def original_source(*args):
            calls.append(('source', args))
            return self.proof
        def projection(root, source, admission, **kwargs):
            calls.append(('projection', admission, kwargs))
            return {'current_product_build_verified': True}
        def after_ui(*args, **kwargs):
            calls.append(('sdk', args, kwargs))
            return {'fixture': 'ORIGINAL_AFTER_UI_VERIFIER_DOUBLE'}
        def modules(path):
            name = Path(path).name
            return {
                'final_integration_source.py': {'verify': original_source},
                'original_editor_mac_projection.py': {'verify': projection},
                'original_editor_sdk_routes.py': {'verify': after_ui},
                'mac-prepared-inputs.py': {'code_images': lambda root: {'fixture': 'actual image verifier double'}},
                'library_v40_hosted_source.py': {'selected_admission':
                    lambda root, build, source: (self.root / MOD.ADMISSION, {'fixture': 'selected current admission'})},
            }[name]
        with patch.dict(function.__globals__, {'ROOT': self.root}), \
                patch.object(driver['runpy'], 'run_path', side_effect=modules):
            legacy = function(app)
            self.assertNotIn('current_hosted_input', legacy)
            self.assertEqual(calls[1][1], self.root / 'Scripts/CI/runtime27-original-editor.inputs.json')
            calls.clear()
            selected = function(app, final_product_source=True)
        self.assertIn('current_hosted_input', selected)
        self.assertEqual([row[0] for row in calls], ['source', 'projection', 'sdk'])
        self.assertEqual(calls[0][1], (self.root, self.root / MOD.MANIFEST, self.binding['sha256']))
        self.assertEqual(calls[1][1:], (self.root / MOD.ADMISSION, {'require_current_build': True}))
        self.assertEqual(calls[2][1][-3:], ('Debug', 'iphonesimulator', app))
        self.assertEqual(calls[2][2], {'route_sha256': self.build['original_editor_routes']['sha256'], 'after_ui': True})

    def test_linux_prepare_only_reports_source_preparation_and_actual_host(self):
        with patch.object(MOD.platform, 'system', return_value='Linux'):
            result = MOD.execution_context(self.head, prepare_only=True)
        self.assertEqual(result['run_kind'], 'source-preparation')
        self.assertEqual(result['execution_context']['kind'], 'source-preparation')
        self.assertEqual(result['execution_context']['host_system'], 'Linux')
        self.assertFalse(result['execution_context']['authenticated_job_admission'])

    def test_hosted_provenance_is_truthful_and_never_claims_authenticated_job_admission(self):
        local = MOD.execution_context(self.head)
        self.assertEqual(local['run_kind'], 'real-local-mac')
        env = {'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': 'davidpovarsky/Maktabah',
               'GITHUB_SHA': self.head, 'EXPECTED_CHECKOUT_SHA': self.head,
               'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '1',
               'GITHUB_JOB': 'explicit-future-fixture', 'GITHUB_WORKFLOW_REF': 'explicit-future-fixture',
               'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64'}
        with patch.dict(os.environ, env):
            hosted = MOD.execution_context(self.head)
            self.assertEqual(hosted['run_kind'], 'real-github-actions-mac')
            self.assertFalse(hosted['execution_context']['authenticated_job_admission'])
            self.assertEqual(MOD.execution_context(self.head, prepare_only=True)['run_kind'], 'source-preparation')
            with patch.dict(os.environ, {'GITHUB_SHA': 'f' * 40}), self.assertRaises(RuntimeError):
                MOD.execution_context(self.head)


class OriginalDriverPreservation(unittest.TestCase):
    def test_entire_native_main_flow_and_untouched_functions_preserve_original_ast(self):
        # Only the built product name changed since: Maktabah.app is now Maayanot.app.
        original = subprocess.check_output(['git', '-C', str(ROOT), 'show', BASE + ':' + DRIVER]).replace(
            b'/Maktabah.app', b'/Maayanot.app')
        actual = (ROOT / DRIVER).read_bytes()
        before = {n.name: n for n in ast.parse(original).body if isinstance(n, ast.FunctionDef)}
        after = {n.name: n for n in ast.parse(actual).body if isinstance(n, ast.FunctionDef)}
        self.assertEqual(set(before), set(after))
        for name in set(before) - {'source_context', 'qualified_build_context', 'main'}:
            self.assertEqual(ast.dump(before[name]), ast.dump(after[name]), name)
        class RemoveOnlyExplicitRouteHooks(ast.NodeTransformer):
            def visit_If(self, node):
                if isinstance(node.test, ast.Attribute) and node.test.attr == 'final_product_source':
                    return None
                return self.generic_visit(node)
            def visit_Expr(self, node):
                call = node.value
                if (isinstance(call, ast.Call) and call.args and isinstance(call.args[0], ast.Constant)
                        and call.args[0].value == '--final-product-source'):
                    return None
                return self.generic_visit(node)
            def visit_Call(self, node):
                if isinstance(node.func, ast.Name) and node.func.id in {'source_context', 'qualified_build_context'}:
                    node.keywords = [k for k in node.keywords if k.arg != 'final_product_source']
                return self.generic_visit(node)
        reverted = RemoveOnlyExplicitRouteHooks().visit(copy.deepcopy(after['main']))
        self.assertEqual(ast.dump(before['main']), ast.dump(reverted))
        # The original decimal-byte floor and positive concurrent-growth/OS
        # requirements live in the unchanged main flow above; these pins also
        # prevent changing the underlying work/margin constants.
        def constants(raw):
            return {n.targets[0].id: ast.literal_eval(n.value) for n in ast.parse(raw).body
                    if isinstance(n, ast.Assign) and len(n.targets) == 1
                    and isinstance(n.targets[0], ast.Name)
                    and n.targets[0].id in {'WORK_BYTES', 'DEFAULT_OS_MARGIN_BYTES', 'RELEASE_ID', 'TAG', 'ARCHIVE'}}
        self.assertEqual(constants(original), constants(actual))


if __name__ == '__main__':
    unittest.main(verbosity=2)
