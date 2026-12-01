"""Admit exact reviewed hosted ownership profiles; this grants no SDK or app credit.

The original app has twelve direct shared package links.  The current SDK owns
thirteen implementation modules, including the transitive AI_Hanlin module,
plus a separately linked Logging image.  Those are deliberately distinct sets.
"""
import hashlib
import json
from pathlib import Path
import plistlib
import re
import struct


REVIEW_SHA256 = 'd606a228210f6f53a69733d8d306161562683543441bde4c806efd83af7d3c0d'
FIELD = 'current_hosted_ownership'
PROFILE_FIELD = 'current_hosted_logging_profile'
DYLIB_COMMANDS = {0xC, 0xD, 0x80000018, 0x8000001F, 0x80000023, 0x20}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def value_digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(',', ':')).encode()).hexdigest()


def hex_digest(value):
    return isinstance(value, str) and re.fullmatch('[a-f0-9]{64}', value) is not None


def integer(value, minimum=1, maximum=None):
    return type(value) is int and value >= minimum and (maximum is None or value <= maximum)


review_path = Path(__file__).resolve().with_name('current-hosted-sdk-ownership-review.json')
require(review_path.is_file() and not review_path.is_symlink() and review_path.stat().st_size <= 65536,
        'Current ownership source review is absent, aliased or oversized')
review_bytes = review_path.read_bytes()
require(hashlib.sha256(review_bytes).hexdigest() == REVIEW_SHA256, 'Current ownership source review changed')
REVIEW = json.loads(review_bytes)
SELECTOR = {'schema': 'otzaria.current-hosted-ownership-admission/1', 'source_review_sha256': REVIEW_SHA256}
DIRECT_LINK_PRODUCTS = REVIEW['direct_host_link_products']
IMPLEMENTATION_MODULES = REVIEW['sdk_implementation_modules']
LOGGING_OWNER = REVIEW['dependency_module_owners']['Logging']
IDENTIFIERS = {LOGGING_OWNER: 'swift-log.Logging', 'Logger': 'logger.Logger',
               'AnytypeOriginalEditor': 'org.otzaria.anytype.original-editor'}

# Preserve the original bd9 review and selector. This second source has a
# separately reviewed device/cancellation closure, not a new ownership policy.
REVIEW_65BC_SHA256 = '73b5192ed0c5ed10c5cacce80196f5132a72827e7c4168522893bdccc0f1e756'
review_65bc_path = Path(__file__).resolve().with_name('current-hosted-sdk-ownership-review-65bc46aa.json')
require(review_65bc_path.is_file() and not review_65bc_path.is_symlink()
        and review_65bc_path.stat().st_size <= 65536,
        'Additional ownership source review is absent, aliased or oversized')
review_65bc_bytes = review_65bc_path.read_bytes()
require(hashlib.sha256(review_65bc_bytes).hexdigest() == REVIEW_65BC_SHA256,
        'Additional ownership source review changed')
REVIEW_65BC = json.loads(review_65bc_bytes)
SOURCE_FIELDS = {'sdk_source_sha', 'sdk_source_tree', 'required_source_inputs'}
require({key: value for key, value in REVIEW_65BC.items() if key not in SOURCE_FIELDS}
        == {key: value for key, value in REVIEW.items() if key not in SOURCE_FIELDS}
        and REVIEW_65BC['required_source_inputs'][
            'Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json']
        == REVIEW['required_source_inputs'][
            'Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json'],
        'Additional source review changes the original ownership or Logging policy')
# This exact source adds original producer diagnostics/routing controls.  Its
# successful Debug job has a separate consumer scope; no Release credit follows.
REVIEW_38D_SHA256 = '658677593baf6b7a167828ed6c65dbe232ee5a85deca6ba90e9728f89c675cd0'
review_38d_path = Path(__file__).resolve().with_name('current-hosted-sdk-ownership-review-38d21777.json')
require(review_38d_path.is_file() and not review_38d_path.is_symlink()
        and review_38d_path.stat().st_size <= 65536,
        'Debug ownership source review is absent, aliased or oversized')
review_38d_bytes = review_38d_path.read_bytes()
require(hashlib.sha256(review_38d_bytes).hexdigest() == REVIEW_38D_SHA256,
        'Debug ownership source review changed')
