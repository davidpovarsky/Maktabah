#!/usr/bin/env python3
"""Prepare reviewable hosted SDK inputs from genuine completed private transport.

This does not restore/admit a binary SDK, build an app, sign, upload or grant
native acceptance. It writes only a new build-directory proposal after actual
three-job success, private mirror readback and the committed final product gate.
The original consumer still executes every distribution and native predicate.
"""
import argparse
import copy
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import runpy
import subprocess
import sys

LIMIT = 16 * 1024**2
MIRROR_HELPER_SHA256 = '324007629bbce7f5d4f5552b5295324404ae4a9f300dd61782e5e6cbe93a25b1'
MANIFEST = 'Scripts/CI/final-integration-source.inputs.json'
NOTICE = 'Source/ChavrusaText/ThirdPartyNotices/NOTICE.txt'
NOTICE_PREFIX = 'https://github.com/davidpovarsky/anytype-swift/tree/'
PRIVATE_ROOT = 'build/original-editor-hosted-sdk-20261129'
OBSERVATIONS = 'Scripts/CI/original-editor-hosted-sdk-provenance-20261129'
FILENAMES = {
    'debug-simulator': 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json',
    'release-device': 'Scripts/CI/original-editor-hosted-release-iphoneos-20261129.inputs.json',
    'release-simulator': 'Scripts/CI/original-editor-hosted-release-iphonesimulator-20261129.inputs.json',
}
ROUTES = 'Scripts/CI/original-editor-hosted-sdk-routes-20261129.json'
REVIEWED_RUNNER_DESCRIPTOR = 'Scripts/CI/original-sdk-dedicated-runner.inputs.json'
RUNNER_HELPER = 'Scripts/CI/original_sdk_runner_route.py'


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, indent=2, sort_keys=True) + '\n').encode()


def relative(value):
    require(isinstance(value, str), 'Missing exact relative metadata path')
    path = PurePosixPath(value)
    require(path.parts and not path.is_absolute() and path.as_posix() == value
            and '..' not in path.parts and '.' not in path.parts and '\\' not in value,
            'Aliased relative metadata path')
    return path


def bounded_bytes(root, name, expected=None):
    root = Path(root).resolve(strict=True)
    path = root / relative(name)
    current = root
    for part in path.relative_to(root).parts:
        current /= part
        require(not current.is_symlink(), 'Aliased proposal input')
    require(path.is_file() and path.resolve(strict=True).is_relative_to(root)
            and 0 < path.stat().st_size <= LIMIT, 'Missing or oversized proposal input')
    raw = path.read_bytes()
    require(len(raw) == path.stat().st_size and len(raw) <= LIMIT, 'Proposal input changed while read')
    if expected is not None:
        require(set(expected) == {'bytes', 'sha256'}
                and len(raw) == expected['bytes'] and digest(raw) == expected['sha256'],
                'Proposal input differs from its exact byte commitment')
    return raw


def json_input(root, name, expected=None):
    value = json.loads(bounded_bytes(root, name, expected))
    require(isinstance(value, dict), 'Proposal JSON input must be an object')
    return value


def git(root, *args):
    result = subprocess.run(['git', '-C', str(root), *args], capture_output=True, timeout=90)
    require(result.returncode == 0, 'Cannot read the exact committed app source')
    return result.stdout


def committed(root, name):
    raw = bounded_bytes(root, name)
    require(git(root, 'show', 'HEAD:' + name) == raw, 'Proposal control differs from committed HEAD: ' + name)
    return raw


def module(root, name, expected=None):
    raw = committed(root, name)
    require(expected is None or digest(raw) == expected, 'Reviewed proposal executable changed: ' + name)
    return runpy.run_path(str(root / name))


