"""Admit an exact hosted original SDK through a separately identified private mirror.

The original GitHub run and release assets retain their identities. A committed
observation captures authenticated producer metadata after completion; the
consumer checks the mirror's actual private state and every transported byte.
This adapter grants no application UI, physical-device or release acceptance.
"""
from datetime import datetime
import json
from pathlib import Path, PurePosixPath
import re
import runpy
import subprocess

REPOSITORY = 'davidpovarsky/anytype-swift'
MIRROR_REPOSITORY = 'davidpovarsky/Maktabah'
BRANCH = 'codex/otzaria-wave1-sdk-shared-deps-20261129'
WORKFLOW = '.github/workflows/otzaria-current-original-sdk.yml'
INPUT_SCHEMA = 'otzaria.hosted-original-editor-input/1'
PACKET_SCHEMA = 'otzaria.private-qualified-original-sdk/1'
OBSERVATION_SCHEMA = 'otzaria.hosted-sdk-producer-observation/1'
MIRROR_SCHEMA = 'otzaria.private-sdk-mirror/1'
PUBLIC_CONTRACT = 'e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3'
NATIVE_SOURCE = '04e0ab2c916542597a40f3a84669cee7fc44d529'
NATIVE_RUN = '46259857756'
COMPILER_BASELINE = 'c8ebfb37bf153e15f02d1d8f6e399e2cb5d8496a'
COMPILER_MANIFEST_BYTES = 1899
COMPILER_SOURCE_REVIEW = {
    'schema': 'otzaria.original-sdk-pasteboard-read-options-adoption/1',
    'status': 'EXACT_PRIVATE_COMPILER_SOURCE_CORRECTION_ONLY',
    'manifest_path': 'Tools/OriginalEditor/HostedSDK/pasteboard-read-options-source.json',
    'manifest_sha256': 'dc74f2b80da5dd284da8f5fe10707ab75cd2195f98da8dc4ec9ce9d4f349614b',
    'path': 'Anytype/Sources/ServiceLayer/Block/Pastboard/PasteboardHelper.swift',
    'before': {'bytes': 6271, 'git_blob': 'e7d115cd681318953bc669a436b72a730114f7ea',
               'sha256': '0eee42f7036e43d74d82088b2bd21696dc3b248f4430e4c9dfc887bbbc1a60d9'},
    'after': {'bytes': 6270, 'git_blob': 'fd8185decb9bce1a3662c5ecca19bbbe4e68c467',
              'sha256': '2a3bae8d19d907dae93550c4573cb1587a7b6c2aa25ae34801d6055f62359d00'},
    'original_sources_tree': '7916d6987efd2e877b547f965c77d6351dba7f5a',
    'current_sources_tree': '51f4bc0d1ab6c77c8429d66e805db66d4f656a4a',
    'public_host_contract_sha256': PUBLIC_CONTRACT,
    'generated_source_changes': 0, 'native_abi_input_changes': 0,
    'public_facade_changes': 0, 'native_builds_replayed': 0,
    'sdk_acceptance': False, 'host_acceptance': False,
}
ASSET_FIELDS = ('id', 'name', 'size', 'digest', 'state')
INPUT_ROLES = {'framework_archive', 'framework_distribution', 'qualification',
               'original_source', 'hanlin_source', 'source_before', 'source_after', 'public_host_contract'}
TRANSPORT_ROLES = INPUT_ROLES | {'packet', 'raw_output_retention'}
RELEASE_ROLES = {'production_input', 'release_execution', 'debug_producer_context', 'debug_qualification', 'native_adoption'}
PRODUCTION_SCHEMA = 'otzaria.original-editor.production-input/1'
QUALIFIED = 'ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS'
VARIANTS = {
    'debug-simulator': {
        'schema': 3, 'configuration': 'Debug', 'platform': 'iphonesimulator',
        'job_name': 'original-editor-framework', 'packet_status': 'PASS_ORIGINAL_DEBUG_SDK',
        'packet_scope': 'DEBUG_SIMULATOR_ORIGINAL_FRAMEWORK_PREREQUISITES_ONLY',
        'qualification_status': QUALIFIED,
        'required_steps': ['Verify actual original Apple toolchain',
                           'Restore qualified native input and execute the full original SDK'],
    },
    'release-simulator': {
        'schema': PRODUCTION_SCHEMA, 'configuration': 'Release', 'platform': 'iphonesimulator',
        'job_name': 'original-editor-release-iphonesimulator', 'packet_status': 'PASS_ORIGINAL_RELEASE_SIMULATOR_SDK',
        'packet_scope': 'RELEASE_IPHONESIMULATOR_ORIGINAL_FRAMEWORK_PREREQUISITES_ONLY',
        'qualification_status': QUALIFIED,
        'required_steps': ['Verify actual original Apple toolchain',
                           'Compile and qualify the original Release framework and external consumer'],
    },
    'release-device': {
        'schema': PRODUCTION_SCHEMA, 'configuration': 'Release', 'platform': 'iphoneos',
        'job_name': 'original-editor-release-iphoneos', 'packet_status': 'PASS_ORIGINAL_RELEASE_DEVICE_SDK',
        'packet_scope': 'RELEASE_IPHONEOS_ORIGINAL_FRAMEWORK_PREREQUISITES_ONLY',
        'qualification_status': 'ACTUAL_ORIGINAL_RELEASE_DEVICE_BUILD_LINK_API_PLATFORM_PASS',
        'required_steps': ['Verify actual original Apple toolchain',
                           'Compile and qualify the original Release framework and external consumer'],
    },
}
_RUNNER_ROUTE_API = None


