"""Closed local Application ownership admission; no app or new native credit.

The original producer already observed this exact source, Debug owner, N3
continuation, 79-pin lock and complete implementation closure.  Reuse only the
unchanged hosted helper's binary/topology algorithms, never its hosted selector.
"""
import hashlib
import json
import subprocess
from pathlib import Path

import original_editor_current_hosted_ownership as original
import original_editor_split_admission as split_provenance
import original_editor_split_release_admission as release_provenance

require = original.require
digest = original.digest
value_digest = original.value_digest
FIELD = 'local_application_ownership'
PROFILE_FIELD = original.PROFILE_FIELD
REVIEW_SHA256 = '07227b3623448dd3a4428ca7fa18f527310936f2f046e00ca6aa3ababb73b904'
HERE = Path(__file__).resolve().parent
review_path = HERE / 'local-application-sdk-ownership-review-f34d0ffe.json'
original.regular(review_path, HERE, limit=65536)
require(digest(review_path) == REVIEW_SHA256, 'Local Application ownership review changed')
REVIEW = json.loads(review_path.read_bytes())
require(REVIEW['schema'] == 'otzaria.local-application-shared-ownership-review/1'
        and REVIEW['scope'] == 'EXACT_LOCAL_DEBUG_APPLICATION_COHORT_ONLY_NO_APP_ACCEPTANCE'
        and REVIEW['native_acceptance'] is False and REVIEW['app_acceptance'] is False,
        'Unreviewed local Application ownership scope')
legacy_path = Path(original.__file__)
original.regular(legacy_path, HERE)
require(digest(legacy_path) == REVIEW['legacy_consumer_helper_sha256'],
        'Original ownership algorithms changed')
application_reader_path = original.regular(HERE / 'original_editor_hanlin_application_source.py', HERE)
CURRENT_APPLICATION_READER_SHA256 = '94ac52a14fec16939cbf14cb691a83b95d3fecbf48404da42c98e9dcbdb7fe4b'
require(digest(application_reader_path) in {REVIEW['application_consumer_helper_sha256'],
                                         CURRENT_APPLICATION_READER_SHA256},
        'Original full Application source reader changed')
DIRECT_LINK_PRODUCTS = REVIEW['direct_host_link_products']
IMPLEMENTATION_MODULES = REVIEW['implementation_modules']
require(DIRECT_LINK_PRODUCTS == original.DIRECT_LINK_PRODUCTS
        and IMPLEMENTATION_MODULES == original.IMPLEMENTATION_MODULES
        and REVIEW['dependency_module_owners'] == original.REVIEW['dependency_module_owners'],
        'Local route changes original implementation ownership')
APP_SCHEMA = 'otzaria.local-application-app-module-ownership/1'


def reviewed_cohort(value):
    """Select one committed cohort; historical f34 keeps its exact old review."""
    if not split_provenance.selected(value):
        return REVIEW, REVIEW_SHA256
    if release_provenance.is_application_owner(value):
        review, review_sha, variant = release_provenance.application_review(value)
        require(review['configuration']['configuration'] == 'Release'
                and review['configuration']['control_sha'] == variant['configuration_fields']['control_sha']
                and review['configuration']['qualification_sha256'] == variant['qualification']['sha256']
                and review.get('legacy_consumer_helper_sha256') == REVIEW['legacy_consumer_helper_sha256']
                and review.get('application_consumer_helper_sha256') == CURRENT_APPLICATION_READER_SHA256
                and review.get('direct_host_link_products') == DIRECT_LINK_PRODUCTS
                and review.get('implementation_modules') == IMPLEMENTATION_MODULES
                and review.get('dependency_module_owners') == REVIEW['dependency_module_owners'],
                'Release application review changes original source or ownership algorithms')
        return review, review_sha
    name = 'Scripts/CI/local-application-sdk-ownership-review-917570b6.json'
    path = original.regular(HERE / Path(name).name, HERE, limit=65536)
    raw = path.read_bytes()
    require(raw == subprocess.check_output(['git', 'show', 'HEAD:' + name], cwd=HERE.parents[1]),
            'Current split ownership review differs from committed source')
    review = json.loads(raw)
    require(review.get('schema') == 'otzaria.local-application-shared-ownership-review/1'
            and review.get('scope') == 'EXACT_LOCAL_DEBUG_APPLICATION_COHORT_ONLY_NO_APP_ACCEPTANCE'
            and review.get('native_acceptance') is False and review.get('app_acceptance') is False
            and review.get('configuration', {}).get('source_sha') == split_provenance.SOURCE
            and review['configuration'].get('control_sha') == split_provenance.CONTROL
            and review['configuration'].get('qualification_sha256')
                == split_provenance.profile()['qualification']['sha256']
            and review.get('legacy_consumer_helper_sha256') == REVIEW['legacy_consumer_helper_sha256']
            and review.get('application_consumer_helper_sha256') == CURRENT_APPLICATION_READER_SHA256
            and review.get('direct_host_link_products') == DIRECT_LINK_PRODUCTS
            and review.get('implementation_modules') == IMPLEMENTATION_MODULES
            and review.get('dependency_module_owners') == REVIEW['dependency_module_owners'],
            'Current split review changes its original source or ownership algorithms')
    return review, hashlib.sha256(raw).hexdigest()