def reviewed_runner_descriptor(root, expected_sha256, runner):
    """Read approval from an explicit committed app input, never producer policy."""
    if expected_sha256 is None:
        return None
    require(isinstance(expected_sha256, str) and re.fullmatch('[a-f0-9]{64}', expected_sha256),
            'An explicit reviewed runner descriptor SHA256 is required')
    raw = committed(root, REVIEWED_RUNNER_DESCRIPTOR)
    require(len(raw) <= 64 * 1024 and digest(raw) == expected_sha256,
            'Committed runner descriptor differs from its reviewed digest')
    value = json.loads(raw)
    require(isinstance(value, dict) and encoded(value) == raw,
            'Reviewed runner descriptor is not canonical JSON bytes')
    reference = {'path': runner['DESCRIPTOR_PATH'], 'bytes': len(raw),
                 'sha256': expected_sha256, 'value': value}
    runner['validate_runner_descriptor'](reference, repository_id=value.get('repository_id'))
    return reference


def bind_runner_observation(variant, observation_raw, values, live, reviewed, hosted, runner):
    """Bind producer route facts to reviewed registrations and actual API jobs.

    The API supplies the runner identity, labels and explicit group observations.
    runner_environment remains a producer execution fact, checked against the
    independent descriptor; it is not presented as a workflow-jobs API field.
    """
    observation = json.loads(observation_raw)
    records = [observation, *(values[key] for key in ('packet', 'release_execution',
        'production_input', 'debug_producer_context', 'debug_packet') if key in values)]
    if reviewed is None:
        hosted['require_matching_runner_routes'](None, *records)
        return observation_raw, None
    repository = live.get('run', {}).get('repository', {})
    require(repository.get('full_name') == hosted['REPOSITORY']
            and observation.get('repository', {}).get('full_name') == hosted['REPOSITORY']
            and observation['repository'].get('id') == repository.get('id'),
            'Reviewed runner route lacks its actual source repository identity')
    jobs = live.get('jobs', [])
    require(isinstance(jobs, list) and len(jobs) == len(hosted['VARIANTS'])
            and all(isinstance(job, dict) for job in jobs)
            and {job.get('name') for job in jobs}
                == {scope['job_name'] for scope in hosted['VARIANTS'].values()},
            'Reviewed runner route lacks the complete actual three-job closure')
    jobs = {job['name']: job for job in jobs}
    job_name = hosted['VARIANTS'][variant]['job_name']
    route = values['packet'].get('runner_route')
    source_inputs = values.get('source_before', {}).get('source_inputs', {})

    def verify(record, role, observed_job):
        for job in (jobs[role], observed_job):
            runner['validate_runner_identity'](record, job, job_name=role,
                repository_id=repository['id'], reviewed_descriptor=reviewed,
                source_inputs=source_inputs)

    verify(route, job_name, observation.get('job', {}))
    if 'runner_route' in observation:
        hosted['require_matching_runner_routes'](route, observation)
    if variant != 'debug-simulator':
        debug_route = values['debug_producer_context'].get('runner_route')
        hosted['require_matching_runner_routes'](debug_route,
            values['debug_producer_context'], values['debug_packet'])
        verify(debug_route, 'original-editor-framework', observation.get('debug_job', {}))
        hosted['require_matching_runner_routes'](route,
            values['release_execution'], values['production_input'])
    if 'runner_route' in observation:
        return observation_raw, copy.deepcopy(route)
    # Preserve every original API object. Only this separately validated producer
    # route is added to the proposed wrapper; source handoff bytes are never edited.
    observation['runner_route'] = copy.deepcopy(route)
    return encoded(observation), copy.deepcopy(route)


def metadata_roles(directory, value, mirror):
    result = {}
    for role, pin in value['roles'].items():
        if role == 'framework_archive':
            continue
        path = mirror['local_source_asset'](directory, pin)
        result[role] = json_input(directory, path.relative_to(directory).as_posix(),
                                 {'bytes': pin['size'], 'sha256': pin['digest'][7:]})
    return result