def require(value, message):
    if not value:
        raise RuntimeError(message)


def positive(value):
    return type(value) is int and value > 0


def hex_digest(value, count=64):
    return isinstance(value, str) and re.fullmatch('[a-f0-9]{' + str(count) + '}', value)


def runner_route_api():
    global _RUNNER_ROUTE_API
    if _RUNNER_ROUTE_API is None:
        _RUNNER_ROUTE_API = runpy.run_path(str(Path(__file__).with_name('original_sdk_runner_route.py')))
    return _RUNNER_ROUTE_API


def configured_runner_route(config):
    if 'runner_route' not in config:
        return None
    route = config['runner_route']
    require(isinstance(route, dict) and route.get('job_name') == config.get('job_name'),
            'Committed dedicated SDK route is missing or names another job')
    runner_route_api()['validate_runner_descriptor'](route.get('descriptor'),
        repository_id=config.get('repository_id'))
    return route


def require_matching_runner_routes(route, *records):
    require(all(isinstance(record, dict) and (
        ('runner_route' not in record) if route is None else record.get('runner_route') == route)
        for record in records), 'Original SDK records disagree on the actual runner route')


def validate_job_runner(config, route, job, *, job_name, source_inputs=None):
    reviewed = configured_runner_route(config)
    return runner_route_api()['validate_runner_identity'](route, job,
        job_name=job_name, repository_id=config['repository_id'],
        reviewed_descriptor=reviewed['descriptor'] if reviewed is not None else None,
        source_inputs=source_inputs)


def exact_asset(value):
    require(isinstance(value, dict) and set(value) == set(ASSET_FIELDS)
            and positive(value['id']) and positive(value['size'])
            and isinstance(value['name'], str) and re.fullmatch(r'[A-Za-z0-9._-]+', value['name'])
            and isinstance(value['digest'], str) and re.fullmatch(r'sha256:[a-f0-9]{64}', value['digest'])
            and value['state'] == 'uploaded', 'Malformed immutable private release asset')
    return value


def asset_reference(value):
    require(isinstance(value, dict) and set(ASSET_FIELDS) <= set(value), 'Missing private asset metadata')
    return exact_asset({key: value[key] for key in ASSET_FIELDS})


def relative_path(value, *, build=False):
    require(isinstance(value, str) and re.fullmatch(r'[A-Za-z0-9_./+-]+', value), 'Malformed hosted input path')
    path = PurePosixPath(value)
    require(path.parts and not path.is_absolute() and '..' not in path.parts
            and path.as_posix() == value and path.as_posix() != '.'
            and (not build or path.parts[0] == 'build'), 'Unsafe hosted input path')
    return path


def input_roles(config):
    return INPUT_ROLES | (RELEASE_ROLES if config.get('schema') == PRODUCTION_SCHEMA else set())


def transport_roles(config):
    return input_roles(config) | {'packet', 'raw_output_retention'} | (
        {'debug_packet'} if config.get('schema') == PRODUCTION_SCHEMA else set())


