#!/usr/bin/env python3
from pathlib import Path
import argparse
import hashlib
import os
import re
import runpy
import sys

root = Path(__file__).resolve().parents[2]
arguments = argparse.ArgumentParser()
arguments.add_argument('--project-path', type=Path, default=root / 'Maktabah.xcodeproj/project.pbxproj')
project_path = arguments.parse_args().project_path
text = project_path.read_text(encoding="utf-8")

native_section_match = re.search(
    r"/\* Begin PBXNativeTarget section \*/(.*?)/\* End PBXNativeTarget section \*/",
    text,
    re.S,
)
if not native_section_match:
    raise SystemExit("PBXNativeTarget section not found in project.pbxproj")

native_section = native_section_match.group(1)

target_match = re.search(
    r"[A-F0-9]+\s*(?:/\* [^*]* \*/)?\s*=\s*\{(?P<body>[^{}]*?name\s*=\s*\"?Maktabah-iOS\"?;[^{}]*?)\};",
    native_section,
    re.S,
)
if not target_match:
    target_match = re.search(
        r"F30576DD2FA46222005732C6\s*(?:/\* [^*]* \*/)?\s*=\s*\{(?P<body>[^{}]*?)\};",
        native_section,
        re.S,
    )

if not target_match:
    raise SystemExit("Maktabah-iOS target build phases were not found")

target_body = target_match.group("body")
build_phases_match = re.search(r"buildPhases\s*=\s*\((.*?)\);", target_body, re.S)
if not build_phases_match:
    raise SystemExit("Maktabah-iOS target build phases were not found")

build_phases_text = build_phases_match.group(1)

def phase_id(label: str) -> str:
    match = re.search(rf"([A-F0-9]+)\s*/\*\s*{re.escape(label)}\s*\*/", build_phases_text)
    if not match:
        raise SystemExit(f"Maktabah-iOS build phase '{label}' was not found in target")
    return match.group(1)

def phase_body(identifier: str, label: str) -> str:
    match = re.search(
        rf"{identifier}\s*(?:/\*\s*{re.escape(label)}\s*\*/)?\s*=\s*\{{.*?files\s*=\s*\((.*?)\);",
        text,
        re.S,
    )
    if not match:
        raise SystemExit(f"{label} phase {identifier} was not found")
    return match.group(1)

sources = phase_body(phase_id("Sources"), "Sources")
frameworks = phase_body(phase_id("Frameworks"), "Frameworks")
resources = phase_body(phase_id("Resources"), "Resources")

missing = []
parse = runpy.run_path(str(root / 'docs/hq-integration/verify_source_registration.py'))['parse']
project, _ = parse(text)
objects = project['objects']
# Resolve each reference through its real PBX group ancestry. Older host
# adapters use a repository-relative path; newer ones use a relative path in
# the existing Source/ChavrusaText group. Both must resolve to the exact file.
parents = {}
for identifier, item in objects.items():
    for child in item.get('children', []):
        parents.setdefault(child, []).append(identifier)
main_group = objects[project['rootObject']]['mainGroup']

def project_relative_path(identifier, seen=frozenset()):
    if identifier in seen or identifier not in objects:
        return None
    item = objects[identifier]
    source_tree = item.get('sourceTree', '<group>')
    if source_tree == 'SOURCE_ROOT' or identifier == main_group:
        parent_path = ''
    elif source_tree == '<group>':
        owners = parents.get(identifier, [])
        if len(owners) != 1:
            return None
        parent_path = project_relative_path(owners[0], seen | {identifier})
        if parent_path is None:
            return None
    else:
        return None
    component = Path(item.get('path', ''))
    if component.is_absolute() or '..' in component.parts:
        return None
    return (Path(parent_path) / component).as_posix()

resolved_source_paths = {identifier: project_relative_path(identifier)
                         for identifier, item in objects.items()
                         if item.get('isa') == 'PBXFileReference'}
# Backend transitions are compiled by all native extensions as well as the
# reader apps. Their durable TOC value belongs to the shared model contract,
# not an app-only session file. Verify its single owner and every consumer's
# actual Sources phase, preserving the original target graph.
toc_contract = 'Source/LibraryBackend/LibraryBackendModels.swift'
toc_declaration = re.compile(r'\bstruct\s+ReaderTOCStructureSelection\b')
toc_owners = [
    source.relative_to(root).as_posix()
    for source in (root / 'Source').rglob('*.swift')
    if '.build' not in source.relative_to(root).parts
    and toc_declaration.search(source.read_text(encoding='utf-8'))
]
if toc_owners != [toc_contract]:
    missing.append(f'Shared TOC contract requires one model owner, found {toc_owners}')
