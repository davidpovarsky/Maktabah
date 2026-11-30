"""Prepare historical Git objects for the explicitly reviewed Hanlin composition.

This adds objects only. The original initializer, source proofs and SDK/native
validators retain their existing inputs and acceptance responsibilities.
"""
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess

INPUTS = 'Scripts/CI/original-editor-hanlin-source-composition-9bc-9565.inputs.json'
ORIGIN = 'https://github.com/davidpovarsky/hanlin-ai.git'
PREPARER = 'Scripts/CI/prepare-hanlin-sdk.py'


def require(value, message):
    if not value:
        raise RuntimeError(message)


def git(root, *arguments, check=True, input=None, timeout=180):
    # Discovery and rechecks must not silently download promised objects or
    # refresh an index. Only the explicit fetch below may acquire objects.
    result = subprocess.run(['git', *arguments], cwd=root, input=input,
                            env={**os.environ, 'GIT_TERMINAL_PROMPT': '0',
                                 'GIT_NO_LAZY_FETCH': '1', 'GIT_OPTIONAL_LOCKS': '0'},
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    if check and result.returncode:
        raise RuntimeError('Hanlin object preparation command failed: '
                           + ' '.join(arguments) + '\n' + result.stderr.decode('utf-8', 'replace'))
    return result


def committed_module(root, relative):
    path = root / relative
    require(path.is_file() and not any(p.is_symlink() for p in (path, *path.parents)
                                     if p.is_relative_to(root)),
            'Hanlin preparation executable is missing or aliased')
    require(path.read_bytes() == git(root, 'show', 'HEAD:' + relative).stdout,
            'Hanlin preparation executable differs from its committed source')
    return runpy.run_path(str(path))


def current_source(root, consumer, source, preparer):
    sdk = root / 'Vendor/HanlinSDK'
    require(sdk.is_dir() and not sdk.is_symlink() and not sdk.parent.is_symlink(),
            'Hanlin checkout is missing or aliased')
    require(git(sdk, 'rev-parse', '--show-toplevel').stdout.decode().strip() == str(sdk),
            'Hanlin path is not its own genuine checkout')
    expected = f'160000 commit {consumer}\tVendor/HanlinSDK\n'.encode()
    require(git(root, 'ls-tree', 'HEAD', '--', 'Vendor/HanlinSDK').stdout == expected,
            'Committed Hanlin gitlink differs from the explicit consumer')
    index = f'160000 {consumer} 0\tVendor/HanlinSDK\0'.encode()
    require(git(root, 'ls-files', '--stage', '-z', '--', 'Vendor/HanlinSDK').stdout == index,
            'Staged Hanlin gitlink differs from the explicit consumer')
    require(git(sdk, 'rev-parse', 'HEAD').stdout.decode().strip() == consumer
            and not git(sdk, 'status', '--porcelain=v1', '--untracked-files=all').stdout,
            'Preserve changed Hanlin checkout before historical object preparation')
    actual = preparer['verify'](consumer)
    require(actual == source, 'Current Hanlin source differs from the original complete preparation proof')
    return {'consumer_source_sha': consumer,
            'application_checkout_sha': git(root, 'rev-parse', 'HEAD').stdout.decode().strip(),
            'source_proof_sha256': hashlib.sha256(json.dumps(actual, sort_keys=True,
                separators=(',', ':')).encode()).hexdigest(),
            'parent_gitlink': consumer, 'index_gitlink': consumer}


def available_objects(sdk, producer, trees):
    if git(sdk, 'cat-file', '-e', producer + '^{commit}', check=False).returncode:
        return None
    rows = git(sdk, 'ls-tree', '-r', '-z', producer, check=False)
    if rows.returncode:
        return None
    blobs = set()
    for row in rows.stdout.split(b'\0'):
        if row:
            metadata, _ = row.split(b'\t', 1)
            _, kind, oid = metadata.split()
            if kind == b'blob':
                blobs.add(oid.decode('ascii'))
    require(blobs, 'Historical Hanlin producer has no source blobs')
    ordered = sorted(blobs)
    actual = git(sdk, 'cat-file', '--batch-check=%(objectname) %(objecttype)',
                 input=('\n'.join(ordered) + '\n').encode()).stdout.decode().splitlines()
    if actual != [oid + ' blob' for oid in ordered]:
        return None
    for path, expected in trees.items():
        require(git(sdk, 'rev-parse', producer + ':' + path).stdout.decode().strip() == expected,
                'Historical Hanlin package tree differs from the committed review: ' + path)
    return {'producer_source_sha': producer,
            'producer_tree': git(sdk, 'rev-parse', producer + '^{tree}').stdout.decode().strip(),
            'available_unique_blobs_without_lazy_fetch': len(blobs)}


def prepare_objects(root, source, consumer, producer, trees, *, origin=ORIGIN, verify_only=False):
    """Object transport boundary; the public entry authenticates its exact plan."""
    root = Path(root).resolve(strict=True)
    preparer = committed_module(root, PREPARER)
    sdk = root / 'Vendor/HanlinSDK'
    before = current_source(root, consumer, source, preparer)
    require(git(sdk, 'remote', 'get-url', 'origin').stdout.decode().strip() == origin,
            'Unexpected Hanlin object origin')
    fetched = False
    try:
        objects = available_objects(sdk, producer, trees)
        if objects is None:
            require(not verify_only, 'Historical Hanlin objects are absent; verification cannot fetch them')
            # The retained MiniApps object-only operation, bounded to this one
            # complete commit tree: no verifier needs producer ancestors.
            # Neither HEAD, checkout nor FETCH_HEAD moves.
            git(sdk, 'fetch', '--depth=1', '--refetch', '--no-filter', '--no-write-fetch-head',
                '--no-auto-maintenance', 'origin', producer, timeout=600)
            fetched = True
            objects = available_objects(sdk, producer, trees)
            require(objects is not None, 'Historical Hanlin objects remain incomplete after explicit fetch')
    finally:
        after = current_source(root, consumer, source, preparer)
        require(after == before
                and git(sdk, 'remote', 'get-url', 'origin').stdout.decode().strip() == origin,
                'Historical Hanlin object preparation changed the current source or origin')
    return {'schema': 'otzaria.hanlin-composition-object-preparation/1',
            'status': 'HISTORICAL_GIT_OBJECTS_READY_SOURCE_AND_NATIVE_VALIDATORS_STILL_REQUIRED',
            'origin': origin, 'explicit_fetch_performed': fetched,
            'fetch_depth': 1,
            'verify_only': verify_only, **objects,
            'consumer_before': before, 'consumer_after': after,
            'checkout_changed': False, 'original_source_receipt_rewritten': False,
            'sdk_or_native_acceptance_granted': False}


def prepare(root, shared, source, *, verify_only=False):
    selected = shared.get('host_source_equivalence')
    pin = selected.get('pin') if isinstance(selected, dict) else None
    # Older source routes retain their exact preparation behavior, including no
    # import of this composition verifier and no additional Git/network work.
    if not isinstance(pin, dict) or pin.get('path') != INPUTS:
        return None
    root = Path(root).resolve(strict=True)
    composition = committed_module(root, 'Scripts/CI/original_editor_hanlin_source_composition.py')
    reviewed = composition['read_source_review'](root, pin, shared['hanlin_revision'])
    require(reviewed == selected, 'Admitted Hanlin source composition changed before object preparation')
    review = reviewed['review']
    result = prepare_objects(root, source, review['consumer_revision'],
                             review['miniapps_producer_revision'], review['miniapps_producer_trees'],
                             verify_only=verify_only)
    result['source_review'] = reviewed['pin']
    return result
