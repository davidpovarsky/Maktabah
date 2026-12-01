#!/usr/bin/env python3
"""Prepare a source-only full-v40 profile proposal; never edit the actual profile.

The actual product, final-source bindings and all three hosted SDK admission
files must already be committed. Only the unchanged original source predicates
validate the proposal. This program performs no native, SDK or network work.
"""
import argparse
import ast
from contextlib import contextmanager
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import subprocess

SELF = 'Scripts/CI/prepare-reader-full-v40-profile.py'
PROFILE = 'Scripts/CI/reader-full-v40-ui-observation.inputs.json'
PROFILE_TEMPLATE_SHA256 = 'd51304b5ea126a71522cb19f16403f797d26e12a97fe858b5076f90dd878aa41'
CONTROLLER = 'Scripts/CI/current_full_v40_hosted.py'
EXTENSION_SHA256 = '50cb6ae296ceb4f0078f7a0883d52974027a590dba491317f4c933fef7221fd7'
ROUTES = 'Scripts/CI/original-editor-hosted-sdk-routes-20261129.json'
DEBUG = 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json'
MANIFEST = 'Scripts/CI/final-integration-source.inputs.json'
BUILD_INPUTS = 'Scripts/CI/hq-stage2-focused-apple.inputs.json'
TREES = ('Source', 'Vendor', 'Maktabah.xcodeproj', 'Maktabah-iOSUITests')
ORIGINAL_GATES = {
    'Scripts/CI/reader-full-v40-ui-observation.py': 'dbbc3bd27044417c8faee9f17583089ce2da9463a3e1715d9403164903ed1317',
    'Scripts/CI/reader-full-v32-ui-observation.py': '75e1f2a609d1807c481fd8a28110940e68d8c9e97a2eb0092750db2107765d49',
    'Scripts/CI/final_integration_source.py': '51284c1a43b6c2e1dbf2f82f9c86dcf60939ceda5863c9c4171984be53f85117',
    'Scripts/CI/original_editor_sdk_routes.py': 'f64dcf73ecd68e653086abaf65c083c297edfbb9be9e3f276083c104b1b85491',
}


def require(value, message):
    if not value:
        raise ValueError(message)


def encoded(value):
    return (json.dumps(value, indent=2, ensure_ascii=True) + '\n').encode()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(root, *args, check=True):
    return subprocess.run(['git', '--no-optional-locks', '-C', str(root), *args],
                          capture_output=True, check=check, timeout=30)


def text(root, *args):
    return git(root, *args).stdout.decode().strip()


def clean_checkout(root, expected):
    require(re.fullmatch('[a-f0-9]{40}', expected), 'Use an exact execution commit')
    require(root.is_absolute() and root.resolve(strict=True) == root,
            'Use a real unaliased absolute checkout')
    require(text(root, 'rev-parse', '--show-toplevel') == str(root)
            and text(root, 'rev-parse', 'HEAD') == expected,
            'Wrong execution checkout')
    require(not text(root, 'status', '--porcelain', '--untracked-files=all', '--ignore-submodules=none'),
            'The execution checkout must be clean before and after preparation')


def input_record(root, expected, name):
    relative = PurePosixPath(name)
    require(isinstance(name, str) and name and not relative.is_absolute()
            and relative.as_posix() == name and '..' not in relative.parts
            and '\\' not in name, 'Input path escapes the reviewed checkout')
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path
            and path.stat().st_nlink == 1, 'Missing or aliased committed input: ' + name)
    rows = git(root, 'ls-tree', '-z', expected, '--', name).stdout.split(b'\0')
    require(len(rows) == 2 and not rows[-1], 'Input has no unique committed object: ' + name)
    header, actual_name = rows[0].split(b'\t', 1)
    mode, kind, blob = header.decode().split()
    require(mode in ('100644', '100755') and kind == 'blob' and actual_name.decode() == name,
            'Input is not a regular committed file: ' + name)
    raw = path.read_bytes()
    require(raw == git(root, 'show', expected + ':' + name).stdout,
            'Input differs from the execution commit: ' + name)
    return raw, {'path': name, 'git_blob': blob, 'mode': mode,
                 'bytes': len(raw), 'sha256': sha(raw)}


