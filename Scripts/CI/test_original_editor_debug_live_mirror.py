"""Adversarial controls; all GitHub and Sentinel replies here are fixtures.

These tests grant no authenticated live relay, SDK binary or native app credit.
"""
import base64
import copy
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock
import zlib

import original_editor_debug_live_mirror as live
import original_editor_hosted_admission as hosted

CI = Path(__file__).resolve().parent
CONFIG = json.loads((CI / Path(live.INPUT_PATH).name).read_bytes())
BASE = datetime(2026, 12, 1, 20, 0, tzinfo=timezone.utc)


def fixture_binding():
    return {'head': 'a' * 40, 'controls': {name: {'bytes': 10, 'sha256': 'b' * 64} for name in live.CONTROL_PATHS},
            'sdk_source_sha': live.debug_job.SOURCE_SHA, 'sdk_run_id': live.debug_job.RUN_ID,
            'sdk_job_id': live.debug_job.JOB_ID, 'workflow_conclusion': 'failure', 'job_conclusion': 'success'}


def fixture_metadata():
    source = CONFIG['hosted_transport']
    release = {'id': source['release_id'], 'tag_name': source['tag_name'], 'target_commitish': source['target_commitish'],
               'draft': True, 'published_at': None}
    assets = [copy.deepcopy(row['mirror']) for row in source['assets'].values()]
    return release, [assets[:4], assets[4:]]


def fixture_envelope(request=None, raw=None):
    request = request or live.make_request(fixture_binding(), 'c' * 64, BASE)
    raw = raw or live.encoded(request)
    start = live.timestamp(request['created_at'])
    stamp = lambda seconds: (start + timedelta(seconds=seconds)).isoformat()
    release, pages = fixture_metadata()
    reads = [{**operation, 'started_at': stamp(4 + index * 2), 'finished_at': stamp(5 + index * 2),
              'returncode': 0, 'stdout': live.packed_body(live.encoded(body)),
              'stderr': {'bytes': 0, 'sha256': live.EMPTY_SHA256}}
             for index, (operation, body) in enumerate(zip(request['reads'], (release, pages)))]
    worker = {'schema': live.WORKER_SCHEMA, 'nonce': request['nonce'], 'request_sha256': live.sha(raw),
              'consumer': request['consumer'], 'started_at': stamp(3), 'finished_at': stamp(8), 'reads': reads}
    launch = {'ok': True, 'host': live.WINDOWS_HOST, 'tool': 'script_run', 'status': 'running', 'job_id': 'job_fixture38d'}
    job = {'id': launch['job_id'], 'host': live.WINDOWS_HOST, 'tool': 'script_run', 'source': 'script_run@' + live.WINDOWS_HOST,
           'type': 'job_result', 'status': 'succeeded', 'exit_code': 0, 'error': None, 'output_truncated': False,
           'created_at': (start + timedelta(seconds=1)).timestamp(), 'started_at': stamp(2), 'finished_at': stamp(9),
           'output': live.encoded(worker).decode()}
    notification = {'ok': True, 'job': job}
    custody = {name: {'bytes': len(live.encoded(value)), 'sha256': live.sha(live.encoded(value))}
               for name, value in [('LAUNCH_REPLY.json', launch), ('TERMINAL_NOTIFICATION.json', notification)]}
    envelope = {'schema': live.TERMINAL_SCHEMA, 'request_sha256': live.sha(raw), 'recorded_at': stamp(10),
                'launch_reply': launch, 'notification': notification, 'custody': custody}
    return request, raw, envelope


def change_worker(envelope, mutate):
    value = json.loads(envelope['notification']['job']['output'])
    mutate(value)
    envelope['notification']['job']['output'] = live.encoded(value).decode()


