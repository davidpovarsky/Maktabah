"""Admit one source-identical implementation for the original Stage B consumer.

This module never grants editor UI credit. Native ownership, all Hanlin package
files, actual Pod source memberships, headers, locks and defined symbols are
required before the generated Debug app may reuse the shared providers.
"""
import hashlib
import json
from pathlib import Path
import plistlib
import re
import shlex
import runpy

from original_editor_host_clang_context import bounded_file, digest, host_module_inventory, modules, require
from original_editor_clang_imports import read_clang_imports
from original_editor_hanlin_source_composition import read_source_review, verify_source_composition, original
import original_editor_current_hosted_ownership as current_ownership
import original_editor_application_ownership as application_ownership
import original_expo_pod_inputs as expo_inputs
from original_editor_device_signature import verify_simulator_host_launcher

RUNTIME = 'OriginalEditorSharedFirebase'
EDITOR = 'AnytypeOriginalEditor'
PRODUCTS = [
    'HanlinHostContracts', 'HanlinAgentCore', 'HanlinChatCore', 'HanlinScriptUI',
    'HanlinChatUI', 'HanlinPresentationKit', 'HanlinRichUI', 'HanlinPlatformContracts',
    'FloatingPanel', 'TorahInspectorCore', 'TorahInspectorUI', 'ZIPFoundation',
]
PODS = {
    'FirebaseCore': ('firebase-ios-sdk', '12.8.0'),
    'FirebaseCoreInternal': ('firebase-ios-sdk', '12.8.0'),
    'FirebaseInstallations': ('firebase-ios-sdk', '12.8.0'),
    'GoogleUtilities': ('googleutilities', '8.1.5'),
    'GoogleDataTransport': ('googledatatransport', '10.1.1'),
    'PromisesObjC': ('promises', '2.4.1'),
    'PromisesSwift': ('promises', '2.4.1'),
    'nanopb': ('nanopb', '3.30910.0'),
}
CLANG_PODS = {
    'FBLPromises': ('PromisesObjC', 'promises/Sources/FBLPromises/include'),
    'GoogleDataTransport': ('GoogleDataTransport', 'GoogleDataTransport/GoogleDataTransport/GDTCORLibrary/Public'),
    'nanopb': ('nanopb', 'nanopb/spm_headers'),
    'FirebaseInstallations': ('FirebaseInstallations', 'firebase-ios-sdk/FirebaseInstallations/Source/Library/Public'),
    'FirebaseCore': ('FirebaseCore', 'firebase-ios-sdk/FirebaseCore/Sources/Public'),
}
HANLIN_ROOTS = ('Packages/HanlinAgentSDK/', 'Packages/HanlinPlatform/', 'Packages/HanlinPresentationSDK/')
POD_XCCONFIG = 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.debug.xcconfig'
SWIFT_POD_MODULES = ('FirebaseCoreInternal', 'Promises')


def application_reader(root):
    """Authenticate the new consumer reader using the existing committed-byte route."""
    root = Path(root).resolve(strict=True)
    name = 'Scripts/CI/original_editor_hanlin_application_source.py'
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'Shared application reader is missing or aliased')
    require(path.read_bytes() == original.git(root, 'show', 'HEAD:' + name),
            'Shared application reader differs from its committed source')
    return runpy.run_path(str(path))


def application_preflight(root, config):
    return application_reader(root)['producer_shared_configuration'](root, config)


def hanlin_source_enrichment(root, source, report, admitted):
    mode = admitted['shared_runtime'].get('hanlin_source_mode', 'packages-v1')
    require(mode in ('packages-v1', 'application-v1'), 'Unknown admitted shared Hanlin source mode')
    if mode == 'application-v1':
        return application_reader(root)['enrichment'](source, report, admitted)
    require('host_application_source_contract' not in admitted['shared_runtime']
            and report['hanlin_sdk_source'].get('mode') != 'application-v1'
            and 'revision' not in report['hanlin_sdk_source'],
            'Application proof cannot use legacy shared enrichment')
    return {'files': source['hanlin_files'],
            'maktabah_revision': report['hanlin_sdk_source']['sha'],
            'framework_revision': admitted['hanlin_source']['revision'],
            'comparison': 'EXACT_COMPLETE_PACKAGE_SOURCES_RESOURCES_MANIFESTS_AND_OPERATIVE_LOCKS'}


