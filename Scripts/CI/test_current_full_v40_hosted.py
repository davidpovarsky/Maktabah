#!/usr/bin/env python3
"""Portable controls: real Git/files/process groups, synthetic GitHub metadata.

No Apple tool, SDK download, corpus, workflow dispatch or native acceptance is
executed. FakeAPI models only authenticated private transport for byte controls.
"""
import ast
import copy
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import current_full_v40_hosted as subject


def load(name, identity):
    spec = importlib.util.spec_from_file_location(identity, HERE / name)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


retainer = load('retain-current-full-v40-evidence.py', 'test_full_v40_retainer')
transport = load('retain-current-miniapps-evidence.py', 'test_full_v40_original_transport')
interruption = load('runtime27_interruption.py', 'test_full_v40_original_interruption')


class Fixture(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='v40-hosted-portable-')
        self.root = Path(self.temporary.name).resolve()
        self.addCleanup(self.temporary.cleanup)

    def put(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data if isinstance(data, bytes) else data.encode())
        return path

    def commit(self):
        def git(*args):
            return subprocess.check_output(['git', '-C', str(self.root), *args], stderr=subprocess.DEVNULL).decode().strip()
        if not (self.root / '.git').exists(): git('init', '-q')
        git('add', '.')
        git('-c', 'user.name=Portable fixture', '-c', 'user.email=fixture@local.invalid',
            'commit', '-qm', 'Synthetic metadata with actual committed source')
        return git('rev-parse', 'HEAD')

    def identity_fixture(self):
        names = (subject.SCRIPT, subject.RETAINER, subject.WORKFLOW, subject.TRANSPORT, subject.INTERRUPTION)
        for name in names: self.put(name, (ROOT / name).read_bytes())
        head = self.commit()
        environment = {
            'GITHUB_ACTIONS': 'true', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
            'GITHUB_REPOSITORY': subject.REPOSITORY, 'GITHUB_SHA': head, 'EXPECTED_CHECKOUT_SHA': head,
            'GITHUB_JOB': subject.JOB, 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
            'RUNNER_ENVIRONMENT': 'github-hosted', 'GITHUB_REF': 'refs/heads/synthetic-control',
            'GITHUB_WORKFLOW_REF': subject.REPOSITORY + '/' + subject.WORKFLOW + '@refs/heads/synthetic-control',
            'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '1', 'RUNNER_NAME': 'metadata-fixture',
            'ORIGINAL_EDITOR_HOSTED_ROUTES': subject.ROUTES, 'ORIGINAL_EDITOR_HOSTED_ADMISSION': subject.DEBUG,
            'V40_RESERVED_OTHER_BYTES': '17',
            'V40_BUILD_WORKSPACE_BYTES': '20000000000',
        }
        event = {'inputs': {'expected_sha': head, 'reserved_other_bytes': '17', 'build_workspace_bytes': '20000000000'}}
        run = {'id': 123, 'run_attempt': 1, 'head_sha': head, 'event': 'workflow_dispatch',
               'head_branch': 'synthetic-control', 'path': subject.WORKFLOW,
               'repository': {'full_name': subject.REPOSITORY}, 'head_repository': {'full_name': subject.REPOSITORY},
               'status': 'in_progress', 'conclusion': None}
        jobs = [{'id': 456, 'name': subject.JOB, 'run_id': 123, 'run_attempt': 1, 'head_sha': head,
                 'runner_id': 789, 'runner_name': 'metadata-fixture', 'labels': ['xcode-27'],
                 'status': 'in_progress', 'conclusion': None, 'started_at': '2026-11-30T00:00:00Z'}]
        return environment, event, run, jobs


