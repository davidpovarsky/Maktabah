#!/usr/bin/env python3
"""Prepare an unsigned PREVIEW using unchanged canonical owner-review tools.

Writes a fresh external preview directory only. No private identity, signer main,
signature generation, registry update, or release authorization is performed.
"""
import argparse
import copy
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import tempfile

REPOSITORY = 'davidpovarsky/Maktabah'
BASE = '157729471b649a023a81f923be33fb7bfa6e41c9'
UPSTREAM = 'a0ed0df908a6cb38bc459d4baaeb400f447b2fc4'
REGISTRY = 'docs/architecture/UPSTREAM_EXCEPTION_REGISTER.json'
PUBLIC_KEY_FINGERPRINT = 'b0f0fa39ad1b59595699cd7eaef340a17567c9ff8dbe1408c2372c2a5866818b'
TOOLS = {'tools/generate_owner_patch_manifest.py': 'dd2d52b8da6c637d123bd6024d364fad60c3d671e37fc2b6e723699c9d451f6b',
         'tools/sign_owner_approvals.py': '07e94cbb190d28d1a0f086f77d47bd8d921cea69bc87a130bd36829cfc0d0006',
         'tools/verify_upstream_boundary.py': '9733798a242382f59da99cb999a169e2c69c59010b336742e9a8fa151e837676'}


def require(value, reason):
    if not value:
        raise ValueError(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, indent=2, ensure_ascii=False) + '\n').encode()


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], timeout=90)


def safe_path(value):
    require(isinstance(value, str) and value and '\\' not in value and '\0' not in value,
            'Invalid protected path identity')
    path = PurePosixPath(value)
    require(not path.is_absolute() and '..' not in path.parts and path.as_posix() == value,
            'Aliased protected path identity')
    return value


def registry_identities(registry):
    entries = registry.get('exceptions')
    require(isinstance(entries, list), 'Original registry has no explicit entries')
    paths, active_ids, reserved = {}, set(), set()
    for entry in entries:
        require(isinstance(entry, dict) and isinstance(entry.get('patch_id'), str) and entry['patch_id'],
                'Original registry has an ambiguous patch identity')
        identifier = entry['patch_id']
        require(identifier not in active_ids, 'Original active registry repeats a patch ID')
        active_ids.add(identifier)
        reserved.add(identifier)
        if entry.get('path') is not None:
            path = safe_path(entry['path'])
            require(path not in paths and entry.get('approval_ref', identifier) == identifier,
                    'Original path or approval reference has conflicting identities')
            paths[path] = entry
    historical = registry.get('superseded_unsigned_proposals', [])
    require(isinstance(historical, list), 'Historical proposals have an unsupported shape')
    for entry in historical:
        require(isinstance(entry, dict), 'Historical proposal is not an object')
        for key in ('patch_id', 'approval_ref'):
            if isinstance(entry.get(key), str) and entry[key]:
                reserved.add(entry[key])
    return paths, reserved


def stable_manifest(original, registry):
    require(original.get('schema_version') == '1.3.0' and original.get('patch_format') == 'git-full-index-v1'
            and original.get('base_commit') == BASE and original.get('pinned_upstream_sha') == UPSTREAM
            and type(original.get('total_patches')) is int
            and original['total_patches'] == len(original.get('patches', [])) > 0,
            'Canonical full-scope manifest contract differs')
    existing, reserved = registry_identities(registry)
    paths = [safe_path(row['path']) for row in original['patches']]
    require(len(set(paths)) == len(paths), 'Canonical manifest repeats a protected path')
    numeric = [int(match[1]) for identifier in reserved
               if (match := re.fullmatch(r'OWNER_PATCH_([0-9]+)', identifier))]
    next_number = max(numeric, default=0) + 1
    allocated = {}
    for path in sorted(set(paths) - set(existing)):
        identifier = 'OWNER_PATCH_%03d' % next_number
        while identifier in reserved:
            next_number += 1
            identifier = 'OWNER_PATCH_%03d' % next_number
        allocated[path] = identifier
        reserved.add(identifier)
        next_number += 1
    result = copy.deepcopy(original)
    for row in result['patches']:
        row['patch_id'] = existing[row['path']]['patch_id'] if row['path'] in existing else allocated[row['path']]
    require(len({row['patch_id'] for row in result['patches']}) == len(paths), 'Stable ID allocation collides')
    for before, after in zip(original['patches'], result['patches'], strict=True):
        require({k: v for k, v in before.items() if k != 'patch_id'} ==
                {k: v for k, v in after.items() if k != 'patch_id'}, 'Stable ID allocation changed canonical patch content')
    return result, allocated