def validate_provider(root, config, qualification, admitted):
    shared = config['shared_runtime']
    owner = qualification.get('shared_runtime_ownership', {})
    source_mode = shared.get('hanlin_source_mode', 'packages-v1')
    require(source_mode in ('packages-v1', 'application-v1'), 'Unknown shared Hanlin source mode')
    application = None
    if source_mode == 'application-v1':
        application_ownership.selected(config)
        application = application_reader(root)['validate_provider'](root, config, qualification, admitted)
        current = False
        implementations = application_ownership.IMPLEMENTATION_MODULES
    else:
        current = current_ownership.selected(config, owner)
        implementations = current_ownership.IMPLEMENTATION_MODULES if current else PRODUCTS
    release_application = (application is not None
                           and application_ownership.release_provenance.is_application_owner(config))
    require(shared.get('kind') == 'original-shared-implementations/1'
            and shared.get('host_products') == (implementations if release_application else
                                               PRODUCTS if application is not None else implementations)
            and shared.get('host_pod_versions') == {k: v[1] for k, v in PODS.items()},
            'Unreviewed exact shared implementation contract')
    identity = {'source_sha': config['source_sha'], 'run_id': str(config['run_id']),
                'run_attempt': str(config['run_attempt'])}
    require(qualification.get('strict_dependency_resolution') == 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED'
            and owner.get('status') == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'
            and owner.get('producer') == identity and owner.get('shared_host_products') == implementations
            and owner.get('stageb_qualified') is False
            and owner.get('host_semantic_equality_required') is True,
            'Original producer has not proven the exact shared implementations')
    require(owner.get('hanlin_package_files') == admitted['hanlin_source']['files']
            and owner.get('hanlin_source_revision') == admitted['hanlin_source']['revision']
            == shared['hanlin_revision']
            and owner.get('shared_swift_ai_sdk_revision') == shared['swift_ai_revision'],
            'Native shared Hanlin source identity differs')
    distribution = root / admitted['distribution_root']
    resolved = {p['identity']: p['state'] for p in
                json.loads((distribution / 'SourceProvenance/Original-Package.resolved').read_text())['pins']}
    require(owner.get('resolved_package_states') == resolved, 'Native resolved package inventory differs')
    for name in [RUNTIME, EDITOR]:
        require(name + '.framework' in admitted['dynamic_frameworks']
                and digest(distribution / 'Frameworks' / (name + '.framework') / name)
                == owner['binary_identity'][name]['sha256'], 'Actual shared implementation binary differs')
    for module in [*implementations, *(['Logging'] if current or application is not None else [])]:
        directory = distribution / 'Modules' / (module + '.swiftmodule')
        actual = {p.relative_to(directory).as_posix(): digest(p) for p in sorted(directory.rglob('*')) if p.is_file()}
        require(actual and actual == owner['shared_module_declarations'][module]
                and owner['host_module_definition_counts'][module] > 0,
                'Shared Host declaration/implementation pair differs: ' + module)
    clang_identity = {**identity, 'original_package_lock_sha256': admitted['original_package_lock_sha256'],
                      'manifest_sha256': shared['clang_manifest_sha256']}
    clang = read_clang_imports(distribution, clang_identity)
    require(clang == shared['clang_roots'], 'Reviewed complete Clang import closure differs')
    equivalence = shared.get('host_source_equivalence')
    equivalence = read_source_review(root, equivalence, shared['hanlin_revision']) if equivalence is not None else None
    current_proof = current_ownership.distribution_proof(config, owner, admitted, distribution) if current else None
    application_proof = (application_ownership.distribution_proof(
        config, qualification, admitted, distribution, application) if application is not None else None)
    require(source_mode != 'packages-v1' or 'host_application_source_contract' not in shared,
            'Application contract cannot use legacy shared source admission')
    return {'schema': 1, 'producer_identity': identity, 'ownership': owner,
            **({'hanlin_source_mode': 'application-v1', 'host_application_source_contract': application}
               if application is not None else {}),
            **({'host_source_equivalence': equivalence} if equivalence is not None else {}),
            **({'implementation_modules': list(implementations), application_ownership.FIELD: application_proof}
               if application is not None else {}),
            'host_products': PRODUCTS, 'host_pod_versions': shared['host_pod_versions'],
            **({'implementation_modules': list(implementations), current_ownership.FIELD: current_proof}
               if current else {}),
            'clang_context': {'producer_identity': clang_identity, **clang},
            'hanlin_revision': shared['hanlin_revision'], 'swift_ai_revision': shared['swift_ai_revision'],
            'producer_original_implementations_preserved': True, 'native_stageb_qualified': False}


