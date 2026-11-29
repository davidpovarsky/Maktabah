"""Synthetic metadata controls only; no network, upload, SDK or native credit."""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import unittest

SOURCE = Path(__file__).with_name('mirror_qualified_sdk.py')
M = runpy.run_path(str(SOURCE))


def pin(number, name):
    return {'id': number, 'name': name, 'size': 100 + number,
            'digest': 'sha256:' + hashlib.sha256(name.encode()).hexdigest(), 'state': 'uploaded'}


def fixtures():
    handoff = {'source_sha': 'a' * 40, 'source_tree': 'b' * 40, 'run_id': 101, 'variants': {}}
    all_values = {}
    for index, variant in enumerate(('debug-simulator', 'release-device', 'release-simulator'), 1):
        name, status, _ = M['VARIANTS'][variant]
        configuration, platform = M['TARGETS'][variant]
        job = {'id': index, 'name': name, 'run_id': 101, 'run_attempt': 1,
               'head_sha': 'a' * 40, 'status': 'completed', 'conclusion': 'success'}
        roles = M['INPUT_ROLES'] | (M['RELEASE_INPUT_ROLES'] if index != 1 else set())
        inputs = {role: pin(index * 100 + number, variant + '-' + role + '.json')
                  for number, role in enumerate(sorted(roles), 1)}
        inputs['public_host_contract']['digest'] = 'sha256:' + M['CONTRACT']
        packet_pin, retained = pin(index * 100 + 80, variant + '-PACKET.json'), pin(index * 100 + 81, variant + '-RETENTION.json')
        packet = {'schema': 'otzaria.private-qualified-original-sdk/1', 'producer_kind': 'github-actions',
                  'artifact_kind': 'private-release-asset', 'repository': M['SOURCE_REPO'],
                  'source_sha': 'a' * 40, 'source_tree': 'b' * 40, 'head_branch': M['BRANCH'],
                  'workflow_path': M['WORKFLOW'], 'run_id': 101, 'run_attempt': 1,
                  'job_name': name, 'job': {**job, 'status': 'in_progress', 'conclusion': None},
                  'configuration': configuration, 'platform': platform,
                  'release_id': M['SOURCE_RELEASE'], 'draft': True, 'archive_format': 'zip', 'archive_root': '.',
                  'status': status, 'full_sdk_accepted': True, 'editor_ui_accepted': False,
                  'native_source_sha': M['NATIVE'], 'native_run_id': 46259857756,
                  'inputs': inputs, 'raw_output_retention': retained}
        observation = {'packet_asset': packet_pin}
        value = {'job_id': index, 'packet_asset': packet_pin,
                 'roles': copy.deepcopy({**inputs, 'packet': packet_pin, 'raw_output_retention': retained})}
        final = {'status': status, 'full_sdk_accepted': True, 'editor_ui_accepted': False,
                 'source_sha': 'a' * 40, 'run_id': '101', 'run_attempt': 1,
                 'configuration': configuration, 'platform': platform,
                 'private_packet_asset': packet_pin, 'private_retention_asset': retained}
        handoff['variants'][variant] = value
        context = None
        if index != 1:
            debug_value, debug_job = handoff['variants']['debug-simulator'], all_values['debug-simulator']['job']
            context = {'schema': 'otzaria.actual-hosted-debug-sdk-producer/1', 'source_sha': 'a' * 40,
                       'run_id': 101, 'run_attempt': 1, 'packet_status': 'PASS_ORIGINAL_DEBUG_SDK',
                       'packet_asset': copy.deepcopy(debug_value['packet_asset']), 'job': copy.deepcopy(debug_job)}
            observation['debug_job'] = copy.deepcopy(debug_job)
            value['roles']['debug_packet'] = copy.deepcopy(debug_value['packet_asset'])
        all_values[variant] = dict(variant=variant, handoff=handoff, value=value, job=job, observation=observation,
                                   packet=packet, final=final, debug_context=context)
    return all_values


