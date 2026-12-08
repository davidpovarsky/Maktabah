"""Bind the original managed Hanlin proof to an actual editor producer.

This is a consumer of the existing source APIs and original producer receipts.
It neither installs an SDK nor derives a replacement legacy sha/git_blobs proof.
The committed production contract remains unbound until its owner supplies the
actual matching compiled-source inventory and distribution/ownership identities.
"""
import copy
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import runpy

from original_editor_hanlin_source_composition import original, original_is_committed

CONTRACT = 'Scripts/CI/original-editor-hanlin-application-source.inputs.json'
# These are the three original producer variants. A contract is selected from
# its actual producer configuration; no JSON is retargeted during a build.
VARIANT_CONTRACTS = (
    {'name': 'debug-simulator', 'schema': 3, 'configuration': 'Debug',
     'platform': 'iphonesimulator', 'path': CONTRACT},
    {'name': 'release-simulator', 'schema': 'otzaria.original-editor.production-input/1',
     'configuration': 'Release', 'platform': 'iphonesimulator',
     'path': 'Scripts/CI/original-editor-hanlin-application-source-release-simulator.inputs.json'},
    {'name': 'release-device', 'schema': 'otzaria.original-editor.production-input/1',
     'configuration': 'Release', 'platform': 'iphoneos',
     'path': 'Scripts/CI/original-editor-hanlin-application-source-release-device.inputs.json'},
)
SCHEMA = 'otzaria.shared-editor-hanlin-application-source/1'
BOUND = 'BOUND_ORIGINAL_SHARED_APPLICATION_SOURCE'
SCOPE = 'EXACT_COMPLETE_APPLICATION_PROOF_AND_ORIGINAL_SHARED_COMPILED_SOURCE'
FIELD = 'host_application_source_contract'
API_PATH = 'Scripts/CI/runtime27_hanlin_source.py'
API_SHA256 = 'a5b145e733d0e0574b9b630e43637413e5cd4e17acc48285d216c7b67b0a2331'
PRODUCER_FIELDS = (
    'repository', 'producer_kind', 'source_sha', 'source_tree',
    'archive_sha256', 'distribution_manifest_sha256', 'qualification_sha256',
    'original_source_sha256', 'hanlin_source_sha256',
)
SHA256_FIELDS = PRODUCER_FIELDS[4:]


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def canonical_sha256(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True,
                                    separators=(',', ':')).encode()).hexdigest()


def hex_value(value, size=64):
    return isinstance(value, str) and re.fullmatch('[a-f0-9]{' + str(size) + '}', value)


def source_mode(shared):
    require(isinstance(shared, dict), 'Missing original shared runtime configuration')
    mode = shared.get('hanlin_source_mode', 'packages-v1')
    require(mode in ('packages-v1', 'application-v1'), 'Unknown shared Hanlin source mode')
    if mode == 'packages-v1':
        require(FIELD not in shared, 'Application contract cannot use the legacy shared source mode')
    else:
        require('host_source_equivalence' not in shared,
                'Application source cannot mix historical equivalence or composition')
    return mode


def original_api(root):
    """Authenticate the already reviewed original consumer before loading it."""
    root = Path(root).resolve(strict=True)
    original_is_committed(root)
    path = root / API_PATH
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'Original application consumer is missing or aliased')
    raw = path.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == API_SHA256
            and raw == original.git(root, 'show', 'HEAD:' + API_PATH),
            'Original application consumer differs from its reviewed committed bytes')
    return runpy.run_path(str(path))


def application_selection(root, config, api):
    """Use the existing authenticated metadata readers, without an SDK check.

    The full original source/installation gate remains mandatory in
    verify_application_sources. This early check only closes selector drift
    before an original mirror, transfer or historical preparation can start.
    """
    before = {name: api['committed_bytes'](root, name)
              for name in api['APPLICATION_IMPLEMENTATIONS']}
    gate = runpy.run_path(str(root / 'Scripts/CI/final_integration_source.py'))
    reference = config.get('final_product_source')
    require(isinstance(reference, dict) and set(reference) == {'manifest', 'sha256'}
            and reference['manifest'] == 'Scripts/CI/final-integration-source.inputs.json'
            and hex_value(reference['sha256']), 'Missing original final source profile')
    raw = gate['committed_bytes'](root, reference['manifest'])
    require(gate['sha'](raw) == reference['sha256'], 'Original final source profile changed')
    value = gate['strict_json'](raw)
    gate['verify_shape'](value)
    require(value['application_source_sha'] == config.get('application_source_sha'),
            'Original application selection has a different source binding')
    reviewed = value.get('reviewed_vendor_source')
    selected_review = gate['application_review_selection'](root, reviewed)
    application = selected_review['application']
    selection = selected_review['selection']
    verifier = application['verifier']
    require(verifier['path'] == 'Scripts/CI/hanlin_application_source.py'
            and hashlib.sha256(before[verifier['path']]).hexdigest() == verifier['sha256'],
            'Original application verifier differs from its authenticated review')
    managed = runpy.run_path(str(root / verifier['path']))
    path = managed[selected_review['contract_key']]
    contract, body = managed['selected_application_contract'](root, selection)
    require(application['contract']['path'] == path
            and hashlib.sha256(body).hexdigest() == application['contract']['sha256']
            and contract['revision'] == application['revision'] == config['hanlin_gitlink'],
            'Original application contract path, digest or revision differs')
    profile = managed['qualified_profile'](contract)
    require(all(api['committed_bytes'](root, name) == body
                for name, body in before.items()),
            'Original application implementation changed during selection')
    return {'selector': selection, 'schema': contract['schema'],
            'contract': {'path': path, 'sha256': hashlib.sha256(body).hexdigest()},
            'revision': contract['revision'], 'tree': contract['tree'],
            'profileQualificationSHA256': canonical_sha256(profile),
            'vendorReview': copy.deepcopy(reviewed)}


