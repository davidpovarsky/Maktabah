#!/usr/bin/env python3
"""Prepare one Debug consumer proposal without changing the full-three contract.

The original workflow remains FAILURE.  This command requires the separately
reviewed successful job, authentic private byte closure, current mirror readback
and the unchanged final product source gate.  It writes reviewable JSON only;
original restored binary admission and actual application acceptance still run.
"""
import argparse
import copy
import json
from pathlib import Path
import runpy
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import original_editor_debug_job_admission as scope
import prepare_hosted_admissions as common

VARIANT = 'debug-simulator'
INPUT = 'Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json'
OBSERVATION = 'Scripts/CI/original-editor-hosted-debug-job-38d21777-provenance/producer.json'
PRIVATE_ROOT = 'build/original-editor-hosted-debug-job-38d21777'
HANDOFF = 'DEBUG_SOURCE_HANDOFF.json'
CLOSURE = 'DEBUG_MIRROR_CLOSURE.json'
FINAL_OBSERVATION = 'DEBUG_MIRROR_FINAL_OBSERVATION.json'
HANDOFF_SCHEMA = 'otzaria.successful-debug-job-source-handoff/1'
CLOSURE_SCHEMA = 'otzaria.successful-debug-job-private-mirror/1'
STATUS = 'EXACT_SUCCESSFUL_DEBUG_JOB_BYTES_NO_APP_OR_RELEASE_ACCEPTANCE'
SOURCE_RECEIPTS = {
    'raw_file_closure': {'filename': 'RAW_VERIFICATION.json',
        'sha256': 'f96411277c02106393993597c4278e1f246d3348280aa7835978bd7c6df8291f'},
    'framework_zip': {'filename': 'ZIP_VERIFICATION.json',
        'sha256': 'c9d09eeb6749440274f68e4f406bb890ca243c527d52f8e85ee4bfc4cacebee0'},
    'source_git_objects': {'filename': 'SOURCE_REVIEW_38D_GIT_OBJECTS.json',
        'sha256': 'aac99bae36e37ca42e9e5bfc65bd9d750ad49420c80004880376ef0bfe3d2f94'},
}
require = common.require


def source_context(handoff, values):
    """Source-only inputs for original qualification; no invented mirror IDs."""
    qualification = values['qualification']
    return {'schema': 3, 'hosted_input_schema': 'otzaria.hosted-original-editor-input/1',
        'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
        'repository': scope.REPOSITORY, 'repository_id': scope.REPOSITORY_ID,
        'source_sha': scope.SOURCE_SHA, 'source_tree': scope.SOURCE_TREE,
        'run_id': scope.RUN_ID, 'run_attempt': 1, 'job_id': scope.JOB_ID,
        'head_branch': scope.BRANCH, 'workflow_path': scope.WORKFLOW,
        'job_name': 'original-editor-framework', 'variant': VARIANT,
        'configuration': 'Debug', 'platform': 'iphonesimulator', 'architectures': ['arm64'],
        'current_hosted_ownership': {'schema': 'otzaria.current-hosted-ownership-admission/1',
            'source_review_sha256': scope.SOURCE_REVIEW_SHA256},
        scope.FIELD: dict(scope.SELECTOR),
        'public_host_contract_sha256': scope.SOURCE_ASSETS['public_host_contract']['digest'][7:],
        'native_source_tree': qualification['heart']['native_qualification']['native_source_tree'],
        'toolchain': {'xcode': qualification['preflight']['xcode'], 'swift': qualification['swift'],
                      'sdk_version': qualification['sdk']},
        'producer_observation': handoff['variants'][VARIANT]['producer_observation'],
        'hosted_transport': {'assets': {role: {'source': pin} for role, pin in scope.SOURCE_ASSETS.items()}}}