def verify_host_sources(root, admitted, report):
    shared = admitted['shared_runtime']
    owner = shared['ownership']
    source_mode = shared.get('hanlin_source_mode', 'packages-v1')
    require(source_mode in ('packages-v1', 'application-v1'), 'Unknown admitted shared source mode')
    if source_mode == 'application-v1':
        host_files, hanlin_identity = application_reader(root)['verify_application_sources'](root, admitted, report)
    else:
        require('host_application_source_contract' not in shared
                and report['hanlin_sdk_source'].get('mode') != 'application-v1'
                and 'revision' not in report['hanlin_sdk_source'],
                'Application proof cannot enter the legacy source composition')
        host_files, hanlin_identity = verify_source_composition(root, shared, report['hanlin_sdk_source'])
    locks = {}
    for name in [
        'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved',
        'Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved',
    ]:
        path = root / name
        pins = {p['identity']: p['state']['revision'] for p in json.loads(path.read_text())['pins']}
        require(pins == report['package_pins'] and pins['swift-ai-sdk'] == shared['swift_ai_revision'],
                'An operative Host project/workspace lock differs: ' + name)
        locks[name] = digest(path)
    for name in [p for p in host_files if p.endswith('Package.resolved')]:
        pins = json.loads((root / 'Vendor/HanlinSDK' / name).read_text()).get('pins', [])
        for pin in pins:
            if pin['identity'] == 'swift-ai-sdk':
                require(pin['state']['revision'] == shared['swift_ai_revision'],
                        'An operative Hanlin package lock differs')
        locks['Vendor/HanlinSDK/' + name] = digest(root / 'Vendor/HanlinSDK' / name)
    raw = (root / 'Podfile.lock').read_text()
    installed = (root / 'Pods/Manifest.lock').read_text()
    require(raw == installed and raw.startswith('PODS:\n'), 'Installed CocoaPods resolution differs')
    top = raw.split('\n\n', 1)[0]
    versions = {}
    for name, version in re.findall(r'^  - ([^\s(]+) \(([^)]+)\)', top, re.M):
        name = name.split('/')[0]
        require(name not in versions or versions[name] == version, 'Conflicting installed Pod versions')
        versions[name] = version
    require(all(versions.get(name) == version for name, (_, version) in PODS.items()),
            'Host CocoaPods and shared provider versions differ')
    dependencies = owner['shared_dependency_sources']
    require(set(dependencies) == {identity for identity, _ in PODS.values()},
            'Native shared provider source inventory is incomplete')
    for identity, row in dependencies.items():
        require(row['revision'] == owner['root_dependency_revisions'][identity]['revision']
                and row['files'], 'Native shared dependency provenance differs')
    static_owner = expo_inputs.static_ownership_for_admission(root, admitted)
    return {'status': 'EXACT_COMPLETE_SHARED_HOST_SOURCE_CLOSURE', 'hanlin_files': len(host_files),
            **({expo_inputs.STATIC_OWNER_FIELD: static_owner} if static_owner is not None else {}),
            **hanlin_identity,
            'hanlin_revision': shared['hanlin_revision'], 'swift_ai_revision': shared['swift_ai_revision'],
            'operative_lock_sha256': locks, 'podfile_lock_sha256': digest(root / 'Podfile.lock'),
            'host_pod_versions': {name: versions[name] for name in PODS},
            'pod_source_contracts': {name: dependencies[identity] for name, (identity, _) in PODS.items()},
            'native_stageb_qualified': False}