def application_variant(config):
    """Select one complete original variant before any producer restoration."""
    if config.get('source_sha') == '917570b6e00a86235f62261ea31e4f0277f0a42d':
        if config.get('configuration') == 'Release':
            import original_editor_split_release_admission as release
            release.validate_configuration(config)
            review, _, _ = release.application_review(config)
            require(config.get('variant', review['variant']) == review['variant'],
                    'Current Release application variant differs from its genuine producer')
            return {'name': review['variant'], 'schema': config['schema'],
                    'configuration': 'Release', 'platform': config['platform'],
                    'path': review['source_contract']['path']}
        require(type(config.get('schema')) is int and config['schema'] == 3
                and config.get('configuration') == 'Debug' and config.get('platform') == 'iphonesimulator'
                and config.get('variant', 'debug-simulator') == 'debug-simulator',
                'Current split source has only its genuinely qualified Debug variant')
        return {'name': 'debug-simulator', 'schema': 3, 'configuration': 'Debug',
                'platform': 'iphonesimulator',
                'path': 'Scripts/CI/original-editor-hanlin-application-source-split-debug-917570b6.inputs.json'}
    rows = VARIANT_CONTRACTS
    keys = {'name', 'schema', 'configuration', 'platform', 'path'}
    require(isinstance(rows, (tuple, list)) and len(rows) == 3
            and all(isinstance(row, dict) and set(row) == keys for row in rows),
            'Duplicate or incomplete original editor application variants')
    require({row['name'] for row in rows}
                == {'debug-simulator', 'release-simulator', 'release-device'}
            and len({row['path'] for row in rows}) == 3
            and len({(row['schema'], row['configuration'], row['platform'])
                     for row in rows}) == 3,
            'Duplicate or incomplete original editor application variants')
    matches = [row for row in rows
               if type(config.get('schema')) is type(row['schema'])
               and all(config.get(key) == row[key]
                       for key in ('schema', 'configuration', 'platform'))]
    require(len(matches) == 1
            and ('variant' not in config or config['variant'] == matches[0]['name']),
            'Missing, unknown or inconsistent original editor application variant')
    return dict(matches[0])


def read_application_contract(root, pin):
    """Retain the original committed-file checks and reject duplicate JSON keys."""
    reviewed = original.read_committed_review(root, pin)
    def unique_pairs(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'Duplicate original shared application contract key: ' + key)
            result[key] = value
        return result
    raw = original.git(root, 'show', 'HEAD:' + pin['path'])
    value = json.loads(raw, object_pairs_hook=unique_pairs)
    require(value == reviewed, 'Original shared application contract changed during its review')
    return value


def producer_binding(config):
    variant = application_variant(config)
    result = {key: config.get(key) for key in PRODUCER_FIELDS}
    require(result['repository'] == 'davidpovarsky/anytype-swift'
            and isinstance(result['producer_kind'], str) and result['producer_kind']
            and hex_value(result['source_sha'], 40) and hex_value(result['source_tree'], 40)
            and all(hex_value(result[key]) for key in SHA256_FIELDS),
            'Original editor producer source or artifact identities are incomplete')
    for key in ('run_id', 'run_attempt'):
        value = config.get(key)
        require(type(value) in (str, int) and str(value),
                'Original editor producer run identity is incomplete')
        result[key] = str(value)
    shared = config['shared_runtime']
    require(hex_value(shared.get('hanlin_revision'), 40)
            and hex_value(shared.get('swift_ai_revision'), 40)
            and hex_value(shared.get('clang_manifest_sha256')),
            'Original shared producer source, lock or Clang identity is incomplete')
    result.update(configuration=variant['configuration'], platform=variant['platform'],
                  hanlin_revision=shared['hanlin_revision'],
                  swift_ai_revision=shared['swift_ai_revision'],
                  clang_manifest_sha256=shared['clang_manifest_sha256'])
    return result