REVIEW_38D = json.loads(review_38d_bytes)
require({key: value for key, value in REVIEW_38D.items() if key not in SOURCE_FIELDS}
        == {key: value for key, value in REVIEW.items() if key not in SOURCE_FIELDS}
        and REVIEW_38D['required_source_inputs'][
            'Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json']
        == REVIEW['required_source_inputs'][
            'Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json'],
        'Debug source review changes the original ownership or Logging policy')
SOURCE_REVIEWS = ((REVIEW_SHA256, REVIEW), (REVIEW_65BC_SHA256, REVIEW_65BC),
                  (REVIEW_38D_SHA256, REVIEW_38D))


def _review_for_source(source_sha):
    matches = [(sha, review) for sha, review in SOURCE_REVIEWS if source_sha == review['sdk_source_sha']]
    require(len(matches) == 1, 'Unknown current ownership selector or exact SDK source')
    return matches[0]


def _review_for_selector(choice):
    matches = [(sha, review) for sha, review in SOURCE_REVIEWS
               if choice == {'schema': SELECTOR['schema'], 'source_review_sha256': sha}]
    require(len(matches) == 1, 'Unknown current ownership selector or exact SDK source')
    return matches[0]


def selector_for_source(source_sha, source_tree):
    """Return a copied selector only for an exact reviewed source/tree pair."""
    sha, review = _review_for_source(source_sha)
    require(source_tree == review['sdk_source_tree'], 'Unknown current ownership selector or exact SDK source')
    return {'schema': SELECTOR['schema'], 'source_review_sha256': sha}


def selected(config, owner=None):
    """Require an explicit current route; never infer it from a permissive list."""
    choice = config.get(FIELD)
    if choice is None:
        require(all(config.get('source_sha') != review['sdk_source_sha'] for _, review in SOURCE_REVIEWS)
                and (owner is None or PROFILE_FIELD not in owner),
                'Current hosted ownership requires its explicit reviewed selector')
        return False
    _, review = _review_for_selector(choice)
    require(config.get('source_sha') == review['sdk_source_sha']
            and config.get('source_tree') == review['sdk_source_tree']
            and config.get('producer_kind') == 'github-actions'
            and config.get('hosted_input_schema') == 'otzaria.hosted-original-editor-input/1'
            and config.get('repository') == 'davidpovarsky/anytype-swift'
            and type(config.get('run_attempt')) is int and config['run_attempt'] == 1,
            'Unknown current ownership selector or exact SDK source')
    return True


def required_steps(config, variant, original):
    result = list(original)
    if selected(config) and variant == 'debug-simulator':
        result.append(REVIEW['required_debug_control_step'])
    return result


def producer_identity(value):
    return {'source_sha': value['source_sha'], 'run_id': str(value['run_id']),
            'run_attempt': str(value['run_attempt'])}


def validate_topology(images):
    require(isinstance(images, dict) and set(images) == set(IDENTIFIERS),
            'Current Logging image membership differs')
    for name, identifier in IDENTIFIERS.items():
        row = images[name]
        keys = {'path', 'sha256', 'identifier', 'executable', 'info_sha256', 'mach_o_header_sha256',
                'cpu_type', 'cpu_subtype', 'file_type', 'command_count', 'load_command_bytes', 'dylib_commands'}
        require(isinstance(row, dict) and set(row) == keys
                and row['path'] == 'Frameworks/' + name + '.framework/' + name
                and row['identifier'] == identifier and row['executable'] == name
                and all(hex_digest(row[key]) for key in ('sha256', 'info_sha256', 'mach_o_header_sha256'))
                and type(row['cpu_type']) is int and row['cpu_type'] == 0x100000C
                and integer(row['cpu_subtype'], 0, 0xFFFFFFFF)
                and type(row['file_type']) is int and row['file_type'] == 6
                and integer(row['command_count'], 1, 4096)
                and integer(row['load_command_bytes'], 1, 2 * 1024**2),
                'Current Logging image identity differs: ' + name)
        commands = row['dylib_commands']
        require(isinstance(commands, list) and 0 < len(commands) <= row['command_count'],
                'Current Logging dylib command inventory differs')
        for command in commands:
            require(isinstance(command, dict) and set(command) == {'command', 'name'}
                    and type(command['command']) is int and command['command'] in DYLIB_COMMANDS
                    and isinstance(command['name'], str) and command['name']
                    and '\n' not in command['name'] and '\r' not in command['name'],
                    'Malformed current Logging dylib command')
        expected = '@rpath/' + name + '.framework/' + name
        require([item['name'] for item in commands if item['command'] == 0xD] == [expected],
                'Current Logging install identity differs')
    install_name = '@rpath/' + LOGGING_OWNER + '.framework/' + LOGGING_OWNER
    edges = []
    for consumer in ('Logger', 'AnytypeOriginalEditor'):
        links = [row for row in images[consumer]['dylib_commands'] if row['name'] == install_name]
        require(links == [{'command': 0xC, 'name': install_name}],
                'Current Logger and editor must strongly load the exact Logging image')
        edges.append({'consumer': consumer, 'command': 'LC_LOAD_DYLIB', 'install_name': install_name})
    return edges