class SourceAndIdentity(Fixture):
    def test_real_committed_source_and_actual_job_metadata_contract(self):
        e, event, run, jobs = self.identity_fixture()
        value = subject.identity(self.root, e, event, run, jobs)
        self.assertEqual(value['source_sha'], e['GITHUB_SHA'])
        self.assertEqual(value['reserved_other_bytes'], 17)
        self.assertEqual(value['build_workspace_bytes'], 20000000000)
        self.assertEqual(value['execution_inputs'][subject.TRANSPORT]['sha256'], subject.TRANSPORT_SHA256)

    def test_wrong_host_source_workflow_and_selector_refused(self):
        original = self.identity_fixture()
        for key, value in (
            ('RUNNER_ENVIRONMENT', 'self-hosted'), ('RUNNER_ARCH', 'X64'),
            ('GITHUB_SHA', '0' * 40), ('GITHUB_JOB', 'other'),
            ('GITHUB_EVENT_NAME', 'push'), ('GITHUB_REPOSITORY', 'someone/fork'),
            ('ORIGINAL_EDITOR_HOSTED_ROUTES', 'legacy.json'),
            ('ORIGINAL_EDITOR_HOSTED_ADMISSION', 'legacy.json'),
            ('V40_RESERVED_OTHER_BYTES', '0'),
            ('V40_BUILD_WORKSPACE_BYTES', '0'),
        ):
            with self.subTest(key=key):
                e, event, run, jobs = copy.deepcopy(original)
                e[key] = value
                with self.assertRaises(RuntimeError): subject.identity(self.root, e, event, run, jobs)

    def test_authenticated_job_is_not_replaced_by_environment(self):
        original = self.identity_fixture()
        for key, value in (('head_sha', 'f' * 40), ('labels', ['macos-26']), ('runner_name', 'other'),
                           ('run_attempt', 2), ('status', 'completed')):
            with self.subTest(key=key):
                e, event, run, jobs = copy.deepcopy(original)
                jobs[0][key] = value
                with self.assertRaises(RuntimeError): subject.identity(self.root, e, event, run, jobs)
        e, event, run, jobs = original
        with self.assertRaises(RuntimeError): subject.identity(self.root, e, event, run, jobs * 2)

    def test_dirty_committed_control_and_profile_are_refused(self):
        e, event, run, jobs = self.identity_fixture()
        (self.root / subject.RETAINER).write_text('# changed\n')
        with self.assertRaises(RuntimeError): subject.identity(self.root, e, event, run, jobs)
        self.put(subject.UI_INPUTS, '{"source":"original"}\n')
        self.commit()
        (self.root / subject.UI_INPUTS).write_text('{"source":"changed"}\n')
        with self.assertRaises(RuntimeError): subject.committed(self.root, subject.UI_INPUTS)

    def test_missing_genuine_admission_is_not_generated(self):
        self.put('README', 'Portable missing-admission control')
        self.commit()
        with self.assertRaises(RuntimeError): subject.committed(self.root, subject.DEBUG)
        self.assertFalse((self.root / subject.DEBUG).exists())

    def test_required_profile_list_is_literal_and_not_self_referential(self):
        tree = ast.parse((HERE / 'current_full_v40_hosted.py').read_bytes())
        node = next(n for n in tree.body if isinstance(n, ast.Assign)
                    and any(isinstance(t, ast.Name) and t.id == 'REQUIRED_PROFILE_INPUTS' for t in n.targets))
        values = ast.literal_eval(node.value)
        self.assertEqual(values, subject.REQUIRED_PROFILE_INPUTS)
        self.assertEqual(len(values), len(set(values)))
        self.assertNotIn(subject.UI_INPUTS, values)
        self.assertFalse(any('EXCEPTION_REGISTER' in value for value in values))
        self.assertIn(subject.OWNER_APPROVAL, values)

    def test_original_sources_and_deadlines_are_unchanged(self):
        base = 'efb765baf793dfc3f81b8fc14e19a3623c3c3838'
        for name in (subject.TRANSPORT, subject.INTERRUPTION, subject.OWNER_APPROVAL,
                     subject.UI_DRIVER, 'Scripts/CI/reader-full-v32-ui-observation.py',
                     'Scripts/CI/hq-stage2-focused-apple.py', 'Scripts/run-otzaria-native-bootstrap-acceptance.sh'):
            with self.subTest(path=name):
                original = subprocess.check_output(['git', '-C', str(ROOT), 'show', base + ':' + name])
                actual = subprocess.check_output(['git', '-C', str(ROOT), 'show', 'HEAD:' + name])
                self.assertEqual(actual, original)
        installer = subprocess.check_output(['git', '-C', str(ROOT), 'show', base + ':' + subject.INSTALLER]).decode()
        reviewed = 'ad3c776ee6e70a16a6e38eff91a6228008dff5db'
        repaired = subprocess.check_output(['git', '-C', str(ROOT), 'show', reviewed + ':' + subject.INSTALLER])
        helper = subprocess.check_output(['git', '-C', str(ROOT), 'show', reviewed + ':' + subject.INSTALLER_SOURCE])
        self.assertEqual(hashlib.sha256(repaired).hexdigest(), subject.INSTALLER_SHA256)
        self.assertEqual(hashlib.sha256(helper).hexdigest(), subject.INSTALLER_SOURCE_SHA256)
        actual = subprocess.check_output(['git', '-C', str(ROOT), 'show', 'HEAD:' + subject.INSTALLER])
        # This isolated donor starts at efb; the final integration already has
        # the separate reviewed repair. Neither state permits an arbitrary edit.
        self.assertIn(actual, (installer.encode(), repaired))
        if actual == repaired:
            integrated = subprocess.check_output(['git', '-C', str(ROOT), 'show', 'HEAD:' + subject.INSTALLER_SOURCE])
            self.assertEqual(integrated, helper)
        def original_functions(raw):
            tree = ast.parse(raw)
            return {node.name: ast.dump(node, include_attributes=False) for node in tree.body
                    if isinstance(node, ast.FunctionDef) and node.name in ('bounded', 'metadata_context', 'inspect_database')}
        self.assertEqual(original_functions(installer), original_functions(repaired))
        self.assertIn('14_500, env, report, out', installer)
        self.assertIn('WORK_BYTES = 24_000_000_000', installer)
        core = (HERE / 'reader-full-v32-ui-observation.py').read_text()
        self.assertIn('2100, environment', core)
        self.assertIn('timeout=900', core)
        self.assertIn('timeout=600', core)

    def test_exact_eight_original_core_blobs(self):
        manifest_path = ROOT / subject.CORE_MANIFEST
        self.assertEqual(hashlib.sha256(manifest_path.read_bytes()).hexdigest(), subject.CORE_MANIFEST_SHA256)
        manifest = json.loads(manifest_path.read_bytes())
        paths = sorted((ROOT / subject.CORE_DIR).glob('*.swift'))
        self.assertEqual({p.name for p in paths}, {Path(name).name for name in manifest['sources']})
        self.assertEqual(len(paths), 8)
        for path in paths:
            data = path.read_bytes(); row = manifest['sources']['Sources/TorahInspectorCore/' + path.name]
            self.assertEqual({'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(),
                              'gitBlob': hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()}, row)

    def test_workflow_is_manual_standard_private_and_keeps_owner_guard(self):
        text = (ROOT / subject.WORKFLOW).read_text()
        self.assertRegex(text, r'(?m)^  workflow_dispatch:$')
        self.assertNotRegex(text, r'(?m)^  (push|pull_request|schedule|workflow_run):')
        self.assertIn('runs-on: xcode-27', text)
        self.assertIn('timeout-minutes: 360', text)
        self.assertNotIn('actions/cache', text)
        self.assertNotIn('actions/upload-artifact', text)
        self.assertIn('secrets.MAKTABAH_OWNER_VERIFICATION_KEY || vars.MAKTABAH_OWNER_VERIFICATION_KEY', text)
        self.assertIn('cryptography==43.0.3', text)
        self.assertIn('if: ${{ always() }}', text)
        workspace = text.split('      build_workspace_bytes:\n', 1)[1].split('\npermissions:', 1)[0]
        self.assertIn('required: true', workspace)
        self.assertNotIn('default:', workspace)