def validate_configuration(config):
    require(config.get('hosted_input_schema') == INPUT_SCHEMA
            and config.get('producer_kind') == 'github-actions'
            and config.get('artifact_kind') == 'private-release-asset'
            and config.get('repository') == REPOSITORY, 'Wrong explicit hosted SDK input route')
    variant = VARIANTS.get(config.get('variant'))
    require(variant is not None and all(config.get(key) == variant[key] for key in
            ('schema', 'configuration', 'platform', 'job_name'))
            and config.get('architectures') == ['arm64'], 'Unreviewed hosted SDK platform or configuration')
    require(not ({'artifact_id', 'framework_artifact', 'evidence_artifact', 'local_execution',
                  'local_execution_sha256', 'local_receipts', 'runtime_qualification_producer'} & set(config)),
            'Hosted private assets cannot borrow Actions-artifact or local-execution identities')
    require(all(positive(config.get(key)) for key in ('repository_id', 'run_id', 'run_attempt', 'job_id', 'archive_bytes'))
            and config['run_attempt'] == 1 and config.get('head_branch') == BRANCH
            and config.get('workflow_path') == WORKFLOW
            and hex_digest(config.get('source_sha'), 40) and hex_digest(config.get('source_tree'), 40)
            and hex_digest(config.get('native_source_tree'), 40),
            'Unfinalized hosted source/run/job identity')
    configured_runner_route(config)
    for name in ('archive_sha256', 'distribution_manifest_sha256', 'qualification_sha256',
                 'original_source_sha256', 'hanlin_source_sha256'):
        require(hex_digest(config.get(name)), 'Unfinalized hosted SDK digest: ' + name)
    require(config.get('public_host_contract_sha256') == PUBLIC_CONTRACT,
            'Hosted SDK requires its exact complete reviewed public contract')
    toolchain = config.get('toolchain', {})
    require(toolchain.get('xcode') == 'Xcode 27.0\nBuild version 27A266a'
            and toolchain.get('sdk_version') == '27.0'
            and isinstance(toolchain.get('swift'), str) and toolchain['swift'], 'Unfrozen hosted Apple toolchain')
    require(isinstance(config.get('shared_runtime'), dict)
            and config['shared_runtime'].get('kind') == 'original-shared-implementations/1',
            'Hosted input omits original shared-runtime admission')
    binding = config.get('app_source_binding', {})
    require(set(binding) == {'manifest', 'sha256'}
            and binding['manifest'] == 'Scripts/CI/final-integration-source.inputs.json'
            and hex_digest(binding['sha256']), 'Hosted input lacks its current app source binding')
    observed = config.get('producer_observation', {})
    require(set(observed) == {'path', 'bytes', 'sha256'} and positive(observed['bytes'])
            and observed['bytes'] <= 16 * 1024**2 and hex_digest(observed['sha256'])
            and relative_path(observed['path']).parts[:2] == ('Scripts', 'CI')
            and observed['path'].endswith('.json'), 'Missing committed original producer observation')
    transport = config.get('hosted_transport', {})
    require(transport.get('schema') == MIRROR_SCHEMA and transport.get('repository') == MIRROR_REPOSITORY
            and positive(transport.get('release_id')) and transport.get('draft') is True
            and isinstance(transport.get('tag_name'), str) and transport['tag_name']
            and hex_digest(transport.get('target_commitish'), 40)
            and set(transport.get('assets', {})) == transport_roles(config),
            'Missing exact private mirror transport')
    paths, source_ids, mirror_ids = [], [], []
    for role, row in transport['assets'].items():
        require(set(row) == {'source', 'mirror', 'path'}, 'Malformed mirror mapping: ' + role)
        source, mirror = exact_asset(row['source']), exact_asset(row['mirror'])
        require(source['size'] == mirror['size'] and source['digest'] == mirror['digest'],
                'Mirror changes original SDK bytes: ' + role)
        paths.append(relative_path(row['path'], build=True))
        source_ids.append(source['id'])
        mirror_ids.append(mirror['id'])
        if role != 'framework_archive':
            require(source['size'] <= 16 * 1024**2, 'Oversized hosted JSON sidecar: ' + role)
    require(len(set(paths)) == len(paths) and len(set(source_ids)) == len(source_ids)
            and len(set(mirror_ids)) == len(mirror_ids), 'Aliased hosted source, mirror or destination')
    destination = relative_path(config['distribution_root'], build=True)
    require(all(not path.is_relative_to(destination) and not destination.is_relative_to(path)
                and not any(other != path and path.is_relative_to(other) for other in paths) for path in paths),
            'Hosted distribution and input destinations overlap')
    aliases = {'framework_archive': ('archive_path', 'archive_sha256'),
               'framework_distribution': ('distribution_manifest_path', 'distribution_manifest_sha256'),
               'hanlin_source': ('hanlin_source_path', 'hanlin_source_sha256')}
    for role, (path_key, sha_key) in aliases.items():
        row = transport['assets'][role]
        require(config.get(path_key) == row['path'] and config[sha_key] == row['source']['digest'][7:],
                'Hosted input aliases disagree: ' + role)
    require(config['archive_bytes'] == transport['assets']['framework_archive']['source']['size'],
            'Hosted archive size aliases disagree')
    for role, key in [('qualification', 'qualification_sha256'), ('original_source', 'original_source_sha256'),
                      ('public_host_contract', 'public_host_contract_sha256')]:
        require(transport['assets'][role]['source']['digest'] == 'sha256:' + config[key],
                'Hosted sidecar digest aliases disagree: ' + role)
    if config['schema'] == PRODUCTION_SCHEMA:
        require(config.get('control_sha') == config['source_sha'] and hex_digest(config.get('native_source_tree'), 40)
                and config.get('hosted_execution_sha256') == transport['assets']['release_execution']['source']['digest'][7:]
                and isinstance(config.get('distribution_files'), dict) and config['distribution_files']
                and isinstance(config.get('hosted_receipts'), dict), 'Incomplete exact hosted Release producer facts')
        if config['platform'] == 'iphoneos':
            require(config.get('signing_team_id') == 'NA6HPWARQ2', 'Release SDK changed its original app signing team')
    return variant


def committed_json(root, reference, api):
    path = api['owned_path'](root, reference['path'])
    require(path.is_file() and path.stat().st_size == reference['bytes'] and api['digest'](path) == reference['sha256'],
            'Committed hosted observation bytes differ')
    require(path.read_bytes() == subprocess.check_output(['git', 'show', 'HEAD:' + reference['path']], cwd=root, timeout=60),
            'Hosted observation is not the exact reviewed Git object')
    return api['read_json'](path)


def timestamp(value):
    require(isinstance(value, str), 'Missing authenticated asset/job timestamp')
    result = datetime.fromisoformat(value.replace('Z', '+00:00'))
    require(result.tzinfo is not None, 'Ambiguous authenticated asset/job timestamp')
    return result