def shared_declaration(root, distribution, sdk_root, module, sdk_map, host_headers, path):
    """Observe original excluded/private and forwarding layouts without exporting them."""
    relative = path.relative_to(sdk_root).as_posix()
    expected = digest(bounded_file(path, distribution))
    if module == 'FBLPromises' and relative == 'FBLPromisePrivate.h':
        # Upstream deliberately excludes this header from its public module.
        # CocoaPods preserves the same bytes in this Pod's private source tree.
        text = sdk_map.read_text()
        require(sum(line.strip() == 'exclude header "FBLPromisePrivate.h"' for line in text.splitlines()) == 1
                and text.count('"FBLPromisePrivate.h"') == 1
                and not host_headers.get(path.name),
                'Promises private declaration is not uniquely excluded from the public module')
        host = root / 'Pods/Headers/Private/PromisesObjC/FBLPromisePrivate.h'
        real = bounded_file(host, root / 'Pods/PromisesObjC')
        require(digest(real) == expected,
                'Excluded Promises private declaration differs from the original Pod')
        return {'sha256': expected, 'host': host.relative_to(root).as_posix(),
                'kind': 'excluded_private', 'exported_to_host': False}
    if module == 'nanopb' and relative in {'pb.h', 'pb_common.h', 'pb_decode.h', 'pb_encode.h'}:
        target = 'nanopb/' + relative
        require(path.read_bytes() == ('#include "' + target + '"\n').encode(),
                'Unreviewed nanopb forwarding declaration')
        actual = bounded_file(sdk_root / target, sdk_root)
        target_hash = digest(actual)
        matches = [p for p, sha in host_headers.get(path.name, []) if sha == target_hash]
        require(len(matches) == 1,
                'Host lacks an unambiguous byte-identical nanopb forwarding target: ' + relative)
        return {'sha256': expected, 'host': matches[0].relative_to(root).as_posix(),
                'kind': 'transparent_forwarder', 'target': target, 'target_sha256': target_hash}
    matches = [p for p, sha in host_headers.get(path.name, []) if sha == expected]
    require(len(matches) == 1,
            'Host lacks an unambiguous byte-identical shared declaration: ' + path.name)
    return {'sha256': expected, 'host': matches[0].relative_to(root).as_posix()}


def project_clang_context(root, distribution, context):
    host_maps = host_module_inventory(root)
    maps, reused, replacements = [], [], {}
    for relative in context['module_maps']:
        original = bounded_file(distribution / relative, distribution)
        names = modules(original)
        collisions = [name for name in names if name in host_maps]
        if not collisions:
            maps.append(str((distribution / relative).relative_to(root)))
            continue
        require(len(names) == len(collisions) == 1 and names[0] in CLANG_PODS,
                'Unreviewed Host/producer Clang collision: ' + repr(names))
        name = names[0]
        pod, suffix = CLANG_PODS[name]
        candidates = [h for h in context['header_search_paths'] if h == 'Clang/Packages/' + suffix]
        require(len(candidates) == 1, 'Shared Clang module lacks its exact declaration root')
        sdk_root = distribution / candidates[0]
        public = root / 'Pods/Headers/Public' / pod
        require(public.is_dir(), 'Actual installed Pod header root is absent')
        host_headers = {}
        for path in public.rglob('*'):
            if path.is_file() and path.suffix in {'.h', '.hh', '.hpp', '.hxx', '.inc', '.def'}:
                real = bounded_file(path, root)
                host_headers.setdefault(path.name, []).append((path, digest(real)))
        exact = {}
        for path in sorted(sdk_root.rglob('*')):
            if not path.is_file() or path.suffix not in {'.h', '.hh', '.hpp', '.hxx', '.inc', '.def'}:
                continue
            exact[path.relative_to(sdk_root).as_posix()] = shared_declaration(
                root, distribution, sdk_root, name, original, host_headers, path)
        require(exact, 'Shared declaration root is empty')
        host_map = root / host_maps[name]
        bounded_file(host_map, root)
        require(modules(host_map) == [name], 'Actual Host canonical map has extra or renamed modules')
        maps.append(host_maps[name])
        replacements[candidates[0]] = public.relative_to(root).as_posix()
        reused.append({'module': name, 'sdk_map': relative, 'sdk_map_sha256': digest(original),
                       'host_map': host_maps[name], 'host_map_sha256': digest(host_map),
                       'declarations': exact})
    require({r['module'] for r in reused} == set(CLANG_PODS),
            'Exact known CocoaPods collision set differs')
    headers = [replacements.get(h, (distribution / h).relative_to(root).as_posix())
               for h in context['header_search_paths']]
    require(len(maps) == len(set(maps)) == len(context['module_maps'])
            and len(headers) == len(set(headers)) == len(context['header_search_paths']),
            'Shared projection changed or duplicated the full import closure')
    return {'schema': 1, 'status': 'HOST_CLANG_CONTEXT_COMPOSED',
            'producer_identity': context['producer_identity'], 'module_maps': maps,
            'header_search_paths': headers, 'runtime_collisions': [],
            'reused_identical_host_modules': reused, 'original_export_modified': False,
            'shared_implementation_required': True, 'native_build_or_runtime_qualified': False}