def review_delta(manifest, registry, registry_raw, manifest_raw):
    existing, _ = registry_identities(registry)
    previous = {path: row for path, row in existing.items() if row.get('status') == 'APPROVED'}
    changed = [{key: row[key] for key in ('path', 'patch_id', 'head_blob_sha', 'patch_digest_sha256')}
               for row in manifest['patches'] if row['path'] not in previous
               or previous[row['path']].get('patch_digest_sha256') != row['patch_digest_sha256']
               or previous[row['path']]['patch_id'] != row['patch_id']]
    return {'schema': 'otzaria.owner-reviewed-final-delta/1', 'source_sha': manifest['head_commit'],
            'manifest_sha256': sha(manifest_raw), 'registry_sha256': sha(registry_raw.replace(b'\r\n', b'\n')),
            'total_patches': manifest['total_patches'], 'reuse_count': manifest['total_patches'] - len(changed),
            'signed_count': len(changed), 'changed': changed}


def change_inventory(manifest, registry, review):
    """Describe the exact review scope without adding fields to the strict signer input."""
    previous, _ = registry_identities(registry)
    selected = {row['path'] for row in review['changed']}
    result = []
    for row in manifest['patches']:
        if row['path'] not in selected:
            continue
        old = previous.get(row['path'])
        if old is None:
            classification = 'NEW_PROTECTED_PATH'
        elif old.get('status') != 'APPROVED':
            classification = 'EXISTING_PATH_WITHOUT_APPROVED_ATTESTATION'
        else:
            classification = 'CHANGED_EXISTING_APPROVED_PATH'
        result.append({'path': row['path'], 'patch_id': row['patch_id'],
            'classification': classification, 'previous_patch_id': old.get('patch_id') if old else None,
            'previous_patch_digest_sha256': old.get('patch_digest_sha256') if old else None,
            'base_blob_sha': row['base_blob_sha'], 'head_blob_sha': row['head_blob_sha'],
            'patch_digest_sha256': row['patch_digest_sha256'], 'patch_file': row['patch_file'],
            'diff_bytes': row['diff_bytes']})
    require(len(result) == review['signed_count'], 'Review inventory does not cover the strict changed scope')
    return result


def inventory_markdown(source, rows):
    labels = {'NEW_PROTECTED_PATH': 'New protected path',
        'CHANGED_EXISTING_APPROVED_PATH': 'Changed approved path',
        'EXISTING_PATH_WITHOUT_APPROVED_ATTESTATION': 'Existing path without approved attestation'}
    # These are display labels only; exact paths and blobs remain in the accompanying JSON.
    text = ['# Unsigned owner-review scope — PREVIEW', '',
        'Source: `' + source + '`. No signatures or release authorization are created.', '',
        '| Patch ID | Classification | Exact protected path |', '| --- | --- | --- |']
    for row in rows:
        display = row['path'].replace('|', '\\|').replace('\n', '\\n').replace('\r', '\\r')
        text.append('| ' + row['patch_id'] + ' | ' + labels[row['classification']] + ' | ' + display + ' |')
    return ('\n'.join(text) + '\n').encode()


