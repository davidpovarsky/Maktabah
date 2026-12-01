"""Select three qualified hosted SDK variants without changing original app gates."""
from pathlib import Path
import runpy

SCHEMA = 'otzaria.hosted-original-editor.build-routes/1'
STATUS = 'QUALIFIED_ORIGINAL_SDK_VARIANTS_NOT_APP_ACCEPTANCE'
KIND = 'github-actions-private-release-assets'


def load(root, manifest, api):
    root = Path(root).resolve(strict=True)
    value, manifest_sha = api['committed_json'](root, manifest)
    helper = runpy.run_path(str(api['owned'](root, 'Scripts/CI/original_editor_hosted_admission.py', 'Scripts/CI/')))
    require, variants = api['require'], api['VARIANTS']
    require(value.get('schema') == SCHEMA and value.get('status') == STATUS
            and value.get('producer_kind') == 'github-actions' and value.get('artifact_kind') == 'private-release-asset'
            and set(value.get('routes', {})) == set(variants)
            and helper['hex_digest'](value.get('sdk_source_sha'), 40)
            and helper['hex_digest'](value.get('sdk_source_tree'), 40)
            and helper['hex_digest'](value.get('native_source_tree'), 40)
            and helper['positive'](value.get('run_id')) and value.get('run_attempt') == 1
            and value.get('signing_team_id') == 'NA6HPWARQ2', 'Incomplete explicit hosted three-variant SDK route')
    admitted = {}
    for name, (configuration, platform) in variants.items():
        row = value['routes'][name]
        require(set(row) == {'configuration', 'platform', 'admission_path', 'admission_sha256'}
                and row['configuration'] == configuration and row['platform'] == platform
                and helper['hex_digest'](row['admission_sha256']), 'Malformed hosted build route: ' + name)
        config, digest = api['committed_json'](root, row['admission_path'])
        helper['debug_job'].reject_full_three_route(config)
        helper['validate_configuration'](config)
        require(digest == row['admission_sha256'] and config['variant'] == name
                and config['source_sha'] == value['sdk_source_sha'] and config['source_tree'] == value['sdk_source_tree']
                and config['native_source_tree'] == value['native_source_tree']
                and config['run_id'] == value['run_id'] and config['run_attempt'] == value['run_attempt']
                and config['app_source_binding'] == value.get('app_source_binding')
                and config['configuration'] == configuration and config['platform'] == platform,
                'Hosted route changed original source, native donor, run or app source binding: ' + name)
        if name == 'release-device':
            require(config['signing_team_id'] == value['signing_team_id'], 'Hosted device route changed the signing team')
        admitted[name] = {**row, 'configuration_input': config}
    require(len({row['admission_path'] for row in admitted.values()}) == 3
            and len({row['configuration_input']['job_id'] for row in admitted.values()}) == 3
            and len({row['configuration_input']['archive_path'] for row in admitted.values()}) == 3
            and len({row['configuration_input']['distribution_root'] for row in admitted.values()}) == 3,
            'Hosted SDK variants alias a job, admission, archive or distribution')
    toolchain = admitted['debug-simulator']['configuration_input']['toolchain']
    require(all(row['configuration_input']['toolchain'] == toolchain for row in admitted.values()),
            'Hosted variants were not qualified with the same actual Apple toolchain')
    return {'manifest_path': manifest, 'manifest_sha256': manifest_sha,
        'sdk_source_sha': value['sdk_source_sha'], 'native_source_tree': value['native_source_tree'],
        'signing_team_id': value['signing_team_id'], 'routes': admitted, 'transport_kind': KIND,
        'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
        'native_build_or_runtime_qualified': False}


def stage(root, routes, api, *, cache_root=None):
    require = api['require']
    require(routes.get('transport_kind') == KIND and cache_root is None,
            'Private hosted variants cannot borrow a local-Mac cache identity')
    root = Path(root).resolve(strict=True)
    restorer = runpy.run_path(str(root / 'Scripts/CI/restore-original-editor-hosted-distribution.py'))
    require(restorer['ROOT'].resolve() == root, 'Hosted transport loaded from another checkout')
    result = {}
    # Sequential transfers keep each actual archive bound to its own private
    # source/mirror receipt and avoid concurrent multi-GB download spikes.
    for name, row in routes['routes'].items():
        evidence = root / 'build/original-editor-hosted-metadata' / name
        evidence.mkdir(parents=True, exist_ok=True)
        proof = restorer['transfer'](row['configuration_input'], evidence)
        receipt = evidence / 'staging.json'
        restorer['SDK']['write'](receipt, {
            'status': 'EXACT_HOSTED_PRIVATE_ASSETS_STAGED_RESTORATION_PENDING',
            'admission_sha256': row['admission_sha256'], **proof,
            'native_build_or_runtime_qualified': False,
        })
        result[name] = {'admission_sha256': row['admission_sha256'],
            'archive_sha256': row['configuration_input']['archive_sha256'],
            'staging_receipt': {'path': receipt.relative_to(root).as_posix(), **api['record'](receipt)},
            'producer_identity_rewritten': False}
    return {'status': 'EXACT_HOSTED_ORIGINAL_SDK_VARIANTS_STAGED',
        'routes_manifest_sha256': routes['manifest_sha256'], 'routes': result,
        'native_build_or_runtime_qualified': False}


def restore(root, routes, evidence, api):
    root = Path(root).resolve(strict=True)
    restorer = runpy.run_path(str(root / 'Scripts/CI/restore-original-editor-hosted-distribution.py'))
    api['require'](routes.get('transport_kind') == KIND and restorer['ROOT'].resolve() == root,
                   'Wrong hosted restore owner or transport')
    for name, route in routes['routes'].items():
        directory = Path(evidence) / ('transport-' + name)
        directory.mkdir(parents=True, exist_ok=True)
        restorer['restore_staged'](route['configuration_input'], directory)