def source_preflight(directory, mirror, hosted, sdk):
    """GET-only authentic successful-job scope, independent of full-three preflight."""
    handoff = common.json_input(directory, HANDOFF)
    require(handoff.get('schema') == HANDOFF_SCHEMA and handoff.get('status') == STATUS
            and handoff.get('source_sha') == scope.SOURCE_SHA and handoff.get('source_tree') == scope.SOURCE_TREE
            and scope.identical(handoff.get('run_id'), scope.RUN_ID)
            and scope.identical(handoff.get(scope.FIELD), scope.SELECTOR)
            and set(handoff.get('variants', {})) == {VARIANT}
            and handoff.get('app_native_acceptance_granted') is False,
            'Missing exact successful Debug job source handoff')
    value = handoff['variants'][VARIANT]
    require(scope.identical(value.get('job_id'), scope.JOB_ID)
            and scope.identical(value.get('roles'), scope.SOURCE_ASSETS)
            and scope.identical(value.get('packet_asset'), scope.SOURCE_ASSETS['packet'])
            and scope.identical(value.get('final_asset'), scope.FINAL_ASSET),
            'Debug source handoff changed an immutable original role or auxiliary final asset')
    for name, expected in SOURCE_RECEIPTS.items():
        record = handoff.get('closure_verification', {}).get(name, {})
        require(record.get('filename') == expected['filename'] and record.get('sha256') == expected['sha256'],
                'Missing original byte/source closure verification: ' + name)
        common.bounded_bytes(directory, record['filename'],
                             {'bytes': record['bytes'], 'sha256': record['sha256']})
    reference = value['producer_observation']
    require(set(reference) == {'filename', 'bytes', 'sha256'}
            and Path(reference['filename']).name == reference['filename'], 'Aliased Debug producer observation')
    observation_raw = common.bounded_bytes(directory, reference['filename'],
        {'bytes': reference['bytes'], 'sha256': reference['sha256']})
    observed = json.loads(observation_raw)
    endpoint = 'repos/' + scope.REPOSITORY
    repository = mirror['api'](endpoint)
    run = mirror['api'](endpoint + '/actions/runs/' + str(scope.RUN_ID))
    job = mirror['api'](endpoint + '/actions/jobs/' + str(scope.JOB_ID))
    commit = mirror['api'](endpoint + '/git/commits/' + scope.SOURCE_SHA)
    release, assets = mirror['source_assets']()
    require(repository.get('id') == scope.REPOSITORY_ID and repository.get('full_name') == scope.REPOSITORY
            and commit.get('sha') == scope.SOURCE_SHA and commit.get('tree', {}).get('sha') == scope.SOURCE_TREE
            and observed.get('schema') == hosted['OBSERVATION_SCHEMA']
            and observed.get('observation_kind') == 'AUTHENTICATED_GITHUB_API',
            'Debug source/observation is not the actual original repository and tree')
    for actual in (observed['run'], run):
        require(actual.get('head_sha') == actual.get('head_commit', {}).get('id') == scope.SOURCE_SHA
                and actual.get('head_branch') == scope.BRANCH and actual.get('path') == scope.WORKFLOW
                and actual.get('event') == 'push'
                and all(actual.get(key, {}).get('full_name') == scope.REPOSITORY
                        and actual[key].get('id') == scope.REPOSITORY_ID
                        for key in ('repository', 'head_repository')),
                'Successful Debug scope changed the exact original owned push')
    selected = {}
    for role, pin in {**scope.SOURCE_ASSETS, 'final_auxiliary': scope.FINAL_ASSET}.items():
        mirror['verify_reference'](pin, assets)
        mirror['local_source_asset'](directory, pin)
        selected[pin['id']] = {'source': pin, 'uses': [{'variant': VARIANT, 'role': role}],
                               'framework': role == 'framework_archive'}
    values = common.metadata_roles(directory, value, mirror)
    final = common.json_input(directory, mirror['local_source_asset'](
        directory, scope.FINAL_ASSET).relative_to(directory).as_posix())
    context = source_context(handoff, values)
    for observation in (observed, {**observed, 'repository': repository, 'run': run, 'job': job, 'release': release}):
        scope.producer_proof(context, values['packet'], observation)
        identity = {'id': scope.JOB_ID, 'run_id': scope.RUN_ID, 'run_attempt': 1,
                    'head_sha': scope.SOURCE_SHA, 'head_branch': scope.BRANCH, 'name': 'original-editor-framework'}
        require(all(scope.identical(observation['job'].get(key), value) for key, value in identity.items()),
                'Original Debug job identity changed')
        for name in hosted['current_ownership'].required_steps(context, VARIANT, hosted['VARIANTS'][VARIANT]['required_steps']):
            rows = [row for row in observation['job'].get('steps', []) if row.get('name') == name]
            require(len(rows) == 1 and rows[0].get('status') == 'completed'
                    and rows[0].get('conclusion') == 'success', 'Original Debug required step failed: ' + name)
    mirror['validate_variant'](VARIANT, handoff, value, job, observed, values['packet'], final, None)
    hosted['validate_source_qualification'](context, values['qualification'], values['source_before'],
                                           values['source_after'], values['original_source'], sdk)
    sdk['require_compiled_host_api'](values['qualification'], admission_schema=3,
        production=False, public_contract_sha256=hosted['PUBLIC_CONTRACT'])
    hosted['validate_raw_retention'](context, values['packet'], values['raw_output_retention'], observed)
    for pin in values['raw_output_retention']['parts']:
        mirror['verify_reference'](pin, assets)
    return handoff, selected, values, observation_raw