class BudgetAndFilesystem(Fixture):
    def budget(self, elapsed):
        start = datetime(2026, 11, 30, tzinfo=timezone.utc).timestamp()
        return subject.Budget({'job_started_at': '2026-11-30T00:00:00Z'}, wall=start + elapsed, monotonic=1000)

    def test_setup_time_counts_and_installer_boundary_is_exact(self):
        on_time = self.budget(3300).decision('install', now=1000)
        self.assertTrue(on_time['admitted'])
        self.assertEqual(on_time['required_seconds'], 18300)
        self.assertFalse(self.budget(3301).decision('install', now=1000)['admitted'])
        self.assertFalse(on_time['combined_worst_case_completion_guaranteed'])

    def test_ui_refuses_late_phase_without_resetting_clock(self):
        budget = self.budget(1000)
        self.assertTrue(budget.decision('ui', now=1000)['admitted'])
        self.assertFalse(budget.decision('ui', now=10501)['admitted'])
        self.assertEqual(budget.decision('ui', now=10501)['required_seconds'], 11100)

    def test_invalid_authenticated_start_is_refused(self):
        with self.assertRaises(RuntimeError): self.budget(-1)
        with self.assertRaises(RuntimeError): self.budget(21600)

    def test_capacity_preserves_original_floors_and_adds_real_reservations(self):
        context = {'reserved_other_bytes': 1234}
        needed = 26000000000 + 1234 + subject.RETENTION_DISK_BYTES
        with mock.patch.object(subject.shutil, 'disk_usage', return_value=shutil._ntuple_diskusage(needed, 0, needed)):
            row = subject.phase_space(self.root, 'install', context)
        self.assertTrue(row['admitted']); self.assertEqual(row['required_bytes'], needed)
        with mock.patch.object(subject.shutil, 'disk_usage', return_value=shutil._ntuple_diskusage(needed, 1, needed - 1)):
            self.assertFalse(subject.phase_space(self.root, 'install', context)['admitted'])
        ui = subject.UI_WORK_BYTES + subject.RETENTION_DISK_BYTES + 1234
        with mock.patch.object(subject.shutil, 'disk_usage', return_value=shutil._ntuple_diskusage(ui, 1, ui - 1)):
            self.assertFalse(subject.phase_space(self.root, 'ui', context)['admitted'])

    def capacity_source(self):
        # These are explicitly synthetic metadata records, never SDK admission.
        routes = {}
        for i, name in enumerate(('debug-simulator', 'release-simulator', 'release-device'), 1):
            digest, size = str(i) * 64, i * 111
            source = {'id': i, 'name': name + '.zip', 'size': size, 'digest': 'sha256:' + digest, 'state': 'uploaded'}
            mirror = {**source, 'id': 100 + i}
            routes[name] = {'admission_path': 'Scripts/CI/synthetic-' + name + '.json', 'admission_sha256': str(i + 3) * 64,
                            'configuration_input': {'archive_bytes': size, 'archive_sha256': digest,
                                'hosted_transport': {'repository': subject.REPOSITORY,
                                    'assets': {'framework_archive': {'source': source, 'mirror': mirror}}}}}
        return {'original_sdk_routes': {'transport_kind': 'github-actions-private-release-assets',
            'manifest_path': subject.ROUTES, 'manifest_sha256': 'a' * 64, 'routes': routes}}

    def test_prebuild_capacity_binds_three_actual_archive_records_and_explicit_workspace(self):
        source = self.capacity_source()
        context = {'reserved_other_bytes': 17, 'build_workspace_bytes': 20000000000}
        needed = 666 + 20000000000 + subject.OS_MARGIN_BYTES + subject.RETENTION_DISK_BYTES + 17
        with mock.patch.object(subject.shutil, 'disk_usage', return_value=shutil._ntuple_diskusage(needed, 0, needed)):
            result = subject.phase_space(self.root, 'build', context, source)
        self.assertTrue(result['admitted']); self.assertEqual(result['required_bytes'], needed)
        self.assertFalse(result['workspace_is_measured_peak'])
        selected = result['selected_sdk_inputs']
        self.assertEqual(selected['route_manifest_sha256'], 'a' * 64)
        self.assertEqual(selected['archive_bytes'], 666)
        for name, row in source['original_sdk_routes']['routes'].items():
            self.assertEqual(selected['archives'][name]['admission_sha256'], row['admission_sha256'])
            self.assertEqual(selected['archives'][name]['source_asset'], row['configuration_input']['hosted_transport']['assets']['framework_archive']['source'])
            self.assertEqual(selected['archives'][name]['mirror_asset'], row['configuration_input']['hosted_transport']['assets']['framework_archive']['mirror'])
        with mock.patch.object(subject.shutil, 'disk_usage', return_value=shutil._ntuple_diskusage(needed, 1, needed - 1)):
            self.assertFalse(subject.phase_space(self.root, 'build', context, source)['admitted'])

    def test_prebuild_capacity_refuses_missing_foreign_or_mismatched_archive_inputs(self):
        original = self.capacity_source()
        for change in ('missing_variant', 'repository', 'source_size', 'mirror_size', 'mirror_digest'):
            value = copy.deepcopy(original)
            routes = value['original_sdk_routes']['routes']
            config = routes['release-device']['configuration_input']
            transport = config['hosted_transport']
            asset = transport['assets']['framework_archive']
            if change == 'missing_variant': routes.pop('release-device')
            elif change == 'repository': transport['repository'] = 'davidpovarsky/anytype-swift'
            elif change == 'source_size': asset['source']['size'] += 1
            elif change == 'mirror_size': asset['mirror']['size'] += 1
            else: asset['mirror']['digest'] = 'sha256:' + 'f' * 64
            with self.subTest(change=change), self.assertRaises(RuntimeError): subject.build_capacity_inputs(value)
        for amount in (None, 0, -1, True):
            with self.subTest(workspace=amount), self.assertRaises(RuntimeError):
                subject.phase_space(self.root, 'build', {'reserved_other_bytes': 0, 'build_workspace_bytes': amount}, original)

    def test_receipts_never_overwrite_or_follow_dangling_alias(self):
        path = self.root / 'RESULT.json'
        subject.write_new(path, {'status': 'ORIGINAL_FAILURE'})
        original = path.read_bytes()
        with self.assertRaises(FileExistsError): subject.write_new(path, {'status': 'PASS'})
        self.assertEqual(path.read_bytes(), original)
        alias = self.root / 'alias.json'; alias.symlink_to(self.root / 'absent.json')
        with self.assertRaises(RuntimeError): subject.write_new(alias, {'status': 'PASS'})
        self.assertFalse((self.root / 'absent.json').exists())

    def test_source_alias_and_hardlink_are_refused(self):
        path = self.put('source.py', 'original')
        alias = self.root / 'alias.py'; alias.symlink_to(path)
        with self.assertRaises(RuntimeError): subject.record(alias)
        os.link(path, self.root / 'hard.py')
        with self.assertRaises(RuntimeError): subject.record(path)

    def test_late_ui_refusal_preserves_completed_prior_receipts_and_starts_no_ui(self):
        # Deliberately synthetic phase outcomes exercise orchestration only.
        # No original native verifier is executed or credited by this fixture.
        context = {'source_sha': 'a' * 40, 'reserved_other_bytes': 0}
        gate = self.put(subject.OUT + '/owner-approval/owner-approval-gate.json', '{"synthetic":true}')
        boundary = self.put(subject.OUT + '/owner-approval/boundary-guard-report.json', '{"synthetic":true}')
        source = {'synthetic_control': True}
        prior = {'status': 'FROZEN_INPUTS_ADMITTED_NO_NATIVE_EXECUTION', 'context': context, 'source': source,
                 'original_owner_approval': {'gate': subject.record(gate), 'boundary_report': subject.record(boundary)}}
        self.put(subject.OUT + '/PREPARE.json', json.dumps(prior))
        calls, retained = [], {}
        def command(root, argv, log, receipt, deadline, original):
            phase = 'install' if subject.INSTALLER in argv else 'build'
            calls.append(phase)
            if phase == 'build':
                self.put('build/hq-stage2/result.json', json.dumps({'status': 'SIMULATOR_BUILD_FOR_REAL_UI_PASS',
                                                                 'checkout_sha': context['source_sha'], 'synthetic': True}))
            else:
                path = self.root / 'build/artifacts/native-v40-integrated-synthetic/RESULT.json'
                value = {'status': 'ORIGINAL_INTEGRATED_V40_NATIVE_PASS', 'checkout_sha': context['source_sha'],
                         'output': str(path.parent), 'owned_simulator_cleanup': 'SHUTDOWN_RETAINED_FOR_ADDITIONAL_ACCEPTANCE',
                         'native_exit': 0, 'evidence_admission_exit': 0,
                         'created_owned_simulator': '11111111-1111-4111-8111-111111111111', 'synthetic': True}
                self.put(path.relative_to(self.root).as_posix(), json.dumps(value))
                retained[path] = path.read_bytes()
            return {'status': 'ORIGINAL_COMMAND_RETURNED', 'returncode_before_cleanup': 0,
                    'owned_cleanup': {'status': 'OWNED_GROUPS_DRAINED'}}
        class Plan:
            deadline = time.monotonic() + 30000
            def decision(self, phase): return {'phase': phase, 'admitted': phase != 'ui'}
        with mock.patch.object(subject, 'frozen_inputs', return_value=source), \
             mock.patch.object(subject, 'supervised', side_effect=command), \
             mock.patch.object(subject, 'phase_space', return_value={'admitted': True}), \
             mock.patch.object(subject.runpy, 'run_path', return_value={'preserve_original_build_audits': lambda *a: None}):
            result = subject.run_phases(self.root, context, Plan(), interruption)
        self.assertEqual(calls, ['build', 'install'])
        self.assertEqual(result['status'], 'INFRASTRUCTURE_BUDGET_EXHAUSTED')
        self.assertEqual(result['refused_phase'], 'ui')
        self.assertFalse(result['full_v40_ui_acceptance'])
        for path, raw in retained.items(): self.assertEqual(path.read_bytes(), raw)