def preflight(root, config):
    """One explicit selection check used before restoration and at admission."""
    root = Path(root).resolve(strict=True)
    shared = config.get('shared_runtime', {})
    mode = source_mode(shared)
    api = original_api(root)
    host = api['read_config'](root)
    require(mode == api['source_mode'](host),
            'Original editor and committed application Hanlin source modes differ')
    if mode == 'packages-v1':
        return None
    require(config.get('schema') in (3, 'otzaria.original-editor.production-input/1'),
            'Application proof requires the original shared producer admission')
    variant = application_variant(config)
    pin = shared.get(FIELD)
    require(isinstance(pin, dict) and set(pin) == {'path', 'sha256'}
            and pin['path'] == variant['path'] and hex_value(pin['sha256']),
            'Missing exact shared application source contract selector')
    review = read_application_contract(root, pin)
    require(review.get('schema') == SCHEMA and review.get('bindingStatus') == BOUND,
            'Shared application producer contract is unbound; original owner handoff required')
    require(set(review) == {'schema', 'bindingStatus', 'scope', 'mode', 'consumerAPI',
                           'application', 'applicationProofSHA256', 'producer', 'compiledSourceInventory',
                           'producerOwnershipSHA256', 'originalPackageLockSHA256',
                           'nativeAcceptance', 'remainingBindings'}
            and review['scope'] == SCOPE and review['mode'] == 'application-v1'
            and review['consumerAPI'] == {'path': API_PATH, 'sha256': API_SHA256}
            and review['nativeAcceptance'] is False and review['remainingBindings'] == [],
            'Shared application contract changes its original API or acceptance scope')
    selection = application_selection(root, host, api)
    require(review['application'] == selection
            and review['producer'] == producer_binding(config)
            and selection['revision'] == config['shared_runtime']['hanlin_revision'],
            'Shared application contract differs from the actual selected source or producer')
    identity = review['compiledSourceInventory']
    require(isinstance(identity, dict) and set(identity) == {'files', 'canonical_sha256'}
            and type(identity['files']) is int and identity['files'] > 0
            and hex_value(identity['canonical_sha256'])
            and hex_value(review['applicationProofSHA256'])
            and hex_value(review['producerOwnershipSHA256'])
            and hex_value(review['originalPackageLockSHA256']),
            'Complete original compiled-source and ownership bindings are missing')
    return {'pin': copy.deepcopy(pin), 'review': review}


def producer_shared_configuration(root, config):
    """Remove only authenticated consumer annotations from the owner comparison."""
    pinned = preflight(root, config)
    shared = config.get('shared_runtime', {})
    consumer = {'hanlin_source_mode', FIELD} if pinned is not None else {
        'hanlin_source_mode', 'host_source_equivalence'}
    return {name: copy.deepcopy(value) for name, value in shared.items() if name not in consumer}


def inventory_identity(files):
    require(isinstance(files, dict) and files, 'Missing complete original compiled-source map')
    for name, checksum in files.items():
        path = PurePosixPath(name) if isinstance(name, str) else None
        require(path is not None and path.parts and not path.is_absolute()
                and '..' not in path.parts and '\\' not in name and path.as_posix() == name
                and '\n' not in name and '\r' not in name and hex_value(checksum),
                'Malformed original compiled-source member')
    return {'files': len(files), 'canonical_sha256': canonical_sha256(files)}


def validate_provider(root, config, qualification, admitted):
    pinned = preflight(root, config)
    require(pinned is not None, 'Application provider requires its explicit selected contract')
    review = pinned['review']
    owner = qualification['shared_runtime_ownership']
    snapshot = admitted['hanlin_source']
    require(canonical_sha256(owner) == review['producerOwnershipSHA256']
            and snapshot['revision'] == review['application']['revision']
            and owner['hanlin_source_revision'] == snapshot['revision']
            and owner['hanlin_package_files'] == snapshot['files']
            and inventory_identity(snapshot['files']) == review['compiledSourceInventory']
            and admitted['original_package_lock_sha256'] == review['originalPackageLockSHA256'],
            'Actual original producer snapshot, full membership, ownership or lock differs')
    return pinned