def mirror_closure(directory, handoff, selected, expected_sha256, mirror):
    raw = common.bounded_bytes(directory, CLOSURE)
    require(common.digest(raw) == expected_sha256, 'Unreviewed Debug mirror closure digest')
    closure = json.loads(raw)
    require(closure.get('schema') == CLOSURE_SCHEMA and closure.get('status') == STATUS
            and closure.get('source_repository') == scope.REPOSITORY
            and closure.get('source_sha') == scope.SOURCE_SHA and closure.get('source_tree') == scope.SOURCE_TREE
            and scope.identical(closure.get('source_run_id'), scope.RUN_ID)
            and scope.identical(closure.get('source_release_id'), scope.RELEASE_ID)
            and scope.identical(closure.get(scope.FIELD), scope.SELECTOR)
            and closure.get('mirror_repository') == 'davidpovarsky/Maktabah'
            and closure.get('draft') is True and closure.get('published_at') is None
            and closure.get('anonymous_release_http_status') == 404
            and closure.get('variants') == handoff['variants']
            and closure.get('source_asset_ids_relabelled') is False
            and closure.get('native_app_acceptance_inferred') is False
            and type(closure.get('original_source_files_deleted')) is int
            and closure['original_source_files_deleted'] == 0
            and set(closure.get('assets', {})) == {str(key) for key in selected},
            'Debug mirror does not preserve the genuine scoped source handoff')
    for identifier, source in selected.items():
        row = closure['assets'][str(identifier)]
        require(scope.identical(row.get('source'), source['source']) and row.get('uses') == source['uses']
                and row.get('authenticated_readback') == {
                    'bytes': source['source']['size'], 'sha256': source['source']['digest'][7:]},
                'Debug mirror changed an actual source role or readback')
        target = mirror['reference'](row['mirror'])
        require(target == row['mirror'] and target['size'] == source['source']['size']
                and target['digest'] == source['source']['digest'], 'Debug mirror changed actual source bytes')
    final = common.json_input(directory, FINAL_OBSERVATION)
    proof = final.get('closure', {})
    pin = mirror['reference'](proof.get('asset', {}))
    require(pin == proof.get('asset') and pin['name'] == CLOSURE
            and pin['size'] == len(raw) and pin['digest'] == 'sha256:' + expected_sha256
            and proof.get('authenticated_readback') == {'bytes': len(raw), 'sha256': expected_sha256},
            'Debug mirror closure lacks its actual private readback')
    return closure, pin


def proposal_config(handoff, closure, observation_raw, values, small, small_ids,
                    binding, hosted, shared, composition):
    # Use the original per-variant constructor without invoking or changing its
    # full-three preparation/preflight.  Scope and owned destinations are explicit.
    config = common.proposal_config(VARIANT, handoff, closure, handoff['variants'][VARIANT],
        observation_raw, values, small, small_ids, binding, hosted, shared, composition)
    config[scope.FIELD] = copy.deepcopy(scope.SELECTOR)
    for role, row in config['hosted_transport']['assets'].items():
        row['path'] = PRIVATE_ROOT + '/assets/' + role + ('.zip' if role == 'framework_archive' else '.json')
    for role, field in (('framework_archive', 'archive_path'),
                        ('framework_distribution', 'distribution_manifest_path'),
                        ('hanlin_source', 'hanlin_source_path')):
        config[field] = config['hosted_transport']['assets'][role]['path']
    config['distribution_root'] = PRIVATE_ROOT + '/distribution'
    config['producer_observation']['path'] = OBSERVATION
    hosted['validate_configuration'](config)
    return config


