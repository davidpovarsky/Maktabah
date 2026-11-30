"""Keep the actual SDK, Host and retained MiniApps source roles distinct.

The v1 verifier and historical reviews remain unchanged. This exact new route
uses two explicitly recorded projections only for the old shared-package byte
check, then the original MiniApps source verifier for the full extra package.
Full producer/Host evidence is preserved and this grants no native credit.
"""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path, PurePosixPath
import re

INPUTS = 'Scripts/CI/original-editor-hanlin-source-composition-9bc-9565.inputs.json'
INPUT_SHA256 = '5b06638c30bfd99eb2dd455d6ca9a68b2ddcc6f0173613b7bc1090267c7c5ad5'
SCHEMA = 'otzaria.shared-hanlin-source-composition/1'
SCOPE = 'EXACT_SHARED_PACKAGE_PROJECTION_AND_SEPARATE_ORIGINAL_MINIAPPS_SOURCE_NO_NATIVE_CREDIT'
SDK_REVISION = '9bcdecfc829d446a773a78b249e894e204b1bcaa'
MINIAPPS_REVISION = '9565a9e4775901a4cee6f0402d7fd2978fab6612'
ORIGINAL_PATH = 'Scripts/CI/original_editor_hanlin_equivalence.py'
ORIGINAL_SHA256 = 'fb4fc231001d29273fbd97635284a7e5112fc2d6c978d76106a5ac95fdfc71ca'


def require(value, message):
    if not value:
        raise RuntimeError(message)


def map_identity(value):
    return {'files': len(value), 'canonical_sha256': hashlib.sha256(
        json.dumps(value, sort_keys=True, separators=(',', ':')).encode()).hexdigest()}


# Authenticate the unchanged executable before importing any of its functions.
_path = Path(__file__).with_name('original_editor_hanlin_equivalence.py')
require(_path.is_file() and not _path.is_symlink()
        and hashlib.sha256(_path.read_bytes()).hexdigest() == ORIGINAL_SHA256,
        'Original Hanlin source verifier changed before import')
_spec = importlib.util.spec_from_file_location('unchanged_hanlin_source_verifier', _path)
original = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(original)


def original_is_committed(root):
    raw = original.git(root, 'show', 'HEAD:' + ORIGINAL_PATH)
    require(hashlib.sha256(raw).hexdigest() == ORIGINAL_SHA256
            and (Path(root) / ORIGINAL_PATH).read_bytes() == raw,
            'Original Hanlin source verifier is not its exact committed input')


def read_source_review(root, pin, producer_revision):
    if not isinstance(pin, dict) or pin.get('path') != INPUTS:
        return original.read_review(root, pin, producer_revision)
    require(pin == {'path': INPUTS, 'sha256': INPUT_SHA256},
            'Unreviewed explicit Hanlin source composition')
    original_is_committed(root)
    review = original.read_committed_review(root, pin)
    require(review.get('schema') == SCHEMA and review.get('scope') == SCOPE
            and review.get('repository') == 'davidpovarsky/hanlin-ai'
            and review.get('sdk_producer_revision') == producer_revision == SDK_REVISION
            and review.get('consumer_revision') == SDK_REVISION
            and review.get('miniapps_producer_revision') == MINIAPPS_REVISION
            and review.get('shared_package_roots') == list(original.SHARED_ROOTS)
            and review.get('host_package_roots') == [*original.SHARED_ROOTS, original.BRIDGE_ROOT]
            and review.get('original_validator') == {'path': ORIGINAL_PATH, 'sha256': ORIGINAL_SHA256}
            and review.get('full_sdk_owner_and_snapshot_preserved') is True
            and review.get('full_host_source_inventory_preserved') is True
            and review.get('source_projection_only') is True
            and review.get('sdk_or_native_acceptance_granted') is False,
            'Hanlin source composition changes the original producer, scope or verifier')
    require(set(review['shared_trees']) == set(original.SHARED_ROOTS)
            and set(review['miniapps_producer_trees']) == set(original.MINIAPPS_TREES)
            and set(review['miniapps_consumer_trees']) == set(original.MINIAPPS_TREES)
            and review['shared_file_count'] + review['miniapps_file_count'] == review['host_file_count'],
            'Hanlin source composition omits a complete package role')
    miniapps = original.read_miniapps_review(root, review['miniapps_source_review'],
                                            MINIAPPS_REVISION, SDK_REVISION)
    require(miniapps['review']['producer_trees'] == review['miniapps_producer_trees']
            and miniapps['review']['consumer_trees'] == review['miniapps_consumer_trees']
            and len(miniapps['review']['producer_files']) == len(miniapps['review']['consumer_files'])
                == review['miniapps_file_count'],
            'Separate original MiniApps review has different complete source trees')
    return {'pin': pin, 'review': review}


def safe_inventory(value, digest_size):
    require(isinstance(value, dict) and value, 'Missing complete source inventory')
    for name, digest in value.items():
        path = PurePosixPath(name) if isinstance(name, str) else None
        require(path is not None and path.parts and not path.is_absolute()
                and '..' not in path.parts and '\\' not in name and path.as_posix() == name
                and isinstance(digest, str) and re.fullmatch('[a-f0-9]{' + str(digest_size) + '}', digest),
                'Malformed complete source inventory entry')