def validate_producer_metadata(config, packet, observed):
    variant = validate_configuration(config)
    require(observed.get('schema') == OBSERVATION_SCHEMA
            and observed.get('observation_kind') == 'AUTHENTICATED_GITHUB_API',
            'Producer metadata lacks its explicit retained observation boundary')
    repository, run, job, release = (observed.get(key, {}) for key in ('repository', 'run', 'job', 'release'))
    require(repository.get('full_name') == REPOSITORY and repository.get('id') == config['repository_id'],
            'Original producer repository differs')
    require(run.get('id') == config['run_id'] and run.get('run_attempt') == 1
            and run.get('head_sha') == run.get('head_commit', {}).get('id') == config['source_sha']
            and run.get('head_branch') == BRANCH and run.get('path') == WORKFLOW and run.get('event') == 'push'
            and run.get('status') == 'completed' and run.get('conclusion') == 'success'
            and all(run.get(key, {}).get('full_name') == REPOSITORY
                    and run[key].get('id') == config['repository_id'] for key in ('repository', 'head_repository')),
            'Original hosted run is not the exact successful owned push')
    identity = {'id': config['job_id'], 'run_id': config['run_id'], 'run_attempt': 1,
                'head_sha': config['source_sha'], 'head_branch': BRANCH, 'name': config['job_name']}
    require(all(job.get(key) == value for key, value in identity.items())
            and job.get('status') == 'completed' and job.get('conclusion') == 'success',
            'Original SDK job is not its completed hosted Apple execution')
    route = configured_runner_route(config)
    require_matching_runner_routes(route, packet, observed)
    validate_job_runner(config, route, job, job_name=config['job_name'])
    for name in variant['required_steps']:
        rows = [row for row in job.get('steps', []) if row.get('name') == name]
        require(len(rows) == 1 and rows[0].get('status') == 'completed' and rows[0].get('conclusion') == 'success',
                'Required original SDK step did not succeed: ' + name)
    require(packet.get('schema') == PACKET_SCHEMA and packet.get('status') == variant['packet_status']
            and packet.get('scope') == variant['packet_scope']
            and packet.get('producer_kind') == 'github-actions' and packet.get('artifact_kind') == 'private-release-asset'
            and all(packet.get(key) == config[key] for key in
                    ('repository', 'source_sha', 'source_tree', 'head_branch', 'workflow_path', 'run_id', 'run_attempt', 'job_name'))
            and packet.get('archive_format') == 'zip' and packet.get('archive_root') == '.'
            and packet.get('configuration') == config['configuration'] + '-Anytype'
            and packet.get('platform') == config['platform']
            and packet.get('full_sdk_accepted') is True and packet.get('editor_ui_accepted') is False
            and packet.get('release_device_accepted') is (config['variant'] == 'release-device')
            and (config['schema'] != PRODUCTION_SCHEMA
                 or packet.get('release_simulator_accepted') is (config['variant'] == 'release-simulator'))
            and set(packet.get('inputs', {})) == input_roles(config),
            'Private packet does not bind the exact complete original SDK variant')
    require(all(packet.get('job', {}).get(key) == value for key, value in identity.items()),
            'Producer packet borrows another job identity')
    require(positive(release.get('id')) and release.get('id') == packet.get('release_id')
            and release.get('draft') is True and packet.get('draft') is True and release.get('published_at') is None,
            'Original SDK transport was not observed as a private draft')
    required = {**packet['inputs'], 'packet': observed.get('packet_asset'),
                'raw_output_retention': packet.get('raw_output_retention')}
    assets = release.get('assets', [])
    for role, reference in required.items():
        reference = exact_asset(reference)
        require(config['hosted_transport']['assets'][role]['source'] == reference,
                'Mirror mapping changed the original source asset: ' + role)
        found = [row for row in assets if row.get('id') == reference['id']]
        require(len(found) == 1 and asset_reference(found[0]) == reference,
                'Original private asset lacks authenticated metadata: ' + role)
        require(timestamp(job['started_at']) <= timestamp(found[0].get('created_at')) <= timestamp(job['completed_at']),
                'Original SDK asset was created outside its successful job: ' + role)
    require(packet.get('native_source_sha') == NATIVE_SOURCE and str(packet.get('native_run_id')) == NATIVE_RUN,
            'Hosted SDK packet relabels its actual original native donor')
    return {'source_repository': REPOSITORY, 'source_release_id': release['id'],
            'source_run_id': config['run_id'], 'source_job_id': config['job_id'],
            'source_observation': config['producer_observation'], 'native_stageb_qualified': False,
            **({'runner_route': route} if route is not None else {})}


def validate_mirror_metadata(config, release, assets):
    transport = config['hosted_transport']
    require(release.get('id') == transport['release_id'] and release.get('draft') is True
            and release.get('published_at') is None and release.get('tag_name') == transport['tag_name']
            and release.get('target_commitish') == transport['target_commitish'],
            'Actual SDK mirror is not its exact private draft')
    for role, row in transport['assets'].items():
        found = [value for value in assets if value.get('id') == row['mirror']['id']]
        require(len(found) == 1 and asset_reference(found[0]) == row['mirror'],
                'Actual private mirror asset differs: ' + role)
    return {'repository': transport['repository'], 'release_id': transport['release_id'],
            'draft': True, 'assets': {key: row['mirror'] for key, row in transport['assets'].items()}}


def current_mirror(root, config, evidence, api):
    transport = config['hosted_transport']
    endpoint = 'repos/' + transport['repository'] + '/releases/' + str(transport['release_id'])
    def fetch(arguments):
        raw = subprocess.check_output(['gh', 'api', *arguments], cwd=root, timeout=90)
        return json.loads(raw)
    release = fetch([endpoint])
    pages = fetch([endpoint + '/assets?per_page=100', '--paginate', '--slurp'])
    require(isinstance(pages, list) and all(isinstance(page, list) for page in pages), 'Malformed mirror asset pages')
    assets = [value for page in pages for value in page]
    receipt = validate_mirror_metadata(config, release, assets)
    api['write'](Path(evidence) / 'current-private-mirror.json', {'release': release, 'assets': assets, 'binding': receipt})
    return receipt


def read_transported(root, config, role, api):
    row = config['hosted_transport']['assets'][role]
    path = api['owned_path'](root, row['path'], build=True)
    require(path.is_file() and path.stat().st_size == row['source']['size']
            and api['digest'](path) == row['source']['digest'][7:], 'Transported original SDK bytes differ: ' + role)
    return api['read_json'](path)