class ProcessOwnership(Fixture):
    def test_actual_portable_nested_child_drained_unrelated_group_untouched(self):
        unrelated = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)'], start_new_session=True)
        def clean_unrelated():
            if unrelated.poll() is None: unrelated.terminate()
            unrelated.wait(timeout=5)
        self.addCleanup(clean_unrelated)
        code = ('import subprocess,sys,time,signal\n'
                'child=subprocess.Popen([sys.executable,"-c","import time; time.sleep(60)"],start_new_session=True)\n'
                'def stop(sig,frame):\n'
                ' child.send_signal(signal.SIGINT)\n'
                ' child.wait(timeout=5)\n'
                ' raise SystemExit(0)\n'
                'signal.signal(signal.SIGINT,stop)\n'
                'time.sleep(60)\n')
        observed = subject.supervised(self.root, [sys.executable, '-c', code], self.root / 'owned.log',
                                      self.root / 'command.json', time.monotonic() + 1.1, interruption)
        self.assertEqual(observed['status'], 'INFRASTRUCTURE_BUDGET_EXHAUSTED')
        self.assertEqual(observed['owned_cleanup']['status'], 'OWNED_GROUPS_DRAINED')
        self.assertGreaterEqual(len(observed['owned_cleanup']['groups']), 2)
        self.assertNotIn(unrelated.pid, observed['owned_cleanup']['groups'])
        self.assertIsNone(unrelated.poll())

    def test_actual_nonzero_child_receipt_is_unchanged(self):
        code = 'from pathlib import Path; Path("original.json").write_text("ORIGINAL_NONZERO\\n"); raise SystemExit(7)'
        result = subject.supervised(self.root, [sys.executable, '-c', code], self.root / 'child.log',
                                    self.root / 'command.json', time.monotonic() + 10, interruption)
        self.assertEqual(result['status'], 'ORIGINAL_COMMAND_RETURNED')
        self.assertEqual(result['returncode_before_cleanup'], 7)
        self.assertEqual((self.root / 'original.json').read_bytes(), b'ORIGINAL_NONZERO\n')
        self.assertFalse(result['native_acceptance_inferred'])

    def test_reused_pid_or_foreign_group_member_never_admitted_for_signal(self):
        parent = os.getpid(); group = os.getpgrp() + 100000
        process = type('Process', (), {'pid': group, 'poll': lambda self: None})()
        rows = {group: {'pid': group, 'parent': parent, 'group': group, 'started': 'original birth'}}
        owned = subject.OwnedGroups(process, snapshot=lambda **kw: copy.deepcopy(rows))
        rows[group]['started'] = 'different birth'
        admitted, refused = owned.admitted_groups()
        self.assertFalse(admitted); self.assertIn(group, refused)
        rows[group]['started'] = 'original birth'
        rows[group + 1] = {'pid': group + 1, 'parent': 1, 'group': group, 'started': 'unrelated birth'}
        admitted, refused = owned.admitted_groups()
        self.assertFalse(admitted); self.assertIn(group, refused)

    def test_drain_margin_refuses_further_groups_without_signalling(self):
        group = os.getpgrp() + 100000
        process = type('Process', (), {'pid': group, 'poll': lambda self: None})()
        rows = {group: {'pid': group, 'parent': os.getpid(), 'group': group, 'started': 'parent birth'},
                group + 1: {'pid': group + 1, 'parent': group, 'group': group + 1, 'started': 'child birth'}}
        owned = subject.OwnedGroups(process, snapshot=lambda **kw: copy.deepcopy(rows))
        rows.pop(group)
        calls = []
        helper = type('Helper', (), {'stop_owned_process_group': lambda *a, **kw: calls.append(a)})()
        with mock.patch.object(subject.time, 'monotonic', return_value=239):
            result = owned.drain(helper, deadline=240)
        self.assertEqual(calls, [])
        self.assertEqual(result['status'], 'OWNED_DRAIN_UNVERIFIED')
        self.assertIn(group + 1, result['refused_groups'])

    def test_many_surviving_groups_cannot_extend_absolute_drain_budget(self):
        group = os.getpgrp() + 100000
        process = type('Process', (), {'pid': group, 'poll': lambda self: None})()
        rows = {group: {'pid': group, 'parent': os.getpid(), 'group': group, 'started': 'parent birth'}}
        rows.update({group + i: {'pid': group + i, 'parent': group, 'group': group + i,
                                'started': 'child-' + str(i)} for i in range(1, 101)})
        clock = [0.0]
        def snapshot(*args, **kwargs):
            clock[0] += 10
            return copy.deepcopy(rows)
        owned = subject.OwnedGroups(process, snapshot=snapshot)
        rows.pop(group)
        calls = []
        helper = type('Helper', (), {'stop_owned_process_group': lambda *a, **kw: calls.append(a) or {}})()
        with mock.patch.object(subject.time, 'monotonic', side_effect=lambda: clock[0]):
            result = owned.drain(helper)
        self.assertLessEqual(clock[0], 300, 'Per-group probes continued after the aggregate deadline')
        self.assertEqual(result['status'], 'OWNED_DRAIN_UNVERIFIED')

    def test_cleanup_exception_does_not_restart_drain_allowance(self):
        calls = []
        class BrokenTracker:
            def __init__(self, process): pass
            def refresh(self): pass
            def drain(self, *args, **kwargs):
                calls.append(kwargs)
                raise RuntimeError('Synthetic process-table observation failure')
        with mock.patch.object(subject, 'OwnedGroups', BrokenTracker), self.assertRaises(RuntimeError):
            subject.supervised(self.root, [sys.executable, '-c', 'pass'], self.root / 'broken.log',
                               self.root / 'broken.json', time.monotonic() + 10, interruption)
        self.assertEqual(len(calls), 1, 'An exception started a fresh cleanup allowance')