def validate_mirror_closure(directory, handoff, selected, expected_sha256, mirror):
    raw = bounded_bytes(directory, 'MIRROR_CLOSURE.json')
    require(re.fullmatch('[a-f0-9]{64}', expected_sha256 or '') and digest(raw) == expected_sha256,
            'Unreviewed final mirror closure digest')
    closure = json.loads(raw)
    require(closure.get('schema') == 'otzaria.qualified-sdk-private-mirror-completion/1'
            and closure.get('status') == 'EXACT_QUALIFIED_SDK_ASSETS_MIRRORED_NO_APP_ACCEPTANCE'
            and closure.get('source_repository') == mirror['SOURCE_REPO']
            and closure.get('source_sha') == handoff['source_sha']
            and closure.get('source_tree') == handoff['source_tree']
            and closure.get('source_run_id') == handoff['run_id']
            and closure.get('source_release_id') == mirror['SOURCE_RELEASE']
            and closure.get('mirror_repository') == mirror['MIRROR_REPO']
            and closure.get('draft') is True and closure.get('published_at') is None
            and closure.get('anonymous_release_http_status') == 404
            and closure.get('variants') == handoff['variants']
            and closure.get('source_asset_ids_relabelled') is False
            and closure.get('native_app_acceptance_inferred') is False
            and closure.get('original_source_files_deleted') == 0
            and set(closure.get('assets', {})) == {str(key) for key in selected},
            'Mirror closure does not preserve its complete genuine source handoff')
    for source_id, source in selected.items():
        row = closure['assets'][str(source_id)]
        require(row.get('source') == source['source'] and row.get('uses') == source['uses']
                and row.get('authenticated_readback') == {
                    'bytes': source['source']['size'], 'sha256': source['source']['digest'][7:]},
                'Source role or authenticated mirror readback changed')
        target = mirror['reference'](row['mirror'])
        require(target == row['mirror'] and target['size'] == source['source']['size']
                and target['digest'] == source['source']['digest'], 'Mirror identity or bytes differ')
    final = json_input(directory, 'MIRROR_FINAL_OBSERVATION.json')
    proof = final.get('closure', {})
    pin = mirror['reference'](proof.get('asset', {}))
    require(pin == proof.get('asset') and pin['name'] == 'MIRROR_CLOSURE.json'
            and pin['size'] == len(raw) and pin['digest'] == 'sha256:' + expected_sha256
            and proof.get('authenticated_readback') == {'bytes': len(raw), 'sha256': expected_sha256},
            'Mirror closure lacks its actual private published-byte commitment')
    return closure, final, pin


def exact_small_metadata(directory, closure, variant, role_values):
    roles = closure['variants'][variant]['roles']
    archive = closure['assets'][str(roles['framework_archive']['id'])]
    member = 'SourceProvenance/ClangImportContext.json'
    lock = 'SourceProvenance/Original-Package.resolved'
    values, identities = {}, {}
    for name in (member, lock):
        records = [row for row in archive.get('retained_small_metadata', [])
                   if row.get('variant') == variant and row.get('member') == name]
        require(len(records) == 1, 'Missing or repeated exact retained SDK metadata')
        row = records[0]
        expected = role_values['framework_distribution']['files'][name]
        require(row.get('archive_source_asset') == roles['framework_archive']
                and row.get('distribution_source_asset') == roles['framework_distribution']
                and row.get('qualification_source_asset') == roles['qualification']
                and row.get('scope') == 'EXACT_SMALL_MEMBER_RETENTION_ONLY_NO_ADMISSION'
                and row.get('local_path') == 'metadata/' + variant + '/' + name
                and {key: row.get(key) for key in ('bytes', 'sha256')} == expected,
                'Retained small metadata belongs to another actual SDK variant')
        values[name] = json_input(directory, row['local_path'], expected)
        identities[name] = expected
    clang = values[member]
    qualification = role_values['qualification']
    require(identities[member]['sha256'] == qualification['original_clang_declarations']['manifest_sha256']
            and clang.get('schema') == 1
            and clang.get('status') == 'ORIGINAL_CLANG_DECLARATIONS_EXPORTED_NOT_QUALIFIED'
            and clang.get('source_sha') == closure['source_sha']
            and str(clang.get('run_id')) == str(closure['source_run_id']) and str(clang.get('run_attempt')) == '1'
            and clang.get('original_package_lock_sha256') == identities[lock]['sha256']
            and clang.get('implementation_translation_units_exported_or_added') is False
            and clang.get('consumer_or_native_qualification') is False,
            'Retained Clang metadata is not the exact actual qualified source closure')
    return values, identities


