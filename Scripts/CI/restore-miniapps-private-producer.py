#!/usr/bin/env python3
"""Download the exact local-origin MiniApps inputs for the original hosted consumer.

No source, archive, code-signing or native acceptance predicate is replaced here.
The normal miniapps-local-producer.py restore validates the downloaded original
manifest and all original source/build/product evidence after app preparation.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = 'davidpovarsky/Maktabah'
PRODUCER = '9565a9e4775901a4cee6f0402d7fd2978fab6612'
CONSUMER = '9bcdecfc829d446a773a78b249e894e204b1bcaa'
SOURCE = 'beee9af23a5b1b12ed0a91cdca6b8118ff506a22'
DESTINATION = Path('/Users/runner/otzaria-miniapps-local-origin-9565')
NAMES = {'producer_manifest': 'producer-manifest.json',
         'app_archive': 'HanlinMiniApps-simulator.zip',
         'build_receipt': 'producer-build-receipt.json', 'build_log': 'build.log',
         'preparation_patch': 'source-preparation.diff'}
ASSET_KEYS = ('id', 'name', 'size', 'digest', 'state')


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def api(endpoint):
    return json.loads(subprocess.check_output(['gh', 'api', endpoint], timeout=90))


def asset_fields(value):
    require(isinstance(value, dict), 'Private MiniApps asset identity is absent')
    require(type(value.get('id')) is int and value['id'] > 0
            and isinstance(value.get('name'), str) and value['name']
            and type(value.get('size')) is int and value['size'] > 0
            and isinstance(value.get('digest'), str)
            and re.fullmatch(r'sha256:[a-f0-9]{64}', value['digest'])
            and value.get('state') == 'uploaded', 'Private MiniApps asset identity is invalid')
    return {key: value[key] for key in ASSET_KEYS}


def require_private_release(value, transport):
    require(value.get('id') == transport['release_id']
            and value.get('tag_name') == transport['release_tag']
            and value.get('target_commitish') == SOURCE
            and value.get('draft') is True and value.get('published_at') is None,
            'MiniApps transport must remain the exact unpublished private draft')


def current_asset(assets, expected):
    pin = asset_fields(expected)
    matches = [row for row in assets if row.get('id') == pin['id']]
    require(len(matches) == 1 and asset_fields(matches[0]) == pin,
            'Current private MiniApps asset differs from its immutable pin')
    return pin


def validate_packet(packet, config, transport):
    require(packet.get('schema') == 'otzaria.private-miniapps-local-producer/1'
            and packet.get('status') == 'EXACT_ORIGINAL_INPUTS_RETAINED_REQUIRES_ORIGINAL_CONSUMER_ADMISSION'
            and packet.get('producer_repository') == config['producer_repository'] == 'davidpovarsky/hanlin-ai'
            and packet.get('producer_source_sha') == config['producer_source_sha'] == PRODUCER
            and packet.get('producer_origin') == config['producer_origin'] == 'local-mac'
            and packet.get('producer_run_id') is None and config.get('producer_run_id') is None
            and config.get('producer_artifact_name') is None
            and packet.get('producer_native_acceptance_status') == 'INFRA_ERROR'
            and packet.get('consumer_sdk_source_sha') == config['consumer_sdk_source_sha'] == CONSUMER
            and packet.get('controls_source_sha') == SOURCE
            and packet.get('transport_repository') == transport['repository'] == REPOSITORY
            and packet.get('release_id') == transport['release_id']
            and packet.get('release_tag') == transport['release_tag'] and packet.get('draft') is True
            and packet.get('new_native_cases_executed') == 0
            and packet.get('new_signing_acceptance') is False,
            'Private MiniApps packet changed producer, consumer, origin or acceptance scope')
    inputs = packet.get('inputs')
    require(isinstance(inputs, dict) and set(inputs) == set(NAMES),
            'Private MiniApps packet omits an original input role')
    for role, name in NAMES.items():
        pin = asset_fields(inputs[role])
        require(pin['name'] == inputs[role].get('filename') == name,
                'Private MiniApps input has an unexpected filename')
    require(inputs['producer_manifest']['digest'] == 'sha256:' + config['local_producer_manifest']['sha256'],
            'Private MiniApps manifest differs from the original pinned producer')


def download(reference, target):
    pin = asset_fields(reference)
    target = Path(target)
    if target.exists() or target.is_symlink():
        require(target.is_file() and not target.is_symlink()
                and target.stat().st_size == pin['size']
                and 'sha256:' + digest(target) == pin['digest'],
                'Existing private MiniApps input changed')
        return target
    descriptor, temporary = tempfile.mkstemp(prefix='.miniapps-download-', dir=target.parent)
    temporary = Path(temporary)
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            subprocess.run(['gh', 'api', 'repos/' + REPOSITORY + '/releases/assets/' + str(pin['id']),
                            '-H', 'Accept: application/octet-stream'], stdout=stream,
                           check=True, timeout=600)
        require(temporary.stat().st_size == pin['size']
                and 'sha256:' + digest(temporary) == pin['digest'],
                'Private MiniApps input download bytes differ')
        os.link(temporary, target)  # Never overwrite an input that appeared concurrently.
    finally:
        temporary.unlink(missing_ok=True)
    return target


def main():
    require(os.environ.get('GITHUB_ACTIONS') == 'true'
            and os.environ.get('GITHUB_REPOSITORY') == REPOSITORY
            and os.environ.get('RUNNER_OS') == 'macOS'
            and os.environ.get('RUNNER_ARCH') == 'ARM64',
            'This explicit transport route is for the actual hosted Apple consumer')
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    require(head == os.environ.get('EXPECTED_CHECKOUT_SHA') == os.environ.get('GITHUB_SHA'),
            'Private MiniApps transport requires the immutable current app checkout')
    path = runpy.run_path(str(ROOT / 'Scripts/CI/miniapps_producer_routes.py'))['resolve_inputs'](
        ROOT, ROOT / 'Scripts/CI/otzaria-miniapps-native.inputs.json')
    config = json.loads(path.read_bytes())
    routes = runpy.run_path(str(ROOT / 'Scripts/CI/miniapps_private_input_routes.py'))
    routes['selected_input'](os.environ)
    admission = routes['admit'](ROOT, os.environ)
    destination = Path(admission['destination']) if admission is not None else DESTINATION
    transport = config.get('private_producer_transport')
    require(isinstance(transport, dict)
            and transport.get('schema') == 'otzaria.private-miniapps-input-route/1'
            and transport.get('repository') == REPOSITORY
            and type(transport.get('release_id')) is int and transport['release_id'] > 0
            and transport.get('release_tag') == 'otzaria-miniapps-private-inputs-9565-20261129',
            'The exact private MiniApps input transport is not committed')
    require(Path(config['local_producer_manifest']['path']) == destination / NAMES['producer_manifest']
            and Path.home().resolve() == destination.parent
            and destination.resolve(strict=False) == destination,
            'Private MiniApps destination must be the explicit owned hosted input directory')
    release_path = 'repos/' + REPOSITORY + '/releases/' + str(transport['release_id'])
    release = api(release_path)
    require_private_release(release, transport)
    assets = api(release_path + '/assets?per_page=100')
    reference = current_asset(assets, transport['manifest_asset'])
    require(reference['name'] == 'MINIAPPS_PRIVATE_MIRROR.json', 'Unexpected MiniApps transport manifest')
    destination.mkdir(exist_ok=True)
    require(not destination.is_symlink() and destination.is_dir(), 'Private MiniApps input root is aliased')
    packet_path = download(reference, destination / reference['name'])
    packet = json.loads(packet_path.read_bytes())
    validate_packet(packet, config, transport)
    for role, name in NAMES.items():
        download(current_asset(assets, packet['inputs'][role]), destination / name)
    require_private_release(api(release_path), transport)
    receipt = {'schema': 'otzaria.private-miniapps-input-download/1',
               'status': 'EXACT_PRIVATE_INPUTS_DOWNLOADED_REQUIRES_ORIGINAL_ADMISSION',
               'consumer_checkout_sha': head, 'producer_sha': PRODUCER,
               'producer_origin': 'local-mac', 'consumer_sdk_sha': CONSUMER,
               'run_id': os.environ.get('GITHUB_RUN_ID'), 'job': os.environ.get('GITHUB_JOB'),
               'configuration_path': str(path.relative_to(ROOT)),
               'configuration_sha256': digest(path), 'transport_manifest_sha256': digest(packet_path),
               'destination': str(destination), 'inputs': packet['inputs'],
               'native_cases_executed': 0, 'extraction_performed': False,
               'codesign_verified': False, 'original_producer_native_status': 'INFRA_ERROR'}
    if admission is not None:
        receipt['private_input_route'] = admission
    (destination / 'CONSUMER_DOWNLOAD.json').write_text(json.dumps(receipt, sort_keys=True, indent=2) + '\n')
    print(json.dumps(receipt))


if __name__ == '__main__':
    main()