def extension_paths(raw):
    declarations = [node for node in ast.parse(raw).body
                    if isinstance(node, ast.Assign) and len(node.targets) == 1
                    and isinstance(node.targets[0], ast.Name)
                    and node.targets[0].id == 'REQUIRED_PROFILE_INPUTS']
    require(len(declarations) == 1, 'Exactly one reviewed input extension is required')
    value = ast.literal_eval(declarations[0].value)
    require(isinstance(value, tuple) and len(value) == 29
            and all(isinstance(name, str) for name in value)
            and len(set(value)) == len(value) and PROFILE not in value,
            'Invalid or self-referencing required input extension')
    require(sha(encoded(list(value))) == EXTENSION_SHA256,
            'The required input extension differs from the reviewed fixed contract')
    return list(value)


def qualified_source(root, expected, application, trees, records):
    """Run unchanged full-source and three-variant source admission predicates."""
    require(os.environ.get('ORIGINAL_EDITOR_HOSTED_ROUTES') == ROUTES
            and os.environ.get('ORIGINAL_EDITOR_HOSTED_ADMISSION') == DEBUG,
            'Both exact current hosted route and Debug selectors are required')
    binding = json.loads((root / BUILD_INPUTS).read_bytes()).get('final_product_source')
    require(isinstance(binding, dict) and set(binding) == {'manifest', 'sha256'}
            and binding['manifest'] == MANIFEST
            and binding['sha256'] == records[MANIFEST]['sha256'],
            'The committed HQ input must bind the exact final-source manifest')
    source = runpy.run_path(str(root / 'Scripts/CI/final_integration_source.py'))['verify'](
        root, root / MANIFEST, binding['sha256'])
    require(source.get('application_source_sha') == application
            and source.get('application_trees') == trees
            and source.get('manifest_sha256') == binding['sha256']
            and source.get('build_input_sha256') == records[BUILD_INPUTS]['sha256'],
            'The genuine full final-source proof belongs to another product or binding')
    catalog = runpy.run_path(str(root / 'Scripts/CI/original_editor_sdk_routes.py'))['load'](root)
    require(catalog.get('manifest_path') == ROUTES
            and catalog.get('manifest_sha256') == records[ROUTES]['sha256']
            and catalog.get('producer_kind') == 'github-actions'
            and catalog.get('artifact_kind') == 'private-release-asset'
            and set(catalog.get('routes', {})) == {'debug-simulator', 'release-device', 'release-simulator'},
            'The exact original hosted three-variant catalogue is required')
    for row in catalog['routes'].values():
        name = row['admission_path']
        require(name in records and row['admission_sha256'] == records[name]['sha256']
                and row['configuration_input']['app_source_binding'] == binding,
                'A selected SDK admission is outside the committed profile or product binding')
    return {'final_source': source, 'sdk_routes': {
        'manifest_path': ROUTES, 'manifest_sha256': catalog['manifest_sha256'],
        'sdk_source_sha': catalog['sdk_source_sha'], 'native_source_tree': catalog['native_source_tree'],
        'routes': {name: {key: row[key] for key in ('configuration', 'platform', 'admission_path', 'admission_sha256')}
                   for name, row in catalog['routes'].items()},
        'scope': 'Unchanged source-catalogue validation; no new SDK/runtime qualification'}}


@contextmanager
def expected_checkout(expected):
    old = os.environ.get('EXPECTED_CHECKOUT_SHA')
    require(old in (None, expected), 'Existing checkout selector conflicts with the proposal source')
    os.environ['EXPECTED_CHECKOUT_SHA'] = expected
    try:
        yield
    finally:
        if old is None:
            os.environ.pop('EXPECTED_CHECKOUT_SHA', None)
        else:
            os.environ['EXPECTED_CHECKOUT_SHA'] = old


def validate_original_proposal(root, proposal, expected):
    path = root / 'Scripts/CI/reader-full-v40-ui-observation.py'
    spec = importlib.util.spec_from_file_location('full_v40_profile_proposal_original', path)
    original = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(original)
    # Only this in-process reader points to the fresh proposal. No original
    # module body, predicate, actual profile path or tracked file is modified.
    original.INPUTS = proposal
    core = original.load_core()
    with expected_checkout(expected):
        return core.source_context(require_frozen=True)