def private_role_paths(variant, roles):
    require(variant in FILENAMES, 'Unknown original SDK variant')
    return {role: PRIVATE_ROOT + '/' + variant + '/assets/' + role
            + ('.zip' if role == 'framework_archive' else '.json') for role in roles}


def proposal_config(variant, handoff, closure, value, observation_raw, values,
                    small, small_identities, binding, hosted, shared, composition,
                    *, runner_route=None):
    scope = hosted['VARIANTS'][variant]
    observation = json.loads(observation_raw)
    roles = value['roles']
    paths = private_role_paths(variant, roles)
    qualification = values['qualification']
    owner = qualification['shared_runtime_ownership']
    source = values['hanlin_source']
    require(owner.get('hanlin_package_files') == source['files']
            and owner.get('hanlin_source_revision') == source['revision'] == composition['SDK_REVISION']
            and owner.get('shared_host_products') == shared['CURRENT_PRODUCTS'],
            'Complete original SDK source owner or shared products differ')
    subset = composition['shared_projection'](owner['hanlin_package_files'])
    review = composition['source_review']['review']
    require(composition['map_identity'](subset) == {
                'files': review['shared_file_count'], 'canonical_sha256': review['shared_sha256_map_digest']},
            'Qualified SDK shared source differs from the exact current Host composition')
    manifest_name = 'SourceProvenance/ClangImportContext.json'
    clang = small[manifest_name]
    observed_shared = {
        'kind': 'original-shared-implementations/1',
        'host_products': copy.deepcopy(owner['shared_host_products']),
        'host_pod_versions': {name: row[1] for name, row in shared['PODS'].items()},
        'hanlin_revision': owner['hanlin_source_revision'],
        'swift_ai_revision': owner['shared_swift_ai_sdk_revision'],
        'clang_manifest_sha256': small_identities[manifest_name]['sha256'],
        'clang_roots': {key: copy.deepcopy(clang[key]) for key in ('module_maps', 'header_search_paths')},
    }
    if variant == 'debug-simulator':
        config = {'schema': 3,
                  'toolchain': {'xcode': qualification['preflight']['xcode'],
                                'swift': qualification['swift'], 'sdk_version': qualification['sdk']},
                  'native_source_tree': qualification['heart']['native_qualification']['native_source_tree'],
                  'shared_runtime': observed_shared,
                  'host_pod_versions_scope': 'REVIEWED_HOST_CONTRACT_NOT_INSTALLED_HOST_OBSERVATION',
                  'native_stageb_qualified': False, 'physical_device_qualified': False}
    else:
        # Preserve every genuine Release fact, including producer-relative
        # hosted_receipts. Only transport destinations and explicit consumer
        # source selection are added below; the original validator compares all.
        config = copy.deepcopy(values['production_input'])
        require(config['shared_runtime'] == observed_shared,
                'Retained Release production facts and actual small metadata disagree')
    hosted['require_matching_runner_routes'](runner_route, observation)
    if variant != 'debug-simulator':
        hosted['require_matching_runner_routes'](runner_route, config)
    if runner_route is not None:
        config['runner_route'] = copy.deepcopy(runner_route)
    config['shared_runtime']['host_source_equivalence'] = copy.deepcopy(composition['source_review']['pin'])
    config.update({
        'hosted_input_schema': hosted['INPUT_SCHEMA'], 'producer_kind': 'github-actions',
        'artifact_kind': 'private-release-asset', 'repository': hosted['REPOSITORY'],
        'repository_id': observation['repository']['id'], 'source_sha': handoff['source_sha'],
        'source_tree': handoff['source_tree'], 'run_id': handoff['run_id'], 'run_attempt': 1,
        'head_branch': hosted['BRANCH'], 'workflow_path': hosted['WORKFLOW'],
        'variant': variant, 'configuration': scope['configuration'], 'platform': scope['platform'],
        'architectures': ['arm64'], 'job_name': scope['job_name'], 'job_id': value['job_id'],
        'archive_path': paths['framework_archive'], 'archive_bytes': roles['framework_archive']['size'],
        'archive_sha256': roles['framework_archive']['digest'][7:],
        'distribution_manifest_path': paths['framework_distribution'],
        'distribution_manifest_sha256': roles['framework_distribution']['digest'][7:],
        'qualification_sha256': roles['qualification']['digest'][7:],
        'original_source_sha256': roles['original_source']['digest'][7:],
        'hanlin_source_path': paths['hanlin_source'], 'hanlin_source_sha256': roles['hanlin_source']['digest'][7:],
        'public_host_contract_sha256': roles['public_host_contract']['digest'][7:],
        'distribution_root': PRIVATE_ROOT + '/' + variant + '/distribution',
        'app_source_binding': dict(binding),
        'producer_observation': {'path': OBSERVATIONS + '/' + variant + '.json',
                                 'bytes': len(observation_raw), 'sha256': digest(observation_raw)},
        'hosted_transport': {'schema': hosted['MIRROR_SCHEMA'], 'repository': hosted['MIRROR_REPOSITORY'],
            'release_id': closure['mirror_release_id'], 'draft': True,
            'tag_name': closure['mirror_tag_name'], 'target_commitish': closure['mirror_target_commitish'],
            'assets': {role: {'source': pin,
                'mirror': closure['assets'][str(pin['id'])]['mirror'], 'path': paths[role]}
                for role, pin in roles.items()}},
    })
    return config


