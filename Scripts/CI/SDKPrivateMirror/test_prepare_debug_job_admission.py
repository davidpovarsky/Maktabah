#!/usr/bin/env python3
"""Synthetic proposal/closure controls; never native or authenticated SDK credit."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

import prepare_debug_job_admission as debug
import prepare_hosted_admissions as common
import original_editor_debug_job_admission as scope
import mirror_qualified_sdk as mirror

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('debug_proposal_original_controls',
    HERE / 'test_prepare_hosted_admissions.py')
original = importlib.util.module_from_spec(spec)
spec.loader.exec_module(original)


class DebugPreparationControls(unittest.TestCase):
    def fixture(self):
        f = original.MetadataFixture(debug.VARIANT)
        f.roles = copy.deepcopy(scope.SOURCE_ASSETS)
        f.value.update(roles=f.roles, job_id=scope.JOB_ID)
        f.handoff.update(source_sha=scope.SOURCE_SHA, source_tree=scope.SOURCE_TREE, run_id=scope.RUN_ID,
                         variants={debug.VARIANT: f.value})
        f.closure['assets'] = {str(pin['id']): {'mirror': {**pin, 'id': pin['id'] + 1000000,
            'name': 'SYNTHETIC-' + pin['name']}} for pin in f.roles.values()}
        f.observation = common.encoded({'repository': {'id': scope.REPOSITORY_ID},
                                       'synthetic_metadata_control': True})
        return f

    def proposal(self, f):
        return debug.proposal_config(f.handoff, f.closure, f.observation, f.values, f.small,
            f.small_ids, f.binding, original.HOSTED, f.shared, f.composition)

    def test_original_constructor_adds_only_explicit_scope_and_owned_paths(self):
        f = self.fixture()
        before = copy.deepcopy(f.values)
        result = self.proposal(f)
        self.assertEqual(result[scope.FIELD], scope.SELECTOR)
        self.assertEqual(result['app_source_binding'], f.binding)
        self.assertEqual(result['producer_observation']['path'], debug.OBSERVATION)
        self.assertEqual(result['distribution_root'], debug.PRIVATE_ROOT + '/distribution')
        self.assertEqual(f.values, before)
        self.assertEqual(set(result['hosted_transport']['assets']), set(scope.SOURCE_ASSETS))
        self.assertTrue(all(row['path'].startswith(debug.PRIVATE_ROOT + '/assets/')
                            for row in result['hosted_transport']['assets'].values()))
        self.assertEqual(result['qualification_sha256'], scope.SOURCE_ASSETS['qualification']['digest'][7:])

    def test_other_job_source_tree_or_original_asset_cannot_be_prepared(self):
        for change in ('job', 'source', 'tree', 'asset'):
            f = self.fixture()
            if change == 'job':
                f.value['job_id'] += 1
            elif change in ('source', 'tree'):
                f.handoff['source_sha' if change == 'source' else 'source_tree'] = 'a' * 40
            else:
                f.roles['framework_archive']['digest'] = 'sha256:' + 'a' * 64
                f.closure['assets'][str(f.roles['framework_archive']['id'])]['mirror']['digest'] = 'sha256:' + 'a' * 64
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                self.proposal(f)

    def test_explicit_scope_and_original_source_profiles_are_not_mutated(self):
        result = self.proposal(self.fixture())
        result[scope.FIELD]['archive_accepted'] = True
        result['current_hosted_ownership']['source_review_sha256'] = 'a' * 64
        fresh = self.proposal(self.fixture())
        self.assertFalse(fresh[scope.FIELD]['archive_accepted'])
        self.assertEqual(fresh['current_hosted_ownership']['source_review_sha256'], scope.SOURCE_REVIEW_SHA256)

    def closure_fixture(self, root):
        roles = copy.deepcopy(scope.SOURCE_ASSETS)
        all_roles = {**roles, 'final_auxiliary': copy.deepcopy(scope.FINAL_ASSET)}
        selected = {pin['id']: {'source': pin, 'uses': [{'variant': debug.VARIANT, 'role': role}],
                                'framework': role == 'framework_archive'} for role, pin in all_roles.items()}
        handoff = {'variants': {debug.VARIANT: {'roles': roles}}}
        closure = {'schema': debug.CLOSURE_SCHEMA, 'status': debug.STATUS,
            'source_repository': scope.REPOSITORY, 'source_sha': scope.SOURCE_SHA,
            'source_tree': scope.SOURCE_TREE, 'source_run_id': scope.RUN_ID,
            'source_release_id': scope.RELEASE_ID, scope.FIELD: copy.deepcopy(scope.SELECTOR),
            'mirror_repository': 'davidpovarsky/Maktabah', 'draft': True, 'published_at': None,
            'anonymous_release_http_status': 404, 'variants': handoff['variants'],
            'source_asset_ids_relabelled': False, 'native_app_acceptance_inferred': False,
            'original_source_files_deleted': 0,
            'assets': {str(identifier): {'source': row['source'], 'uses': row['uses'],
                'mirror': {**row['source'], 'id': identifier + 1000000},
                'authenticated_readback': {'bytes': row['source']['size'], 'sha256': row['source']['digest'][7:]}}
                for identifier, row in selected.items()}}
        return handoff, selected, closure

    def write_closure(self, root, closure):
        raw = common.encoded(closure)
        (root / debug.CLOSURE).write_bytes(raw)
        pin = {'id': 999, 'name': debug.CLOSURE, 'size': len(raw), 'digest': 'sha256:' + common.digest(raw),
               'state': 'uploaded'}
        (root / debug.FINAL_OBSERVATION).write_bytes(common.encoded({'closure': {'asset': pin,
            'authenticated_readback': {'bytes': len(raw), 'sha256': common.digest(raw)}}}))
        return common.digest(raw)

    def test_scoped_complete_mirror_metadata_closure_passes_without_native_credit(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            handoff, selected, closure = self.closure_fixture(root)
            result, pin = debug.mirror_closure(root, handoff, selected, self.write_closure(root, closure), vars(mirror))
            self.assertEqual(result, closure)
            self.assertEqual(pin['name'], debug.CLOSURE)
            self.assertFalse(result['native_app_acceptance_inferred'])

    def test_closure_cannot_promote_scope_change_source_or_lose_private_readback(self):
        for change in ('scope', 'status', 'source', 'run', 'private', 'anonymous', 'role', 'readback', 'mirror_bytes'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as folder:
                root = Path(folder).resolve()
                handoff, selected, closure = self.closure_fixture(root)
                first = next(iter(closure['assets']))
                if change == 'scope':
                    closure[scope.FIELD]['release_simulator_accepted'] = True
                elif change == 'status':
                    closure['status'] = 'EXACT_QUALIFIED_SDK_ASSETS_MIRRORED_NO_APP_ACCEPTANCE'
                elif change == 'source':
                    closure['source_sha'] = 'f' * 40
                elif change == 'run':
                    closure['source_run_id'] += 1
                elif change == 'private':
                    closure['draft'] = False
                elif change == 'anonymous':
                    closure['anonymous_release_http_status'] = 200
                elif change == 'role':
                    del closure['assets'][first]
                elif change == 'readback':
                    closure['assets'][first]['authenticated_readback']['sha256'] = 'f' * 64
                else:
                    closure['assets'][first]['mirror']['digest'] = 'sha256:' + 'f' * 64
                digest = self.write_closure(root, closure)
                with self.assertRaises(RuntimeError):
                    debug.mirror_closure(root, handoff, selected, digest, vars(mirror))

    def test_closure_itself_must_be_exact_published_bytes_and_unaliased(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            handoff, selected, closure = self.closure_fixture(root)
            digest = self.write_closure(root, closure)
            with self.assertRaises(RuntimeError):
                debug.mirror_closure(root, handoff, selected, 'f' * 64, vars(mirror))
            final = json.loads((root / debug.FINAL_OBSERVATION).read_bytes())
            final['closure']['authenticated_readback']['sha256'] = 'f' * 64
            (root / debug.FINAL_OBSERVATION).write_bytes(common.encoded(final))
            with self.assertRaises(RuntimeError):
                debug.mirror_closure(root, handoff, selected, digest, vars(mirror))
            (root / debug.CLOSURE).rename(root / 'actual.json')
            (root / debug.CLOSURE).symlink_to(root / 'actual.json')
            with self.assertRaises(RuntimeError):
                debug.mirror_closure(root, handoff, selected, digest, vars(mirror))

    def test_full_three_or_unqualified_handoff_is_refused_before_network_or_output(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            for value in ({}, {'status': 'ACTUAL_COMPLETED_ORIGINAL_SDK_SOURCE_HANDOFF'},
                          {'schema': debug.HANDOFF_SCHEMA, 'status': debug.STATUS,
                           'source_sha': 'f' * 40}):
                (root / debug.HANDOFF).write_bytes(common.encoded(value))
                with self.assertRaisesRegex(RuntimeError, 'exact successful Debug job source handoff'):
                    debug.source_preflight(root, {}, {}, {})
            self.assertEqual({path.name for path in root.iterdir()}, {debug.HANDOFF})


if __name__ == '__main__':
    unittest.main()