def validate_raw_retention(config, packet, retained, observed):
    require(retained.get('schema') == 'otzaria.private-original-sdk-transport/1'
            and retained.get('source_sha') == config['source_sha'] and str(retained.get('run_id')) == str(config['run_id'])
            and retained.get('release_id') == packet['release_id'] and retained.get('draft') is True
            and retained.get('scope') == ('ACTUAL_ORIGINAL_RELEASE_SDK_OUTPUTS_WITH_SEPARATE_QUALIFICATION'
                    if config['schema'] == PRODUCTION_SCHEMA else 'ACTUAL_ORIGINAL_DEBUG_SDK_OUTPUTS_WITH_SEPARATE_QUALIFICATION')
            and retained.get('acceptance_inferred') is False and hex_digest(retained.get('index_sha256'))
            and positive(retained.get('file_count')) and positive(retained.get('uncompressed_bytes'))
            and isinstance(retained.get('parts'), list) and retained['parts'],
            'Original complete raw SDK evidence retention is missing')
    ids, size = set(), 0
    for reference in retained['parts']:
        reference = exact_asset(reference)
        require(reference['id'] not in ids, 'Aliased original raw SDK retention part')
        ids.add(reference['id'])
        rows = [row for row in observed['release']['assets'] if row.get('id') == reference['id']]
        require(len(rows) == 1 and asset_reference(rows[0]) == reference, 'Original raw evidence part is not pinned')
        size += reference['size']
    require(size == retained.get('compressed_bytes'), 'Raw SDK retention size does not equal its exact parts')


def validate_private_compiler_source(config, before, heart):
    """Admit the exact reviewed ReadOptions literal, keeping both real baselines."""
    source = before.get('generated_import_source', {}).get('compiler_compatibility_source_adoption', {})
    native = heart.get('reviewed_private_compiler_source_adoption', {})
    for record, baseline in ((source, COMPILER_BASELINE), (native, NATIVE_SOURCE)):
        require(isinstance(record, dict)
                and set(record) == set(COMPILER_SOURCE_REVIEW) | {'original_source', 'current_source', 'verified_source_files'}
                and all(record.get(key) == value for key, value in COMPILER_SOURCE_REVIEW.items())
                and record.get('original_source') == baseline and record.get('current_source') == config['source_sha']
                and positive(record.get('verified_source_files'))
                and all(type(record.get(key)) is int and record[key] == 0 for key in
                        ('generated_source_changes', 'native_abi_input_changes', 'public_facade_changes', 'native_builds_replayed'))
                and record.get('sdk_acceptance') is False and record.get('host_acceptance') is False,
                'Private compiler correction differs from its exact reviewed source or native baseline')
    require(source['verified_source_files'] == native['verified_source_files']
            and before.get('original_trees', {}).get('Anytype/Sources') == COMPILER_SOURCE_REVIEW['current_sources_tree']
            and config['public_host_contract_sha256'] == PUBLIC_CONTRACT,
            'Private compiler correction does not bind the complete current original source tree')
    manifest = before.get('source_inputs', {}).get(COMPILER_SOURCE_REVIEW['manifest_path'], {})
    require(manifest.get('sha256') == COMPILER_SOURCE_REVIEW['manifest_sha256']
            and type(manifest.get('bytes')) is int and manifest['bytes'] == COMPILER_MANIFEST_BYTES,
            'Private compiler review manifest is not an exact actual compiled source input')


def validate_source_qualification(config, qualification, before, after, original, api):
    identity = qualification.get('execution_identity', {})
    require(identity.get('producer_kind') == 'github-actions' and identity.get('source_sha') == config['source_sha']
            and identity.get('run_id') == str(config['run_id']) and identity.get('run_attempt') == '1'
            and not ({'local_execution', 'local_execution_sha256'} & set(identity)),
            'Qualification does not retain its actual hosted execution identity')
    require(before == after and before.get('status') == 'SOURCE_BOUND_FRAMEWORK_RUNTIME_NOT_RUN'
            and before.get('head_sha') == config['source_sha'] and before.get('execution_identity') == identity
            and original.get('application_source') == config['source_sha']
            and original.get('original_trees') == before.get('original_trees')
            and before.get('public_host_contract_sha256') == config['public_host_contract_sha256']
            and config['public_host_contract_sha256'] in api['REVIEWED_PUBLIC_HOST_CONTRACTS'],
            'Exact hosted source, public contract or before/after closure changed')
    route = configured_runner_route(config)
    if route is not None:
        runner_route_api()['validate_runner_descriptor'](route['descriptor'],
            repository_id=config['repository_id'], source_inputs=before.get('source_inputs', {}))
    transition = before.get('generated_import_source', {}).get('shared_torah_dependency_adoption', {})
    require(transition.get('current_source') == config['source_sha']
            and transition.get('after_revision') == '414e0d3e95d53509381d233a23fcdd28ef24167a'
            and transition.get('unchanged_package_pins') == 66 and transition.get('native_abi_input_changes') == 0
            and transition.get('generated_source_changes') == 0 and transition.get('sdk_acceptance') is False,
            'Hosted source lacks the exact shared Torah dependency transition')
    heart = qualification.get('heart', {})
    require(heart.get('schema') == 'otzaria.hosted-original-native-sdk-adoption/1' and heart.get('status') == 'PASS'
            and heart.get('app_source_sha') == config['source_sha'] and heart.get('producer_kind') == 'github-actions'
            and heart.get('native_producer_source_sha') == NATIVE_SOURCE
            and heart.get('native_producer_run_id') == NATIVE_RUN
            and heart.get('native_producer_identity', {}).get('producer_kind') == 'github-actions'
            and heart.get('native_producer_identity', {}).get('source_sha') == NATIVE_SOURCE
            and heart['native_producer_identity'].get('run_id') == NATIVE_RUN
            and heart['native_producer_identity'].get('run_attempt') == '1'
            and heart.get('native_qualification', {}).get('status') == 'PASS'
            and heart['native_qualification'].get('native_source_tree') == config['native_source_tree']
            and heart.get('original_native_qualification', {}).get('native_qualification') == heart['native_qualification']
            and heart.get('native_receipts_modified') is False and heart.get('native_builds_replayed') == 0
            and heart.get('generated_files_verified') == 733 and heart.get('generated_files_written') == 0
            and heart.get('full_sdk_accepted') is False and heart.get('editor_ui_accepted') is False,
            'SDK lost its separate original native producer qualification')
    manifest = before.get('source_inputs', {}).get('Tools/OriginalEditor/HostedSDK/native-producer.json', {})
    require(hex_digest(heart.get('native_receipt_sha256')) and hex_digest(heart.get('adoption_receipt_sha256'))
            and hex_digest(heart.get('native_manifest_sha256')) and manifest.get('sha256') == heart['native_manifest_sha256'],
            'Native donor manifest is not bound to the actual compiled source observation')
    validate_private_compiler_source(config, before, heart)
    require(qualification.get('status') == QUALIFIED and qualification.get('phase') == 'COMPLETE'
            and qualification.get('source_sha') == config['source_sha']
            and str(qualification.get('run_id')) == str(config['run_id']) and str(qualification.get('run_attempt')) == '1'
            and qualification.get('original_framework_build') == 'PASS' and qualification.get('external_consumer_build') == 'PASS'
            and qualification.get('same_toolchain_only') is True and type(qualification.get('native_editor_ui_tests')) is int
            and qualification['native_editor_ui_tests'] == 0
            and qualification.get('swift') == config['toolchain']['swift']
            and qualification.get('sdk') == config['toolchain']['sdk_version']
            and qualification.get('shared_runtime_ownership', {}).get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS',
            'Hosted transport cannot qualify an unfinished framework or award native app UI credit')
    observations = qualification.get('verified_runtime_observations', [])
    require(len(observations) == 2 and {row.get('language') for row in observations} == {'en', 'he'}
            and all(row.get('status') == 'ACTUAL_IMPORT_LINK_RESOURCE_RUNTIME_PASS' for row in observations),
            'Hosted original external resource observations did not both execute')
    return heart