def verify_product_binding(root, expected_manifest, sdk_source, final_source):
    raw = committed(root, MANIFEST)
    require(digest(raw) == expected_manifest, 'Final app source manifest is not the selected exact bytes')
    # This is the unchanged source gate, including historical receipts and all
    # four product-tree identities. No signature/key or build command runs here.
    proof = final_source['verify'](root, root / MANIFEST, expected_manifest)
    notice = committed(root, NOTICE)
    links = re.findall(re.escape(NOTICE_PREFIX) + r'([a-f0-9]{40})(?![a-f0-9])', notice.decode())
    require(links == [sdk_source], 'Final product NOTICE does not name the genuine qualified SDK source')
    require(git(root, 'show', proof['application_source_sha'] + ':' + NOTICE) == notice,
            'SDK NOTICE is outside the exact final product source')
    return proof, {'path': NOTICE, 'bytes': len(notice), 'sha256': digest(notice), 'sdk_source_sha': sdk_source}


def prepare(root, source_directory, mirror_directory, expected_closure, expected_manifest, output,
            *, reviewed_runner_descriptor_sha256=None):
    root, source_directory, mirror_directory = (Path(path).resolve(strict=True)
                                               for path in (root, source_directory, mirror_directory))
    output = Path(output).absolute()
    require(not output.exists() and output.resolve() == output and output.is_relative_to(root / 'build'),
            'Use a new canonical owned build-directory proposal')
    require(not git(root, 'status', '--porcelain'), 'Final source checkout is not clean')
    head = git(root, 'rev-parse', 'HEAD').decode().strip()
    previous_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(root / 'Scripts/CI'))
    try:
        mirror = module(root, 'Scripts/CI/SDKPrivateMirror/mirror_qualified_sdk.py', MIRROR_HELPER_SHA256)
        hosted = module(root, 'Scripts/CI/original_editor_hosted_admission.py')
        runner = module(root, RUNNER_HELPER)
        reviewed = reviewed_runner_descriptor(root, reviewed_runner_descriptor_sha256, runner)
        sdk = module(root, 'Scripts/CI/hq-original-editor-distribution.py')
        shared = module(root, 'Scripts/CI/original_editor_shared_runtime.py')
        composition = module(root, 'Scripts/CI/original_editor_hanlin_source_composition.py')
        composition['source_review'] = composition['read_source_review'](root,
            {'path': composition['INPUTS'], 'sha256': composition['INPUT_SHA256']}, composition['SDK_REVISION'])
        # Live authenticated source preflight refuses pending/failed runs before
        # any proposal output directory exists. It performs no mirror upload.
        handoff, selected, _, live_source = mirror['preflight'](source_directory)
        closure, _, closure_pin = validate_mirror_closure(
            mirror_directory, handoff, selected, expected_closure, mirror)
        endpoint = 'repos/' + hosted['MIRROR_REPOSITORY'] + '/releases/' + str(closure['mirror_release_id'])
        live_release = mirror['api'](endpoint)
        pages = mirror['api'](endpoint + '/assets?per_page=100', '--paginate', '--slurp')
        require(isinstance(pages, list) and all(isinstance(page, list) for page in pages),
                'Malformed actual mirror asset pages')
        live_assets = [row for page in pages for row in page]
        mirror['verify_reference'](closure_pin, {row['id']: row for row in live_assets})
        require(mirror['readback'](closure_pin) == {'bytes': closure_pin['size'], 'sha256': expected_closure},
                'Actual private mirror closure bytes differ')
        require(mirror['anonymous_private'](closure['mirror_release_id']) == 404,
                'Actual mirror is no longer private')
        final_source = module(root, 'Scripts/CI/final_integration_source.py')
        product, notice = verify_product_binding(root, expected_manifest, handoff['source_sha'], final_source)
        binding = {'manifest': MANIFEST, 'sha256': expected_manifest}
        configs, files, observation_bindings = {}, {}, {}
        for variant in FILENAMES:
            value = handoff['variants'][variant]
            values = metadata_roles(source_directory, value, mirror)
            reference = value['producer_observation']
            observation_raw = bounded_bytes(source_directory, reference['filename'],
                {'bytes': reference['bytes'], 'sha256': reference['sha256']})
            source_observation_raw = observation_raw
            observation_raw, runner_route = bind_runner_observation(
                variant, observation_raw, values, live_source, reviewed, hosted, runner)
            observation = json.loads(observation_raw)
            small, small_ids = exact_small_metadata(mirror_directory, closure, variant, values)
            config = proposal_config(variant, handoff, closure, value, observation_raw, values,
                                     small, small_ids, binding, hosted, shared, composition,
                                     runner_route=runner_route)
            hosted['validate_producer_metadata'](config, values['packet'], observation)
            hosted['validate_mirror_metadata'](config, live_release, live_assets)
            if variant == 'debug-simulator':
                hosted['validate_source_qualification'](config, values['qualification'], values['source_before'],
                                                       values['source_after'], values['original_source'], sdk)
            else:
                hosted['validate_release_qualification'](config, values['qualification'], values['source_before'],
                    values['source_after'], values['original_source'], values, observation, sdk)
            sdk['require_compiled_host_api'](values['qualification'], admission_schema=3,
                production=variant != 'debug-simulator', public_contract_sha256=hosted['PUBLIC_CONTRACT'])
            hosted['validate_raw_retention'](config, values['packet'], values['raw_output_retention'], observation)
            require(config['shared_runtime']['hanlin_revision'] == product['hanlin_source']
                    and config['shared_runtime']['swift_ai_revision'] == product['swift_ai_sdk_source'],
                    'Qualified SDK shared source differs from final app source')
            configs[variant] = config
            files[FILENAMES[variant]] = encoded(config)
            files[config['producer_observation']['path']] = observation_raw
            if reviewed is not None:
                observation_bindings[variant] = {
                    'source_handoff': dict(reference),
                    'proposed_committed_observation': dict(config['producer_observation']),
                    'runner_route_added': observation_raw != source_observation_raw,
                    'original_api_objects_changed': False,
                    'runner_environment_source': 'REVIEWED_PRODUCER_EXECUTION_NOT_REST_API'}
        debug = configs['debug-simulator']
        require(all(config['toolchain'] == debug['toolchain']
                    and config['native_source_tree'] == debug['native_source_tree'] for config in configs.values()),
                'Three qualified variants do not share the actual native donor and Apple toolchain')
        require(len({config['job_id'] for config in configs.values()}) == 3,
                'Distinct SDK variants borrowed one job')
        routes = {'schema': 'otzaria.hosted-original-editor.build-routes/1',
            'status': 'QUALIFIED_ORIGINAL_SDK_VARIANTS_NOT_APP_ACCEPTANCE',
            'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
            'sdk_source_sha': handoff['source_sha'], 'sdk_source_tree': handoff['source_tree'],
            'native_source_tree': debug['native_source_tree'], 'run_id': handoff['run_id'], 'run_attempt': 1,
            'signing_team_id': 'NA6HPWARQ2', 'app_source_binding': binding,
            'routes': {variant: {'configuration': config['configuration'], 'platform': config['platform'],
                'admission_path': FILENAMES[variant], 'admission_sha256': digest(files[FILENAMES[variant]])}
                for variant, config in configs.items()}}
        files[ROUTES] = encoded(routes)
        require(all(0 < len(raw) <= LIMIT for raw in files.values()),
                'Generated committed metadata exceeds its bounded JSON input contract')
        require(git(root, 'rev-parse', 'HEAD').decode().strip() == head
                and not git(root, 'status', '--porcelain'), 'Final source changed during preparation')
        if reviewed is not None:
            require(reviewed_runner_descriptor(root, reviewed_runner_descriptor_sha256, runner) == reviewed,
                    'Reviewed runner descriptor changed during preparation')
        # Recheck actual draft state after all input validation, before output.
        final_live_release = mirror['api'](endpoint)
        for config in configs.values():
            hosted['validate_mirror_metadata'](config, final_live_release, live_assets)
        receipt = {'schema': 'otzaria.hosted-sdk-admission-preparation/1',
            'status': 'EXACT_CONFIGURATION_PROPOSAL_REQUIRES_COMMIT_AND_ORIGINAL_RESTORED_ADMISSION',
            'source_checkout_sha': head, 'actual_sdk_source_sha': handoff['source_sha'],
            'actual_sdk_run_id': handoff['run_id'], 'actual_sdk_run_attempt': 1,
            'mirror_release_id': closure['mirror_release_id'], 'mirror_closure_asset': closure_pin,
            'final_product_source': product, 'qualified_sdk_notice': notice,
            'files': {name: {'bytes': len(raw), 'sha256': digest(raw)} for name, raw in files.items()},
            **({'reviewed_runner_descriptor': {'path': REVIEWED_RUNNER_DESCRIPTOR,
                    'bytes': reviewed['bytes'], 'sha256': reviewed['sha256']},
                'producer_observation_bindings': observation_bindings} if reviewed is not None else {}),
            'framework_archives_expanded': 0, 'binary_sdk_admitted': False,
            'app_native_acceptance_granted': False, 'signatures_written': 0, 'uploads_executed': 0}
        # No partial proposal can be mistaken for a complete one: receipt last.
        output.mkdir(parents=True)
        for name, raw in files.items():
            path = output / relative(name)
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open('xb') as stream:
                stream.write(raw)
        with (output / 'PREPARATION.json').open('xb') as stream:
            stream.write(encoded(receipt))
        return receipt
    finally:
        sys.path.pop(0)
        sys.dont_write_bytecode = previous_bytecode


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--source-handoff', type=Path, required=True)
    parser.add_argument('--mirror', type=Path, required=True)
    parser.add_argument('--mirror-closure-sha256', required=True)
    parser.add_argument('--final-manifest-sha256', required=True)
    parser.add_argument('--reviewed-runner-descriptor-sha256',
                        help='Explicit SHA256 of committed ' + REVIEWED_RUNNER_DESCRIPTOR)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    receipt = prepare(args.root, args.source_handoff, args.mirror, args.mirror_closure_sha256,
                      args.final_manifest_sha256, args.output,
                      reviewed_runner_descriptor_sha256=args.reviewed_runner_descriptor_sha256)
    print(json.dumps(receipt, sort_keys=True))


if __name__ == '__main__':
    main()
