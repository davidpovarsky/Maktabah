#!/usr/bin/env python3
"""Read-only controls over one actual unsigned PREVIEW and its existing public attestations."""
import argparse
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


helper = load('owner_preview_controls', Path(__file__).with_name('prepare-final-owner-review.py'))


class OwnerPreviewControls(unittest.TestCase):
    def remap(self, original=None, registry=None):
        return helper.stable_manifest(original or ORIGINAL, registry or REGISTRY)

    def verify(self, registry=None, manifest=None, review=None):
        return helper.verify_existing_reuse(manifest or MANIFEST, registry or REGISTRY, review or REVIEW, GUARD)

    def reused(self, registry):
        path = PREVIEW['verified_existing_reuse'][0]['path']
        return next(row for row in registry['exceptions'] if row.get('path') == path)

    def test_actual_manifest_changes_only_stable_ids(self):
        result, allocated = self.remap()
        self.assertEqual(result, MANIFEST)
        self.assertEqual(allocated, PREVIEW['new_ids'])
        self.assertEqual(helper.encoded(MANIFEST), (OUTPUT / 'manifest.json').read_bytes())
        for original, stable in zip(ORIGINAL['patches'], result['patches'], strict=True):
            self.assertEqual({k: v for k, v in original.items() if k != 'patch_id'},
                             {k: v for k, v in stable.items() if k != 'patch_id'})
        previous, _ = helper.registry_identities(REGISTRY)
        for row in result['patches']:
            if row['path'] in previous:
                self.assertEqual(row['patch_id'], previous[row['path']]['patch_id'])

    def test_actual_original_registry_and_information_remain_exact(self):
        before = copy.deepcopy(REGISTRY)
        self.remap()
        self.assertEqual(REGISTRY, before)
        self.assertEqual(PREVIEW['preserved_informational_entries'],
                         [row for row in REGISTRY['exceptions'] if row.get('path') is None])
        self.assertEqual(PREVIEW['superseded_proposal_count_preserved'],
                         len(REGISTRY['superseded_unsigned_proposals']))
        self.assertEqual(helper.git(REPO, 'show', SOURCE + ':' + helper.REGISTRY), REGISTRY_RAW)

    def test_new_ids_ignore_generator_order_and_reserve_historical_ids(self):
        original = copy.deepcopy(ORIGINAL)
        original['patches'].reverse()
        self.assertEqual(self.remap(original=original)[1], self.remap()[1])
        registry = copy.deepcopy(REGISTRY)
        registry['superseded_unsigned_proposals'].append({'patch_id': 'OWNER_PATCH_900', 'approval_ref': 'OWNER_PATCH_901'})
        result, allocated = self.remap(registry=registry)
        self.assertEqual(min(int(value.rsplit('_', 1)[1]) for value in allocated.values()), 902)
        previous, _ = helper.registry_identities(REGISTRY)
        self.assertTrue(all(row['patch_id'] == previous[row['path']]['patch_id']
                            for row in result['patches'] if row['path'] in previous))

    def test_ambiguous_original_ids_paths_and_aliases_refused(self):
        registry = copy.deepcopy(REGISTRY)
        path_row = next(row for row in registry['exceptions'] if row.get('path'))
        for kind in ('id', 'path', 'approval_ref'):
            value = copy.deepcopy(registry)
            duplicate = copy.deepcopy(path_row)
            if kind == 'id':
                duplicate['path'] = 'Source/OtherPreviewPath.swift'
            elif kind == 'path':
                duplicate['patch_id'] = duplicate['approval_ref'] = 'OWNER_PATCH_999'
            else:
                duplicate['path'] = 'Source/OtherPreviewPath.swift'
                duplicate['patch_id'] = 'OWNER_PATCH_999'
            value['exceptions'].append(duplicate)
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                self.remap(registry=value)

    def test_noncanonical_or_duplicate_manifest_paths_refused(self):
        for path in ('../Source/X.swift', '/Source/X.swift', 'Source//X.swift', 'Source/./X.swift', 'Source\\X.swift', ''):
            original = copy.deepcopy(ORIGINAL)
            original['patches'][0]['path'] = path
            with self.subTest(path=path), self.assertRaises(ValueError):
                self.remap(original=original)
        original = copy.deepcopy(ORIGINAL)
        original['patches'][1]['path'] = original['patches'][0]['path']
        with self.assertRaises(ValueError):
            self.remap(original=original)

    def test_canonical_scope_contract_is_not_widened_or_relabelled(self):
        for key, value in [('schema_version', '1.2.0'), ('patch_format', 'text'),
                           ('base_commit', '1' * 40), ('pinned_upstream_sha', '2' * 40),
                           ('total_patches', ORIGINAL['total_patches'] - 1)]:
            original = copy.deepcopy(ORIGINAL)
            original[key] = value
            with self.subTest(field=key), self.assertRaises(ValueError):
                self.remap(original=original)

    def test_strict_review_and_full_classified_inventory(self):
        review = helper.review_delta(MANIFEST, REGISTRY, REGISTRY_RAW, helper.encoded(MANIFEST))
        self.assertEqual(review, REVIEW)
        self.assertEqual(set(review), {'schema', 'source_sha', 'manifest_sha256', 'registry_sha256',
            'total_patches', 'reuse_count', 'signed_count', 'changed'})
        inventory = helper.change_inventory(MANIFEST, REGISTRY, review)
        self.assertEqual(inventory, json.loads((OUTPUT / 'REVIEW_SCOPE_PREVIEW.json').read_bytes()))
        self.assertEqual({row['path'] for row in inventory}, {row['path'] for row in review['changed']})
        self.assertEqual(review['total_patches'], review['reuse_count'] + review['signed_count'])
        self.assertEqual(helper.sha(helper.encoded(inventory)), PREVIEW['changed_scope_inventory_sha256'])
        self.assertEqual(PREVIEW['signatures_created'], 0)
        self.assertFalse(PREVIEW['private_key_accessed'])
        self.assertFalse(PREVIEW['release_authorization_granted'])

    def test_all_reuse_signatures_verify_with_the_original_public_verifier(self):
        verified = self.verify()
        self.assertEqual(verified, PREVIEW['verified_existing_reuse'])
        self.assertEqual(len(verified), REVIEW['reuse_count'])

    def test_changed_signature_is_refused_by_real_ed25519_verification(self):
        registry = copy.deepcopy(REGISTRY)
        row = self.reused(registry)
        # Public signature bytes only: no private key, new key, or synthetic signature is generated.
        original = row['owner_attestation']['signature']
        row['owner_attestation']['signature'] = ('0' if original[0] != '0' else '1') + original[1:]
        with self.assertRaisesRegex(ValueError, 'public verification'):
            self.verify(registry=registry)

    def test_expired_reuse_is_refused_before_crypto_acceptance(self):
        registry = copy.deepcopy(REGISTRY)
        self.reused(registry)['owner_attestation']['expires_at'] = '2000-01-01T00:00:00Z'
        with self.assertRaisesRegex(ValueError, 'cannot be reused'):
            self.verify(registry=registry)

    def test_actual_signed_blob_and_alias_mutations_are_refused(self):
        for field, mutation in [('blob', '3' * 40), ('approval_ref', 'OWNER_PATCH_999')]:
            registry = copy.deepcopy(REGISTRY)
            row = self.reused(registry)
            if field == 'blob':
                row['expected_head_blob_sha'] = mutation
            else:
                row[field] = mutation
            with self.subTest(field=field), self.assertRaises((ValueError, GUARD.PatchVerificationError)):
                self.verify(registry=registry)

    def test_public_identity_and_attestation_source_are_pinned(self):
        for field in ('public_key', 'signer_public_key', 'repo', 'base_sha'):
            registry = copy.deepcopy(REGISTRY)
            row = self.reused(registry)
            if field == 'public_key':
                registry['owner_verification_public_key'] = '0' * 64
            else:
                row['owner_attestation'][field] = 'changed-public-value'
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.verify(registry=registry)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--preview', type=Path, required=True)
    args = parser.parse_args()
    REPO, OUTPUT = args.repo.resolve(strict=True), args.preview.resolve(strict=True)
    PREVIEW = json.loads((OUTPUT / 'PREVIEW.json').read_bytes())
    SOURCE = PREVIEW['source_sha']
    ORIGINAL = json.loads((OUTPUT / 'CANONICAL_NUMBERED_MANIFEST.json').read_bytes())
    MANIFEST = json.loads((OUTPUT / 'manifest.json').read_bytes())
    REGISTRY_RAW = (OUTPUT / 'ORIGINAL_REGISTRY.json').read_bytes()
    REGISTRY = json.loads(REGISTRY_RAW)
    REVIEW = json.loads((OUTPUT / 'REVIEWED_DELTA_PREVIEW.json').read_bytes())
    assert PREVIEW['status'] == 'PREVIEW_UNSIGNED_NOT_RELEASE_AUTHORIZATION'
    assert helper.git(REPO, 'rev-parse', 'HEAD').decode().strip() == SOURCE
    assert not helper.git(REPO, 'status', '--porcelain', '--untracked-files=no')
    raw = helper.git(REPO, 'show', SOURCE + ':tools/verify_upstream_boundary.py')
    assert helper.sha(raw.replace(b'\r\n', b'\n')) == helper.TOOLS['tools/verify_upstream_boundary.py']
    with tempfile.TemporaryDirectory(prefix='otzaria-public-owner-verifier-controls-') as directory:
        path = Path(directory) / 'verify_upstream_boundary.py'
        path.write_bytes(raw)
        GUARD = helper.import_module('actual_public_boundary_verifier', path)
        result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(OwnerPreviewControls))
    raise SystemExit(0 if result.wasSuccessful() else 1)