def plan_pod_link_route(root, source_proof, *, configuration='Debug'):
    require(configuration in {'Debug', 'Release'}, 'Unreviewed app Pod configuration')
    relative = POD_XCCONFIG.replace('.debug.xcconfig', '.' + configuration.lower() + '.xcconfig')
    path = root / relative
    require(path.is_file() and not path.is_symlink(), 'Missing generated app ' + configuration + ' xcconfig')
    raw = path.read_text()
    rows = [line for line in raw.splitlines(keepends=True) if line.startswith('OTHER_LDFLAGS = ')]
    require(len(rows) == 1, 'Ambiguous generated CocoaPods linker settings')
    before = rows[0]
    after = before
    for pod in PODS:
        token = ' -l"' + pod + '"'
        require(after.count(token) == 1, 'Missing or repeated actual shared Pod link input: ' + pod)
        after = after.replace(token, '', 1)
    before_tokens, after_tokens = shlex.split(before), shlex.split(after)
    expected_removed = {'-l' + pod for pod in PODS}
    require([t for t in before_tokens if t not in expected_removed] == after_tokens
            and all(before_tokens.count(t) == 1 for t in expected_removed),
            'Shared link projection changed another linker input')
    projected = raw.replace(before, after, 1)
    static_owner = source_proof.get(expo_inputs.STATIC_OWNER_FIELD)
    static_route = {}
    if static_owner is not None:
        require(static_owner.get('schema') == 'otzaria.original-expo-static-owner/1'
                and static_owner.get('module') == 'ExpoAsset'
                and static_owner.get('owner') == 'AnytypeOriginalEditor.framework'
                and expo_inputs.ASSET_ENTRY in static_owner.get('publicSymbols', [])
                and static_owner.get('nativeBuildAcceptance') is False,
                'No verified original static Asset ABI owner')
        token = ' -framework "ExpoAsset"'
        require(after.count(token) == 1, 'Missing or duplicate genuine static Asset framework link')
        without_asset = after.replace(token, '', 1)
        before_args, after_args = shlex.split(after), shlex.split(without_asset)
        index = before_args.index('ExpoAsset')
        require(index > 0 and before_args[index - 1] == '-framework'
                and before_args[:index - 1] + before_args[index + 1:] == after_args,
                'Static Asset ownership changed another framework link')
        projected = raw.replace(before, without_asset, 1)
        swift_rows = [line for line in raw.splitlines(keepends=True)
                      if line.startswith('OTHER_SWIFT_FLAGS = ')]
        require(len(swift_rows) <= 1 and raw.endswith('\n'), 'Ambiguous original Swift compiler options')
        flags = ' -Xfrontend -disable-autolink-framework -Xfrontend ExpoAsset'
        if swift_rows:
            old_swift = swift_rows[0]
            require('ExpoAsset' not in shlex.split(old_swift), 'Static Asset compiler input was already projected')
            new_swift = old_swift.rstrip('\n') + flags + '\n'
            projected = projected.replace(old_swift, new_swift, 1)
            start = min(raw.index(before), raw.index(old_swift))
            end = max(raw.index(before) + len(before), raw.index(old_swift) + len(old_swift))
        else:
            old_swift, new_swift = None, 'OTHER_SWIFT_FLAGS = $(inherited)' + flags + '\n'
            projected += new_swift
            start, end = raw.index(before), len(raw)
        # The legacy exact-substitution fields can retain a bounded multi-line
        # span. Existing writers and inverse readers remain byte-exact.
        before = raw[start:end]
        after = projected[start:len(projected) - (len(raw) - end)]
        require(raw.replace(before, after, 1) == projected,
                'Static Asset compiler/linker projection changed unrelated settings')
        static_route = {expo_inputs.STATIC_OWNER_FIELD: static_owner,
                        'swift_autolink_frameworks_disabled': ['ExpoAsset'],
                        'swift_before_line': old_swift, 'swift_after_line': new_swift}
    require(projected.replace(after, before, 1) == raw, 'Generated linker configuration inverse differs')
    return {'path': relative, 'before_sha256': hashlib.sha256(raw.encode()).hexdigest(),
            'after_sha256': hashlib.sha256(projected.encode()).hexdigest(),
            'before_line': before, 'after_line': after,
            'shared_pod_libraries': list(PODS), 'pod_source_contracts': source_proof['pod_source_contracts'],
            'other_linker_inputs_unchanged': True, **static_route}