def validate_profile(owner, identity):
    require(isinstance(owner, dict) and owner.get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'
            and owner.get('producer') == identity and owner.get('stageb_qualified') is False
            and owner.get('host_semantic_equality_required') is True
            and owner.get('shared_host_products') == IMPLEMENTATION_MODULES
            and owner.get('shared_dependency_module_owners') == REVIEW['dependency_module_owners'],
            'Current SDK implementation membership or producer identity differs')
    counts = owner.get('host_module_definition_counts', {})
    modules = set(IMPLEMENTATION_MODULES) | {'Logging'}
    declarations = owner.get('shared_module_declarations')
    require(isinstance(counts, dict) and set(counts) == modules and all(integer(n) for n in counts.values())
            and integer(owner.get('definition_count')) and owner['definition_count'] >= sum(counts.values())
            and isinstance(declarations, dict) and set(declarations) == modules,
            'Current SDK lacks a complete observed implementation/declaration pair')
    profile = owner.get(PROFILE_FIELD)
    keys = {'schema', 'status', 'dependency_module_owners', 'package', 'original_package_lock_sha256',
            'logger_manifest_sha256', 'existing_seal_sha256', 'binary_identity', 'required_load_edges',
            'acceptance_granted'}
    seal = REVIEW['required_source_inputs']['Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json']
    require(isinstance(profile, dict) and set(profile) == keys
            and profile['schema'] == REVIEW['logging_profile_schema']
            and profile['status'] == 'OBSERVED_PINNED_CURRENT_HOSTED_LOGGING_PRODUCT'
            and profile['dependency_module_owners'] == REVIEW['dependency_module_owners']
            and profile['package'] == REVIEW['swift_log_package']
            and profile['original_package_lock_sha256'] == REVIEW['original_package_lock']['sha256']
            == owner.get('original_package_lock_sha256')
            and profile['logger_manifest_sha256'] == REVIEW['logger_manifest_sha256']
            and profile['existing_seal_sha256'] == seal['sha256'] and profile['acceptance_granted'] is False,
            'Current hosted Logging source profile differs')
    require(profile['required_load_edges'] == validate_topology(profile['binary_identity']),
            'Current Logging required load-edge receipt differs')
    for name, row in profile['binary_identity'].items():
        require(owner.get('binary_identity', {}).get(name) == {key: row[key] for key in ('path', 'sha256')},
                'Current Logging profile is detached from its original symbol-scanned image')
    return profile


def source_binding(identity, profile):
    review_sha, _ = _review_for_source(identity['source_sha'])
    return {'schema': 'otzaria.current-hosted-ownership-source-binding/1',
            'source_review_sha256': review_sha, 'producer_identity': identity,
            'logging_profile_sha256': value_digest(profile), 'acceptance_granted': False}


def validate_source(config, before, owner):
    if not selected(config, owner):
        return None
    _, review = _review_for_selector(config[FIELD])
    require(before.get('head_sha') == review['sdk_source_sha'], 'Current ownership source observation differs')
    actual = before.get('source_inputs', {})
    for name, expected in review['required_source_inputs'].items():
        require(actual.get(name) == expected, 'Current ownership source input differs: ' + name)
    identity = producer_identity(config)
    return source_binding(identity, validate_profile(owner, identity))


def regular(path, parent, *, limit=None):
    path, parent = Path(path), Path(parent)
    require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path
            and path.is_relative_to(parent) and (limit is None or path.stat().st_size <= limit),
            'Current ownership input is absent, aliased, escaping or oversized')
    return path