def validate_release_qualification(config, qualification, before, after, original, values, observed, api):
    """Keep Debug source facts, Release job identity and native donor identity separate."""
    debug, context, execution, production, native = (values[key] for key in
        ('debug_qualification', 'debug_producer_context', 'release_execution', 'production_input', 'native_adoption'))
    heart = validate_source_qualification(config, debug, before, after, original, api)
    api['require_compiled_host_api'](debug, admission_schema=3, public_contract_sha256=config['public_host_contract_sha256'])
    assets = config['hosted_transport']['assets']
    source_sha = lambda role: assets[role]['source']['digest'][7:]
    debug_job = observed.get('debug_job', {})
    require(context.get('schema') == 'otzaria.actual-hosted-debug-sdk-producer/1'
            and context.get('source_sha') == config['source_sha'] and context.get('run_id') == config['run_id']
            and context.get('run_attempt') == 1 and context.get('packet_status') == 'PASS_ORIGINAL_DEBUG_SDK'
            and context.get('source_before_sha256') == source_sha('source_before')
            and context.get('qualification_sha256') == source_sha('debug_qualification')
            and hex_digest(context.get('raw_retention_sha256')) and context.get('native_tests_replayed') == 0
            and context.get('job') == debug_job and positive(debug_job.get('id'))
            and debug_job.get('id') != config['job_id'] and debug_job.get('name') == 'original-editor-framework'
            and debug_job.get('run_id') == config['run_id'] and debug_job.get('run_attempt') == 1
            and debug_job.get('head_sha') == config['source_sha'] and debug_job.get('head_branch') == BRANCH
            and debug_job.get('status') == 'completed' and debug_job.get('conclusion') == 'success'
            and timestamp(debug_job['completed_at']) <= timestamp(observed['job']['started_at']),
            'Release prerequisite is not the same-source completed original Debug job')
    route = configured_runner_route(config)
    debug_route = context.get('runner_route')
    require((route is None) == (debug_route is None),
            'Release and its original Debug prerequisite use different runner routes')
    require_matching_runner_routes(debug_route, context, values['debug_packet'])
    validate_job_runner(config, debug_route, debug_job, job_name='original-editor-framework',
                        source_inputs=before.get('source_inputs', {}))
    require_matching_runner_routes(route, execution, production)
    validate_job_runner(config, route, observed.get('job', {}), job_name=config['job_name'],
                        source_inputs=before.get('source_inputs', {}))
    for name in VARIANTS['debug-simulator']['required_steps']:
        steps = [row for row in debug_job.get('steps', []) if row.get('name') == name]
        require(len(steps) == 1 and steps[0].get('status') == 'completed' and steps[0].get('conclusion') == 'success',
                'Actual Debug prerequisite step did not pass: ' + name)
    packet_asset = exact_asset(context.get('packet_asset'))
    records = [row for row in observed['release']['assets'] if row.get('id') == packet_asset['id']]
    require(len(records) == 1 and asset_reference(records[0]) == packet_asset
            and timestamp(debug_job['started_at']) <= timestamp(records[0]['created_at']) <= timestamp(debug_job['completed_at']),
            'Release lost its separately retained original Debug packet')
    debug_packet = values['debug_packet']
    require(assets['debug_packet']['source'] == packet_asset
            and debug_packet.get('schema') == PACKET_SCHEMA and debug_packet.get('status') == 'PASS_ORIGINAL_DEBUG_SDK'
            and debug_packet.get('scope') == VARIANTS['debug-simulator']['packet_scope']
            and debug_packet.get('producer_kind') == 'github-actions' and debug_packet.get('artifact_kind') == 'private-release-asset'
            and all(debug_packet.get(key) == config[key] for key in
                    ('repository', 'source_sha', 'source_tree', 'head_branch', 'workflow_path', 'run_id', 'run_attempt'))
            and debug_packet.get('job_name') == 'original-editor-framework'
            and debug_packet.get('configuration') == 'Debug-Anytype' and debug_packet.get('platform') == 'iphonesimulator'
            and debug_packet.get('full_sdk_accepted') is True and debug_packet.get('editor_ui_accepted') is False
            and debug_packet.get('release_device_accepted') is False
            and debug_packet.get('release_id') == observed['release']['id'] and debug_packet.get('draft') is True
            and set(debug_packet.get('inputs', {})) == INPUT_ROLES
            and all(debug_packet.get('job', {}).get(key) == debug_job.get(key) for key in
                    ('id', 'run_id', 'run_attempt', 'head_sha', 'head_branch', 'name')),
            'Release predecessor packet is not the actual same-source original Debug producer')
    for role, copied_role in [('qualification', 'debug_qualification'), ('source_before', 'source_before'),
                              ('source_after', 'source_after'), ('public_host_contract', 'public_host_contract')]:
        original_asset, copied = exact_asset(debug_packet['inputs'][role]), assets[copied_role]['source']
        require(all(original_asset[key] == copied[key] for key in ('size', 'digest')),
                'Release copied a different original Debug prerequisite: ' + role)
    debug_retained = exact_asset(debug_packet.get('raw_output_retention'))
    require(debug_retained['digest'][7:] == context['raw_retention_sha256'], 'Original Debug raw evidence identity changed')
    for reference in [*debug_packet['inputs'].values(), debug_retained]:
        reference = exact_asset(reference)
        rows = [row for row in observed['release']['assets'] if row.get('id') == reference['id']]
        require(len(rows) == 1 and asset_reference(rows[0]) == reference
                and timestamp(debug_job['started_at']) <= timestamp(rows[0]['created_at']) <= timestamp(debug_job['completed_at']),
                'An original Debug prerequisite asset lost its authenticated job binding')
    require(execution.get('schema') == 'otzaria.original-editor.hosted-release-execution/1'
            and execution.get('repository') == REPOSITORY and execution.get('execution_id') == str(config['run_id'])
            and execution.get('source_sha') == execution.get('control_sha') == config['source_sha']
            and execution.get('source_tree') == execution.get('control_tree') == config['source_tree']
            and execution.get('configuration') == 'Release-Anytype' and execution.get('platform') == config['platform']
            and execution.get('github_job_id') == config['job_id'] and execution.get('github_job_name') == config['job_name']
            and execution.get('architectures') == ['arm64'] and execution.get('host', {}).get('system') == 'Darwin'
            and execution['host'].get('architecture') == 'arm64' and execution['host'].get('hostname')
            and execution.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'Release compiler descriptor does not bind the actual source/job/platform')
    controls = execution.get('control_files', {})
    source_controls = {name: {key: row[key] for key in ('bytes', 'sha256')}
                       for name, row in before.get('source_inputs', {}).items()
                       if name.startswith('Tools/OriginalEditor/HostedRelease/')}
    require(controls and controls == source_controls, 'Release controller inputs differ from actual compiled source closure')
    identity = {'producer_kind': 'github-actions', 'source_sha': config['source_sha'],
        'run_id': str(config['run_id']), 'run_attempt': '1', 'github_job_id': config['job_id'],
        'github_job_name': config['job_name'], 'hosted_execution_sha256': source_sha('release_execution'),
        'hosted_execution': execution}
    require(qualification.get('execution_identity') == identity and qualification.get('heart') == heart
            and qualification.get('configuration') == 'Release-Anytype' and qualification.get('platform') == config['platform']
            and qualification.get('architectures') == ['arm64'] and qualification.get('control_sha') == config['source_sha']
            and qualification.get('owned_command_groups_drained') is True
            and qualification.get('status') == VARIANTS[config['variant']]['qualification_status']
            and qualification.get('phase') == 'COMPLETE' and qualification.get('source_sha') == config['source_sha']
            and str(qualification.get('run_id')) == str(config['run_id']) and str(qualification.get('run_attempt')) == '1'
            and qualification.get('original_framework_build') == 'PASS' and qualification.get('external_consumer_build') == 'PASS'
            and qualification.get('same_toolchain_only') is True and type(qualification.get('native_editor_ui_tests')) is int
            and qualification['native_editor_ui_tests'] == 0 and qualification.get('swift') == config['toolchain']['swift']
            and qualification.get('sdk') == config['toolchain']['sdk_version'] and qualification.get('xcode') == config['toolchain']['xcode']
            and qualification.get('shared_runtime_ownership', {}).get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS',
            'Original actual Release qualification or separate execution identity is incomplete')
    observations = qualification.get('verified_runtime_observations', [])
    if config['platform'] == 'iphoneos':
        require(observations == [] and qualification.get('device_runtime') == 'NOT_RUN',
                'Release device compiler proof cannot claim physical-device execution')
    else:
        require(len(observations) == 2 and {row.get('language') for row in observations} == {'en', 'he'}
                and all(row.get('status') == 'ACTUAL_IMPORT_LINK_RESOURCE_RUNTIME_PASS' for row in observations),
                'Release Simulator lacks actual original en/he resource observations')
    require(native.get('schema') == 'otzaria.hosted-original-native-sdk-adoption/1'
            and native.get('consumer_source_sha') == config['source_sha'] and native.get('native_source_sha') == NATIVE_SOURCE
            and native.get('native_run_id') == NATIVE_RUN and native.get('native_manifest_sha256') == heart['native_manifest_sha256']
            and source_sha('native_adoption') == heart['adoption_receipt_sha256']
            and native.get('native_receipts_modified') is False and native.get('native_builds_replayed') == 0
            and native.get('full_sdk_accepted') is False and native.get('editor_ui_accepted') is False,
            'Release SDK changed its original native adoption receipt')
    require(production.get('schema') == PRODUCTION_SCHEMA and production.get('producer_kind') == 'github-actions'
            and production.get('status') == 'QUALIFIED_HOSTED_RELEASE_SDK_INPUT_REQUIRES_COMMITTED_ADMISSION'
            and production.get('native_stageb_qualified') is False and production.get('physical_device_qualified') is False,
            'Release packet lacks its original compiler-derived production input')
    unchanged = ('repository', 'source_sha', 'control_sha', 'run_attempt', 'configuration', 'platform', 'architectures',
        'public_host_contract_sha256', 'native_source_tree', 'hosted_execution_sha256', 'archive_bytes', 'archive_sha256',
        'distribution_manifest_sha256', 'qualification_sha256', 'original_source_sha256', 'hanlin_source_sha256',
        'toolchain', 'distribution_files', 'hosted_receipts')
    require(all(production.get(key) == config[key] for key in unchanged)
            and str(production.get('run_id')) == str(config['run_id'])
            and production.get('signing_team_id') == config.get('signing_team_id')
            and production['native_source_tree'] == heart['native_qualification'].get('native_source_tree')
            and production.get('shared_runtime') == {key: value for key, value in config['shared_runtime'].items()
                                                    if key != 'host_source_equivalence'},
            'Committed Release input changed original observed facts outside transport paths')
    role_map = {'execution': 'release_execution', 'source_before': 'source_before', 'source_after': 'source_after',
                'abi': 'native_adoption', 'abi_source_before': 'source_before', 'abi_execution': 'debug_producer_context'}
    require(set(production['hosted_receipts']) == set(role_map), 'Original Release receipt closure is incomplete')
    for role, transported_role in role_map.items():
        row, asset = production['hosted_receipts'][role], assets[transported_role]['source']
        require(set(row) == {'path', 'bytes', 'sha256'} and relative_path(row['path'], build=True)
                and row['bytes'] == asset['size'] and row['sha256'] == asset['digest'][7:],
                'Original Release receipt binding differs: ' + role)
    return heart