class TerminalControls(unittest.TestCase):
    def test_exact_fresh_fixture_preserves_private_metadata_and_failed_run(self):
        request, raw, envelope = fixture_envelope()
        release, pages, receipt = live.validate_terminal(request, raw, envelope, BASE + timedelta(seconds=11))
        self.assertEqual((release, pages), fixture_metadata())
        self.assertEqual(receipt['consumer']['workflow_conclusion'], 'failure')
        self.assertEqual(receipt['status'], 'FRESH_AUTHENTICATED_RESPONSES_ONLY')
        for field in ('sdk_admitted', 'app_native_acceptance_granted', 'release_acceptance_granted'):
            self.assertIs(receipt[field], False)
        self.assertTrue(hosted.validate_mirror_metadata(CONFIG, release, [asset for page in pages for asset in page])['draft'])

    def test_all_unknown_or_non_successful_sentinel_outcomes_refuse(self):
        cases = [
            ('running', None), ('timeout', -1), ('cancelled', -1), ('failed', 1),
            ('failed', 0), ('succeeded', 1), ('succeeded', False), ('unknown', 0), ('', 0),
        ]
        for status, code in cases:
            with self.subTest(status=status, code=code):
                request, raw, envelope = fixture_envelope()
                envelope['notification']['job'].update(status=status, exit_code=code)
                with self.assertRaises(RuntimeError):
                    live.validate_terminal(request, raw, envelope, BASE + timedelta(seconds=11))

    def test_terminal_identity_custody_and_freshness_inverses(self):
        changes = {
            'launch_not_ok': lambda e: e['launch_reply'].update(ok=False),
            'launch_wrong_host': lambda e: e['launch_reply'].update(host='host_other'),
            'launch_wrong_tool': lambda e: e['launch_reply'].update(tool='exec'),
            'launch_not_running': lambda e: e['launch_reply'].update(status='succeeded'),
            'launch_invalid_id': lambda e: e['launch_reply'].update(job_id='not-a-job'),
            'notification_not_ok': lambda e: e['notification'].update(ok=False),
            'outer_truncated': lambda e: e['notification'].update(_truncation={'response_truncated': True}),
            'outer_null_truncation': lambda e: e['notification'].update(_truncation=None),
            'outer_missing_truncation_flag': lambda e: e['notification'].update(_truncation={}),
            'launch_truncated': lambda e: e['launch_reply'].update(_truncation={'response_truncated': True}),
            'job_wrong_id': lambda e: e['notification']['job'].update(id='job_other'),
            'job_wrong_host': lambda e: e['notification']['job'].update(host='host_other'),
            'job_wrong_tool': lambda e: e['notification']['job'].update(tool='exec'),
            'job_wrong_type': lambda e: e['notification']['job'].update(type='announcement'),
            'job_wrong_source': lambda e: e['notification']['job'].update(source='script_run@host_other'),
            'job_error': lambda e: e['notification']['job'].update(error='actual error'),
            'truncated': lambda e: e['notification']['job'].update(output_truncated=True),
            'null_truncation': lambda e: e['notification']['job'].update(output_truncated=None),
            'missing_truncation': lambda e: e['notification']['job'].pop('output_truncated'),
            'missing_created': lambda e: e['notification']['job'].pop('created_at'),
            'bool_created': lambda e: e['notification']['job'].update(created_at=True),
            'old_created': lambda e: e['notification']['job'].update(created_at=(BASE - timedelta(seconds=1)).timestamp()),
            'missing_started': lambda e: e['notification']['job'].pop('started_at'),
            'naive_started': lambda e: e['notification']['job'].update(started_at='2026-12-01T20:00:02'),
            'future_finished': lambda e: e['notification']['job'].update(finished_at=(BASE + timedelta(seconds=12)).isoformat()),
            'reversed_job': lambda e: e['notification']['job'].update(finished_at=(BASE + timedelta(seconds=1)).isoformat()),
            'missing_output': lambda e: e['notification']['job'].pop('output'),
            'oversized_output': lambda e: e['notification']['job'].update(output=' ' * (live.OUTPUT_LIMIT + 1)),
            'wrong_request_hash': lambda e: e.update(request_sha256='0' * 64),
            'future_recorded': lambda e: e.update(recorded_at=(BASE + timedelta(seconds=12)).isoformat()),
            'missing_custody': lambda e: e.update(custody={}),
            'empty_custody_digest': lambda e: e['custody']['LAUNCH_REPLY.json'].update(sha256=''),
        }
        for name, mutate in changes.items():
            with self.subTest(name=name):
                request, raw, envelope = fixture_envelope()
                mutate(envelope)
                with self.assertRaises((RuntimeError, ValueError)):
                    live.validate_terminal(request, raw, envelope, BASE + timedelta(seconds=11))

    def test_worker_nonce_source_endpoint_pagination_and_bytes_inverses(self):
        changes = {
            'nonce': lambda w: w.update(nonce='d' * 64),
            'request': lambda w: w.update(request_sha256='e' * 64),
            'commit': lambda w: w['consumer'].update(head='f' * 40),
            'helper': lambda w: w['consumer']['controls'][live.MODULE_PATH].update(sha256='0' * 64),
            'admission': lambda w: w['consumer']['controls'][live.INPUT_PATH].update(sha256='0' * 64),
            'run_status': lambda w: w['consumer'].update(workflow_conclusion='success'),
            'source': lambda w: w['consumer'].update(sdk_source_sha='0' * 40),
            'old_worker': lambda w: w.update(started_at=(BASE + timedelta(seconds=1)).isoformat()),
            'late_worker': lambda w: w.update(finished_at=(BASE + timedelta(seconds=10)).isoformat()),
            'one_get': lambda w: w['reads'].pop(),
            'three_gets': lambda w: w['reads'].append(copy.deepcopy(w['reads'][0])),
            'post': lambda w: w['reads'][0].update(method='POST'),
            'wrong_release': lambda w: w['reads'][0]['argv'].__setitem__(2, live.ENDPOINT + '0'),
            'without_pagination': lambda w: w['reads'][1]['argv'].remove('--paginate'),
            'without_slurp': lambda w: w['reads'][1]['argv'].remove('--slurp'),
            'different_timeout': lambda w: w['reads'][0].update(timeout_seconds=600),
            'failed_get': lambda w: w['reads'][0].update(returncode=1),
            'bool_get_code': lambda w: w['reads'][0].update(returncode=False),
            'stderr': lambda w: w['reads'][0]['stderr'].update(bytes=1),
            'reordered_reads': lambda w: w['reads'].reverse(),
            'response_digest': lambda w: w['reads'][0]['stdout'].update(sha256='0' * 64),
            'response_size': lambda w: w['reads'][0]['stdout'].update(bytes=1),
            'response_garbage': lambda w: w['reads'][0]['stdout'].update(zlib_base64='not-base64!'),
            'unpaged_array': lambda w: w['reads'][1].update(stdout=live.packed_body(live.encoded(fixture_metadata()[1][0]))),
        }
        for name, mutate in changes.items():
            with self.subTest(name=name):
                request, raw, envelope = fixture_envelope()
                change_worker(envelope, mutate)
                with self.assertRaises((RuntimeError, ValueError)):
                    live.validate_terminal(request, raw, envelope, BASE + timedelta(seconds=11))

    def test_stale_and_future_requests_refuse_even_successful_terminal(self):
        request, raw, envelope = fixture_envelope()
        for seconds in (-1, live.REQUEST_SECONDS, live.REQUEST_SECONDS + 1):
            with self.subTest(seconds=seconds), self.assertRaises(RuntimeError):
                live.validate_terminal(request, raw, envelope, BASE + timedelta(seconds=seconds))

    def test_changed_request_operation_or_binding_refuses(self):
        changes = [lambda r: r.update(timeout_seconds=601), lambda r: r.update(host_id='host_other'),
                   lambda r: r.update(link_id='link_other'), lambda r: r.update(transport='snapshot'),
                   lambda r: r['reads'][0].update(method='POST'), lambda r: r['consumer'].update(sdk_job_id=1),
                   lambda r: r['consumer']['controls'].pop(live.MODULE_PATH),
                   lambda r: r.update(app_native_acceptance_granted=True), lambda r: r.update(nonce='../escape')]
        for index, mutate in enumerate(changes):
            with self.subTest(index=index):
                request, _, _ = fixture_envelope()
                mutate(request)
                with self.assertRaises(RuntimeError):
                    live.validate_request(request, BASE + timedelta(seconds=11))

    def test_compression_limit_trailing_data_and_duplicate_json_refuse(self):
        for raw in [zlib.compress(b'x' * (live.BODY_LIMIT + 1)), zlib.compress(b'{}') + b'junk', zlib.compress(b'{}')[:-1]]:
            with self.subTest(size=len(raw)), self.assertRaises(RuntimeError):
                live.unpack_body({'bytes': 2, 'sha256': live.sha(b'{}'), 'zlib_base64': base64.b64encode(raw).decode()})
        for raw in (b'{"a":1,"a":2}', b'{"a":NaN}', b'{"a":Infinity}'):
            with self.subTest(raw=raw), self.assertRaises(RuntimeError):
                live.document(raw)