def parse_dylib_commands(header):
    """The reviewed producer's bounded thin-ARM64 load-command interpretation."""
    require(len(header) >= 32, 'Truncated current ownership Mach-O header')
    magic, cpu, subtype, kind, count, size, flags, reserved = struct.unpack_from('<8I', header)
    require(magic == 0xFEEDFACF and cpu == 0x100000C and kind == 6
            and 0 < count <= 4096 and 0 < size <= 2 * 1024**2 and len(header) == 32 + size,
            'Current ownership requires an actual bounded ARM64 dynamic image')
    offset, commands = 32, []
    for _ in range(count):
        require(offset + 8 <= len(header), 'Truncated current ownership load command')
        command, length = struct.unpack_from('<II', header, offset)
        require(length >= 8 and length % 8 == 0 and offset + length <= len(header),
                'Malformed current ownership load command length')
        if command in DYLIB_COMMANDS:
            require(length >= 24, 'Truncated current ownership dylib command')
            name_offset = struct.unpack_from('<I', header, offset + 8)[0]
            require(24 <= name_offset < length, 'Malformed current ownership dylib name offset')
            encoded = header[offset + name_offset:offset + length]
            require(b'\0' in encoded, 'Unterminated current ownership dylib name')
            name = encoded.split(b'\0', 1)[0].decode('utf-8')
            require(name and '\n' not in name and '\r' not in name, 'Invalid current ownership dylib name')
            commands.append({'command': command, 'name': name})
        offset += length
    require(offset == len(header), 'Current ownership load command count or extent differs')
    return {'cpu_type': cpu, 'cpu_subtype': subtype, 'file_type': kind,
            'command_count': count, 'load_command_bytes': size, 'dylib_commands': commands}


def observe_images(root):
    root = Path(root).resolve(strict=True)
    result = {}
    for name, identifier in IDENTIFIERS.items():
        framework = root / 'Frameworks' / (name + '.framework')
        info_path = regular(framework / 'Info.plist', root, limit=1024**2)
        info = plistlib.loads(info_path.read_bytes())
        require(info.get('CFBundleExecutable') == name and info.get('CFBundleIdentifier') == identifier
                and info.get('CFBundlePackageType') == 'FMWK', 'Current ownership framework Info differs')
        binary = regular(framework / name, root)
        with binary.open('rb') as stream:
            initial = stream.read(32)
            require(len(initial) == 32, 'Truncated current ownership binary')
            size = struct.unpack_from('<I', initial, 20)[0]
            require(0 < size <= 2 * 1024**2, 'Unbounded current ownership command region')
            header = initial + stream.read(size)
        result[name] = {'path': binary.relative_to(root).as_posix(), 'sha256': digest(binary),
                        'identifier': identifier, 'executable': name, 'info_sha256': digest(info_path),
                        'mach_o_header_sha256': hashlib.sha256(header).hexdigest(), **parse_dylib_commands(header)}
    validate_topology(result)
    return result


def distribution_proof(config, owner, admitted, distribution):
    require(selected(config, owner), 'Current distribution proof needs the explicit current route')
    profile = validate_profile(owner, producer_identity(config))
    binding = source_binding(producer_identity(config), profile)
    require(admitted.get(FIELD) == binding, 'Current provider lacks its admitted source binding')
    lock = regular(Path(distribution) / 'SourceProvenance/Original-Package.resolved', Path(distribution), limit=4 * 1024**2)
    require(digest(lock) == REVIEW['original_package_lock']['sha256'], 'Current original package lock differs')
    pins = json.loads(lock.read_bytes())['pins']
    require([row for row in pins if row.get('identity') == 'swift-log'] == [REVIEW['swift_log_package']],
            'Current swift-log source pin differs')
    require(observe_images(distribution) == profile['binary_identity'],
            'Actual current distribution differs from its original observed Logging profile')
    return {'schema': 'otzaria.current-hosted-distribution-ownership/1', 'source_review_sha256': binding['source_review_sha256'],
            'source_binding_sha256': value_digest(binding), 'logging_profile_sha256': value_digest(profile)}