def prepare(root, source_directory, mirror_directory, expected_closure, expected_manifest, output):
    root, source_directory, mirror_directory = (Path(path).resolve(strict=True)
        for path in (root, source_directory, mirror_directory))
    output = Path(output).absolute()
    require(not output.exists() and output.resolve() == output and output.is_relative_to(root / 'build'),
            'Use a new canonical owned Debug proposal directory')
    require(not common.git(root, 'status', '--porcelain'), 'Final source checkout is not clean')
    head = common.git(root, 'rev-parse', 'HEAD').decode().strip()
    previous_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(root / 'Scripts/CI'))
    try:
        mirror = common.module(root, 'Scripts/CI/SDKPrivateMirror/mirror_qualified_sdk.py', common.MIRROR_HELPER_SHA256)
        hosted = common.module(root, 'Scripts/CI/original_editor_hosted_admission.py')
        sdk = common.module(root, 'Scripts/CI/hq-original-editor-distribution.py')
        shared = common.module(root, 'Scripts/CI/original_editor_shared_runtime.py')
        composition = common.module(root, 'Scripts/CI/original_editor_hanlin_source_composition.py')
        common.committed(root, 'Scripts/CI/original_editor_debug_job_admission.py')
        common.committed(root, 'Scripts/CI/SDKPrivateMirror/prepare_debug_job_admission.py')
        common.committed(root, 'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py')
        composition['source_review'] = composition['read_source_review'](root,
            {'path': composition['INPUTS'], 'sha256': composition['INPUT_SHA256']}, composition['SDK_REVISION'])
        handoff, selected, values, observation_raw = source_preflight(source_directory, mirror, hosted, sdk)
        closure, closure_pin = mirror_closure(mirror_directory, handoff, selected, expected_closure, mirror)
        endpoint = 'repos/' + hosted['MIRROR_REPOSITORY'] + '/releases/' + str(closure['mirror_release_id'])
        live_release = mirror['api'](endpoint)
        pages = mirror['api'](endpoint + '/assets?per_page=100', '--paginate', '--slurp')
        require(isinstance(pages, list) and all(isinstance(page, list) for page in pages),
                'Malformed actual Debug mirror asset pages')
        live_assets = [row for page in pages for row in page]
        mirror['verify_reference'](closure_pin, {row['id']: row for row in live_assets})
        require(mirror['readback'](closure_pin) == {'bytes': closure_pin['size'], 'sha256': expected_closure}
                and mirror['anonymous_private'](closure['mirror_release_id']) == 404,
                'Actual Debug mirror closure changed or is not private')
        final_source = common.module(root, 'Scripts/CI/final_integration_source.py')
        product, notice = common.verify_product_binding(root, expected_manifest, scope.SOURCE_SHA, final_source)
        binding = {'manifest': common.MANIFEST, 'sha256': expected_manifest}
        small, small_ids = common.exact_small_metadata(mirror_directory, closure, VARIANT, values)
        config = proposal_config(handoff, closure, observation_raw, values, small, small_ids,
                                 binding, hosted, shared, composition)
        producer = hosted['validate_producer_metadata'](config, values['packet'], json.loads(observation_raw))
        hosted['validate_mirror_metadata'](config, live_release, live_assets)
        require(config['shared_runtime']['hanlin_revision'] == product['hanlin_source']
                and config['shared_runtime']['swift_ai_revision'] == product['swift_ai_sdk_source'],
                'Successful Debug shared source differs from final app source')
        require(common.git(root, 'rev-parse', 'HEAD').decode().strip() == head
                and not common.git(root, 'status', '--porcelain'), 'Final source changed during Debug preparation')
        hosted['validate_mirror_metadata'](config, mirror['api'](endpoint), live_assets)
        files = {INPUT: common.encoded(config), OBSERVATION: observation_raw}
        require(all(0 < len(raw) <= common.LIMIT for raw in files.values()), 'Oversized Debug proposal')
        receipt = {'schema': 'otzaria.successful-debug-job-admission-preparation/1',
            'status': 'DEBUG_CONFIGURATION_PROPOSAL_REQUIRES_COMMIT_AND_ORIGINAL_RESTORED_ADMISSION',
            'source_checkout_sha': head, 'actual_sdk_source_sha': scope.SOURCE_SHA,
            'actual_sdk_run_id': scope.RUN_ID, 'actual_sdk_run_attempt': 1,
            'actual_workflow_conclusion': 'failure', 'actual_debug_job_id': scope.JOB_ID,
            'actual_debug_job_conclusion': 'success', 'hosted_producer': producer,
            'mirror_release_id': closure['mirror_release_id'], 'mirror_closure_asset': closure_pin,
            'final_product_source': product, 'qualified_sdk_notice': notice,
            'files': {name: {'bytes': len(raw), 'sha256': common.digest(raw)} for name, raw in files.items()},
            'framework_archives_expanded': 0, 'binary_sdk_admitted': False,
            'app_native_acceptance_granted': False, 'release_acceptance_granted': False,
            'signatures_written': 0, 'uploads_executed': 0}
        output.mkdir(parents=True)
        for name, raw in files.items():
            path = output / common.relative(name)
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open('xb') as stream:
                stream.write(raw)
        with (output / 'DEBUG_PREPARATION.json').open('xb') as stream:
            stream.write(common.encoded(receipt))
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
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(prepare(args.root, args.source_handoff, args.mirror,
        args.mirror_closure_sha256, args.final_manifest_sha256, args.output), sort_keys=True))


if __name__ == '__main__':
    main()