def validate_release_continuation_presence(config, review):
    """Check declared roles only; the caller must admit the genuine full cohort."""
    for field in ('release_postbuild_execution', 'release_consumer_execution'):
        checksum = field + '_sha256'
        require((field in config) == (checksum in review),
                'Release application continuation presence differs: ' + field)
        if field in config:
            require(type(config[field]) is dict and bool(config[field])
                    and value_digest(config[field]) == review[checksum],
                    'Release application continuation bytes differ: ' + field)


def selected(config):
    """The existing, explicit Application source pin is the only selector."""
    review, review_sha = reviewed_cohort(config)
    shared = config.get('shared_runtime', {})
    require(shared.get('hanlin_source_mode') == 'application-v1'
            and shared.get('host_application_source_contract') == review['source_contract']
            and original.FIELD not in config and 'hosted_input_schema' not in config
            and 'artifact_kind' not in config,
            'Local Application ownership requires its exact explicit source selector')
    release = review['configuration']['configuration'] == 'Release'
    require({key: config.get(key) for key in review['configuration']} == review['configuration']
            and ((config.get('schema') == 'otzaria.original-editor.production-input/1')
                 if release else type(config.get('schema')) is int)
            and type(config.get('run_attempt')) is int
            and value_digest(config) == review['admission']['canonical_sha256'],
            'Unreviewed local Application source, owner, variant or transport')
    if release:
        release_provenance.validate_configuration(config)
        require(value_digest(config.get('debug_execution_control')) == review['release_debug_execution_control_sha256'],
                'Release application original Debug compiler custody changed')
        validate_release_continuation_presence(config, review)
        return True
    require(value_digest(config.get('execution_control')) == review['execution_control_sha256'],
            'Local Application compiled controller changed')
    if split_provenance.selected(config):
        split_provenance.validate_configuration(config)
        require(value_digest(config.get('split_host_execution')) == review['split_host_execution_sha256']
                and value_digest(config.get('packaging_continuation')) == review['packaging_continuation_sha256'],
                'Local Application split compiler/consumer or packaging custody changed')
    else:
        require(value_digest(config.get('postbuild_execution')) == review['postbuild_execution_sha256'],
                'Local Application original post-build controller changed')
    return True


def validate_profile(owner, identity):
    review, review_sha = reviewed_cohort(identity)
    require(value_digest(owner) == review['ownership_canonical_sha256']
            and owner.get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'
            and owner.get('producer') == identity and owner.get('stageb_qualified') is False
            and owner.get('host_semantic_equality_required') is True
            and owner.get('shared_host_products') == IMPLEMENTATION_MODULES
            and owner.get('shared_dependency_module_owners') == review['dependency_module_owners'],
            'Local Application original ownership source or membership changed')
    expected = set(IMPLEMENTATION_MODULES) | {'Logging'}
    counts = owner.get('host_module_definition_counts', {})
    declarations = owner.get('shared_module_declarations')
    require(isinstance(counts, dict) and set(counts) == expected
            and all(original.integer(n) for n in counts.values())
            and original.integer(owner.get('definition_count'))
            and owner['definition_count'] >= sum(counts.values())
            and isinstance(declarations, dict) and set(declarations) == expected,
            'Local Application lacks complete original implementation/declaration pairs')
    profile = owner.get(PROFILE_FIELD)
    keys = {'schema', 'status', 'dependency_module_owners', 'package',
            'original_package_lock_sha256', 'logger_manifest_sha256', 'existing_seal_sha256',
            'binary_identity', 'required_load_edges', 'acceptance_granted',
            'application_revision_pin_adoption'}
    require(isinstance(profile, dict) and set(profile) == keys
            and profile['schema'] == 'otzaria.current-hosted-logging-product/1'
            and profile['status'] == 'OBSERVED_PINNED_CURRENT_HOSTED_LOGGING_PRODUCT'
            and profile['dependency_module_owners'] == review['dependency_module_owners']
            and profile['package'] == review['logging_package']
            and profile['application_revision_pin_adoption'] == review['logging_revision_pin_adoption']
            and profile['original_package_lock_sha256'] == review['original_package_lock']['sha256']
            == owner.get('original_package_lock_sha256')
            and profile['logger_manifest_sha256'] == review['logger_manifest_sha256']
            and profile['existing_seal_sha256'] == review['existing_seal_sha256']
            and profile['acceptance_granted'] is False,
            'Local Application original Logging source/pin adoption differs')
    require(profile['required_load_edges'] == original.validate_topology(profile['binary_identity']),
            'Local Application Logging edges differ')
    for name, row in profile['binary_identity'].items():
        require(owner['binary_identity'].get(name) == {key: row[key] for key in ('path', 'sha256')},
                'Local Application Logging profile is detached from its symbol-scanned image')
    if review['configuration']['configuration'] == 'Release':
        # Original Release records its checked controls in QUALIFICATION, while
        # the original Debug application producer records them in this owner.
        require('application_source_controller' not in owner
                and isinstance(review.get('release_reused_controls_sha256'), str),
                'Release ownership borrowed the Debug controller receipt shape')
    else:
        control = owner.get('application_source_controller', {})
        require(control.get('status') == 'PASS_ORIGINAL_RELEASE_CONTROL_INVERSES'
                and control.get('new_editor_acceptance') is False,
                'Original Application ownership controller proof is missing')
        for name, checksum in review['original_control_sources'].items():
            row = control.get('controls', {}).get(name, {})
            require(row.get('current_sha256') == checksum and row.get('exact_inverse') is True,
                    'Original Application ownership controller source differs: ' + name)
    return profile


