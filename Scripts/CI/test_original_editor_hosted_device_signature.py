#!/usr/bin/env python3
"""Synthetic metadata and real Git controls; no native signature or SDK acceptance."""
import copy
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
M = runpy.run_path(str(HERE / 'original_editor_device_signature.py'))
FIXTURES = runpy.run_path(str(HERE / 'test-original-editor-hosted-admission.py'))
SDK, HOSTED = FIXTURES['SDK'], FIXTURES['HOSTED']
encoded = FIXTURES['encoded']


class HostedDeviceSignatureBindingControls(unittest.TestCase):
    dedicated_runner = False

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-hosted-device-binding-')
        self.addCleanup(self.temporary.cleanup)
        descriptor = FIXTURES['synthetic_runner_descriptor']() if self.dedicated_runner else None
        self.f = FIXTURES['ReleaseFixture'](Path(self.temporary.name), 'release-device', dedicated=descriptor)
        for name in ('hq-original-editor-distribution.py', 'original_editor_hosted_admission.py',
                     'original_sdk_runner_route.py',
                     'original-editor-hosted-files-miniapps-public-contract.json'):
            (self.f.root / 'Scripts/CI' / name).write_bytes((HERE / name).read_bytes())
        original = runpy.run_path(str(HERE / 'restore-original-editor-distribution.py'))
        generic = runpy.run_path(str(HERE / 'original_editor_local_admission.py'))
        self.distribution, files = generic['restore_archive'](
            self.f.root, self.f.config, SDK, original['zip_members'])
        proof = HOSTED['validate_provenance'](self.f.root, self.f.config, self.f.qualification, SDK)
        self.admitted = {**proof, **{key: copy.deepcopy(self.f.config[key]) for key in
            ('source_sha', 'run_id', 'run_attempt', 'archive_sha256', 'distribution_root', 'toolchain')},
            'schema': M['SCHEMA'], 'admission_path': self.f.admission.relative_to(self.f.root).as_posix(),
            'admission_sha256': SDK['digest'](self.f.admission), 'distribution_files': files,
            'dynamic_frameworks': ['AnytypeOriginalEditor.framework'], 'resource_bundles': []}
        # These are deliberately metadata-only synthetic exports, never code-signed products.
        self.target = self.f.root / 'build/controls/Maktabah.app'
        self.target.mkdir(parents=True)
        self.evidence = self.f.root / 'build/device-binding-control'
        self.receipt = self.f.root / 'build/synthetic-device-admission.json'

    def bind(self, configuration=None, admitted=None):
        return M['bind_reviewed_device_configuration'](
            self.f.root, self.f.config if configuration is None else configuration,
            self.admitted if admitted is None else admitted, SDK)

    def context(self, admitted=None):
        self.receipt.write_bytes(encoded(self.admitted if admitted is None else admitted))
        return M['context'](self.f.root, self.receipt, SDK['digest'](self.receipt),
                            self.target, self.evidence)

    def local_pair(self):
        configuration = {key: copy.deepcopy(self.f.config[key]) for key in
            ('source_sha', 'control_sha', 'native_source_tree', 'configuration', 'platform',
             'qualification_sha256', 'signing_team_id', 'distribution_root')}
        configuration.update(producer_kind='local-mac',
            run_id='local-90d4161d-8f44-4449-bdd6-2a440b537722', run_attempt=1,
            local_execution_sha256='a' * 64)
        return configuration, copy.deepcopy(configuration)

    def test_hosted_device_context_uses_exact_proof_without_native_credit(self):
        result = self.context()
        self.assertEqual(result[2], self.admitted)
        self.assertEqual(result[3], self.distribution)
        self.assertEqual(result[4], self.target)
        self.assertEqual(self.admitted['run_id'], 101)
        self.assertEqual(self.admitted['hosted_producer']['source_job_id'], 403)
        self.assertIs(self.admitted['physical_device_qualified'], False)
        self.assertIs(self.admitted['native_stageb_qualified'], False)
        self.assertIs(self.admitted['editor_ui_accepted'], False)
        self.assertNotIn('local_execution_sha256', self.admitted)

    def test_local_owner_still_uses_the_original_binding(self):
        config, admitted = self.local_pair()
        self.assertIsNone(M['bind_reviewed_configuration'](config, admitted))
        self.assertIsNone(self.bind(config, admitted))
        admitted['local_execution_sha256'] = 'b' * 64
        for call in (lambda: M['bind_reviewed_configuration'](config, admitted),
                     lambda: self.bind(config, admitted)):
            with self.assertRaisesRegex(RuntimeError, 'different committed SDK: local_execution_sha256'):
                call()

    def test_partial_hosted_markers_cannot_fall_back_to_local_identity(self):
        for owner in ('configuration', 'admitted'):
            for key, value in [('producer_kind', 'github-actions'), ('artifact_kind', 'private-release-asset'),
                               ('hosted_input_schema', HOSTED['INPUT_SCHEMA']), ('hosted_transport', {})]:
                config, admitted = self.local_pair()
                (config if owner == 'configuration' else admitted)[key] = value
                with self.subTest(owner=owner, marker=key), self.assertRaisesRegex(RuntimeError, 'explicit hosted SDK input route'):
                    self.bind(config, admitted)

    def test_hosted_receipt_cannot_borrow_local_or_actions_artifact_identity(self):
        for key in ('local_execution', 'local_execution_sha256', 'local_receipts', 'artifact_id',
                    'framework_artifact', 'evidence_artifact', 'runtime_qualification_producer'):
            changed = copy.deepcopy(self.admitted)
            changed[key] = 'synthetic-foreign-owner'
            with self.subTest(field=key), self.assertRaisesRegex(RuntimeError, 'cannot borrow local or Actions artifact identity'):
                self.bind(admitted=changed)

    def test_run_ids_cannot_coerce_strings_or_booleans(self):
        for key, value in [('run_id', '101'), ('run_attempt', '1'), ('run_attempt', True), ('run_id', 102)]:
            changed = copy.deepcopy(self.admitted)
            changed[key] = value
            with self.subTest(field=key, value=value), self.assertRaisesRegex(RuntimeError, 'different committed SDK: ' + key):
                self.bind(admitted=changed)

    def test_receipt_source_qualification_and_team_remain_exact(self):
        for key, value in [('source_sha', 'e' * 40), ('control_sha', 'e' * 40),
                           ('native_source_tree', 'e' * 40), ('qualification_sha256', 'e' * 64),
                           ('signing_team_id', 'AAAAAAAAAA'), ('distribution_root', 'build/other')]:
            changed = copy.deepcopy(self.admitted)
            changed[key] = value
            with self.subTest(field=key), self.assertRaisesRegex(RuntimeError, 'different committed SDK: ' + key):
                self.bind(admitted=changed)

    def test_release_simulator_cannot_use_the_device_binder(self):
        folder = self.f.root / 'simulator-control'
        folder.mkdir()
        simulator = FIXTURES['ReleaseFixture'](folder, 'release-simulator')
        HOSTED['validate_configuration'](simulator.config)
        with self.assertRaisesRegex(RuntimeError, 'explicit hosted Release device owner'):
            self.bind(configuration=simulator.config)

    def test_retained_job_and_private_mirror_proofs_cannot_be_rebound(self):
        for field in ('job', 'mirror'):
            changed = copy.deepcopy(self.admitted)
            if field == 'job':
                changed['hosted_producer']['source_job_id'] += 1
            else:
                changed['hosted_transport']['release_id'] += 1
            with self.subTest(field=field), self.assertRaisesRegex(RuntimeError, 'producer proof differs'):
                self.bind(admitted=changed)

    def test_prerequisite_proof_cannot_be_promoted_to_native_acceptance(self):
        for key in ('physical_device_qualified', 'native_stageb_qualified', 'editor_ui_accepted'):
            for value in (True, 0):
                changed = copy.deepcopy(self.admitted)
                changed[key] = value
                with self.subTest(field=key, value=value), self.assertRaisesRegex(RuntimeError, 'producer proof differs'):
                    self.bind(admitted=changed)

    def test_source_sidecar_is_revalidated_at_the_device_boundary(self):
        path = self.f.root / self.f.rows['source_after']['path']
        path.write_bytes(path.read_bytes() + b' ')
        with self.assertRaisesRegex(RuntimeError, 'Transported original SDK bytes differ: source_after'):
            self.context()
        self.assertFalse(self.evidence.exists())

    def test_hosted_observation_must_still_be_the_committed_git_object(self):
        path = self.f.root / self.f.config['producer_observation']['path']
        path.write_bytes(path.read_bytes() + b' ')
        config = copy.deepcopy(self.f.config)
        config['producer_observation'].update(bytes=path.stat().st_size, sha256=SDK['digest'](path))
        with self.assertRaisesRegex(RuntimeError, 'observation is not the exact reviewed Git object'):
            self.bind(configuration=config)

    def test_committed_admission_cannot_be_replaced_by_working_bytes(self):
        self.f.admission.write_bytes(self.f.admission.read_bytes() + b' ')
        changed = copy.deepcopy(self.admitted)
        changed['admission_sha256'] = SDK['digest'](self.f.admission)
        with self.assertRaisesRegex(RuntimeError, 'Device admission is not the committed source'):
            self.context(changed)
        self.assertFalse(self.evidence.exists())

    def test_original_distribution_inventory_gate_still_runs_after_binding(self):
        (self.distribution / 'unexpected.txt').write_bytes(b'Changed after original admission.\n')
        with self.assertRaisesRegex(RuntimeError, 'Original device distribution changed'):
            self.context()
        self.assertFalse(self.evidence.exists())


class DedicatedRunnerDeviceSignatureBindingControls(HostedDeviceSignatureBindingControls):
    """The existing device-binding refusals also govern the new runner route."""
    dedicated_runner = True


if __name__ == '__main__':
    unittest.main(verbosity=2)
