"""Closed local Application ownership admission; no app or new native credit.

The original producer already observed this exact source, Debug owner, N3
continuation, 79-pin lock and complete implementation closure.  Reuse only the
unchanged hosted helper's binary/topology algorithms, never its hosted selector.
"""
import hashlib
import json
from pathlib import Path

import original_editor_current_hosted_ownership as original

require = original.require
digest = original.digest
value_digest = original.value_digest
FIELD = 'local_application_ownership'
PROFILE_FIELD = original.PROFILE_FIELD
REVIEW_SHA256 = '7edf829b41c7de98abca9a87bc951927efb121a8dfe41f08f431a8ca542b8266'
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
require(digest(application_reader_path) == REVIEW['application_consumer_helper_sha256'],
        'Original full Application source reader changed')
DIRECT_LINK_PRODUCTS = REVIEW['direct_host_link_products']
IMPLEMENTATION_MODULES = REVIEW['implementation_modules']
require(DIRECT_LINK_PRODUCTS == original.DIRECT_LINK_PRODUCTS
        and IMPLEMENTATION_MODULES == original.IMPLEMENTATION_MODULES
        and REVIEW['dependency_module_owners'] == original.REVIEW['dependency_module_owners'],
        'Local route changes original implementation ownership')
APP_SCHEMA = 'otzaria.local-application-app-module-ownership/1'


def selected(config):
    """The existing, explicit Application source pin is the only selector."""
    shared = config.get('shared_runtime', {})
    require(shared.get('hanlin_source_mode') == 'application-v1'
            and shared.get('host_application_source_contract') == REVIEW['source_contract']
            and original.FIELD not in config and 'hosted_input_schema' not in config
            and 'artifact_kind' not in config,
            'Local Application ownership requires its exact explicit source selector')
    require({key: config.get(key) for key in REVIEW['configuration']} == REVIEW['configuration']
            and type(config.get('schema')) is int and type(config.get('run_attempt')) is int
            and value_digest(config) == REVIEW['admission']['canonical_sha256'],
            'Unreviewed local Application source, owner, variant or transport')
    require(value_digest(config.get('execution_control')) == REVIEW['execution_control_sha256']
            and value_digest(config.get('postbuild_execution')) == REVIEW['postbuild_execution_sha256'],
            'Local Application compiled or post-build controller changed')
    return True


def validate_profile(owner, identity):
    require(value_digest(owner) == REVIEW['ownership_canonical_sha256']
            and owner.get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'
            and owner.get('producer') == identity and owner.get('stageb_qualified') is False
            and owner.get('host_semantic_equality_required') is True
            and owner.get('shared_host_products') == IMPLEMENTATION_MODULES
            and owner.get('shared_dependency_module_owners') == REVIEW['dependency_module_owners'],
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
            and profile['dependency_module_owners'] == REVIEW['dependency_module_owners']
            and profile['package'] == REVIEW['logging_package']
            and profile['application_revision_pin_adoption'] == REVIEW['logging_revision_pin_adoption']
            and profile['original_package_lock_sha256'] == REVIEW['original_package_lock']['sha256']
            == owner.get('original_package_lock_sha256')
            and profile['logger_manifest_sha256'] == REVIEW['logger_manifest_sha256']
            and profile['existing_seal_sha256'] == REVIEW['existing_seal_sha256']
            and profile['acceptance_granted'] is False,
            'Local Application original Logging source/pin adoption differs')
    require(profile['required_load_edges'] == original.validate_topology(profile['binary_identity']),
            'Local Application Logging edges differ')
    for name, row in profile['binary_identity'].items():
        require(owner['binary_identity'].get(name) == {key: row[key] for key in ('path', 'sha256')},
                'Local Application Logging profile is detached from its symbol-scanned image')
    control = owner.get('application_source_controller', {})
    require(control.get('status') == 'PASS_ORIGINAL_RELEASE_CONTROL_INVERSES'
            and control.get('new_editor_acceptance') is False,
            'Original Application ownership controller proof is missing')
    for name, checksum in REVIEW['original_control_sources'].items():
        row = control.get('controls', {}).get(name, {})
        require(row.get('current_sha256') == checksum and row.get('exact_inverse') is True,
                'Original Application ownership controller source differs: ' + name)
    return profile