def verify_existing_reuse(manifest, registry, review, guard):
    """Verify existing public attestations only; never construct a private identity."""
    key = registry.get('owner_verification_public_key')
    require(isinstance(key, str) and re.fullmatch('[a-f0-9]{64}', key)
            and sha(bytes.fromhex(key)) == PUBLIC_KEY_FINGERPRINT, 'Original public verification identity differs')
    previous, _ = registry_identities(registry)
    changed = {row['path'] for row in review['changed']}
    checked = []
    for row in manifest['patches']:
        if row['path'] in changed:
            continue
        old = previous[row['path']]
        attestation = old.get('owner_attestation', {})
        blob, digest, identifier = guard.attested_record_fields(old, attestation)
        require((blob, digest, identifier) == (row['head_blob_sha'], row['patch_digest_sha256'], row['patch_id'])
                and attestation.get('base_sha') == BASE and attestation.get('repo') == REPOSITORY
                and attestation.get('signer_public_key') == key,
                'An unchanged approval candidate has conflicting signed source fields')
        expired, reason = guard.is_attestation_expired(attestation.get('expires_at'))
        require(not expired, 'An unchanged approval candidate cannot be reused: ' + str(reason))
        payload = guard.construct_canonical_attestation_payload(repo=REPOSITORY, path=row['path'], base_sha=BASE,
            head_blob_sha=blob, patch_sha256=digest, approval_id=identifier, expires_at=attestation['expires_at'])
        valid, reason = guard.verify_ed25519_signature(key, attestation.get('signature'), payload)
        require(valid, 'An unchanged approval candidate failed original public verification: ' + str(reason))
        checked.append({'path': row['path'], 'patch_id': identifier, 'expires_at': attestation['expires_at']})
    require(len(checked) == review['reuse_count'], 'Publicly verified reuse count differs')
    return checked


def import_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