class ScopeAndDefaultControls(unittest.TestCase):
    def test_explicit_selection_routes_to_separate_debug_transport(self):
        release, pages = fixture_metadata()
        with mock.patch.dict(os.environ, {live.SELECTOR_ENV: live.SELECTOR}), \
             mock.patch.object(live, 'fresh_mirror', return_value=(release, pages)) as bridge, \
             mock.patch.object(hosted.subprocess, 'check_output', side_effect=AssertionError('Default gh called for explicit relay')):
            hosted.current_mirror(Path('/fixture'), CONFIG, Path('/fixture/build/evidence'), {'write': lambda *args: None})
        bridge.assert_called_once()

    def test_default_remains_exact_two_original_gh_calls_and_common_validator(self):
        release, pages = fixture_metadata()
        writes = []
        environment = {key: value for key, value in os.environ.items() if key != live.SELECTOR_ENV}
        with mock.patch.dict(os.environ, environment, clear=True), \
             mock.patch.object(hosted.subprocess, 'check_output', side_effect=[live.encoded(release), live.encoded(pages)]) as gh, \
             mock.patch.object(live, 'fresh_mirror', side_effect=AssertionError('Default path used relay')):
            receipt = hosted.current_mirror(Path('/fixture'), CONFIG, Path('/fixture/build/evidence'), {'write': lambda *args: writes.append(args)})
        self.assertEqual(gh.call_args_list, [mock.call(['gh', 'api', *args], cwd=Path('/fixture'), timeout=90) for args in live.READS])
        self.assertEqual(receipt['release_id'], 465371587)
        self.assertEqual(len(writes), 1)
        self.assertEqual(writes[0][0], Path('/fixture/build/evidence/current-private-mirror.json'))

    def test_common_metadata_validator_still_rejects_public_or_changed_assets(self):
        for change in ('public', 'target', 'asset', 'duplicate'):
            with self.subTest(change=change):
                release, pages = fixture_metadata()
                if change == 'public': release['draft'] = False
                elif change == 'target': release['target_commitish'] = '0' * 40
                elif change == 'asset': pages[0][0]['digest'] = 'sha256:' + '0' * 64
                else: pages[1].append(copy.deepcopy(pages[0][0]))
                with mock.patch.dict(os.environ, {live.SELECTOR_ENV: live.SELECTOR}), \
                     mock.patch.object(live, 'fresh_mirror', return_value=(release, pages)), self.assertRaises(RuntimeError):
                    hosted.current_mirror(Path('/fixture'), CONFIG, Path('/fixture/build/evidence'), {'write': lambda *args: None})

    def test_unselected_transport_does_not_change_existing_variant_routing(self):
        environment = {key: value for key, value in os.environ.items() if key != live.SELECTOR_ENV}
        for variant in ('debug-simulator', 'release-simulator', 'release-device'):
            with self.subTest(variant=variant):
                config = copy.deepcopy(CONFIG)
                config.pop(live.debug_job.FIELD)
                config['variant'] = variant
                release, pages = fixture_metadata()
                with mock.patch.dict(os.environ, environment, clear=True), \
                     mock.patch.object(hosted.subprocess, 'check_output', side_effect=[live.encoded(release), live.encoded(pages)]) as gh, \
                     mock.patch.object(live, 'fresh_mirror', side_effect=AssertionError('Changed original variant path')):
                    hosted.current_mirror(Path('/fixture'), config, Path('/fixture/build/evidence'), {'write': lambda *args: None})
                self.assertEqual(gh.call_count, 2)

    def test_unknown_empty_selector_never_falls_back_to_gh(self):
        for value in ('', 'snapshot', 'SENTINEL-FRESH-GET-V1'):
            with self.subTest(value=value), mock.patch.dict(os.environ, {live.SELECTOR_ENV: value}), \
                 mock.patch.object(hosted.subprocess, 'check_output', side_effect=AssertionError('Unsafe fallback')), \
                 self.assertRaises(RuntimeError):
                hosted.current_mirror(Path('/fixture'), CONFIG, Path('/fixture/build/evidence'), {'write': lambda *args: None})

    def test_unmarked_full_three_release_device_and_archive_scopes_refuse(self):
        mutations = [lambda c: c.pop(live.debug_job.FIELD), lambda c: c.update(schema=4),
                     lambda c: c.update(variant='release-simulator'), lambda c: c.update(configuration='Release'),
                     lambda c: c.update(platform='iphoneos'), lambda c: c.update(archive_accepted=False),
                     lambda c: c.update(signing_team_id='NA6HPWARQ2'),
                     lambda c: c['hosted_transport'].update(release_id=1)]
        for index, mutate in enumerate(mutations):
            with self.subTest(index=index):
                config = copy.deepcopy(CONFIG)
                mutate(config)
                with self.assertRaises(RuntimeError):
                    live.validate_scope(config)