class ReviewedBoundaryRegressions(Fixture):
    def test_build_capacity_refusal_happens_before_original_command(self):
        context = {'source_sha': 'a' * 40, 'reserved_other_bytes': 0, 'build_workspace_bytes': 123456789}
        gate = self.put(subject.OUT + '/owner-approval/owner-approval-gate.json', '{"synthetic":true}')
        boundary = self.put(subject.OUT + '/owner-approval/boundary-guard-report.json', '{"synthetic":true}')
        source = {'synthetic_control': True}
        self.put(subject.OUT + '/PREPARE.json', json.dumps({
            'status': 'FROZEN_INPUTS_ADMITTED_NO_NATIVE_EXECUTION', 'context': context, 'source': source,
            'original_owner_approval': {'gate': subject.record(gate), 'boundary_report': subject.record(boundary)}}))
        class Plan:
            deadline = time.monotonic() + 30000
            def decision(self, phase): return {'phase': phase, 'admitted': True}
        with mock.patch.object(subject, 'frozen_inputs', return_value=source), \
             mock.patch.object(subject, 'phase_space', return_value={'admitted': False}), \
             mock.patch.object(subject, 'supervised', side_effect=AssertionError('Native command started before capacity admission')) as command:
            result = subject.run_phases(self.root, context, Plan(), interruption)
        self.assertEqual(command.call_count, 0)
        self.assertEqual(result['status'], 'INFRASTRUCTURE_CAPACITY_REFUSAL')
        self.assertEqual(result['refused_phase'], 'build')

    def test_wrapper_never_sets_broad_ui_acceptance_from_observation_status(self):
        tree = ast.parse((HERE / 'current_full_v40_hosted.py').read_bytes())
        wider = []
        for node in ast.walk(tree):
            if isinstance(node, ast.keyword) and node.arg == 'full_v40_ui_acceptance':
                if isinstance(node.value, ast.Constant) and node.value.value is True: wider.append(node.lineno)
            if isinstance(node, ast.Dict):
                for key, value in zip(node.keys, node.values):
                    if isinstance(key, ast.Constant) and key.value == 'full_v40_ui_acceptance' and \
                       isinstance(value, ast.Constant) and value.value is True: wider.append(node.lineno)
        self.assertEqual(wider, [], 'Original observations requiring metric review became broader acceptance')