def prepare(root, source, output):
    root, output = Path(root).resolve(strict=True), Path(output).absolute()
    require(re.fullmatch('[a-f0-9]{40}', source) and git(root, 'rev-parse', 'HEAD').decode().strip() == source,
            'PREVIEW source must be this exact immutable checkout')
    require(not git(root, 'status', '--porcelain', '--untracked-files=no'), 'PREVIEW checkout has modified tracked inputs')
    require(output.resolve(strict=False) == output and not output.exists()
            and not output.is_relative_to(root) and not root.is_relative_to(output),
            'Use a new canonical PREVIEW directory outside the source checkout')
    raw_tools = {name: git(root, 'show', source + ':' + name) for name in TOOLS}
    require(all(sha(raw.replace(b'\r\n', b'\n')) == TOOLS[name] for name, raw in raw_tools.items()),
            'An original canonical executable changed; no module was imported')
    registry_raw = git(root, 'show', source + ':' + REGISTRY)
    registry = json.loads(registry_raw)
    require(registry.get('baseline_commit') == BASE and registry.get('upstream_pinned_sha') == UPSTREAM,
            'Original registry baseline/upstream differs')
    registry_identities(registry)
    old_path = list(sys.path)
    old_guard = sys.modules.get('verify_upstream_boundary')
    try:
        # Exact Git-backed copies permit a sparse checkout without changing any canonical source.
        with tempfile.TemporaryDirectory(prefix='otzaria-canonical-owner-preview-') as temporary:
            temporary = Path(temporary)
            for name, raw in raw_tools.items():
                path = temporary / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(raw)
            tools = temporary / 'tools'
            guard = import_module('preview_original_boundary_guard', tools / 'verify_upstream_boundary.py')
            sys.modules['verify_upstream_boundary'] = guard
            sys.path.insert(0, str(tools))
            generator = import_module('preview_original_generator', tools / 'generate_owner_patch_manifest.py')
            signer = import_module('preview_original_preconditions', tools / 'sign_owner_approvals.py')
            original, patches = generator.generate_manifest(str(root), BASE, source, UPSTREAM)
            manifest, allocated = stable_manifest(original, registry)
            manifest_raw = encoded(manifest)
            review = review_delta(manifest, registry, registry_raw, manifest_raw)
            inventory = change_inventory(manifest, registry, review)
            verified_reuse = verify_existing_reuse(manifest, registry, review, guard)
            output.mkdir(parents=True, exist_ok=False)
            for name, raw in patches.items():
                require(Path(name).name == name, 'Canonical patch filename leaves the PREVIEW output')
                with (output / name).open('xb') as stream:
                    stream.write(raw)
            # Only the canonical precondition/identity functions are used; signer.main is never invoked.
            signer.validate_manifest_preconditions(manifest, output, str(root))
            payloads = [{**row, 'expected_patch_file': row['patch_file']} for row in manifest['patches']]
            paths = {row['path'] for row in payloads}
            proposed = copy.deepcopy(registry)
            proposed['exceptions'] = [entry for entry in proposed['exceptions'] if entry.get('path') not in paths]
            proposed['exceptions'].extend({'path': row['path'], 'patch_id': row['patch_id'],
                'approval_ref': row['patch_id'], 'status': 'OWNER_APPROVAL_REQUIRED',
                'expected_head_blob_sha': row['head_blob_sha'], 'patch_digest_sha256': row['patch_digest_sha256']}
                for row in payloads)
            signer.validate_register_identities(proposed, payloads)  # In-memory proposal only; never saved as the register.
            require(git(root, 'rev-parse', 'HEAD').decode().strip() == source
                    and not git(root, 'status', '--porcelain', '--untracked-files=no')
                    and git(root, 'show', source + ':' + REGISTRY) == registry_raw,
                    'Original source/registry changed during PREVIEW preparation')
            status = {'schema': 'otzaria.unsigned-final-owner-review-preparation/1',
                'status': 'PREVIEW_UNSIGNED_NOT_RELEASE_AUTHORIZATION', 'at_utc': datetime.now(timezone.utc).isoformat(),
                'source_sha': source, 'canonical_tool_sha256': TOOLS,
                'canonical_numbered_manifest_sha256': sha(encoded(original)),
                'stable_manifest_sha256': sha(manifest_raw), 'review_delta_sha256': sha(encoded(review)),
                'original_registry_sha256': review['registry_sha256'], 'total_protected_paths': len(payloads),
                'existing_path_id_count': len(registry_identities(registry)[0]),
                'new_path_count': len(allocated), 'new_ids': allocated,
                'preserved_informational_entries': [entry for entry in registry['exceptions'] if entry.get('path') is None],
                'superseded_proposal_count_preserved': len(registry.get('superseded_unsigned_proposals', [])),
                'verified_existing_reuse': verified_reuse,
                'planned_new_signature_count': review['signed_count'],
                'changed_scope_classification_counts': {name: sum(row['classification'] == name for row in inventory)
                    for name in sorted({row['classification'] for row in inventory})},
                'changed_scope_inventory_sha256': sha(encoded(inventory)),
                'signed_count_field_scope': 'Planned future signatures only; strict review schema compatibility',
                'canonical_full_scope_generated': True, 'canonical_preconditions_passed': True,
                'canonical_register_identities_passed': True, 'canonical_tools_modified': False,
                'registry_modified': False, 'private_key_accessed': False, 'signer_main_executed': False,
                'signatures_created': 0, 'final_source_bound': False, 'release_authorization_granted': False}
            values = {'CANONICAL_NUMBERED_MANIFEST.json': encoded(original), 'manifest.json': manifest_raw,
                      'ORIGINAL_REGISTRY.json': registry_raw, 'REVIEWED_DELTA_PREVIEW.json': encoded(review),
                      'REVIEW_SCOPE_PREVIEW.json': encoded(inventory),
                      'REVIEW_SCOPE_PREVIEW.md': inventory_markdown(source, inventory),
                      'PREVIEW.json': encoded(status)}
            for name, raw in values.items():
                with (output / name).open('xb') as stream:
                    stream.write(raw)
            return status
    finally:
        sys.path[:] = old_path
        if old_guard is None:
            sys.modules.pop('verify_upstream_boundary', None)
        else:
            sys.modules['verify_upstream_boundary'] = old_guard


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--out-dir', type=Path, required=True)
    args = parser.parse_args()
    status = prepare(args.repo, args.source, args.out_dir)
    print(json.dumps({key: status[key] for key in ('status', 'source_sha', 'total_protected_paths', 'new_path_count',
        'planned_new_signature_count', 'stable_manifest_sha256', 'review_delta_sha256', 'signatures_created')}))


if __name__ == '__main__':
    main()