def shared_projection(value):
    return {name: digest for name, digest in value.items()
            if name.startswith(tuple(root + '/' for root in original.SHARED_ROOTS))}


def verify_source_composition(root, shared, source):
    selected = shared.get('host_source_equivalence')
    pin = selected.get('pin') if isinstance(selected, dict) else None
    if not isinstance(pin, dict) or pin.get('path') != INPUTS:
        return original.verify_hanlin_sources(root, shared, source)
    root = Path(root)
    pinned = read_source_review(root, selected['pin'], shared['hanlin_revision'])
    require(pinned == selected, 'Admitted source composition changed before source verification')
    review = pinned['review']
    sdk = root / 'Vendor/HanlinSDK'
    require(source.get('sha') == SDK_REVISION
            and original.git(root, 'rev-parse', 'HEAD:Vendor/HanlinSDK').decode().strip() == SDK_REVISION
            and original.git(sdk, 'rev-parse', 'HEAD').decode().strip() == SDK_REVISION,
            'Actual Host source or Git checkout differs from its exact role')
    all_files = source.get('git_blobs')
    safe_inventory(all_files, 40)
    require(source.get('layout') == review['host_package_roots']
            and source.get('verified_files') == len(all_files) == review['host_file_count'],
            'Host source must retain its full original four-package inventory')
    expected = original.leaves(sdk, SDK_REVISION, review['host_package_roots'])
    require(all_files == expected, 'Full Host package source membership differs from actual Git objects')
    working = {path.relative_to(sdk).as_posix() for directory in review['host_package_roots']
               for path in (sdk / directory).rglob('*') if path.is_file() or path.is_symlink()}
    require(working == set(expected), 'Full Host packages contain missing or additional files')
    for path, expected_tree in review['shared_trees'].items():
        require(original.tree(sdk, shared['hanlin_revision'], path)
                == original.tree(sdk, SDK_REVISION, path) == expected_tree,
                'SDK and Host shared-package trees differ')
    for path, expected_tree in review['miniapps_consumer_trees'].items():
        require(original.tree(sdk, SDK_REVISION, path) == expected_tree,
                'Current original MiniApps package/module tree differs')

    owner = shared['ownership']
    require(owner.get('hanlin_source_revision') == SDK_REVISION,
            'Complete SDK owner receipt has a different original source')
    full_owner = owner.get('hanlin_package_files')
    safe_inventory(full_owner, 64)
    host_subset, owner_subset = shared_projection(all_files), shared_projection(full_owner)
    require(host_subset.keys() == owner_subset.keys()
            and len(owner_subset) == review['shared_file_count']
            and map_identity(owner_subset)['canonical_sha256'] == review['shared_sha256_map_digest'],
            'The complete SDK/Host inputs do not contain the exact shared package projection')
    before_owner, before_host = map_identity(full_owner), map_identity(all_files)
    # These are new copies used only by the unchanged three-package verifier.
    # The original complete producer receipt remains bound by validate_provider.
    projected_shared = copy.deepcopy(shared)
    projected_shared.pop('host_source_equivalence', None)
    projected_shared['ownership']['hanlin_package_files'] = dict(owner_subset)
    projected_source = {**source, 'layout': list(original.SHARED_ROOTS),
                        'verified_files': len(host_subset), 'git_blobs': dict(host_subset)}
    checked_subset, original_shared_proof = original.verify_hanlin_sources(
        root, projected_shared, projected_source)
    require(checked_subset == host_subset, 'Original shared verifier changed projection membership')
    miniapps = original.read_miniapps_review(root, review['miniapps_source_review'],
                                            MINIAPPS_REVISION, SDK_REVISION)
    original_miniapps_proof = original.verify_miniapps_sources(root, MINIAPPS_REVISION, SDK_REVISION, miniapps)
    require(original_miniapps_proof['verified_files'] == review['miniapps_file_count']
            and original_miniapps_proof['new_native_acceptance'] is False,
            'Original MiniApps source verifier changed its scope')
    require(map_identity(full_owner) == before_owner and map_identity(all_files) == before_host,
            'Complete original SDK or Host evidence changed during projection verification')
    return all_files, {
        'schema': 'otzaria.verified-hanlin-source-composition/1', 'scope': SCOPE,
        'producer_hanlin_revision': SDK_REVISION, 'host_hanlin_revision': SDK_REVISION,
        'miniapps_producer_revision': MINIAPPS_REVISION, 'source_equivalence': pinned,
        'shared_hanlin_files': len(owner_subset), 'additional_miniapps_files': review['miniapps_file_count'],
        'explicit_projection': {
            'sdk_complete_sha256_inventory': before_owner,
            'sdk_shared_sha256_inventory': map_identity(owner_subset),
            'sdk_non_host_shared_files_preserved': len(full_owner) - len(owner_subset),
            'host_complete_git_blob_inventory': before_host,
            'host_shared_git_blob_inventory': map_identity(host_subset),
            'projection_roots': list(original.SHARED_ROOTS),
            'original_full_receipts_rewritten': False,
        },
        'original_shared_verification': original_shared_proof,
        'original_miniapps_verification': original_miniapps_proof,
        'new_sdk_or_native_acceptance': False,
    }
