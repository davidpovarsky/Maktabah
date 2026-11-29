#!/usr/bin/env python3
"""Mechanical filesystem/Git/transport controls; no live service or native credit."""
import contextlib
import copy
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('private_miniapps_retainer', HERE / 'retain-current-miniapps-evidence.py')
MOD = importlib.util.module_from_spec(spec)
spec.loader.exec_module(MOD)


class FakeAPI:
    """Explicit authenticated-service double, never a producer observation."""
    def __init__(self, context):
        self.context = context
        self.release = None
        self.payloads, self.upload_names, self.rows = {}, [], []
        self.bad_upload = self.bad_readback = self.publish_during_readback = False

    def request(self, endpoint, method='GET', payload=None):
        if '/commits/' in endpoint:
            return {'sha': self.context['source_sha']}
        if '/actions/runs/' in endpoint:
            return {'id': self.context['run_id'], 'run_attempt': self.context['run_attempt'],
                    'head_sha': self.context['source_sha'], 'event': self.context.get('event', 'workflow_dispatch'),
                    'head_branch': self.context.get('head_branch', 'control'),
                    'path': self.context['workflow_path'],
                    'repository': {'full_name': MOD.REPOSITORY}, 'head_repository': {'full_name': MOD.REPOSITORY}}
        if method == 'POST':
            self.release = {**payload, 'id': 17, 'published_at': None}
            return copy.deepcopy(self.release)
        return copy.deepcopy(self.release)

    def paged(self, endpoint):
        return copy.deepcopy(self.rows if endpoint.endswith('/assets') else [self.release] if self.release else [])

    def upload(self, release_id, path, name):
        assert release_id == 17
        data = path.read_bytes()
        row = {'id': 101 + len(self.rows), 'name': name, 'state': 'uploaded', 'size': len(data),
               'digest': 'sha256:' + hashlib.sha256(data).hexdigest()}
        self.rows.append(row)
        self.payloads[row['id']] = data
        self.upload_names.append(name)
        return {**row, 'digest': 'sha256:' + '0' * 64} if self.bad_upload else copy.deepcopy(row)

    def readback(self, asset):
        data = self.payloads[asset['id']]
        if self.publish_during_readback:
            self.release['draft'] = False
            self.release['published_at'] = '2026-11-29T00:00:00Z'
        return {'bytes': len(data), 'sha256': '0' * 64 if self.bad_readback else hashlib.sha256(data).hexdigest()}


class RetentionTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-private-retention-control-')
        self.root = Path(self.temporary.name).resolve()  # Actual Darwin /var alias is not a canonical workspace.
        self.artifacts = self.root / 'build/artifacts'
        self.artifacts.mkdir(parents=True)
        self.raw = os.urandom(6000)
        (self.artifacts / 'actual-output.bin').write_bytes(self.raw)
        self.result = b'{"status":"FAILED","producer_native_acceptance_status":"INFRA_ERROR"}\n'
        (self.artifacts / 'result.json').write_bytes(self.result)
        self.hq = self.root / 'build/hq-stage2'
        self.hq.mkdir()
        (self.hq / 'compiler.log').write_text('Actual fixture log; synthetic control only.\n')
        (self.hq / 'DerivedData').mkdir()
        (self.hq / 'DerivedData/excluded.json').write_text('cache excluded')
        self.context = {'source_sha': 'a' * 40, 'run_id': 11, 'run_attempt': 1,
                        'workflow_path': MOD.WORKFLOW}
        self.api = FakeAPI(self.context)
        self.tag = 'otzaria-miniapps-native-control'
        self.release_id = MOD.create_draft(self.api, self.context, self.tag)
        self.publisher = MOD.Publisher(self.api, self.context, self.tag, self.release_id)
        self.workspace = self.root / 'build/private-retention-control'
        self.workspace.mkdir()

    def tearDown(self):
        self.temporary.cleanup()

    def test_complete_closure_roundtrip_preserves_failed_outcomes_and_excludes_cache(self):
        (self.artifacts / 'relative-link').symlink_to('actual-output.bin')
        before = MOD.inventory(self.root)
        self.assertNotIn('build/hq-stage2/DerivedData/excluded.json', before)
        parts = MOD.Parts(self.workspace, 'control', self.publisher, limit=1024)
        MOD.archive(self.root, before, parts)
        self.assertEqual(before, MOD.inventory(self.root))
        self.assertGreater(len(parts.parts), 1)
        self.assertTrue(all(proof['asset']['size'] <= 1024 for proof in parts.parts))
        payload = b''.join(self.api.payloads[proof['asset']['id']] for proof in parts.parts)
        self.assertEqual(parts.hash.hexdigest(), hashlib.sha256(payload).hexdigest())
        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:gz') as archive:
            self.assertEqual(set(archive.getnames()), set(before))
            self.assertEqual(archive.extractfile('build/artifacts/actual-output.bin').read(), self.raw)
            self.assertEqual(archive.extractfile('build/artifacts/result.json').read(), self.result)
            self.assertEqual(archive.getmember('build/artifacts/relative-link').linkname, 'actual-output.bin')
        self.assertFalse(list(self.workspace.glob('*.part*')))
        self.assertEqual((self.artifacts / 'result.json').read_bytes(), self.result)

    def test_root_alias_and_external_symlink_fail_before_upload(self):
        secret = self.root / 'outside.bin'
        secret.write_bytes(b'outside authorized closure')
        (self.artifacts / 'outside-link').symlink_to(secret)
        with self.assertRaisesRegex(RuntimeError, 'leaves the explicit'):
            MOD.inventory(self.root)
        (self.artifacts / 'outside-link').unlink()
        original = self.root / 'original-artifacts'
        self.artifacts.rename(original)
        self.artifacts.symlink_to(original, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, 'root is aliased'):
            MOD.inventory(self.root)
        self.assertEqual(self.api.upload_names, [])

    def test_credentials_and_special_files_are_never_archived(self):
        for name in ['AuthKey_control.p8', 'certificate.p12', '.env']:
            path = self.artifacts / name
            path.write_text('CONTROL ONLY')
            with self.assertRaisesRegex(RuntimeError, 'Credential'):
                MOD.inventory(self.root)
            path.unlink()
        fifo = self.artifacts / 'special-pipe'
        os.mkfifo(fifo)
        with self.assertRaisesRegex(RuntimeError, 'Special file'):
            MOD.inventory(self.root)
        self.assertEqual(self.api.upload_names, [])

    def test_same_size_restored_timestamp_mutation_is_detected_by_archived_hash(self):
        before = MOD.inventory(self.root)
        path = self.artifacts / 'actual-output.bin'
        saved = path.stat()
        path.write_bytes(b'x' * len(self.raw))
        os.utime(path, ns=(saved.st_atime_ns, saved.st_mtime_ns))
        parts = MOD.Parts(self.workspace, 'mutation', self.publisher, limit=1024)
        with self.assertRaisesRegex(RuntimeError, 'Archived bytes differ'):
            MOD.archive(self.root, before, parts)
        if parts.stream:
            parts.stream.close()
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))

    def test_duplicate_draft_and_asset_cannot_be_replaced(self):
        with self.assertRaisesRegex(RuntimeError, 'already exists'):
            MOD.create_draft(self.api, self.context, self.tag)
        path = self.artifacts / 'actual-output.bin'
        self.publisher.publish(path, 'owned.bin')
        with self.assertRaisesRegex(RuntimeError, 'replacement'):
            self.publisher.publish(path, 'owned.bin')
        self.assertEqual(self.api.upload_names, ['owned.bin'])

    def test_published_or_foreign_draft_is_refused_before_upload(self):
        for key, value in [('draft', False), ('target_commitish', 'b' * 40), ('tag_name', 'other'),
                           ('published_at', '2026-11-29T00:00:00Z')]:
            original = self.api.release[key]
            self.api.release[key] = value
            with self.assertRaisesRegex(RuntimeError, 'unpublished current-source draft'):
                self.publisher.publish(self.artifacts / 'actual-output.bin', 'refused.bin')
            self.api.release[key] = original
        self.assertEqual(self.api.upload_names, [])

    def test_server_metadata_and_independent_readback_are_both_mandatory(self):
        path = self.artifacts / 'actual-output.bin'
        self.api.bad_upload = True
        with self.assertRaisesRegex(RuntimeError, 'metadata differs'):
            self.publisher.publish(path, 'bad-server.bin')
        self.api.bad_upload = False
        self.api.bad_readback = True
        with self.assertRaisesRegex(RuntimeError, 'readback differs'):
            self.publisher.publish(path, 'bad-readback.bin')
        self.api.bad_readback = False
        self.api.publish_during_readback = True
        with self.assertRaisesRegex(RuntimeError, 'unpublished current-source draft'):
            self.publisher.publish(path, 'became-public.bin')
        self.assertEqual(path.read_bytes(), self.raw)

    def test_failed_readback_keeps_owned_temporary_part_and_originals(self):
        self.api.bad_readback = True
        parts = MOD.Parts(self.workspace, 'failed', self.publisher, limit=1024)
        with self.assertRaisesRegex(RuntimeError, 'readback differs'):
            parts.write(b'x' * 1024)
        self.assertTrue((self.workspace / 'failed.tar.gz.part0001').is_file())
        self.assertEqual(parts.parts, [])
        self.assertEqual((self.artifacts / 'actual-output.bin').read_bytes(), self.raw)

    def initialize_git(self):
        for name in (MOD.SCRIPT, MOD.WORKFLOW):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('synthetic control source\n')
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        subprocess.run(['git', '-C', str(self.root), 'add', MOD.SCRIPT, MOD.WORKFLOW], check=True)
        subprocess.run(['git', '-C', str(self.root), '-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                        'commit', '-qm', 'Synthetic mechanical source'], check=True)
        head = subprocess.check_output(['git', '-C', str(self.root), 'rev-parse', 'HEAD'], text=True).strip()
        self.context['source_sha'] = head
        self.api = FakeAPI(self.context)
        return {'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': MOD.REPOSITORY,
                'GITHUB_EVENT_NAME': 'workflow_dispatch', 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
                'GITHUB_REF': 'refs/heads/control',
                'GITHUB_SHA': head, 'EXPECTED_CHECKOUT_SHA': head, 'GITHUB_RUN_ID': '11', 'GITHUB_RUN_ATTEMPT': '1',
                'GITHUB_JOB': 'synthetic-control', 'GH_TOKEN': 'synthetic-control-no-network',
                'GITHUB_WORKFLOW_REF': MOD.REPOSITORY + '/' + MOD.WORKFLOW + '@refs/heads/control'}

    def test_real_git_identity_requires_exact_committed_driver_workflow_and_run(self):
        env = self.initialize_git()
        run = self.api.request('repos/' + MOD.REPOSITORY + '/actions/runs/11')
        self.assertEqual(MOD.identity(self.root, env, run)['source_sha'], self.context['source_sha'])
        for key, value in [('GITHUB_SHA', 'b' * 40), ('GITHUB_EVENT_NAME', 'push'), ('GITHUB_RUN_ATTEMPT', '2')]:
            with self.assertRaises(RuntimeError):
                MOD.identity(self.root, {**env, key: value}, run)
        (self.root / MOD.SCRIPT).write_text('changed executable control')
        with self.assertRaisesRegex(RuntimeError, 'differs from its committed'):
            MOD.identity(self.root, env, run)

    def test_only_exact_discovery_push_and_authenticated_branch_are_allowed(self):
        env = self.initialize_git()
        ref = 'refs/heads/' + MOD.DISCOVERY_BRANCH
        env.update(GITHUB_EVENT_NAME='push', GITHUB_REF=ref,
                   GITHUB_WORKFLOW_REF=MOD.REPOSITORY + '/' + MOD.WORKFLOW + '@' + ref)
        run = self.api.request('repos/' + MOD.REPOSITORY + '/actions/runs/11')
        run.update(event='push', head_branch=MOD.DISCOVERY_BRANCH)
        self.assertEqual(MOD.identity(self.root, env, run)['event'], 'push')
        for mutated_env, mutated_run in [
            ({**env, 'GITHUB_REF': 'refs/heads/main'}, {**run, 'head_branch': 'main'}),
            (env, {**run, 'head_branch': 'other'}), (env, {**run, 'event': 'workflow_dispatch'}),
            ({**env, 'GITHUB_EVENT_NAME': 'pull_request'}, {**run, 'event': 'pull_request'}),
            ({**env, 'GITHUB_WORKFLOW_REF': MOD.REPOSITORY + '/.github/workflows/other.yml@' + ref}, run),
        ]:
            with self.assertRaises(RuntimeError):
                MOD.identity(self.root, mutated_env, mutated_run)

    def test_final_index_is_last_and_retention_never_promotes_failed_native_result(self):
        env = self.initialize_git()
        with patch.object(MOD, 'ROOT', self.root), patch.object(MOD, 'GitHub', return_value=self.api), \
             patch.object(MOD.platform, 'system', return_value='Darwin'), \
             patch.object(MOD.platform, 'machine', return_value='arm64'), patch.dict(os.environ, env), \
             contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(MOD.main(), 0)
        self.assertTrue(self.api.upload_names[-1].endswith('-INDEX.json'))
        self.assertEqual(sum(name.endswith('-INDEX.json') for name in self.api.upload_names), 1)
        index_row = self.api.rows[-1]
        index = json.loads(self.api.payloads[index_row['id']])
        self.assertFalse(index['native_acceptance_inferred'])
        self.assertFalse(index['producer_native_acceptance_inferred'])
        self.assertFalse(index['original_outcomes_modified'])
        self.assertEqual(index['files']['build/artifacts/result.json']['sha256'], hashlib.sha256(self.result).hexdigest())
        self.assertEqual((self.artifacts / 'result.json').read_bytes(), self.result)
        receipt = list((self.root / 'build/private-miniapps-native-retention').glob('*/RETENTION.json'))
        self.assertEqual(len(receipt), 1)
        self.assertEqual(json.loads(receipt[0].read_text())['original_output_files_deleted'], 0)


if __name__ == '__main__':
    unittest.main(verbosity=2)