class Boundaries(unittest.TestCase):
    def test_all_three_realistic_shapes_allow_admission_time_job_snapshot(self):
        for values in fixtures().values():
            M['validate_variant'](**values)

    def test_valid_same_run_debug_roles_cannot_replace_release_simulator_roles(self):
        for role in ('framework_archive', 'qualification', 'source_before', 'raw_output_retention', 'packet'):
            with self.subTest(role=role):
                values = fixtures()
                selected = values['release-simulator']
                selected['value']['roles'][role] = values['debug-simulator']['value']['roles'][role]
                with self.assertRaises(RuntimeError):
                    M['validate_variant'](**selected)

    def test_equal_role_count_with_wrong_role_name_is_refused(self):
        values = fixtures()['release-device']
        values['value']['roles']['unrelated'] = values['value']['roles'].pop('release_execution')
        with self.assertRaises(RuntimeError):
            M['validate_variant'](**values)

    def test_packet_identity_and_platform_are_each_bound(self):
        replacements = {'source_sha': 'c' * 40, 'source_tree': 'c' * 40, 'run_id': 102, 'run_attempt': 2,
                        'job_name': 'original-editor-framework', 'configuration': 'Debug-Anytype',
                        'platform': 'iphoneos', 'workflow_path': '.github/workflows/other.yml',
                        'head_branch': 'other', 'release_id': 99, 'repository': 'foreign/repo'}
        for key, replacement in replacements.items():
            with self.subTest(key=key):
                values = fixtures()['release-simulator']
                values['packet'][key] = replacement
                with self.assertRaises(RuntimeError):
                    M['validate_variant'](**values)

    def test_packet_job_cannot_borrow_valid_completed_other_variant(self):
        values = fixtures()
        selected = values['release-simulator']
        selected['packet']['job'] = values['debug-simulator']['job']
        with self.assertRaises(RuntimeError):
            M['validate_variant'](**selected)

    def test_final_auxiliary_must_bind_both_exact_private_assets(self):
        for key in ('private_packet_asset', 'private_retention_asset'):
            with self.subTest(key=key):
                values = fixtures()
                selected = values['release-simulator']
                selected['final'][key] = values['debug-simulator']['final'][key]
                with self.assertRaises(RuntimeError):
                    M['validate_variant'](**selected)

    def test_release_debug_context_cannot_borrow_other_packet_or_uncompleted_job(self):
        for mutation in ('packet', 'job', 'run', 'source'):
            with self.subTest(mutation=mutation):
                values = fixtures()['release-device']
                context = values['debug_context']
                if mutation == 'packet':
                    context['packet_asset'] = values['value']['packet_asset']
                elif mutation == 'job':
                    context['job']['status'] = 'in_progress'
                elif mutation == 'run':
                    context['run_id'] = 102
                else:
                    context['source_sha'] = 'd' * 40
                with self.assertRaises(RuntimeError):
                    M['validate_variant'](**values)

    def test_completed_observation_must_name_actual_variant_packet(self):
        values = fixtures()
        selected = values['release-simulator']
        selected['observation']['packet_asset'] = values['debug-simulator']['value']['packet_asset']
        with self.assertRaises(RuntimeError):
            M['validate_variant'](**selected)

    def test_final_failure_or_native_acceptance_promotion_is_refused(self):
        for key, replacement in (('status', 'FAIL_PRIVATE_RETENTION'), ('editor_ui_accepted', True),
                                 ('full_sdk_accepted', False), ('configuration', 'Debug-Anytype')):
            with self.subTest(key=key):
                values = fixtures()['release-device']
                values['final'][key] = replacement
                with self.assertRaises(RuntimeError):
                    M['validate_variant'](**values)


if __name__ == '__main__':
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Boundaries))
    summary = {'status': 'PASS' if result.wasSuccessful() else 'FAIL', 'tests': result.testsRun,
               'failures': len(result.failures), 'errors': len(result.errors), 'skipped': len(result.skipped),
               'controller_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
               'test_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
               'scope': 'Synthetic metadata boundary controls; no network, upload, SDK compilation or native acceptance'}
    SOURCE.with_name('VARIANT_BINDING_CONTROLS.json').write_text(json.dumps(summary, indent=2) + '\n')
    raise SystemExit(0 if result.wasSuccessful() else 1)