def validate_cohort(config, qualification, admitted, application):
    review, review_sha = reviewed_cohort(config)
    selected(config)
    release = review['configuration']['configuration'] == 'Release'
    require(value_digest(qualification) == review['qualification_canonical_sha256']
            and qualification.get('status') == (review['qualification_status'] if release
                 else 'ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS')
            and qualification.get('phase') == 'COMPLETE'
            and qualification.get('original_framework_build') == 'PASS'
            and qualification.get('external_consumer_build') == 'PASS'
            and qualification.get('control_sha') == config['control_sha'],
            'Local Application does not have its exact complete original qualification')
    if release:
        execution = qualification['execution_identity']
        observed = execution['local_execution']
        require(execution['local_execution_sha256'] == config['local_execution_sha256']
                and observed['control_sha'] == config['control_sha']
                and observed['source_tree'] == config['source_tree']
                and value_digest({k: observed[k] for k in
                    ('control_root', 'control_sha', 'control_tree', 'control_files')}) == review['execution_control_sha256']
                and value_digest(qualification.get('reused_original_controls')) == review['release_reused_controls_sha256']
                and qualification.get('debug_execution_control') == config['debug_execution_control']
                and qualification.get('resumed_from') == config.get('release_postbuild_execution')
                and qualification.get('consumer_continuation') == config.get('release_consumer_execution'),
                'Release application lost its actual original checked control/owner receipts')
    elif split_provenance.selected(config):
        require(qualification.get('execution_control') == config['execution_control'],
                'Debug application compiled controller changed')
        split_provenance.require_qualification(qualification)
        require(qualification.get('split_host_execution') == config['split_host_execution']
                and qualification.get('packaging_continuation') == config['packaging_continuation'],
                'Local Application genuine split qualification differs')
    else:
        require(qualification.get('execution_control') == config['execution_control']
                and qualification.get('postbuild_execution') == config['postbuild_execution'],
                'Local Application original post-build qualification differs')
    identity = original.producer_identity(config)
    profile = validate_profile(qualification.get('shared_runtime_ownership', {}), identity)
    require(isinstance(application, dict) and application.get('pin') == review['source_contract']
            and application.get('review', {}).get('producerOwnershipSHA256') == review['ownership_canonical_sha256']
            and application['review'].get('originalPackageLockSHA256') == review['original_package_lock']['sha256'],
            'Local Application lacks the authenticated original full-source contract')
    require(admitted.get('admission_path') == review['admission']['path']
            and admitted.get('admission_sha256') == review['admission']['sha256']
            and admitted.get('source_sha') == config['source_sha']
            and original.producer_identity(admitted) == identity
            and admitted.get('producer_kind') == 'local-mac'
            and admitted.get('local_execution_sha256') == config['local_execution_sha256']
            and admitted.get('archive_sha256') == config['archive_sha256']
            and admitted.get('original_package_lock_sha256') == review['original_package_lock']['sha256'],
            'Local Application provider is detached from its admitted source/transport')
    return identity, profile