def validate_provenance(root, config, qualification, api):
    validate_configuration(config)
    observed = committed_json(root, config['producer_observation'], api)
    packet = read_transported(root, config, 'packet', api)
    producer = validate_producer_metadata(config, packet, observed)
    before, after = (read_transported(root, config, key, api) for key in ('source_before', 'source_after'))
    original = read_transported(root, config, 'original_source', api)
    require(read_transported(root, config, 'qualification', api) == qualification,
            'Restored and independently transported SDK qualification differ')
    if config['schema'] == PRODUCTION_SCHEMA:
        values = {key: read_transported(root, config, key, api) for key in RELEASE_ROLES | {'debug_packet'}}
        heart = validate_release_qualification(config, qualification, before, after, original, values, observed, api)
    else:
        heart = validate_source_qualification(config, qualification, before, after, original, api)
    retained = read_transported(root, config, 'raw_output_retention', api)
    validate_raw_retention(config, packet, retained, observed)
    return {'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
            'hosted_producer': producer, 'hosted_transport': config['hosted_transport'],
            **({'runner_route': config['runner_route']} if 'runner_route' in config else {}),
            'native_abi_provenance': heart, 'public_host_contract_sha256': config['public_host_contract_sha256'],
            **({key: config.get(key) for key in ('configuration', 'platform', 'architectures', 'control_sha',
                 'native_source_tree', 'qualification_sha256', 'signing_team_id', 'hosted_execution_sha256', 'hosted_receipts')}
               if config['schema'] == PRODUCTION_SCHEMA else {}),
            'native_stageb_qualified': False, 'physical_device_qualified': False, 'editor_ui_accepted': False,
            'scope': 'EXACT_HOSTED_PRODUCER_SOURCE_AND_ABI_PROVENANCE_ONLY'}


def select_admission(root, relative, api):
    relative_path(relative)
    require(relative.startswith('Scripts/CI/') and relative.endswith('.json'), 'Unreviewed hosted admission path')
    path = api['owned_path'](root, relative)
    require(path.read_bytes() == subprocess.check_output(['git', 'show', 'HEAD:' + relative], cwd=root, timeout=60),
            'Hosted admission differs from its committed bytes')
    validate_configuration(api['read_json'](path))
    return path


def current_app_source(root, config, api):
    """Use the same exact product and generated project/privacy predicates as local builds."""
    validate_configuration(config)
    binding = config['app_source_binding']
    actual = api['read_json'](api['owned_path'](root, 'Scripts/CI/hq-stage2-focused-apple.inputs.json'))
    require(actual.get('final_product_source') == binding, 'Hosted SDK does not select the exact final app source')
    helper = runpy.run_path(str(api['owned_path'](root, 'Scripts/CI/final_integration_source.py')))
    return helper['verify'](root, Path(root) / binding['manifest'], binding['sha256'])

