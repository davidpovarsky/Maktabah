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
PROFILE_SHA256 = '5a8f598ede88849cd2797ef3a86349434726a1e59946725cb87524cda3608720'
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


def validate_prior_simulator_postbuild(config, qualification, continuation, post, debug_owner):
    """Retain one actual failed postbuild; it grants no runtime acceptance."""
    names = {'prior_postbuild', 'prior_postbuild_evidence',
             'prior_postbuild_terminal_sha256', 'prior_postbuild_descriptor_sha256',
             'prior_postbuild_continuation_sha256'}
    pin = post.get('prior_postbuild')
    if pin is None:
        require(not names & set(continuation),
                'Unreviewed prior Simulator postbuild owner')
        return None
    require(config['platform'] == 'iphonesimulator' and names <= set(continuation),
            'A prior Simulator failure requires its complete separate provenance')
    prior = continuation['prior_postbuild']
    runtime = prior.get('runtime_execution', {})
    compiled = qualification['execution_identity']['local_execution']
    control = prior.get('controller', {})
    descriptor_sha = hashlib.sha256(
        (json.dumps(runtime, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
    prior_sha = hashlib.sha256(
        (json.dumps(prior, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
    require(split.canonical(prior) == pin['canonical_sha256']
            and prior_sha == pin['continuation_sha256']
            == continuation['prior_postbuild_continuation_sha256']
            and descriptor_sha == pin['descriptor_sha256']
            == continuation['prior_postbuild_descriptor_sha256']
            == prior['runtime_execution_sha256']
            and continuation['prior_postbuild_terminal_sha256'] == pin['terminal_sha256']
            and prior.get('schema') == SIMULATOR_POSTBUILD_SCHEMA
            and prior.get('source_sha') == config['source_sha']
            and prior.get('compiled_owner') == qualification['execution_identity']
            and prior.get('compiled_control') == continuation['compiled_control']
            and control.get('sha') == pin['controller_sha']
            and control['sha'] not in {config['control_sha'], post['controller_sha']}
            and prior.get('execution_id') == pin['execution_id']
            and prior['execution_id'] not in {
                config['run_id'], debug_owner['run_id'], continuation['execution_id']}
            and prior.get('original_inputs_sha256') == pin['original_inputs_sha256']
            and prior['original_inputs_sha256'] != post['original_inputs_sha256']
            and prior.get('original_terminal_sha256') == pin['original_terminal_sha256']
            == continuation['original_terminal_sha256']
            and prior.get('original_evidence') == continuation['original_evidence']
            and prior.get('root') == continuation['root']
            and prior.get('original_work') == prior.get('work_root') == continuation['work_root']
            and prior.get('evidence_root') == continuation['prior_postbuild_evidence']
            and prior['evidence_root'] not in {prior['original_evidence'], continuation['evidence_root']}
            and prior.get('new_framework_builds') == 0
            and prior.get('original_failed_execution_preserved') is True
            and prior.get('original_public_api_evidence_reused') is True
            and prior.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and not names & set(prior),
            'The actual failed prior Simulator/compiler ownership chain changed')
    require(runtime.get('schema') == 'otzaria.original-editor.release-execution/1'
            and runtime.get('repository') == config['repository']
            and runtime.get('execution_id') == prior['execution_id']
            and runtime.get('source_sha') == config['source_sha']
            and runtime.get('source_tree') == compiled['source_tree']
            and runtime.get('control_sha') == control['sha']
            and runtime.get('control_root') == control['root']
            and runtime.get('control_tree') == control['tree']
            and runtime.get('control_files') == control['files']
            and runtime.get('host') == compiled['host']
            and runtime.get('root') == prior['root']
            and runtime.get('work_root') == prior['work_root']
            and runtime.get('evidence_root') == prior['evidence_root']
            and prior['runtime_execution_path'] ==
                str(Path(prior['evidence_root']) / 'release-execution.json')
            and runtime.get('platform') == 'iphonesimulator'
            and runtime.get('configuration') == 'Release-Anytype'
            and runtime.get('architectures') == ['arm64']
            and runtime.get('compiled_execution_id') == config['run_id']
            and runtime.get('compiled_execution_sha256') == config['local_execution_sha256']
            and runtime.get('original_inputs_sha256') == pin['original_inputs_sha256']
            and runtime.get('started_at') == prior['started_at']
            and runtime.get('purpose') == 'ACTUAL_ORIGINAL_RELEASE_SIMULATOR_POSTBUILD_NOT_COMPILER'
            and runtime.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'The failed prior runtime was relabelled as another compiler or continuation')
    failure = pin['failure']
    cleanup = failure['owned_simulator_cleanup']
    require(failure['status'] == 'FAIL'
            and failure['phase'] == 'CONTINUATION_ORIGINAL_RELEASE_COMPILED_OUTPUTS'
            and failure['error_type'] == 'RuntimeError'
            and failure['error'] == 'Unreviewed universal framework signing transform'
            and failure['original_framework_build'] == 'PASS'
            and failure['external_consumer_build'] == 'NOT_RUN'
            and failure['verified_runtime_observations'] == []
            and failure['current_framework_builds'] == 0
            and failure['owned_command_groups_drained'] is True
            and cleanup['status'] == 'PASS' and cleanup['owned_simulator_removed'] is True
            and cleanup['name'] == 'OriginalEditor-Release-' + prior['execution_id'] + '-ipad'
            and cleanup['udid'] != qualification['preflight']['selected']['ipad']['udid'],
            'An unsuccessful prior Simulator attempt cannot grant runtime acceptance or reuse its device')
    started = datetime.fromisoformat(prior['started_at'])
    failed = datetime.fromisoformat(failure['finished_at'])
    current = datetime.fromisoformat(continuation['started_at'])
    require(all(value.tzinfo is not None for value in (started, failed, current))
            and current >= failed >= started,
            'The actual prior failure and current Simulator execution ordering differs')
    return {'schema': SIMULATOR_POSTBUILD_SCHEMA,
            'execution_id': prior['execution_id'], 'controller_sha': control['sha'],
            'terminal_sha256': pin['terminal_sha256'],
            'descriptor_sha256': descriptor_sha, 'new_framework_builds': 0,
            'scope': 'EXACT_FAILED_PRIOR_POSTBUILD_NO_RUNTIME_ACCEPTANCE'}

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
    prior = validate_prior_simulator_postbuild(config, qualification, continuation, post, debug_owner)
    return {'schema': SIMULATOR_POSTBUILD_SCHEMA,
            'execution_id': uuid_value, 'controller_sha': post['controller_sha'],
            'execution_sha256': descriptor_sha, 'owned_simulator_udid': udid,
            'capture_canonical_sha256': pinned['capture_canonical_sha256'],
            'cleanup_canonical_sha256': pinned['cleanup_canonical_sha256'],
            'compiler_execution_id': config['run_id'],
            'scope': 'ACTUAL_ORIGINAL_SIMULATOR_POSTBUILD_IDENTITY_ONLY',
            **({'prior_failed_postbuild': prior} if prior else {})}


def validate_restored_finalization(config, qualification, current, continuation, pin, debug_owner):
    """Admit an independent authenticated copy without restoring old physical identity."""
    value = current['restored_finalization']
    profile = value['profile']
    controller = value['restoration_controller']
    finalizer = current['finalization_execution']
    compiled = qualification['execution_identity']['local_execution']
    runtime_control = current['handoff']['contract']['controller']
    wire = lambda item: (json.dumps(item, indent=2, sort_keys=True) + '\n').encode()
    require(split.canonical(value) == pin['canonical_sha256']
            and value['schema'] == 'otzaria.original-editor.independent-restored-finalization/1'
            and value['profile_sha256'] == pin['profile_sha256']
            and hashlib.sha256(wire(profile)).hexdigest() == value['profile_sha256']
            and profile['schema'] == 'otzaria.original-editor.independent-restored-finalization-input/1'
            and profile['source_sha'] == SOURCE
            and profile['parent_control'] == runtime_control['sha']
            and value['old_anchor_sha256'] == profile['anchor_sha256'] == current['anchor_sha256']
            and value['event_cause'] == profile['physical_event_cause'] == 'UNKNOWN'
            and value['old_same_path_custody_readmitted'] is False
            and profile['old_same_path_custody_status'] == 'FAILED_PRESERVED_NOT_READMITTED'
            and value['compiler_physical_identity_transferred'] is False
            and profile['compiler_physical_identity_transferred'] is False
            and value['old_physical_identity_survived'] is False
            and profile['old_physical_identity_survived'] is False
            and value['new_framework_builds'] == value['new_consumer_builds']
                == value['native_reexports'] == value['new_runtime_runs'] == 0
            and profile['new_framework_builds'] == profile['new_consumer_builds']
                == profile['native_reexports'] == profile['new_runtime_runs'] == 0
            and value['acceptance'] == profile['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'Independent restoration changed its exact original packets or readmitted failed physical custody')
    require(value['original_compiler'] == qualification['execution_identity']
            and value['original_export_consumer'] == continuation
            and value['completed_runtime_result_sha256'] == profile['actual_runtime_sha256']
                == current['runtime_result_sha256']
            and {k: value['completed_runtime_controller'][k] for k in ('sha', 'tree', 'files')} == runtime_control
            and value['completed_runtime_controller']['root'] == profile['parent_control_root']
            and value['restoration_execution'] == finalizer
            and controller['sha'] == pin['controller_sha']
            and split.canonical(controller) == pin['controller_canonical_sha256']
            and controller['sha'] not in {runtime_control['sha'], config['control_sha'], continuation['controller']['sha']}
            and set(controller) == set(value['completed_runtime_controller']) == {'root', 'sha', 'tree', 'files'}
            and (finalizer['control_sha'], finalizer['control_tree'], finalizer['control_root'], finalizer['control_files']) ==
                (controller['sha'], controller['tree'], controller['root'], controller['files']),
            'Actual restoration, original compiler and completed runtime controllers were combined')
    prefix = 'Tools/OriginalEditor/ApplicationRelease/'
    added = {prefix + name for name in (
        'application_release_restored_finalize.py', 'run_application_release_restored_finalize.py',
        'release-simulator01-restored-finalization-inputs.json', 'RELEASE_RESTORED_FINALIZATION_INVERSE.json')}
    require(set(controller['files']) == set(runtime_control['files']) | added
            and all(controller['files'][key] == row for key, row in runtime_control['files'].items())
            and controller['files'][prefix + 'release-simulator01-restored-finalization-inputs.json']['sha256']
                == value['profile_sha256'],
            'Independent restoration altered an original runtime, source, ownership or package helper')
    root = Path(compiled['root'])
    work = root / profile['new_work_relative']
    evidence = root / profile['new_evidence_relative']
    require(profile['original_source_root'] == str(root)
            and str(root / profile['original_work_relative']) == compiled['work_root']
            and work.parent == evidence.parent == root / 'build'
            and work != evidence and str(work) != compiled['work_root']
            and str(evidence) not in {compiled['evidence_root'], continuation['evidence_root'],
                                      continuation['prior_postbuild']['evidence_root']}
            and value['new_work_root'] == finalizer['work_root'] == str(work)
            and value['new_evidence_root'] == finalizer['evidence_root'] == str(evidence)
            and finalizer['purpose'] == 'ACTUAL_INDEPENDENT_RESTORED_RELEASE_OWNERSHIP_AND_PACKAGE_ONLY'
            and finalizer['owner'] == 'ChatGPT/OTZ-RELEASE-FIRST-RECOVERY-PRO/root'
            and finalizer['coordination_owner'] == profile['execution_owner']
            and profile['execution_owner']['agent_path'] == '/root'
            and qualification['distribution'] == str(work / 'distribution')
            and config['distribution_root'] == (work / 'distribution').relative_to(root).as_posix()
            and config['distribution_manifest_path'] == (evidence / 'framework-distribution.json').relative_to(root).as_posix()
            and config['archive_path'] == (evidence / 'Release-SDK.zip').relative_to(root).as_posix(),
            'Restored copies lost their new real path/owner or relabelled the original compiler work')
    handoff = current['handoff']
    require(profile['handoff']['sha256'] == current['handoff_sha256']
            and profile['forward_archive']['sha256'] == handoff['archive_sha256']
            and profile['forward_transport']['sha256'] == handoff['transport_sha256']
            and profile['return_archive']['sha256'] == current['return_archive_sha256']
            and profile['return_transport']['sha256'] == current['return_transport_sha256']
            and value['forward_restore']['status'] == value['return_restore']['status']
                == 'EXACT_TRANSPORT_RESTORED_NOT_ACCEPTANCE'
            and value['forward_restore']['archive_sha256'] == profile['forward_archive']['sha256']
            and value['return_restore']['archive_sha256'] == profile['return_archive']['sha256']
            and value['forward_restore']['host'] == value['return_restore']['host'] == compiled['host']
            and value['forward_restore']['destination'] == str(work / 'restored-forward')
            and value['return_restore']['destination'] == str(evidence / 'returned-runtime'),
            'The restored inputs were not independently authenticated on the actual original Mac')
    copies = value['owned_copies']
    cache = copies['package_cache']
    quarantine = copies['cache_quarantine']
    require(copies['copy_method'] == 'ORIGINAL_NATIVE_APFS_CLONEFILE_NO_COPY_FALLBACK'
            and copies['compiler_physical_identity_transferred'] is False
            and copies['old_physical_identity_survived'] is False
            and copies['distribution_source'] == str(Path(compiled['work_root']) / 'distribution')
            and copies['distribution_copy'] == str(work / 'distribution')
            and copies['distribution_manifest_sha256'] == profile['original_distribution_manifest_sha256']
            and copies['distribution_files'] == profile['original_distribution_members']
            and copies['distribution_bytes'] == profile['original_distribution_bytes']
            and copies['consumer_copy'] == str(work / 'consumer-derived/Build/Products/Release-iphonesimulator/OriginalEditorConsumer.app')
            and copies['consumer_inventory_sha256'] == handoff['consumer_inventory_sha256']
            and value['physical_inventory_sha256'] == pin['physical_inventory_sha256']
            and cache['status'] == 'QUALIFIED_PRIVATE_PACKAGE_INPUTS_ONLY'
            and cache['source_root'] == str(root)
            and cache['seed'] == str(Path(debug_owner['local_execution']['work_root']) / 'producer-derived-preserved')
            and cache['private_derived'] == str(work / 'producer-derived')
            and cache['source_donor_unchanged'] is True and cache['cloned_only_source_packages'] is True
            and cache['copied_compiler_outputs'] == 0 and cache['clone_fallback_allowed'] is False
            and cache['git_relocation']['status'] == 'VERIFIED_PRIVATE_GIT_ALTERNATES_RELOCATED'
            and cache['git_relocation']['source_donor_unchanged'] is True
            and cache['git_relocation']['grants_product_acceptance'] is False
            and quarantine['from'] == str(work / 'producer-derived')
            and quarantine['to'] == str(work / 'producer-derived-preserved')
            and quarantine['copied_compiler_outputs'] == 0
            and isinstance(quarantine['device'], int) and isinstance(quarantine['inode'], int)
            and quarantine['device'] > 0 and quarantine['inode'] > 0
            and controller['files'][prefix + 'application_split_release_package_cache.py']['sha256']
                == profile['cache_helper_sha256']
            and controller['files'][prefix + 'application-split-release-package-cache.json']['sha256']
                == profile['cache_policy_sha256'],
            'Restored SDK/app/source-cache copies lost the exact original no-replay ownership route')
    prior = value['prior_failed_admissions']
    expected = {row['path']: row for row in profile['prior_admission_files']}
    actual = {row['path']: row for row in prior['files']}
    require(len(expected) == len(actual) == len(prior['files']) == 5
            and set(actual) == set(expected)
            and all(all(actual[path][key] == item for key, item in row.items()) for path, row in expected.items())
            and prior['physical_event_cause'] == 'UNKNOWN'
            and prior['old_same_path_custody_status'] == 'FAILED_PRESERVED_NOT_READMITTED'
            and prior['acceptance'] == 'NO_QUALIFICATION_GRANTED_BY_OLD_REFUSALS',
            'Original failed physical-custody evidence was lost or converted into acceptance')
    wanted = [row for row in prior['files'] if row['role'] == 'closed-admission-result']
    raw_results = pin['prior_admission_results']
    require(len(wanted) == len(raw_results) == 2, 'Both actual failed finalization admissions are required')
    previous_hash = None
    for row, raw in zip(wanted, raw_results):
        body = raw.encode('utf-8')
        require(len(body) == row['bytes'] and hashlib.sha256(body).hexdigest() == row['sha256'],
                'Raw failed finalization record differs from its authenticated original bytes')
        record = json.loads(raw)
        require(record['returncode'] == 1 and record['source'] == SOURCE
                and record['control'] == runtime_control['sha']
                and record['finished_at'] and record['started_at']
                and datetime.fromisoformat(record['started_at']) <= datetime.fromisoformat(record['finished_at'])
                <= datetime.fromisoformat(finalizer['started_at']),
                'A completed successful or later admission was substituted for an original failure')
        if previous_hash is not None:
            require(record['status'] == 'FAIL'
                    and record['phase'] == 'FINALIZATION_ADMISSION_BEFORE_QUALIFICATION'
                    and record['prior_finalization_admission_sha256'] == previous_hash,
                    'The actual second physical-custody refusal was relabelled')
        previous_hash = row['sha256']
    return {'controller': {k: controller[k] for k in ('sha', 'tree', 'files')},
            'work_root': str(work), 'purpose': finalizer['purpose'],
            'proof': {'schema': value['schema'], 'scope': 'ACTUAL_INDEPENDENT_RESTORED_COPY_IDENTITY_ONLY',
                      'controller_sha': controller['sha'], 'profile_sha256': value['profile_sha256'],
                      'physical_inventory_sha256': value['physical_inventory_sha256'],
                      'old_same_path_custody_readmitted': False, 'physical_event_cause': 'UNKNOWN',
                      'new_framework_builds': 0, 'new_consumer_builds': 0, 'new_runtime_runs': 0}}


def validate_cross_mac_runtime(config, qualification, continuation, post, pin, debug_owner):
    """Bind actual remote runtime and original-owner finalization separately."""
    current = qualification['runtime_continuation']
    wire = lambda value: hashlib.sha256(
        (json.dumps(value, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
    require(split.canonical(current) == pin['canonical_sha256']
            and current['schema'] == 'otzaria.original-editor.release-cross-mac-runtime/1'
            and current['anchor_sha256'] == pin['anchor_sha256']
            and current['failed_mac1_execution_sha256'] == pin['failed_execution']['sha256']
            and current['handoff_sha256'] == pin['handoff_sha256']
            and current['return_transport_sha256'] == pin['return_transport_sha256']
            and current['return_archive_sha256'] == pin['return_archive_sha256']
            and current['runtime_result_sha256'] == pin['runtime_result_sha256']
            and current['new_framework_builds'] == current['new_consumer_builds']
                == current['native_reexports'] == 0
            and current['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and qualification['current_framework_builds'] == qualification['current_consumer_builds']
                == qualification['current_native_reexports'] == 0,
            'Actual cross-Mac continuation changed its original source, evidence or replay scope')
    failed = current['failed_mac1_execution']
    compiled = qualification['execution_identity']['local_execution']
    require(wire(failed) == pin['failed_execution']['sha256']
            and split.canonical(failed) == pin['failed_execution']['canonical_sha256']
            and failed['execution_identity'] == qualification['execution_identity']
            and failed['resumed_from'] == continuation
            and failed['status'] == 'FAIL' and failed['phase'] == 'ACTUAL_RELEASE_EXTERNAL_RESOURCE_RUNTIME'
            and failed['error_type'] == 'TimeoutExpired'
            and failed['error'] == str(subprocess.TimeoutExpired(
                ['xcrun', 'simctl', 'bootstatus', failed['preflight']['selected']['ipad']['udid'], '-b'], 600))
            and failed['original_framework_build'] == failed['external_consumer_build'] == 'PASS'
            and failed['verified_runtime_observations'] == []
            and failed['owned_command_groups_drained'] is True
            and not failed.get('cleanup_error') and not failed.get('final_observation_error'),
            'The actual failed first-Mac runtime was replaced or granted acceptance')
    retained = validate_simulator_postbuild_runtime(
        config, failed, continuation, post, debug_owner)
    handoff = current['handoff']
    contract = handoff['contract']
    result = current['runtime_result']
    runtime = result['runtime_execution']
    finalizer = current['finalization_execution']
    receiver = contract['consumer']
    control = contract['controller']
    schema = current['schema']
    restored_pin = pin.get('restored_finalization')
    require(('restored_finalization' in current) == (restored_pin is not None),
            'Unregistered independent restored finalization')
    restored = (validate_restored_finalization(
        config, qualification, current, continuation, restored_pin, debug_owner)
        if restored_pin is not None else None)
    finalizer_control = restored['controller'] if restored else control
    finalizer_work = restored['work_root'] if restored else compiled['work_root']
    finalizer_purpose = (restored['purpose'] if restored else
                         'ACTUAL_ORIGINAL_MAC1_RELEASE_OWNERSHIP_AND_PACKAGE_ONLY')
    require(wire(handoff) == current['handoff_sha256']
            and handoff['schema'] == schema
            and handoff['status'] == 'SIGNED_RELEASE_CONSUMER_READY_RUNTIME_NOT_QUALIFIED'
            and handoff['source_sha'] == SOURCE and handoff['anchor_sha256'] == current['anchor_sha256']
            and handoff['failed_execution_sha256'] == current['failed_mac1_execution_sha256']
            and handoff['compiled_owner'] == qualification['execution_identity']
            and handoff['export_consumer_owner'] == continuation
            and handoff['contract_sha256'] == split.canonical(contract)
            and handoff['acceptance'] == contract['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and handoff['native_compiles'] == handoff['consumer_compiles'] == handoff['exports_replayed'] == 0
            and handoff['original_producer_derived'] ==
                str(Path(compiled['work_root']) / 'producer-derived')
            and contract['schema'] == 'otzaria.original-editor.local-split-host/1'
            and contract['repository'] == config['repository']
            and contract['configuration'] == 'Release-Anytype' and contract['platform'] == 'iphonesimulator'
            and contract['source']['sha'] == SOURCE and contract['source']['tree'] == compiled['source_tree']
            and contract['compiler'] == {
                'execution_id': config['run_id'], 'host': compiled['host'], 'root': compiled['root'],
                'work': compiled['work_root'], 'evidence': compiled['evidence_root']}
            and set(control) == {'sha', 'tree', 'files'}
            and control['sha'] == pin['controller_sha']
            and control['sha'] not in {config['control_sha'], post['controller_sha']}
            and control['files']['Tools/OriginalEditor/ApplicationRelease/release-simulator01-runtime01-inputs.json.gz']['sha256']
                == current['anchor_sha256'],
            'Original packet lost its exact source, compiler, controller or no-fallback boundary')
    identities = {config['run_id'], debug_owner['run_id'], continuation['execution_id'],
                  continuation['prior_postbuild']['execution_id']}
    for value in (runtime['execution_id'], finalizer['execution_id']):
        require(value.startswith('local-') and str(uuid.UUID(value[6:])) == value[6:]
                and value not in identities, 'Cross-Mac phase reused an actual original owner')
        identities.add(value)
    require(runtime['schema'] == finalizer['schema'] == 'otzaria.original-editor.release-execution/1'
            and runtime['repository'] == finalizer['repository'] == config['repository']
            and runtime['source_sha'] == finalizer['source_sha'] == SOURCE
            and runtime['source_tree'] == finalizer['source_tree'] == compiled['source_tree']
            and runtime['control_sha'] == control['sha']
            and runtime['control_tree'] == control['tree']
            and runtime['control_files'] == control['files']
            and finalizer['control_sha'] == finalizer_control['sha']
            and finalizer['control_tree'] == finalizer_control['tree']
            and finalizer['control_files'] == finalizer_control['files']
            and runtime['platform'] == finalizer['platform'] == 'iphonesimulator'
            and runtime['configuration'] == finalizer['configuration'] == 'Release-Anytype'
            and runtime['architectures'] == finalizer['architectures'] == ['arm64']
            and runtime['acceptance'] == finalizer['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and runtime['execution_id'] == receiver['execution_id'] == pin['runtime_execution_id']
            and runtime['host'] == receiver['host'] and runtime['host'] != compiled['host']
            and runtime['host']['system'] == 'Darwin' and runtime['host']['architecture'] == 'arm64'
            and runtime['host']['hostname']
            and runtime['root'] == receiver['root'] and runtime['root'] != compiled['root']
            and runtime['work_root'] == receiver['work'] and runtime['evidence_root'] == receiver['evidence']
            and runtime['purpose'] == 'ACTUAL_CROSS_MAC_RELEASE_RESOURCE_RUNTIME_ONLY'
            and runtime['compiled_execution_id'] == config['run_id']
            and runtime['handoff_sha256'] == current['handoff_sha256']
            and wire(runtime) == pin['runtime_execution_sha256']
            and finalizer['execution_id'] == pin['finalization_execution_id']
            and wire(finalizer) == pin['finalization_execution_sha256']
            and finalizer['host'] == compiled['host'] and finalizer['root'] == compiled['root']
            and finalizer['work_root'] == finalizer_work
            and finalizer['evidence_root'] not in {
                compiled['evidence_root'], continuation['evidence_root'],
                continuation['prior_postbuild']['evidence_root'], receiver['evidence']}
            and finalizer['purpose'] == finalizer_purpose,
            'Actual receiver and original-owner finalizer identities were combined or changed')
    require(wire(result) == current['runtime_result_sha256']
            and result['schema'] == schema
            and result['status'] == 'ACTUAL_CROSS_MAC_RELEASE_RESOURCE_RUNTIME_PASS'
            and result['phase'] == 'RUNTIME_COMPLETE_FINALIZATION_REQUIRED'
            and result['SDK_qualification'] == 'NOT_GRANTED_REQUIRES_ORIGINAL_MAC1_OWNERSHIP_AND_PACKAGE'
            and result['source_sha'] == SOURCE and result['source_tree'] == compiled['source_tree']
            and result['run_id'] == runtime['execution_id'] and result['run_attempt'] == '1'
            and result['compiled_owner'] == qualification['execution_identity']
            and result['export_consumer_owner'] == continuation
            and result['failed_execution_sha256'] == current['failed_mac1_execution_sha256']
            and result['handoff_sha256'] == current['handoff_sha256']
            and result['contract_sha256'] == handoff['contract_sha256']
            and result['archive_sha256'] == handoff['archive_sha256']
            and result['transport_sha256'] == handoff['transport_sha256']
            and result['consumer_inventory_sha256'] == handoff['consumer_inventory_sha256']
            and result['framework_builds'] == result['consumer_builds'] == result['exports_replayed'] == 0
            and result['native_editor_ui_tests'] == 0 and result['signature_verified'] is True
            and result['owned_command_groups_drained'] is True
            and not result.get('error') and not result.get('cleanup_error')
            and not result.get('final_observation_error'),
            'Actual receiving-Mac runtime failed or claimed premature SDK acceptance')
    preflight = result['preflight']
    capture = result['capture_identity']
    selected = preflight['selected']['ipad']
    cleanup = result['owned_simulator_cleanup']
    require(preflight == qualification['preflight']
            and preflight['status'] == 'PREFLIGHT_PASS_UI_NOT_RUN'
            and preflight['platform'] == 'iphonesimulator'
            and {k: preflight[k] for k in ('source_sha', 'run_id', 'run_attempt')} ==
                {'source_sha': SOURCE, 'run_id': runtime['execution_id'], 'run_attempt': '1'}
            and all(preflight[k] == result[k] == qualification[k] == failed[k] for k in ('xcode', 'swift', 'sdk'))
            and str(uuid.UUID(selected['udid'])).upper() == selected['udid']
            and selected['name'] == 'OriginalEditor-Release-' + runtime['execution_id'] + '-ipad'
            and selected['udid'] not in {
                failed['preflight']['selected']['ipad']['udid'],
                post['runtime']['original_compiler_simulator_udid'],
                post['prior_postbuild']['failure']['owned_simulator_cleanup']['udid']}
            and cleanup == qualification['owned_simulator_cleanup'] == {
                'status': 'PASS', 'name': selected['name'], 'udid': selected['udid'],
                'owned_simulator_removed': True}
            and capture == qualification['capture_identity']
            and capture['schema'] == schema and capture['scope'] == 'actual_resource_runs_only'
            and capture['execution_id'] == runtime['execution_id'] and capture['host'] == runtime['host']
            and capture['release_execution_sha256'] == pin['runtime_execution_sha256']
            and capture['original_local_reader_sha256'] ==
                qualification['source_reader_modules']['application_local_execution']['sha256']
            and capture['retained_compiler'] == qualification['execution_identity']
            and capture['retained_export_consumer'] == continuation
            and capture['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and result['verified_runtime_observations'] == qualification['verified_runtime_observations']
            and len(result['verified_runtime_observations']) == 2
            and {v['language'] for v in result['verified_runtime_observations']} == {'en', 'he'}
            and all(v['status'] == 'ACTUAL_IMPORT_LINK_RESOURCE_RUNTIME_PASS'
                    for v in result['verified_runtime_observations']),
            'Actual second-Mac preflight, capture, resources or cleanup changed')
    moments = [datetime.fromisoformat(v) for v in
        (failed['finished_at'], runtime['started_at'], result['finished_at'],
         finalizer['started_at'], qualification['finished_at'])]
    require(all(v.tzinfo is not None for v in moments)
            and moments == sorted(moments),
            'Original failed runtime, actual receiver and finalization ordering differs')
    return {'schema': schema, 'scope': 'ACTUAL_CROSS_MAC_RUNTIME_AND_ORIGINAL_FINALIZATION_IDENTITY_ONLY',
            'retained_failed_runtime': retained, 'failed_execution_sha256': pin['failed_execution']['sha256'],
            'runtime_execution_id': runtime['execution_id'], 'runtime_execution_sha256': pin['runtime_execution_sha256'],
            'runtime_host': runtime['host'], 'owned_simulator_udid': selected['udid'],
            'controller_sha': control['sha'], 'finalization_execution_id': finalizer['execution_id'],
            'finalization_execution_sha256': pin['finalization_execution_sha256'],
            'new_framework_builds': 0, 'new_consumer_builds': 0, 'native_reexports': 0}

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
    remote = variant.get('runtime_continuation')
    require(('runtime_continuation' in qualification) == (remote is not None)
            and (remote is None or (config['platform'] == 'iphonesimulator' and post is not None)),
            'Unreviewed additional cross-Mac runtime continuation')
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
        proof['runtime_provenance'] = (validate_cross_mac_runtime(
            config, qualification, continuation, post, remote, owner) if remote is not None else
            validate_simulator_postbuild_runtime(config, qualification, continuation, post, owner))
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