def verify_application_sources(root, admitted, report):
    """Keep the complete application proof and the complete producer map separate."""
    root = Path(root).resolve(strict=True)
    config = original.read_committed_review(root, {
        'path': admitted['admission_path'], 'sha256': admitted['admission_sha256']})
    pinned = preflight(root, config)
    shared = admitted['shared_runtime']
    require(pinned is not None and shared.get('hanlin_source_mode') == 'application-v1'
            and shared.get(FIELD) == pinned,
            'Admitted shared application selection changed before source verification')
    review = pinned['review']
    owner = shared['ownership']
    files = owner['hanlin_package_files']
    owner_before, source_before = canonical_sha256(owner), canonical_sha256(report['hanlin_sdk_source'])
    require(owner_before == review['producerOwnershipSHA256']
            and inventory_identity(files) == review['compiledSourceInventory']
            and files == admitted['hanlin_source']['files']
            and shared['hanlin_revision'] == admitted['hanlin_source']['revision']
                == review['application']['revision']
            and admitted['original_package_lock_sha256'] == review['originalPackageLockSHA256'],
            'Original shared compiled-source membership or ownership changed')
    api = original_api(root)
    observed = api['verify_application_source'](root, api['read_config'](root),
        **({'prepared_report': report} if 'prepared_native_host_source' in report else {}))
    proof = observed['hanlin_sdk_source']
    application = review['application']
    require(observed['hanlin_source_mode'] == 'application-v1'
            and observed['hanlin_application_contract'] == application['selector']
            and api['proof_pin'](observed) == application['revision']
            and proof == report['hanlin_sdk_source']
            and canonical_sha256(proof) == review['applicationProofSHA256']
            and proof['schema'] == application['schema']
            and proof['tree'] == application['tree']
            and proof['contractSHA256'] == application['contract']['sha256']
            and canonical_sha256(proof['profileQualification'])
                == application['profileQualificationSHA256']
            and hex_value(proof.get('originalInstallationSHA256'))
            and hex_value(proof.get('originalNativeInstallationSHA256')),
            'Complete original application proof differs from the build or selected profile')
    inventory = proof['inventory']
    sdk = root / 'Vendor/HanlinSDK'
    for name, checksum in files.items():
        row = inventory.get(name)
        path = sdk / name
        require(isinstance(row, dict) and row.get('kind') == 'file'
                and row.get('sha256') == checksum
                and path.is_file() and not path.is_symlink() and path.resolve() == path
                and original.digest(path) == checksum,
                'Actual application source differs from original compiled shared member: ' + name)
    require(canonical_sha256(owner) == owner_before
            and canonical_sha256(report['hanlin_sdk_source']) == source_before,
            'Original producer or application proof changed during source comparison')
    regular = {name: copy.deepcopy(row) for name, row in inventory.items() if row['kind'] == 'file'}
    require(set(files).issubset(regular), 'Original compiled-source member is absent')
    return regular, {
        'schema': 'otzaria.verified-shared-hanlin-application-source/1',
        'scope': SCOPE, 'hanlin_source_mode': 'application-v1',
        'producer_hanlin_revision': shared['hanlin_revision'],
        'host_hanlin_revision': proof['revision'],
        'shared_hanlin_files': len(files),
        'compiled_source_inventory': copy.deepcopy(review['compiledSourceInventory']),
        'application_source_contract': copy.deepcopy(pinned['pin']),
        'hanlin_application_contract': application['selector'],
        'original_hanlin_application': copy.deepcopy(proof),
        'full_producer_and_application_proofs_preserved': True,
        'new_sdk_or_native_acceptance': False,
    }


def enrichment(source, report, admitted):
    shared = admitted['shared_runtime']
    require(source_mode(shared) == 'application-v1'
            and source.get('hanlin_source_mode') == 'application-v1'
            and source.get('scope') == SCOPE
            and source.get('original_hanlin_application') == report.get('hanlin_sdk_source')
            and canonical_sha256(report.get('hanlin_sdk_source'))
                == shared[FIELD]['review']['applicationProofSHA256']
            and source.get('application_source_contract') == shared[FIELD]['pin']
            and source.get('compiled_source_inventory')
                == shared[FIELD]['review']['compiledSourceInventory']
            and source.get('host_hanlin_revision') == admitted['hanlin_source']['revision'],
            'Original application enrichment differs from the full selected source proof')
    return {'schema': 'otzaria.shared-hanlin-application-enrichment/1',
            'comparison': SCOPE,
            'application_source_contract': copy.deepcopy(source['application_source_contract']),
            'hanlin_application_contract': source['hanlin_application_contract'],
            'original_hanlin_application': copy.deepcopy(source['original_hanlin_application']),
            'compiled_source_inventory': copy.deepcopy(source['compiled_source_inventory']),
            'framework_revision': admitted['hanlin_source']['revision'],
            'producer_identity': copy.deepcopy(shared['producer_identity']),
            'new_sdk_or_native_acceptance': False}