def propose(root, application, expected, output):
    root, output = Path(root), Path(output)
    clean_checkout(root, expected)
    require(Path(__file__).resolve() == root / SELF,
            'Run this committed generator from the selected execution checkout')
    require(re.fullmatch('[a-f0-9]{40}', application)
            and git(root, 'merge-base', '--is-ancestor', application, expected, check=False).returncode == 0,
            'The exact product source must be an execution-source ancestor')
    trees = {name: text(root, 'rev-parse', expected + ':' + name) for name in TREES}
    require(all(text(root, 'rev-parse', application + ':' + name) == value for name, value in trees.items()),
            'The product and execution source trees differ')
    require(output.is_absolute() and not output.exists() and not output.is_symlink()
            and output.parent.is_dir() and output.parent.resolve(strict=True) == output.parent
            and not output.is_relative_to(root), 'Choose a fresh unaliased proposal directory outside the checkout')
    profile_raw, profile_record = input_record(root, expected, PROFILE)
    require(sha(profile_raw) == PROFILE_TEMPLATE_SHA256,
            'Preserve the exact original unfinalized profile; never replace an existing freeze')
    config = json.loads(profile_raw)
    extension_raw, extension_record = input_record(root, expected, CONTROLLER)
    extension = extension_paths(extension_raw)
    existing = config['execution_input_paths']
    require(len(existing) == len(set(existing)) == 67 and PROFILE not in existing,
            'Original execution inputs changed or self-reference the profile')
    names = existing + [name for name in extension if name not in existing]
    require(set(config['catalog_compiled_sources']).issubset(names), 'A compiled catalog source is omitted')
    records = {name: input_record(root, expected, name)[1] for name in names}
    require(all(records[name]['sha256'] == digest for name, digest in ORIGINAL_GATES.items()),
            'An original source predicate changed')
    qualifications = qualified_source(root, expected, application, trees, records)
    clean_checkout(root, expected)
    require(input_record(root, expected, PROFILE)[1] == profile_record,
            'Actual unfinalized profile changed during admission')
    proposed = dict(config)
    proposed.update(application_source_sha=application, application_trees=trees,
                    input_sha256={name: records[name]['sha256'] for name in names},
                    execution_input_paths=names,
                    source_status='FROZEN_SOURCE_INPUTS_ONLY_NATIVE_UI_NOT_EXECUTED')
    output.mkdir()
    candidate = output / Path(PROFILE).name
    with candidate.open('xb') as stream:
        stream.write(encoded(proposed))
    report = {'schema': 'otzaria.full-v40.profile-proposal/1', 'status': 'STARTED_NOT_ACCEPTED',
              'application_source_sha': application, 'execution_source_sha': expected,
              'application_trees': trees, 'original_profile': profile_record,
              'required_extension': {'controller': extension_record, 'contract_sha256': EXTENSION_SHA256,
                                     'paths': extension}, 'execution_inputs': records,
              'proposal': {'path': str(candidate), 'bytes': candidate.stat().st_size,
                           'sha256': sha(candidate.read_bytes())}, 'qualified_source': qualifications,
              'actual_profile_modified': False, 'native_ui_executed': 0, 'sdk_builds': 0,
              'network_requests': 0, 'workflow_dispatches': 0, 'native_acceptance': False,
              'validation_scope': 'Original v40 module INPUTS points only to this external proposal; unchanged load_core/source_context(require_frozen=True) predicates execute against the real checkout. This is not native or final dispatch acceptance.'}
    failure = None
    try:
        report['original_source_validation'] = validate_original_proposal(root, candidate, expected)
        clean_checkout(root, expected)
        require(input_record(root, expected, PROFILE)[1] == profile_record
                and {name: input_record(root, expected, name)[1] for name in names} == records,
                'Committed profile or execution bytes changed during proposal validation')
        report['status'] = 'SOURCE_PROFILE_PROPOSAL_ONLY_REQUIRES_REVIEW_AND_COMMIT'
    except BaseException as error:
        failure = error
        report.update(status='FAILED_NO_PROFILE_ACCEPTANCE', error_type=type(error).__name__, error=str(error))
    report['finished_at'] = datetime.now(timezone.utc).isoformat()
    with (output / 'RESULT.json').open('x') as stream:
        stream.write(encoded(report).decode())
    if failure is not None:
        raise failure
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', required=True, type=Path)
    parser.add_argument('--application-source', required=True)
    parser.add_argument('--expected-checkout', required=True)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    report = propose(args.root, args.application_source, args.expected_checkout, args.output)
    print(json.dumps({'status': report['status'], 'proposal': report['proposal'],
                      'actual_profile_modified': False, 'native_acceptance': False}))


if __name__ == '__main__':
    main()
