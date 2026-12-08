"""Read genuine Release products of the current original two-host SDK source.

This retains the original Debug ABI and its source owner, then authenticates the
distinct real Release compiler and (when present) its bounded postbuild owner.
It adds no compiler, resource, UI, signature or shared-ownership acceptance.
"""
from datetime import datetime
import hashlib
import uuid
import json
from pathlib import Path
import subprocess

import original_editor_split_admission as split

SOURCE = split.SOURCE
PROFILE_PATH = Path(__file__).with_name('original-editor-split-release-917570b6.provenance.json')
PROFILE_SHA256 = '222004cb60016dcc0f262a3a2fae8be9a9cdc04a7e4ed79e266bf25fc15cd42c'
SCHEMA = 'otzaria.original-editor.split-release-provenance/1'
POSTBUILD_SCHEMA = 'otzaria.original-editor.release-device-postbuild-execution/1'
SIMULATOR_POSTBUILD_SCHEMA = 'otzaria.original-editor.release-simulator-postbuild-execution/1'


def require(value, message):
    if not value:
        raise RuntimeError(message)


def selected(value):
    return value.get('source_sha') == SOURCE


def profile():
    require(PROFILE_PATH.is_file() and not PROFILE_PATH.is_symlink()
            and split.digest(PROFILE_PATH) == PROFILE_SHA256,
            'Current original Release provenance profile changed')
    value = json.loads(PROFILE_PATH.read_bytes())
    debug = split.profile()
    require(value['schema'] == SCHEMA and value['source_sha'] == SOURCE
            and value['debug_profile_sha256'] == split.PROFILE_SHA256
            and value['debug_qualification_sha256'] == debug['qualification']['sha256']
            and value['native_acceptance_added'] is False
            and value['editor_ui_acceptance_added'] is False,
            'Unreviewed original Release source or acceptance scope')
    return value, debug



def application_review(value):
    """Read a committed Host annotation for one genuine completed Release owner."""
    p, _ = profile()
    matches = [row for row in p['variants'].values()
               if value.get('source_sha') == SOURCE
               and str(value.get('run_id')) == str(row['configuration_fields']['run_id'])]
    require(len(matches) == 1,
            'No genuine completed Release application owner is registered')
    variant = matches[0]
    binding = variant.get('application')
    require(type(binding) is dict,
            'Completed Release producer lacks its explicit Host application binding')
    pin = binding['review']
    relative = Path(pin['path'])
    require(relative.parent.as_posix() == 'Scripts/CI' and relative.suffix == '.json',
            'Release ownership review escaped its original CI source')
    path = PROFILE_PATH.parent / relative.name
    require(path.is_file() and not path.is_symlink() and path.stat().st_size == pin['bytes']
            and split.digest(path) == pin['sha256']
            and path.read_bytes() == subprocess.check_output(
                ['git', 'show', 'HEAD:' + relative.as_posix()], cwd=PROFILE_PATH.parents[2]),
            'Release ownership review differs from its committed source')
    review = json.loads(path.read_bytes())
    require(review.get('schema') == 'otzaria.local-application-shared-ownership-review/1'
            and review.get('scope') == 'EXACT_LOCAL_RELEASE_APPLICATION_COHORT_ONLY_NO_APP_ACCEPTANCE'
            and review.get('native_acceptance') is False and review.get('app_acceptance') is False
            and review['admission'] == binding['admission']
            and review['source_contract'] == binding['source_contract']
            and review['configuration']['source_tree'] == binding['source_tree']
            and review['qualification_canonical_sha256'] == variant['qualification']['canonical_sha256']
            and all(review['configuration'].get(k) == expected
                    for k, expected in variant['configuration_fields'].items()
                    if k in review['configuration']),
            'Release application review changed its original producer or acceptance scope')
    return review, pin['sha256'], variant


def is_application_owner(value):
    """Identity-only dispatch; the selected review still verifies every input."""
    if not selected(value):
        return False
    p, _ = profile()
    return any(str(value.get('run_id')) == str(row['configuration_fields']['run_id'])
               for row in p['variants'].values())