toc_consumers = {
    'Source/LibraryBackend/BackendCoordinator.swift',
    'Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift',
    'Source/Features/Reader/Models/ReaderState.swift',
    'Source/Features/Reader/ViewModel/BookTOCViewModel.swift',
    'Source/Features/Reader/ViewModel/ReaderViewModel.swift',
}
for native_target in objects.values():
    if native_target.get('isa') != 'PBXNativeTarget':
        continue
    target_sources = [
        resolved_source_paths.get(objects[build_file].get('fileRef'))
        for phase_id in native_target['buildPhases']
        if objects[phase_id]['isa'] == 'PBXSourcesBuildPhase'
        for build_file in objects[phase_id]['files']
    ]
    if toc_consumers.intersection(target_sources):
        count = target_sources.count(toc_contract)
        if count != 1:
            missing.append(
                f"Shared TOC contract requires exactly one source membership in "
                f"{native_target['name']}, found {count}: {toc_contract}"
            )

target = objects['F30576DD2FA46222005732C6']
# Notebook's first Save calls these original implementations from the iOS
# editor. Require real resolved paths, exactly one app registration, and no
# accidental registration in macOS, extension, or test targets.
first_save_paths = (
    'Source/ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSavePersistence.swift',
    'Source/ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSaveSession.swift',
)
for expected in first_save_paths:
    if not (root / expected).is_file():
        missing.append(f'First Save source missing on disk: {expected}')
    refs = [identifier for identifier, path in resolved_source_paths.items() if path == expected]
    if len(refs) != 1:
        missing.append(f'First Save requires exactly one source reference: {expected}')
        continue
    for native_target in objects.values():
        if native_target.get('isa') != 'PBXNativeTarget':
            continue
        count = sum(
            objects[build_file].get('fileRef') == refs[0]
            for phase_id in native_target['buildPhases']
            if objects[phase_id]['isa'] == 'PBXSourcesBuildPhase'
            for build_file in objects[phase_id]['files']
        )
        required = 1 if native_target is target else 0
        if count != required:
            missing.append(
                f"First Save requires {required} source membership in "
                f"{native_target['name']}, found {count}: {expected}"
            )
framework_phase = next(objects[item] for item in target['buildPhases'] if objects[item]['isa'] == 'PBXFrameworksBuildPhase')
package_roots = {'Actions': 'OtzariaActionCore', 'UIRouting': 'OtzariaUIRouting'}
package_specs = {f'Source/Otzaria/{folder}': name for folder, name in package_roots.items()}
host_path = 'Source/ChavrusaText/UIRoutingHost'
if (root / host_path / 'Package.swift').is_file():
    package_specs[host_path] = 'ChavrusaUIRoutingHost'
for relative_path, name in package_specs.items():
    package_path = root / relative_path
    if not (package_path / 'Package.swift').is_file():
        continue
    products = [item for item in target.get('packageProductDependencies', [])
                if objects[item].get('productName') == name]
    if len(products) != 1:
        missing.append(f'{name}: exactly one iOS package product dependency required')
        continue
    product = products[0]
    package = objects.get(objects[product].get('package'), {})
    if package.get('isa') != 'XCLocalSwiftPackageReference' or package.get('relativePath') != relative_path:
        missing.append(f'{name}: wrong local package reference')
    elif objects[product]['package'] not in objects[project['rootObject']].get('packageReferences', []):
        missing.append(f'{name}: package missing from project references')
    if sum(objects[item].get('productRef') == product for item in framework_phase['files']) != 1:
        missing.append(f'{name}: exactly one linked package product required')
# The real app uses explicit ChavrusaText membership even though MaktabahTests
# is synchronized. A standalone SDK compile cannot establish target membership.
overview_bridge = root / "Source/ChavrusaText/ReaderHost/ReaderOverviewPresentation.swift"
if overview_bridge.is_file() and "/* ReaderOverviewPresentation.swift in Sources */" not in sources:
    missing.append(overview_bridge.relative_to(root).as_posix())
# Only these four public adapter units are SPM-only. The other original reader
# files remain app compilation units. This map is reviewed against the exact
# root Package.swift below; changed manifest bytes require ownership re-review,
# never an automatic hash refresh or a directory-wide source exemption.
root_spm_only_sources = {
    'Source/Otzaria/SharedCorpus/OtzariaCorpusReader.swift': 'OtzariaSharedCorpus',
    'Source/Otzaria/SharedCorpus/OtzariaCorpusProvider.swift': 'OtzariaSharedCorpus',
    'Source/Otzaria/SharedCorpus/OtzariaCorpusProvenance.swift': 'OtzariaSharedCorpus',
    'Source/Otzaria/SharedZayit/OtzariaSharedZayitRuntime.swift': 'OtzariaSharedZayit',
}
root_package = root / 'Package.swift'
root_spm_authority = False
if 'OTZARIA_COMPONENT_SHARED_ROOT' in os.environ:
    missing.append('Root SPM app ownership requires the original non-component package graph')
elif not root_package.is_file() or root_package.is_symlink():
    missing.append('Root SPM ownership requires the original regular Package.swift')
