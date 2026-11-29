#!/usr/bin/env python3
"""Restore a reviewed original hosted SDK from its exact private Maktabah mirror."""
import argparse
from pathlib import Path
import runpy
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SDK = runpy.run_path(str(ROOT / 'Scripts/CI/hq-original-editor-distribution.py'))
HOSTED = runpy.run_path(str(ROOT / 'Scripts/CI/original_editor_hosted_admission.py'))
require = SDK['require']


def download(config, role):
    transport = config['hosted_transport']
    row = transport['assets'][role]
    target = SDK['owned_path'](ROOT, row['path'], build=True)
    target.parent.mkdir(parents=True, exist_ok=True)
    reference = row['mirror']
    if target.exists():
        require(target.is_file() and target.stat().st_size == reference['size']
                and SDK['digest'](target) == reference['digest'][7:],
                'Refusing to overwrite a different hosted SDK input: ' + role)
        return target
    partial = target.with_suffix(target.suffix + '.partial')
    # Failed or interrupted transfers remain distinguishable and are never adopted.
    with partial.open('xb') as output:
        subprocess.run(['gh', 'api', 'repos/' + transport['repository'] + '/releases/assets/' + str(reference['id']),
                        '-H', 'Accept: application/octet-stream'], cwd=ROOT, stdout=output, check=True, timeout=1200)
    require(partial.stat().st_size == reference['size'] and SDK['digest'](partial) == reference['digest'][7:],
            'Private mirror download differs from the original asset: ' + role)
    require(not target.exists(), 'Hosted SDK input destination appeared during download')
    partial.rename(target)
    return target


def transfer(config, evidence):
    HOSTED['validate_configuration'](config)
    observed = HOSTED['committed_json'](ROOT, config['producer_observation'], SDK)
    mirror = HOSTED['current_mirror'](ROOT, config, evidence, SDK)
    # Authenticate the small producer packet before transferring the framework.
    download(config, 'packet')
    packet = HOSTED['read_transported'](ROOT, config, 'packet', SDK)
    HOSTED['validate_producer_metadata'](config, packet, observed)
    for role in sorted(HOSTED['transport_roles'](config) - {'packet', 'framework_archive'}):
        download(config, role)
    qualification = HOSTED['read_transported'](ROOT, config, 'qualification', SDK)
    provenance = HOSTED['validate_provenance'](ROOT, config, qualification, SDK)
    download(config, 'framework_archive')
    return {'provenance': provenance, 'current_private_mirror': mirror}


def restore_staged(config, evidence, transport=None):
    qualification = HOSTED['read_transported'](ROOT, config, 'qualification', SDK)
    provenance = HOSTED['validate_provenance'](ROOT, config, qualification, SDK)
    mirror = (transport['current_private_mirror'] if transport is not None
              else HOSTED['current_mirror'](ROOT, config, evidence, SDK))
    # These are the original exact ZIP/member/mode/inventory predicates. Only
    # the producer metadata and transport differ from the historical routes.
    original = runpy.run_path(str(ROOT / 'Scripts/CI/restore-original-editor-distribution.py'))
    generic = runpy.run_path(str(ROOT / 'Scripts/CI/original_editor_local_admission.py'))
    destination, files = generic['restore_archive'](ROOT, config, SDK, original['zip_members'])
    require(SDK['digest'](destination / 'SourceProvenance/OriginalSource.json') == config['original_source_sha256'],
            'Restored original source differs from the independently transported original receipt')
    require(SDK['read_json'](destination / 'QUALIFICATION.json') == qualification,
            'Restored original qualification differs from its exact hosted sidecar')
    receipt = {
        'status': 'EXACT_HOSTED_ORIGINAL_SDK_PRIVATE_ASSETS_RESTORED',
        'source_sha': config['source_sha'], 'provenance': provenance, 'current_private_mirror': mirror,
        'distribution_root': config['distribution_root'], 'files': len(files),
        'overwritten_inputs': 0, 'native_editor_ui_tests': 0, 'native_stageb_qualified': False,
        'scope': 'TRANSPORT_AND_SOURCE_PROVENANCE_ONLY_ORIGINAL_BINARY_ADMISSION_STILL_REQUIRED',
    }
    SDK['write'](evidence / 'restoration.json', receipt)
    return receipt


def stage(config, evidence):
    return restore_staged(config, evidence, transfer(config, evidence))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument('--admission', required=True)
    args = parser.parse_args()
    path = HOSTED['select_admission'](ROOT, args.admission, SDK)
    config = SDK['read_json'](path)
    evidence = ROOT / 'build/original-editor-hosted-metadata' / config['variant']
    evidence.mkdir(parents=True, exist_ok=True)
    stage(config, evidence)