def binding(identity, profile):
    review, review_sha = reviewed_cohort(identity)
    return {'schema': 'otzaria.local-application-ownership-source-binding/1',
            'source_review_sha256': review_sha, 'producer_identity': identity,
            'source_tree': review['configuration']['source_tree'],
            'admission_sha256': review['admission']['sha256'],
            'source_contract': review['source_contract'],
            'qualification_sha256': review['configuration']['qualification_sha256'],
            'ownership_sha256': review['ownership_canonical_sha256'],
            'compiled_control_sha256': review['execution_control_sha256'],
            **({'release_reused_controls_sha256': review['release_reused_controls_sha256'],
                'release_debug_execution_control_sha256': review['release_debug_execution_control_sha256'],
                **{name: review[name] for name in
                   ('release_postbuild_execution_sha256', 'release_consumer_execution_sha256')
                   if name in review}}
               if review['configuration']['configuration'] == 'Release' else
               {'split_host_execution_sha256': review['split_host_execution_sha256'],
                'packaging_continuation_sha256': review['packaging_continuation_sha256']}
               if split_provenance.selected(identity) else
               {'postbuild_execution_sha256': review['postbuild_execution_sha256']}),
            'logging_profile_sha256': value_digest(profile), 'app_acceptance_granted': False}


def distribution_proof(config, qualification, admitted, distribution, application):
    review, review_sha = reviewed_cohort(config)
    identity, profile = validate_cohort(config, qualification, admitted, application)
    lock = original.regular(Path(distribution) / 'SourceProvenance/Original-Package.resolved',
                            Path(distribution), limit=4 * 1024**2)
    require(digest(lock) == review['original_package_lock']['sha256'],
            'Local Application original package lock differs')
    pins = json.loads(lock.read_bytes())['pins']
    require(len(pins) == review['original_package_lock']['pin_count']
            and len({row['identity'] for row in pins}) == len(pins)
            and [row for row in pins if row.get('identity') == 'swift-log'] == [review['logging_package']],
            'Local Application exact 79-pin closure or swift-log source differs')
    require(original.observe_images(distribution) == profile['binary_identity'],
            'Actual local Application distribution differs from original Logging images')
    return {'schema': 'otzaria.local-application-distribution-ownership/1',
            'binding': binding(identity, profile)}


def app_contract(root, admitted):
    review, review_sha = reviewed_cohort(admitted)
    shared = admitted['shared_runtime']
    require(shared.get('hanlin_source_mode') == 'application-v1'
            and original.FIELD not in shared and original.FIELD not in admitted,
            'Local Application cannot use a hosted app ownership route')
    root = Path(root).resolve(strict=True)
    config_path = original.regular(root / review['admission']['path'], root,
                                   limit=review['admission']['bytes'])
    require(digest(config_path) == review['admission']['sha256'],
            'Local Application committed admission changed')
    config = json.loads(config_path.read_bytes())
    selected(config)
    require(admitted.get('admission_path') == review['admission']['path']
            and admitted.get('admission_sha256') == review['admission']['sha256']
            and admitted.get('producer_kind') == 'local-mac'
            and original.producer_identity(admitted) == original.producer_identity(config)
            and admitted.get('local_execution_sha256') == config['local_execution_sha256']
            and admitted.get('archive_sha256') == config['archive_sha256']
            and admitted.get('original_package_lock_sha256') == review['original_package_lock']['sha256']
            and shared.get('host_products') == DIRECT_LINK_PRODUCTS
            and shared.get('implementation_modules') == IMPLEMENTATION_MODULES,
            'Local Application app owner/source/link contract differs')
    source_path = original.regular(root / review['source_contract']['path'], root, limit=1024**2)
    require(digest(source_path) == review['source_contract']['sha256']
            and shared.get('host_application_source_contract') == {
                'pin': review['source_contract'], 'review': json.loads(source_path.read_bytes())},
            'Local Application full-source admission changed')
    identity = original.producer_identity(admitted)
    profile = validate_profile(shared['ownership'], identity)
    expected = {'schema': 'otzaria.local-application-distribution-ownership/1',
                'binding': binding(identity, profile)}
    require(shared.get(FIELD) == expected, 'Local Application distribution ownership binding changed')
    return {**expected['binding'], 'direct_host_link_products': list(DIRECT_LINK_PRODUCTS),
            'implementation_modules': list(IMPLEMENTATION_MODULES),
            'dependency_module_owners': dict(review['dependency_module_owners'])}


validate_app_paths = original.validate_app_paths


def verify_app_modules(admitted, app, symbols, contract):
    # Keep the complete original actual-image / unique-provider algorithm.
    proof = original.verify_app_modules(admitted, app, symbols, contract)
    return {**proof, 'schema': APP_SCHEMA}


def validate_reuse(contract, previous, app):
    proof = previous.get(FIELD)
    require(isinstance(proof, dict) and proof.get('schema') == APP_SCHEMA
            and original.FIELD not in previous,
            'Local Application app proof is absent or uses a hosted alias')
    # Only the receipt envelope is renamed. Every original pre/post-UI image,
    # binding, module-count and selected-definition assertion still executes.
    original.validate_reuse(contract, {
        **previous, original.FIELD: {**proof, 'schema': 'otzaria.current-hosted-app-module-ownership/1'}}, app)