def swift_import_arguments(distribution, context):
    require(read_clang_imports(distribution, context['producer_identity'])
            == {k: context[k] for k in ['module_maps', 'header_search_paths']},
            'Admitted shared Clang input closure changed')
    return [argument for path in context['header_search_paths'] for argument in
            ['-Xcc', '-I' + str(distribution / path)]] + [
            argument for path in context['module_maps'] for argument in
            ['-Xcc', '-fmodule-map-file=' + str(distribution / path)]]


def recorded_host_library_paths(root, records):
    """Recheck actual build-phase library observations without guessing archive paths."""
    root = Path(root).resolve()
    require(isinstance(records, dict) and set(records) == set(PODS),
            'Incomplete original Host library observations')
    result = {}
    for pod, record in records.items():
        path = Path(record['canonical_path'])
        require(path.is_absolute() and path.resolve() == path
                and path.is_relative_to(root / 'build') and path.is_file() and not path.is_symlink()
                and type(record.get('bytes')) is int and record['bytes'] > 0
                and path.stat().st_size == record['bytes'] and digest(path) == record['sha256'],
                'Observed original Host library changed or escaped its owned build: ' + pod)
        result[pod] = path
    return result


def archive_runtime_symbols(output):
    """Read actual Mach-O archive visibility, including private extern definitions."""
    public, private = set(), set()
    swift_prefixes = tuple('_$' + spelling + str(len(module)) + module
                           for module in SWIFT_POD_MODULES for spelling in ('s', 'S'))
    definition = re.compile(
        r"^[0-9a-fA-F]+ \(([^)]+)\) (?:weak )?(private external|external)(?: \[[^\]]+\])* (.+)$")
    for raw in output.splitlines():
        line = raw.strip()
        if not line or re.fullmatch(r"[^:]+\.o(?:\))?:", line):
            continue
        match = definition.fullmatch(line)
        require(match, "Unexpected actual Host archive symbol record")
        section, visibility, symbol = match.groups()
        if not symbol.startswith('_') or 'PodsDummy_' in symbol:
            continue
        if symbol.startswith(('_$s', '_$S')) and not symbol.startswith(swift_prefixes):
            continue
        # Swift's private type-reference labels describe mangled metadata;
        # linker remapping can change these names without changing a definition.
        if (symbol.startswith(('_symbolic ', '_associated conformance ')) and visibility == 'private external'
                and section == '__TEXT,__swift5_typeref'):
            continue
        require(not any(c.isspace() for c in symbol), "Unexpected actual Host archive symbol name")
        (private if visibility == 'private external' else public).add(symbol)
    return public, private - public


def private_linker_glue(symbol):
    modules = '|'.join(SWIFT_POD_MODULES)
    if re.fullmatch(r"__swift_FORCE_LOAD_\$_swift[A-Za-z0-9]+_\$_(?:" + modules + r")", symbol):
        return True
    return symbol.startswith(('_$s8Promises', '_$S8Promises')) and re.search(r"fA[0-9]*_$", symbol) is not None