def validate_cohort(config, qualification, admitted, application):
    selected(config)
    require(value_digest(qualification) == REVIEW['qualification_canonical_sha256']
            and qualification.get('status') == 'ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS'
            and qualification.get('phase') == 'COMPLETE'
            and qualification.get('original_framework_build') == 'PASS'
            and qualification.get('external_consumer_build') == 'PASS'
            and qualification.get('execution_control') == config['execution_control']
            and qualification.get('postbuild_execution') == config['postbuild_execution']
            and qualification.get('control_sha') == config['control_sha'],
            'Local Application does not have its exact complete original qualification')
    identity = original.producer_identity(config)
    profile = validate_profile(qualification.get('shared_runtime_ownership', {}), identity)
    require(isinstance(application, dict) and application.get('pin') == REVIEW['source_contract']
            and application.get('review', {}).get('producerOwnershipSHA256') == REVIEW['ownership_canonical_sha256']
            and application['review'].get('originalPackageLockSHA256') == REVIEW['original_package_lock']['sha256'],
            'Local Application lacks the authenticated original full-source contract')
    require(admitted.get('admission_path') == REVIEW['admission']['path']
            and admitted.get('admission_sha256') == REVIEW['admission']['sha256']
            and admitted.get('source_sha') == config['source_sha']
            and original.producer_identity(admitted) == identity
            and admitted.get('producer_kind') == 'local-mac'
            and admitted.get('local_execution_sha256') == config['local_execution_sha256']
            and admitted.get('archive_sha256') == config['archive_sha256']
            and admitted.get('original_package_lock_sha256') == REVIEW['original_package_lock']['sha256'],
            'Local Application provider is detached from its admitted source/transport')
    return identity, profile


def binding(identity, profile):
    return {'schema': 'otzaria.local-application-ownership-source-binding/1',
            'source_review_sha256': REVIEW_SHA256, 'producer_identity': identity,
            'source_tree': REVIEW['configuration']['source_tree'],
            'admission_sha256': REVIEW['admission']['sha256'],
            'source_contract': REVIEW['source_contract'],
            'qualification_sha256': REVIEW['configuration']['qualification_sha256'],
            'ownership_sha256': REVIEW['ownership_canonical_sha256'],
            'compiled_control_sha256': REVIEW['execution_control_sha256'],
            'postbuild_execution_sha256': REVIEW['postbuild_execution_sha256'],
            'logging_profile_sha256': value_digest(profile), 'app_acceptance_granted': False}


def distribution_proof(config, qualification, admitted, distribution, application):
    identity, profile = validate_cohort(config, qualification, admitted, application)
    lock = original.regular(Path(distribution) / 'SourceProvenance/Original-Package.resolved',
                            Path(distribution), limit=4 * 1024**2)
    require(digest(lock) == REVIEW['original_package_lock']['sha256'],
            'Local Application original package lock differs')
    pins = json.loads(lock.read_bytes())['pins']
    require(len(pins) == REVIEW['original_package_lock']['pin_count']
            and len({row['identity'] for row in pins}) == len(pins)
            and [row for row in pins if row.get('identity') == 'swift-log'] == [REVIEW['logging_package']],
            'Local Application exact 79-pin closure or swift-log source differs')
    require(original.observe_images(distribution) == profile['binary_identity'],
            'Actual local Application distribution differs from original Logging images')
    return {'schema': 'otzaria.local-application-distribution-ownership/1',
            'binding': binding(identity, profile)}


def app_contract(root, admitted):
    shared = admitted['shared_runtime']
    require(shared.get('hanlin_source_mode') == 'application-v1'
            and original.FIELD not in shared and original.FIELD not in admitted,
            'Local Application cannot use a hosted app ownership route')
    root = Path(root).resolve(strict=True)
    config_path = original.regular(root / REVIEW['admission']['path'], root,
                                   limit=REVIEW['admission']['bytes'])
    require(digest(config_path) == REVIEW['admission']['sha256'],
            'Local Application committed admission changed')
    config = json.loads(config_path.read_bytes())
    selected(config)
    require(admitted.get('admission_path') == REVIEW['admission']['path']
            and admitted.get('admission_sha256') == REVIEW['admission']['sha256']
            and admitted.get('producer_kind') == 'local-mac'
            and original.producer_identity(admitted) == original.producer_identity(config)
            and admitted.get('local_execution_sha256') == config['local_execution_sha256']
            and admitted.get('archive_sha256') == config['archive_sha256']
            and admitted.get('original_package_lock_sha256') == REVIEW['original_package_lock']['sha256']
            and shared.get('host_products') == DIRECT_LINK_PRODUCTS
            and shared.get('implementation_modules') == IMPLEMENTATION_MODULES,
            'Local Application app owner/source/link contract differs')
    source_path = original.regular(root / REVIEW['source_contract']['path'], root, limit=1024**2)
    require(digest(source_path) == REVIEW['source_contract']['sha256']
            and shared.get('host_application_source_contract') == {
                'pin': REVIEW['source_contract'], 'review': json.loads(source_path.read_bytes())},
            'Local Application full-source admission changed')
    identity = original.producer_identity(admitted)
    profile = validate_profile(shared['ownership'], identity)
    expected = {'schema': 'otzaria.local-application-distribution-ownership/1',
                'binding': binding(identity, profile)}
    require(shared.get(FIELD) == expected, 'Local Application distribution ownership binding changed')
    return {**expected['binding'], 'direct_host_link_products': list(DIRECT_LINK_PRODUCTS),
            'implementation_modules': list(IMPLEMENTATION_MODULES),
            'dependency_module_owners': dict(REVIEW['dependency_module_owners'])}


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