def validate_configuration(config):
    p, debug = profile()
    variant = p['variants'].get(config.get('platform'))
    require(type(variant) is dict,
            'No actual completed Release qualification is registered for this platform')
    require(config.get('schema') == 'otzaria.original-editor.production-input/1'
            and config.get('producer_kind') == 'local-mac'
            and config.get('repository') == 'davidpovarsky/anytype-swift'
            and config.get('source_sha') == SOURCE
            and config.get('configuration') == 'Release'
            and config.get('architectures') == ['arm64']
            and config.get('abi_provenance') == split.ABI_SCHEMA
            and 'postbuild_execution' not in config and 'execution_control' not in config,
            'Current Release cannot borrow the Debug producer or its variant')
    for name, expected in variant['configuration_fields'].items():
        require(config.get(name) == expected,
                'Actual original Release configuration changed: ' + name)
    shared = config.get('shared_runtime', {})
    application_fields = {'hanlin_source_mode', 'host_application_source_contract'}
    bound = bool(application_fields & set(shared))
    if bound:
        binding = variant.get('application')
        require(type(binding) is dict
                and application_fields <= set(shared)
                and shared['hanlin_source_mode'] == 'application-v1'
                and shared['host_application_source_contract'] == binding['source_contract']
                and config.get('source_tree') == binding['source_tree']
                and split.canonical(config) == binding['admission']['canonical_sha256'],
                'Release Host annotations differ from their exact original application binding')
    for name, expected in variant.get('canonical_fields', {}).items():
        observed = config.get(name)
        if name == 'shared_runtime' and bound:
            observed = {k: v for k, v in shared.items() if k not in application_fields}
        require(split.canonical(observed) == expected,
                'Actual original Release structured field changed: ' + name)
    for name, row in variant['receipts'].items():
        actual = config.get('local_receipts', {}).get(name, {})
        require(actual.get('bytes') == row['bytes'] and actual.get('sha256') == row['sha256'],
                'Actual original Release receipt identity changed: ' + name)
    require(set(config['local_receipts']) == set(variant['receipts']),
            'Current Release receipt roles changed')
    post = variant.get('postbuild')
    require(('release_postbuild_execution' in config) == (post is not None),
            'Release postbuild controller must remain separately declared')
    if post is not None:
        require(split.canonical(config['release_postbuild_execution']) == post['canonical_sha256'],
                'Actual Release postbuild descriptor changed')
    consumer = variant.get('consumer_continuation')
    require(('release_consumer_execution' in config) == (consumer is not None),
            'Release consumer continuation must remain separately declared')
    if consumer is not None:
        require(post is not None and
                split.canonical(config['release_consumer_execution']) == consumer['canonical_sha256'],
                'Actual original consumer continuation descriptor changed')
    return p, debug, variant


def validate_archived_abi(values, config, heart, before):
    p, debug, variant = validate_configuration(config)
    role_map = {'abi': 'abi', 'abi_archived_component': 'abi_archived_component',
                'abi_execution': 'execution', 'abi_source_before': 'source_before',
                'source_before': 'source_before', 'source_after': 'source_after'}
    for name, original_name in role_map.items():
        expected = debug['receipts'][original_name]
        row = config['local_receipts'][name]
        require(split.canonical(values[name]) == expected['canonical_sha256']
                and row['bytes'] == expected['bytes'] and row['sha256'] == expected['sha256'],
                'Release replaced an original split ABI/source receipt: ' + name)
    require(split.canonical(before) == debug['receipts']['source_before']['canonical_sha256']
            and split.canonical(heart) == debug['canonical_fields']['heart'],
            'Release does not use the exact original split ABI/source owner')
    abi, component, original = values['abi'], values['abi_archived_component'], values['abi_execution']
    require(abi['native_component'] == component and abi['consumer_source_sha'] == SOURCE
            and abi['consumer_execution_sha256'] == config['local_receipts']['abi_execution']['sha256']
            and abi['native_receipts_modified'] is False and abi['native_builds_replayed'] == 0
            and original == before['execution_identity']['local_execution']
            and original['execution_id'] != config['run_id']
            and config['local_execution_sha256'] != abi['consumer_execution_sha256'],
            'Release reassigned or replayed the original native ABI producer')
    require(heart == {'schema': split.ABI_SCHEMA,
                      'receipt_sha256': debug['receipts']['abi']['sha256'],
                      'app_source_sha': SOURCE, 'producer_kind': 'local-mac', **component,
                      'status': 'PASS', 'original_component_status': component['status']},
            'Release component differs from the actual original import ABI')
    observed = values['abi_archived_verification']
    retained = p['original_archived_verification']
    row = config['local_receipts']['abi_archived_verification']
    require(row['bytes'] == retained['bytes'] and row['sha256'] == retained['sha256']
            and split.canonical(observed) == retained['canonical_sha256']
            and observed['schema'] == 'otzaria.archived-native-application-verification/1'
            and observed['status'] == 'CURRENT_ORIGINAL_ARCHIVED_NATIVE_VERIFIER_PASS'
            and observed['verification_source'] == 'UNCHANGED_ORIGINAL_SPLIT_FINALIZER_IMPORT_ABI_AFTER'
            and observed['producer_source_sha'] == SOURCE
            and observed['observed_heart'] == heart
            and observed['abi_sha256'] == debug['receipts']['abi']['sha256']
            and observed['component_sha256'] == debug['receipts']['abi_archived_component']['sha256']
            and observed['source_observation_sha256'] == debug['receipts']['source_before']['sha256']
            and observed['finalization_execution_sha256'] ==
                debug['receipts']['split_finalization_execution']['sha256']
            and observed['original_stdout_sha256'] == observed['finalization_execution_sha256']
            and observed['source_unchanged'] is True
            and type(observed['returncode']) is int and observed['returncode'] == 0
            and type(observed['new_native_tests']) is int and observed['new_native_tests'] == 0
            and observed['new_sdk_or_ui_credit'] is False,
            'Original split finalizer Import ABI verification changed')
    return {'schema': split.ABI_SCHEMA, 'current_debug_owner_source': SOURCE,
            'current_debug_owner_execution_sha256': debug['receipts']['execution']['sha256'],
            'original_native_producer_identity': component['original_native_producer_identity'],
            'component_sha256': debug['receipts']['abi_archived_component']['sha256'],
            'scope': 'EXACT_ORIGINAL_SPLIT_DEBUG_ABI_OWNER_RETAINED_BY_RELEASE',
            'native_builds_replayed': 0, 'new_sdk_or_ui_credit': False}