def protobuf_exported_symbols(binary, output):
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    require(len(lines) >= 3 and lines[0] == str(binary) + " [arm64]:"
            and lines[1] == "-exports:" and lines[2].split() == ["offset", "symbol"],
            "Unexpected original Protobuf export table")
    symbols = set()
    for line in lines[3:]:
        fields = line.split()
        require(len(fields) in (2, 3) and re.fullmatch(r"0x[0-9a-fA-F]+", fields[0])
                and (len(fields) == 2 or fields[2] in ("[weak-def]", "[per-thread]")),
                "Unexpected original Protobuf export entry")
        if fields[1].startswith("_"):
            symbols.add(fields[1])
    require(symbols, "Missing original Protobuf export definitions")
    return symbols


def verify_app_ownership(root, admitted, app, evidence, command, *, after_ui=False, host_library_files=None):
    owner = admitted['shared_runtime']['ownership']
    static_owner = expo_inputs.static_ownership_for_admission(root, admitted)
    local_application = admitted['shared_runtime'].get('hanlin_source_mode') == 'application-v1'
    require(local_application or application_ownership.FIELD not in admitted['shared_runtime'],
            'Local Application ownership cannot fall back to a historical app route')
    ownership_api = application_ownership if local_application else current_ownership
    current_contract = (application_ownership.app_contract(root, admitted) if local_application
                        else current_ownership.app_contract(admitted))
    images = {app.name: app / plistlib.loads((app / 'Info.plist').read_bytes())['CFBundleExecutable']}
    for path in sorted(app.rglob('*.framework')):
        info = plistlib.loads((path / 'Info.plist').read_bytes())
        binary = path / info['CFBundleExecutable']
        if binary.is_file():
            require(path.name not in images, 'Duplicate embedded framework identity')
            images[path.name] = binary
    for path in sorted(app.glob('*.dylib')):
        images[path.name] = path
    if current_contract is not None:
        ownership_api.validate_app_paths(app, images)
    if after_ui:
        previous = json.loads((evidence / 'shared-app-ownership.json').read_text())
        if static_owner is not None:
            require(previous.get(expo_inputs.STATIC_OWNER_FIELD) == static_owner,
                    'Original static Asset ownership changed during UI execution')
        current = {name: digest(path) for name, path in images.items()}
        original_hashes = previous['image_sha256']
        changed = {name for name, sha in current.items() if original_hashes.get(name) != sha}
        require(previous['status'] == 'PASS_SINGLE_SHARED_APP_IMPLEMENTATIONS'
                and previous['producer'] == owner['producer']
                and original_hashes.keys() == current.keys() and changed <= {'Maayanot.app'},
                'Previously verified app/provider image closure changed during UI execution')
        if changed:
            verify_simulator_host_launcher(app, evidence, original_hashes['Maayanot.app'], current['Maayanot.app'])
        if current_contract is not None:
            ownership_api.validate_reuse(current_contract, previous, app)
        reused = {**previous, 'source_receipt_sha256': digest(evidence / 'shared-app-ownership.json'),
                  'verification': 'EXACT_BINARY_CLOSURE_REUSES_PRE_UI_NATIVE_SYMBOL_PROOF',
                  'native_symbol_commands_replayed': False}
        if changed:
            reused.update(verification='SIGNATURE_ONLY_HOST_CHANGE_REUSES_PRE_UI_NATIVE_SYMBOL_PROOF',
                          hosted_launcher_sha256=current['Maayanot.app'])
        (evidence / 'after-ui-shared-app-ownership.json').write_text(
            json.dumps(reused, indent=2, sort_keys=True) + '\n')
        return reused
    symbols = {}
    prefix = 'after-ui-' if after_ui else ''
    for index, (name, binary) in enumerate(images.items()):
        label = prefix + 'shared-owner-' + str(index)
        argv = ['xcrun', 'nm', '-gjU']
        split_protobuf = (name == 'ProtobufMessages.framework'
                          and admitted.get('schema') == 'otzaria.original-editor.production-admission/1')
        if split_protobuf:
            # The original image has many dyld-only exports. Scan both complete
            # tables without nm's expensive merged lookup against its nlist.
            argv.extend(['--no-sort', '--no-dyldinfo'])
        output = command([*argv, str(binary)], root=root, evidence=evidence, label=label, timeout=60)
        symbols[name] = {line.strip() for line in output.splitlines() if line.startswith('_')}
        if split_protobuf:
            exports = command(['xcrun', 'dyld_info', '-exports', str(binary)], root=root, evidence=evidence,
                              label=label + '-dyld-exports', timeout=60)
            symbols[name].update(protobuf_exported_symbols(binary, exports))
    runtime, editor = RUNTIME + '.framework', EDITOR + '.framework'
    require(runtime in symbols and editor in symbols, 'Built app lacks shared implementation images')
    implementations = ownership_api.IMPLEMENTATION_MODULES if current_contract is not None else PRODUCTS
    namespaces = ['_$s' + str(len(m)) + m for m in implementations]
    required_editor = {s for s in symbols[editor] if s.startswith(tuple(namespaces))
                       or s.startswith('_cmark_') or s.startswith(('_OBJC_CLASS_$_MT', '_OBJC_METACLASS_$_MT'))}
    require(required_editor and all(any(s.startswith(p) for s in required_editor) for p in namespaces),
            'Built app lost a required shared Host module implementation')
    current_proof = (ownership_api.verify_app_modules(admitted, app, symbols, current_contract)
                     if current_contract is not None else None)
    # A private extern from an object archive usually becomes a local
    # definition when linked into the shared framework. Keep the external
    # ownership assertion for ABI symbols and verify private definitions in
    # the provider's actual complete defined nlist.
    provider_defined = set(command(
        ['xcrun', 'nm', '-j', '-U', '--no-dyldinfo', str(images[runtime])],
        root=root, evidence=evidence, label='shared-provider-complete-defined-nlist', timeout=60).splitlines())
    required_runtime = set()
    library_proofs = {}
    observed_libraries = (recorded_host_library_paths(root, host_library_files)
                          if host_library_files is not None else None)
    for pod in PODS:
        candidates = ([observed_libraries[pod]] if observed_libraries is not None else
                      [p for p in app.parent.rglob('lib' + pod + '.a') if p.is_file() and not p.is_symlink()])
        require(len(candidates) == 1, 'Missing or ambiguous actual Host Pod library: ' + pod)
        library = candidates[0]
        output = command(['xcrun', 'nm', '-m', '-g', '-U', str(library)], root=root, evidence=evidence,
                         label='shared-host-library-visibility-' + pod, timeout=60)
        public, private = archive_runtime_symbols(output)
        require(public and public <= symbols[runtime],
                'Shared provider is missing an actual Host external definition: ' + pod
                + ': ' + repr(sorted(public - symbols[runtime])[:20]))
        missing_private = private - provider_defined
        require(all(private_linker_glue(symbol) for symbol in missing_private)
                and all(symbol not in exported for exported in symbols.values() for symbol in missing_private),
                'Shared provider is missing an actual Host private definition: ' + pod
                + ': ' + repr(sorted(s for s in missing_private if not private_linker_glue(s))[:20]))
        required_runtime |= public
        library_proofs[pod] = {'path': library.relative_to(root).as_posix(), 'sha256': digest(library),
                               'required_symbol_count': len(public),
                               'observed_private_symbol_count': len(private - missing_private),
                               'private_linker_glue_not_emitted': sorted(missing_private)}
    for target, required_symbols in [(runtime, required_runtime), (editor, required_editor)]:
        for symbol in required_symbols:
            actual = sorted(name for name, values in symbols.items() if symbol in values)
            require(actual == [target], 'Built app has a duplicate or wrong shared provider: ' + symbol)
    result = {'status': 'PASS_SINGLE_SHARED_APP_IMPLEMENTATIONS',
              **({expo_inputs.STATIC_OWNER_FIELD: static_owner,
                  'original_expo_static_app_verification': expo_inputs.verify_app_static_owner(static_owner, symbols)}
                 if static_owner is not None else {}),
              'producer': owner['producer'], 'host_library_proofs': library_proofs,
              **({ownership_api.FIELD: current_proof} if current_contract is not None else {}),
              'runtime_required_symbols': sorted(required_runtime),
              'editor_shared_symbol_count': len(required_editor),
              'image_sha256': {name: digest(path) for name, path in images.items()},
              'stageb_qualified': False}
    (evidence / (prefix + 'shared-app-ownership.json')).write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    return result