class FilesystemAndWorkerControls(unittest.TestCase):
    def fixture_repository(self, root):
        for relative in live.CONTROL_PATHS:
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(CI / Path(relative).name, path)
        (root / '.gitignore').write_text('build/\n')
        subprocess.run(['git', 'init', '-q', str(root)], check=True, capture_output=True)
        subprocess.run(['git', '-C', str(root), 'add', '.'], check=True, capture_output=True)
        subprocess.run(['git', '-C', str(root), '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid',
                        '-c', 'commit.gpgSign=false', 'commit', '-qm', 'Fixture committed controls'], check=True, capture_output=True)

    def test_real_committed_byte_binding_rejects_dirty_controls_and_changed_config(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.fixture_repository(root)
            binding = live.consumer_binding(root, CONFIG, clean=True)
            self.assertEqual(set(binding['controls']), set(live.CONTROL_PATHS))
            for relative in (live.INPUT_PATH, live.MODULE_PATH, 'Scripts/CI/original_editor_hosted_admission.py'):
                with self.subTest(path=relative):
                    path = root / relative
                    original = path.read_bytes()
                    path.write_bytes(original + b'\n')
                    with self.assertRaises(RuntimeError): live.consumer_binding(root, CONFIG)
                    path.write_bytes(original)
            changed = copy.deepcopy(CONFIG)
            changed['hosted_transport']['tag_name'] += '-changed'
            with self.assertRaises(RuntimeError): live.consumer_binding(root, changed)

    def test_worker_executes_only_two_fixed_gets_and_preserves_raw_fixture_bytes(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.fixture_repository(root)
            binding = live.consumer_binding(root, CONFIG, clean=True)
            request = live.make_request(binding, 'd' * 64, live.now())
            request_raw = live.encoded(request)
            bodies = [live.encoded(value) for value in fixture_metadata()]
            calls, real_run = [], subprocess.run
            def fake_run(argv, **kwargs):
                if argv[0] != 'gh': return real_run(argv, **kwargs)
                calls.append((argv, kwargs))
                return subprocess.CompletedProcess(argv, 0, bodies[len(calls) - 1], b'')
            with mock.patch.object(live.platform, 'system', return_value='Windows'), mock.patch.object(live.subprocess, 'run', side_effect=fake_run):
                output = live.worker(root, request_raw)
                with self.assertRaises(FileExistsError): live.worker(root, request_raw)
            self.assertEqual([call[0] for call in calls], [['gh', 'api', *args] for args in live.READS])
            self.assertTrue(all(call[1]['timeout'] == 90 and call[1]['capture_output'] is True for call in calls))
            self.assertEqual([live.unpack_body(row['stdout']) for row in json.loads(output)['reads']], bodies)
            directory = root / 'build/debug-live-mirror-worker' / request['nonce']
            self.assertEqual((directory / 'WORKER_RESULT.json').read_bytes(), output)
            self.assertEqual((directory / '0-stdout.bin').read_bytes(), bodies[0])
            self.assertEqual((directory / '1-stdout.bin').read_bytes(), bodies[1])
            self.assertFalse(live.git(root, 'status', '--porcelain=v1').strip())

    def test_worker_rejects_non_windows_and_changed_source_before_any_get(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.fixture_repository(root)
            request = live.make_request(live.consumer_binding(root, CONFIG, clean=True), 'd' * 64, live.now())
            with mock.patch.object(live.platform, 'system', return_value='Linux'), self.assertRaises(RuntimeError):
                live.worker(root, live.encoded(request))
            (root / live.INPUT_PATH).write_bytes((root / live.INPUT_PATH).read_bytes() + b'\n')
            with mock.patch.object(live.platform, 'system', return_value='Windows'), self.assertRaises(RuntimeError):
                live.worker(root, live.encoded(request))

    def test_failed_or_timed_out_worker_retains_failure_and_never_emits_success(self):
        for failure in ('exit', 'timeout'):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                self.fixture_repository(root)
                request = live.make_request(live.consumer_binding(root, CONFIG, clean=True), 'd' * 64, live.now())
                real_run = subprocess.run
                def fake_run(argv, **kwargs):
                    if argv[0] != 'gh': return real_run(argv, **kwargs)
                    if failure == 'timeout': raise subprocess.TimeoutExpired(argv, 90)
                    return subprocess.CompletedProcess(argv, 1, b'', b'fixture authentication error')
                with mock.patch.object(live.platform, 'system', return_value='Windows'), \
                     mock.patch.object(live.subprocess, 'run', side_effect=fake_run), self.assertRaises(RuntimeError):
                    live.worker(root, live.encoded(request))
                directory = root / 'build/debug-live-mirror-worker' / request['nonce']
                self.assertTrue((directory / 'REQUEST.json').is_file())
                self.assertFalse((directory / 'WORKER_RESULT.json').exists())
                self.assertTrue((directory / ('READ_FAILURE.json' if failure == 'timeout' else '0-stderr.bin')).is_file())
    def test_atomic_record_refuses_overwrite_and_path_escape(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / 'record.json'
            live.save_new(path, b'first')
            with self.assertRaises(RuntimeError): live.save_new(path, b'second')
            self.assertEqual(path.read_bytes(), b'first')
            for relative in ('../outside', 'Source/file', 'build/../Source/file'):
                with self.subTest(path=relative), self.assertRaises(RuntimeError): live.owned(root, relative)
            (root / 'build').mkdir()
            try:
                (root / 'build/linked').symlink_to(root, target_is_directory=True)
            except OSError:
                self.skipTest('Local fixture host cannot create symlinks')
            with self.assertRaises(RuntimeError): live.owned(root, 'build/linked/file')


class ConsumerCustodyControls(unittest.TestCase):
    def prepare_request(self, root):
        request, raw, envelope = fixture_envelope()
        directory = root / 'build/evidence/live-mirror' / request['nonce']
        directory.mkdir(parents=True)
        (root / live.INPUT_PATH).parent.mkdir(parents=True, exist_ok=True)
        (root / live.INPUT_PATH).write_bytes(live.encoded(CONFIG))
        live.save_new(directory / 'REQUEST.json', raw)
        self.write_custody(directory, envelope)
        return directory, request, raw, envelope

    def write_custody(self, directory, envelope):
        live.save_new(directory / 'LAUNCH_REPLY.json', live.encoded(envelope['launch_reply']))
        live.save_new(directory / 'TERMINAL_NOTIFICATION.json', live.encoded(envelope['notification']))

    def test_record_retains_actual_fields_and_refuses_second_terminal(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            directory, request, raw, envelope = self.prepare_request(root)
            with mock.patch.object(live, 'consumer_binding', return_value=fixture_binding()), \
                 mock.patch.object(live, 'now', return_value=BASE + timedelta(seconds=11)):
                receipt = live.record_terminal(root, directory / 'REQUEST.json')
                with self.assertRaises(RuntimeError): live.record_terminal(root, directory / 'REQUEST.json')
            self.assertEqual(receipt['sentinel_job_id'], 'job_fixture38d')
            retained = json.loads((directory / 'TERMINAL.json').read_bytes())
            self.assertEqual(retained['notification'], envelope['notification'])
            self.assertFalse((directory / 'CONSUMED.json').exists())

    def test_genuine_timeout_shape_records_unknown_and_cannot_be_repaired_in_place(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            directory, request, raw, envelope = self.prepare_request(root)
            envelope['notification']['job'].update(status='timeout', exit_code=-1, output_truncated=False)
            (directory / 'TERMINAL_NOTIFICATION.json').write_bytes(live.encoded(envelope['notification']))
            with mock.patch.object(live, 'consumer_binding', return_value=fixture_binding()), \
                 mock.patch.object(live, 'now', return_value=BASE + timedelta(seconds=11)):
                with self.assertRaises(RuntimeError): live.record_terminal(root, directory / 'REQUEST.json')
                self.assertTrue((directory / 'UNKNOWN.json').is_file())
                self.assertFalse((directory / 'TERMINAL.json').exists())
                with self.assertRaises(RuntimeError): live.load_request(root, directory / 'REQUEST.json')

    def test_finite_consumer_wait_does_not_consume_old_snapshot(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            with mock.patch.dict(os.environ, {live.SELECTOR_ENV: live.SELECTOR}), \
                 mock.patch.object(live, 'consumer_binding', return_value=fixture_binding()), \
                 mock.patch.object(live, 'now', return_value=BASE), \
                 mock.patch.object(live.time, 'monotonic', side_effect=[0, live.REQUEST_SECONDS + 1]), \
                 self.assertRaises(RuntimeError):
                live.fresh_mirror(root, CONFIG, root / 'build/evidence')
            requests = list((root / 'build/evidence/live-mirror').iterdir())
            self.assertEqual(len(requests), 1)
            self.assertTrue((requests[0] / 'UNKNOWN.json').is_file())
            self.assertFalse((requests[0] / 'CONSUMED.json').exists())

    def test_actual_nonce_fixture_flow_consumes_atomically_and_never_reuses_response(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / live.INPUT_PATH).parent.mkdir(parents=True)
            (root / live.INPUT_PATH).write_bytes(live.encoded(CONFIG))
            clock = [BASE]
            def controller(_):
                directory = next((root / 'build/evidence/live-mirror').iterdir())
                raw = (directory / 'REQUEST.json').read_bytes()
                request = live.document(raw)
                _, _, envelope = fixture_envelope(request, raw)
                self.write_custody(directory, envelope)
                clock[0] = BASE + timedelta(seconds=11)
                live.record_terminal(root, directory / 'REQUEST.json')
            with mock.patch.dict(os.environ, {live.SELECTOR_ENV: live.SELECTOR}), \
                 mock.patch.object(live, 'consumer_binding', return_value=fixture_binding()), \
                 mock.patch.object(live, 'now', side_effect=lambda: clock[0]), \
                 mock.patch.object(live.time, 'sleep', side_effect=controller):
                self.assertEqual(live.fresh_mirror(root, CONFIG, root / 'build/evidence'), fixture_metadata())
                directory = next((root / 'build/evidence/live-mirror').iterdir())
                self.assertTrue((directory / 'CONSUMED.json').is_file())
                with self.assertRaises(RuntimeError): live.load_request(root, directory / 'REQUEST.json')

    def test_changed_raw_tool_custody_after_record_is_unknown_without_consumption(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / live.INPUT_PATH).parent.mkdir(parents=True)
            (root / live.INPUT_PATH).write_bytes(live.encoded(CONFIG))
            clock = [BASE]
            def controller(_):
                directory = next((root / 'build/evidence/live-mirror').iterdir())
                raw = (directory / 'REQUEST.json').read_bytes()
                request = live.document(raw)
                _, _, envelope = fixture_envelope(request, raw)
                self.write_custody(directory, envelope)
                clock[0] = BASE + timedelta(seconds=11)
                live.record_terminal(root, directory / 'REQUEST.json')
                (directory / 'LAUNCH_REPLY.json').write_bytes(b'{"ok":false}')
            with mock.patch.dict(os.environ, {live.SELECTOR_ENV: live.SELECTOR}), \
                 mock.patch.object(live, 'consumer_binding', return_value=fixture_binding()), \
                 mock.patch.object(live, 'now', side_effect=lambda: clock[0]), \
                 mock.patch.object(live.time, 'sleep', side_effect=controller), self.assertRaises(RuntimeError):
                live.fresh_mirror(root, CONFIG, root / 'build/evidence')
            directory = next((root / 'build/evidence/live-mirror').iterdir())
            self.assertTrue((directory / 'UNKNOWN.json').is_file())
            self.assertFalse((directory / 'CONSUMED.json').exists())


if __name__ == '__main__':
    unittest.main()