class FakeAPI:
    def __init__(self, context, fail_index=False):
        self.context, self.release, self.assets, self.payloads = context, None, [], {}
        self.fail_index, self.calls = fail_index, []

    def request(self, endpoint, method='GET', payload=None):
        if '/commits/' in endpoint: return {'sha': self.context['source_sha']}
        if method == 'POST':
            self.release = {'id': 1234, 'published_at': None, **payload}
        if '/releases' in endpoint: return dict(self.release)
        raise AssertionError('Unexpected fixture API call: ' + endpoint)

    def paged(self, endpoint):
        if endpoint.endswith('/assets'): return copy.deepcopy(self.assets)
        return [dict(self.release)] if self.release else []

    def upload(self, release_id, path, name):
        self.calls.append(name)
        if self.fail_index and name.endswith('-INDEX.json'): raise RuntimeError('Synthetic terminal upload failure')
        data = path.read_bytes(); ident = 2000 + len(self.assets)
        row = {'id': ident, 'name': name, 'size': len(data), 'digest': 'sha256:' + hashlib.sha256(data).hexdigest(), 'state': 'uploaded'}
        self.assets.append(row); self.payloads[ident] = data
        return row

    def readback(self, asset):
        data = self.payloads[asset['id']]
        return {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}


class PrivateRetention(Fixture):
    def files(self):
        self.put('build/artifacts/native-v40-integrated-synthetic/RESULT.json', '{"status":"FAILED","synthetic":true}\n')
        self.put('build/artifacts/current-full-v40-hosted/RESULT.json', '{"status":"ORIGINAL_COMMAND_NONZERO","synthetic":true}\n')
        self.put('build/hq-stage2/original-editor/ownership/nm.log', 'private raw symbol witness\n')
        self.put('build/hq-stage2/original-editor-release-device/distribution-admission.json', '{"synthetic":true}\n')
        self.put('build/hq-stage2/transport-debug-simulator/raw/readback.json', '{"synthetic":true}\n')
        self.put('build/hq-stage2/result.json', '{"status":"FAILED","synthetic":true}\n')
        self.put('build/original-editor-hosted-metadata/debug-simulator/current-private-mirror.json', '{"synthetic":true,"release":123}\n')
        self.put('build/original-editor-hosted-metadata/debug-simulator/staging.json', '{"synthetic":true,"status":"STAGED"}\n')
        self.put('build/DerivedData/never-selected.bin', 'unselected compiler cache')
        self.put('build/original-editor-hosted-distributions/never-selected.bin', 'unselected SDK payload')

    def test_all_nested_hq_and_original_artifacts_are_retained(self):
        self.files()
        rows = retainer.inventory(self.root, transport)
        self.assertIn('build/hq-stage2/original-editor/ownership/nm.log', rows)
        self.assertIn('build/hq-stage2/original-editor-release-device/distribution-admission.json', rows)
        self.assertIn('build/hq-stage2/transport-debug-simulator/raw/readback.json', rows)
        self.assertIn('build/original-editor-hosted-metadata/debug-simulator/current-private-mirror.json', rows)
        self.assertIn('build/original-editor-hosted-metadata/debug-simulator/staging.json', rows)
        self.assertTrue(any(name.endswith('/RESULT.json') for name in rows))
        self.assertFalse(any('DerivedData' in name for name in rows))
        self.assertFalse(any('original-editor-hosted-distributions' in name for name in rows))

    def test_hosted_metadata_uses_the_same_exact_root_alias_mode_and_credential_guards(self):
        self.files()
        selected = self.root / 'build/original-editor-hosted-metadata'
        moved = self.root / 'build/metadata-outside-selection'
        selected.rename(moved); selected.symlink_to(moved)
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)
        selected.unlink(); moved.rename(selected)
        escape = selected / 'escape.json'
        escape.symlink_to('../hq-stage2/result.json')
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)
        escape.unlink()
        credential = self.put('build/original-editor-hosted-metadata/private.key', 'forbidden fixture')
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)
        credential.unlink()
        member = selected / 'debug-simulator/staging.json'
        member.chmod(0o4755)
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)
        member.chmod(0o644)

    def test_nested_alias_escape_and_credential_path_refused(self):
        self.files()
        alias = self.root / 'build/hq-stage2/original-editor/escape'
        alias.symlink_to(self.root / 'build/DerivedData/never-selected.bin')
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)
        alias.unlink()
        self.put('build/hq-stage2/transport-debug-simulator/private.key', 'forbidden fixture')
        with self.assertRaises(RuntimeError): retainer.inventory(self.root, transport)

    def retain_fixture(self, *, fail_index=False):
        self.files()
        context = {'source_sha': 'a' * 40, 'run_id': 11, 'run_attempt': 1, 'repository': subject.REPOSITORY}
        api = FakeAPI(context, fail_index)
        patches = (mock.patch.object(subject, 'observe', return_value=({'synthetic': True}, [])),
                   mock.patch.object(subject, 'identity', return_value=context))
        return context, api, patches

    def test_original_transfer_primitives_preserve_failed_receipts_and_private_closure(self):
        context, api, patches = self.retain_fixture()
        before = {p: p.read_bytes() for p in (self.root / 'build').rglob('*') if p.is_file()}
        with patches[0], patches[1]:
            receipt = retainer.retain(self.root, {}, context, {}, [], {}, transport, api)
        self.assertEqual(receipt['status'], 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED')
        self.assertFalse(receipt['native_acceptance_inferred'])
        self.assertTrue(api.release['draft']); self.assertIsNone(api.release['published_at'])
        self.assertTrue(api.calls[0].endswith('-SOURCE_INPUTS.json'))
        self.assertTrue(api.calls[-1].endswith('-INDEX.json'))
        self.assertTrue(any(name.endswith('-install.json') for name in api.calls))
        self.assertTrue(any('.tar.gz.part0001' in name for name in api.calls))
        self.assertFalse(list((self.root / 'build/private-full-v40-retention').rglob('*.tar.gz.part*')),
                         'Verified completed archive parts must not accumulate in the retention workspace')
        for path, raw in before.items(): self.assertEqual(path.read_bytes(), raw)
        index = json.loads(api.payloads[receipt['index']['asset']['id']])
        self.assertIn('build/hq-stage2/original-editor/ownership/nm.log', index['files'])
        self.assertIn('build/original-editor-hosted-metadata/debug-simulator/staging.json', index['files'])
        self.assertIn('build/original-editor-hosted-metadata/debug-simulator/current-private-mirror.json', index['files'])
        self.assertFalse(index['simulator_state_archived'])

    def test_incomplete_private_upload_never_claims_complete_or_retries(self):
        context, api, patches = self.retain_fixture(fail_index=True)
        original = (self.root / 'build/artifacts/native-v40-integrated-synthetic/RESULT.json').read_bytes()
        with patches[0], patches[1], self.assertRaises(RuntimeError):
            retainer.retain(self.root, {}, context, {}, [], {}, transport, api)
        base = self.root / 'build/private-full-v40-retention'
        self.assertFalse(list(base.rglob('RETENTION.json')))
        failures = list(base.rglob('RETENTION_FAILED.json')); self.assertEqual(len(failures), 1)
        self.assertEqual(json.loads(failures[0].read_bytes())['status'], 'PRIVATE_RETENTION_INCOMPLETE')
        self.assertEqual(sum(name.endswith('-INDEX.json') for name in api.calls), 1)
        self.assertEqual((self.root / 'build/artifacts/native-v40-integrated-synthetic/RESULT.json').read_bytes(), original)

    def test_unverified_owned_process_drain_blocks_inventory_publication(self):
        self.files()
        self.put(subject.OUT + '/build-command.json', '{"owned_cleanup":{"status":"OWNED_DRAIN_UNVERIFIED"}}')
        with self.assertRaises(RuntimeError): retainer.require_drained(self.root)


if __name__ == '__main__':
    unittest.main(verbosity=2)