# These reviewed manifests retain the exact four SPM-only owners: the
# original 18-source Corpus and the 19-source Corpus with the canonical
# identifier helper. That helper remains subject to the app-source scan.
# The reviewed fc4 successor changes only the Inspector revision literal
# from the 19-source manifest; its source ownership remains identical.
# The reviewed namespace relocation changes only three component source paths;
# the default graph and these exact four SPM-only source owners are unchanged.
elif hashlib.sha256(root_package.read_bytes()).hexdigest() not in (
    '8f9ca14cf03ad4790aef8de0d5f7e13bdce5e734e0977e2a7dbc9cbd947ccf69',
    '3602e7af22324addee21157dc5b8d3915e181aa946e093c9b11d0f68a0a21f24',
    'bf1cddbc04fa4e1b803ab22c15be52fc4db805424f18910b29589ca303ab152b',
    '122619661f9b59861717118e18f9109297efb3f501f88aa316d2a154fd44fcdc',
):
    missing.append('Root SPM ownership changed: re-review Package.swift and the exact source map')
else:
    root_spm_authority = True
    for expected, package_name in root_spm_only_sources.items():
        if not (root / expected).is_file():
            missing.append(f'{package_name}: original SPM source missing on disk: {expected}')
        for native_target in objects.values():
            if native_target.get('isa') != 'PBXNativeTarget':
                continue
            count = sum(
                resolved_source_paths.get(objects[build_file].get('fileRef')) == expected
                for phase_id in native_target['buildPhases']
                if objects[phase_id]['isa'] == 'PBXSourcesBuildPhase'
                for build_file in objects[phase_id]['files']
            )
            if count:
                missing.append(
                    f"SPM-owned source compiled into {native_target['name']} "
                    f"({count} memberships): {expected} ({package_name})"
                )
            # Current app/extension targets use explicit Sources. Any future
            # synchronized root covering these units needs its own review.
            for group in native_target.get('fileSystemSynchronizedGroups', []):
                group_path = project_relative_path(group)
                if group_path is None:
                    missing.append(f"Unresolved synchronized source root in {native_target['name']}")
                elif (group_path in {'', '.'} or expected == group_path
                      or expected.startswith(group_path.rstrip('/') + '/')):
                    missing.append(
                        f"SPM-owned source covered by {native_target['name']} "
                        f"synchronized root: {expected} ({package_name})"
                    )

for source in sorted((root / "Source" / "Otzaria").rglob("*.swift")):
    if '.build' in source.relative_to(root).parts:
        continue
    if "Experimental" in source.parts:
        continue
    if root_spm_authority and source.relative_to(root).as_posix() in root_spm_only_sources:
        continue
    relative = source.relative_to(root / 'Source/Otzaria').parts
    if relative[0] in package_roots:
        # SPM compiles its Sources and owns its manifest/tests. Only explicit
        # Integration sources outside that target belong in app source phases.
        if (len(relative) > 1 and relative[1] in {'Sources', 'Tests'}) or relative[1:] == ('Package.swift',):
            if f'/* {source.name} in Sources */' in sources:
                missing.append(f'SPM-owned file compiled into app: {source.relative_to(root).as_posix()}')
            continue
    token = f"/* {source.name} in Sources */"
    if token not in sources:
        missing.append(source.relative_to(root).as_posix())

if host_path in package_specs:
    source_phase = next(objects[item] for item in target['buildPhases'] if objects[item]['isa'] == 'PBXSourcesBuildPhase')
    for source in sorted((root / host_path).rglob('*.swift')):
        if '.build' in source.relative_to(root / host_path).parts:
            continue
        relative = source.relative_to(root / host_path)
        if relative.parts[0] in {'Sources', 'Tests'} or relative.as_posix() == 'Package.swift':
            if f'/* {source.name} in Sources */' in sources:
                missing.append(f'SPM-owned host file compiled into app: {source.relative_to(root).as_posix()}')
        elif relative.parts[0] == 'Integration':
            expected = source.relative_to(root).as_posix()
            refs = [key for key, item in objects.items()
                    if item.get('isa') == 'PBXFileReference' and resolved_source_paths.get(key) == expected]
            if len(refs) != 1 or sum(objects[item].get('fileRef') == refs[0] for item in source_phase['files']) != 1:
                missing.append(f'Exactly one app host Integration source required: {expected}')

for expected in [
    "OtzariaSearchEngine.xcframework in Frameworks",
    "MaktabahZayitSearch.xcframework in Frameworks",
]:
    if expected not in frameworks:
        missing.append(expected)

for expected in [
    "dictionary.json in Resources",
    "Acronyms.json in Resources",
    "miniTest10.profile.json in Resources",
]:
    if expected not in resources:
        missing.append(expected)

if missing:
    print("Missing Maktabah-iOS project membership:", file=sys.stderr)
    for item in missing:
        print(f"  {item}", file=sys.stderr)
    raise SystemExit(1)

print(
    "Verified Maktabah-iOS app/package source ownership for "
    f"{sum('.build' not in path.relative_to(root).parts for path in (root / 'Source/Otzaria').rglob('*.swift'))} Otzaria Swift files, "
    "Notebook first Save, both search frameworks, and required dictionaries"
)