def validate_simulator_postbuild_runtime(config, qualification, continuation, post, debug_owner):
    """Bind a new actual Simulator runtime without relabelling its compiler."""
    require(config['platform'] == 'iphonesimulator'
            and continuation['schema'] == SIMULATOR_POSTBUILD_SCHEMA
            and 'consumer_continuation' not in qualification
            and 'release_consumer_execution' not in config
            and type(post.get('runtime')) is dict,
            'Simulator postbuild requires its exact single runtime continuation')
    pinned = post['runtime']
    runtime = continuation.get('runtime_execution', {})
    compiled = qualification['execution_identity']['local_execution']
    control = continuation['controller']
    descriptor_sha = hashlib.sha256(
        (json.dumps(runtime, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
    require(split.canonical(runtime) == pinned['execution']['canonical_sha256']
            and descriptor_sha == pinned['execution']['sha256']
            == continuation['runtime_execution_sha256']
            and runtime.get('schema') == 'otzaria.original-editor.release-execution/1'
            and runtime.get('repository') == config['repository']
            and runtime.get('source_sha') == config['source_sha']
            and runtime.get('source_tree') == compiled['source_tree']
            and runtime.get('execution_id') == continuation['execution_id']
            and runtime.get('execution_id') not in {config['run_id'], debug_owner['run_id']}
            and runtime.get('control_sha') == control['sha'] == post['controller_sha']
            and runtime.get('control_tree') == control['tree']
            and runtime.get('control_root') == control['root']
            and runtime.get('control_files') == control['files']
            and runtime.get('root') == compiled['root'] == continuation['root']
            and runtime.get('work_root') == compiled['work_root'] == continuation['work_root']
            and runtime.get('evidence_root') == continuation['evidence_root']
            and runtime.get('evidence_root') != compiled['evidence_root']
            and continuation['runtime_execution_path'] ==
                str(Path(continuation['evidence_root']) / 'release-execution.json')
            and runtime.get('configuration') == 'Release-Anytype'
            and runtime.get('platform') == 'iphonesimulator'
            and runtime.get('architectures') == ['arm64']
            and runtime.get('host') == compiled['host']
            and runtime['host'].get('system') == 'Darwin'
            and runtime['host'].get('architecture') == 'arm64'
            and runtime['host'].get('hostname')
            and runtime.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and runtime.get('purpose') == 'ACTUAL_ORIGINAL_RELEASE_SIMULATOR_POSTBUILD_NOT_COMPILER'
            and runtime.get('compiled_execution_id') == config['run_id']
            and runtime.get('compiled_execution_sha256') == config['local_execution_sha256']
            and runtime.get('original_inputs_sha256') == post['original_inputs_sha256']
            and runtime.get('started_at') == continuation['started_at'],
            'Actual Simulator runtime descriptor differs from its distinct original owner')
    uuid_value = runtime['execution_id']
    require(uuid_value.startswith('local-')
            and str(uuid.UUID(uuid_value[6:])) == uuid_value[6:],
            'Actual Simulator continuation UUID is malformed')
    preflight = qualification.get('preflight', {})
    require(split.canonical(preflight) == pinned['preflight_canonical_sha256']
            and preflight.get('status') == 'PREFLIGHT_PASS_UI_NOT_RUN'
            and preflight.get('platform') == 'iphonesimulator'
            and {k: preflight.get(k) for k in ('source_sha', 'run_id', 'run_attempt')} ==
                {'source_sha': config['source_sha'], 'run_id': uuid_value, 'run_attempt': '1'}
            and all(preflight.get(k) == qualification.get(k) for k in ('xcode', 'swift', 'sdk')),
            'Actual Simulator preflight does not belong to its runtime continuation')
    selected = preflight.get('selected', {}).get('ipad', {})
    udid = selected.get('udid', '')
    require(isinstance(udid, str) and str(uuid.UUID(udid)).upper() == udid.upper()
            and udid != pinned['original_compiler_simulator_udid']
            and selected.get('name') == 'OriginalEditor-Release-' + uuid_value + '-ipad',
            'Simulator continuation reused or renamed another owner device')
    capture = qualification.get('capture_identity', {})
    require(split.canonical(capture) == pinned['capture_canonical_sha256']
            and capture.get('schema') == 'otzaria.original-editor.release-capture-identity/1'
            and capture.get('release_execution_id') == uuid_value
            and capture.get('release_execution_sha256') == descriptor_sha
            and capture.get('descriptor') ==
                str(Path(continuation['evidence_root']) / 'release-capture-local-execution.json')
            and capture.get('original_debug_execution_id') == debug_owner['run_id']
            and capture.get('original_debug_execution_sha256') == debug_owner['local_execution_sha256']
            and capture.get('scope') == 'actual_resource_runs_only'
            and capture.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'Actual original capture identity replaced the runtime or qualified Debug owner')
    cleanup = qualification.get('owned_simulator_cleanup', {})
    require(split.canonical(cleanup) == pinned['cleanup_canonical_sha256']
            and cleanup == {'status': 'PASS', 'udid': udid, 'name': selected['name'],
                            'owned_simulator_removed': True},
            'Actual Simulator continuation did not clean up its own exact device')
    started = datetime.fromisoformat(runtime['started_at'])
    compiled_started = datetime.fromisoformat(compiled['started_at'])
    finished = datetime.fromisoformat(qualification['finished_at'])
    require(started.tzinfo is not None and compiled_started.tzinfo is not None
            and finished.tzinfo is not None and finished >= started >= compiled_started,
            'Actual compiler and Simulator runtime execution ordering differs')
    return {'schema': SIMULATOR_POSTBUILD_SCHEMA,
            'execution_id': uuid_value, 'controller_sha': post['controller_sha'],
            'execution_sha256': descriptor_sha, 'owned_simulator_udid': udid,
            'capture_canonical_sha256': pinned['capture_canonical_sha256'],
            'cleanup_canonical_sha256': pinned['cleanup_canonical_sha256'],
            'compiler_execution_id': config['run_id'],
            'scope': 'ACTUAL_ORIGINAL_SIMULATOR_POSTBUILD_IDENTITY_ONLY'}

def validate_controls(config, qualification, before):
    p, debug, variant = validate_configuration(config)
    require(split.canonical(qualification) == variant['qualification']['canonical_sha256']
            and config['qualification_sha256'] == variant['qualification']['sha256'],
            'Actual completed original Release qualification changed')
    require(qualification['debug_simulator_qualification_sha256'] == debug['qualification']['sha256']
            and split.canonical(before) == debug['receipts']['source_before']['canonical_sha256']
            and qualification['debug_execution_control'] == config['debug_execution_control'],
            'Release lost the unchanged completed Debug SDK or its controller')
    value = config['debug_execution_control']
    owner = before['execution_identity']
    require(set(value) == {'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256', 'observation'}
            and value['source_sha'] == SOURCE
            and value['run_id'] == owner['run_id']
            and value['run_attempt'] == owner['run_attempt'] == '1'
            and value['local_execution_sha256'] == owner['local_execution_sha256']
            and value['run_id'] != config['run_id']
            and value['local_execution_sha256'] != config['local_execution_sha256']
            and split.canonical(value['observation']) == debug['canonical_fields']['execution_control'],
            'Release substituted a Debug split compiler identity')
    result = {'schema': split.SCHEMA, 'source_sha': SOURCE,
              'controller_sha': split.CONTROL, 'debug_execution_id': value['run_id'],
              'debug_local_execution_sha256': value['local_execution_sha256'],
              'debug_qualification_sha256': debug['qualification']['sha256']}
    post = variant.get('postbuild')
    if post is None:
        require('resumed_from' not in qualification and 'release_postbuild_execution' not in config
                and 'consumer_continuation' not in qualification
                and 'release_consumer_execution' not in config,
                'Unreviewed Release continuation')
        return result, None
    continuation = config['release_postbuild_execution']
    post_schema = (SIMULATOR_POSTBUILD_SCHEMA if config['platform'] == 'iphonesimulator'
                   else POSTBUILD_SCHEMA)
    require(continuation == qualification.get('resumed_from')
            and split.canonical(continuation) == post['canonical_sha256']
            and continuation['schema'] == post_schema
            and continuation['source_sha'] == SOURCE
            and continuation['compiled_owner'] == qualification['execution_identity']
            and continuation['compiled_control']['sha'] == config['control_sha']
            and continuation['controller']['sha'] == post['controller_sha']
            and continuation['controller']['sha'] != config['control_sha']
            and continuation['execution_id'] != config['run_id']
            and continuation['execution_id'] != value['run_id']
            and continuation['original_inputs_sha256'] == post['original_inputs_sha256']
            and continuation['original_terminal_sha256'] == post['original_terminal_sha256']
            and continuation['root'] == qualification['execution_identity']['local_execution']['root']
            and continuation['work_root'] == continuation['original_work']
            and continuation['evidence_root'] != continuation['original_evidence']
            and continuation['new_framework_builds'] == 0
            and continuation['original_failed_execution_preserved'] is True
            and continuation['original_public_api_evidence_reused'] is True
            and continuation['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and qualification['current_framework_builds'] == 0
            and qualification['owned_command_groups_drained'] is True,
            'Actual compiled and postbuild owners were combined or changed')
    started = datetime.fromisoformat(continuation['started_at'])
    finished = datetime.fromisoformat(qualification['finished_at'])
    require(started.tzinfo is not None and finished.tzinfo is not None and finished >= started,
            'Actual Release postbuild did not finish after its own start')
    proof = {'schema': post_schema,
             'compiler_control_sha': config['control_sha'],
             'compiler_execution_id': config['run_id'],
             'controller_sha': post['controller_sha'],
             'execution_id': continuation['execution_id'],
             'original_inputs_sha256': post['original_inputs_sha256'],
             'new_framework_builds': 0,
             'scope': 'ACTUAL_ORIGINAL_RELEASE_POSTBUILD_PROVENANCE_ONLY'}
    if config['platform'] == 'iphonesimulator':
        proof['runtime_provenance'] = validate_simulator_postbuild_runtime(
            config, qualification, continuation, post, owner)
    consumer = variant.get('consumer_continuation')
    if consumer is None:
        require('consumer_continuation' not in qualification and 'release_consumer_execution' not in config,
                'Unreviewed additional Release consumer')
        return result, proof
    current = config['release_consumer_execution']
    require(current == qualification.get('consumer_continuation')
            and split.canonical(current) == consumer['canonical_sha256']
            and current['schema'] == 'otzaria.original-editor.release-device-consumer-continuation/1'
            and current['source_sha'] == SOURCE
            and current['compiled_owner'] == qualification['execution_identity']
            and current['export_owner'] == continuation
            and current['controller']['sha'] == consumer['controller_sha']
            and current['controller']['sha'] not in {config['control_sha'], post['controller_sha']}
            and current['execution_id'] not in {config['run_id'], value['run_id'], continuation['execution_id']}
            and current['original_inputs_sha256'] == consumer['original_inputs_sha256']
            and current['original_terminal_sha256'] == consumer['original_terminal_sha256']
            and current['root'] == continuation['root']
            and current['original_work'] == current['work_root'] == continuation['work_root']
            and current['original_evidence'] == continuation['evidence_root']
            and current['evidence_root'] not in {current['original_evidence'], continuation['original_evidence']}
            and current['consumer_source'] == consumer['source']
            and qualification['compiled_consumer_api_probe_sha256'] == consumer['source']['sha256']
            and current['new_framework_builds'] == 0 and current['native_reexports'] == 0
            and qualification['current_native_reexports'] == 0
            and current['original_failed_execution_preserved'] is True
            and current['original_export_evidence_reused'] is True
            and current['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'Completed original compiler/export/consumer ownership chain changed')
    consumer_started = datetime.fromisoformat(current['started_at'])
    require(consumer_started.tzinfo is not None and finished >= consumer_started >= started,
            'Actual original consumer execution ordering differs')
    proof['consumer_provenance'] = {
        'schema': current['schema'], 'controller_sha': consumer['controller_sha'],
        'execution_id': current['execution_id'], 'original_inputs_sha256': current['original_inputs_sha256'],
        'consumer_source': current['consumer_source'], 'new_framework_builds': 0, 'native_reexports': 0}
    return result, proof