def app_contract(admitted):
    shared = admitted['shared_runtime']
    owner = shared['ownership']
    proof = shared.get(FIELD)
    if proof is None:
        require(all(admitted.get('source_sha') != review['sdk_source_sha'] for _, review in SOURCE_REVIEWS)
                and PROFILE_FIELD not in owner,
                'Current app cannot reuse a historical ownership route')
        return None
    _review_for_source(admitted.get('source_sha'))
    require(admitted.get('producer_kind') == 'github-actions'
            and shared.get('host_products') == DIRECT_LINK_PRODUCTS
            and shared.get('implementation_modules') == IMPLEMENTATION_MODULES
            and hex_digest(admitted.get('admission_sha256')), 'Current app link or implementation contract differs')
    identity = producer_identity(admitted)
    profile = validate_profile(owner, identity)
    binding = source_binding(identity, profile)
    expected = {'schema': 'otzaria.current-hosted-distribution-ownership/1', 'source_review_sha256': binding['source_review_sha256'],
                'source_binding_sha256': value_digest(binding), 'logging_profile_sha256': value_digest(profile)}
    require(proof == expected and admitted.get(FIELD) == binding, 'Current app source/profile binding changed')
    return {'source_review_sha256': binding['source_review_sha256'], 'admission_sha256': admitted['admission_sha256'],
            'producer_identity': identity, 'source_binding_sha256': value_digest(binding),
            'logging_profile_sha256': value_digest(profile), 'direct_host_link_products': list(DIRECT_LINK_PRODUCTS),
            'implementation_modules': list(IMPLEMENTATION_MODULES),
            'dependency_module_owners': dict(REVIEW['dependency_module_owners'])}


def validate_app_paths(app, images):
    app = Path(app).resolve(strict=True)
    for path in images.values():
        regular(path, app)
    for name in IDENTIFIERS:
        require(images.get(name + '.framework') == app / 'Frameworks' / (name + '.framework') / name,
                'Current app provider path is missing or aliased')


def verify_app_modules(admitted, app, symbols, contract):
    profile = admitted['shared_runtime']['ownership'][PROFILE_FIELD]
    observed = observe_images(app)
    # Existing device verification remains responsible for the exact permitted
    # signing mutation.  Re-signing may change LC_CODE_SIGNATURE, not dylib edges.
    for name, row in observed.items():
        original = profile['binary_identity'][name]
        require(all(row[key] == original[key] for key in
                    ('path', 'identifier', 'executable', 'info_sha256', 'cpu_type', 'cpu_subtype', 'file_type', 'dylib_commands')),
                'Current embedded provider Info or load topology changed')
    expected = {**dict.fromkeys(IMPLEMENTATION_MODULES, 'AnytypeOriginalEditor.framework'),
                'Logging': LOGGING_OWNER + '.framework'}
    counts, owners = {}, {}
    for module, provider in expected.items():
        prefix = '_$s' + str(len(module)) + module
        definitions = {symbol for values in symbols.values() for symbol in values if symbol.startswith(prefix)}
        require(definitions, 'Current app lacks a module implementation: ' + module)
        counts[module] = len(definitions)
        for symbol in definitions:
            actual = sorted(name for name, values in symbols.items() if symbol in values)
            require(actual == [provider], 'Current app has a wrong or duplicate module provider: ' + module)
            owners[symbol] = provider
    return {'schema': 'otzaria.current-hosted-app-module-ownership/1', 'binding': contract,
            'module_definition_counts': counts, 'selected_definitions_sha256': value_digest(owners),
            'image_topology': observed, 'app_acceptance_granted': False}


def validate_reuse(contract, previous, app):
    proof = previous.get(FIELD)
    require(isinstance(proof, dict) and proof.get('schema') == 'otzaria.current-hosted-app-module-ownership/1'
            and proof.get('binding') == contract and proof.get('app_acceptance_granted') is False
            and set(proof.get('module_definition_counts', {})) == set(IMPLEMENTATION_MODULES) | {'Logging'}
            and all(integer(n) for n in proof['module_definition_counts'].values())
            and hex_digest(proof.get('selected_definitions_sha256')),
            'Current app ownership proof cannot be reused for another admission or profile')
    validate_topology(proof.get('image_topology'))
    require(all(previous.get('image_sha256', {}).get(name + '.framework') == row['sha256']
                for name, row in proof['image_topology'].items()),
            'Current app ownership proof is detached from its pre-UI images')
    require(observe_images(app) == proof['image_topology'],
            'Current app provider Info or load topology changed during UI execution')
